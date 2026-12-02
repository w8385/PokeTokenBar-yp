import Foundation

/// What the games ask for, as the dex card names it. Text lives in `LocalizationEvolution.swift`.
enum EvolutionOriginal: Equatable, Sendable {
    case happiness(Int)
    case affection(Int)
    case time(DayPeriod)
    /// A special Rockruff (Own Tempo) levelling up at dusk.
    case dusk
    case fullMoon
    case knownMove(String)
    case knownMoveType(String)
    case heldItem(String)
    case partySpecies(Int)
    case partyType(String)
    case relativeStats(Int)
    case beauty(Int)
    case upsideDown
    case rain
    case steps(Int)
    case multiplayer
    case criticalHits(Int)
    case damageTaken(Int)
    case recoil(Int)
    case moveUses(String, Int)
    case defeatedBisharp(Int)
    case coins(Int)
    case candies(Int)
    case tower
    case spinWithSweet
    case random
    case nature
    case shed
    case useItem(String)
    case trade
    case tradeHolding(String)
    case tradeForSpecies(Int)
}

/// How a trade step is met in this app: the receiver's copy evolves when the trade completes, or the Linking Cord
/// does it for a Pokémon the player already has.
enum EvolutionTrade: Equatable, Sendable {
    case plain
    /// The item is held while it is traded, so it goes along with the Pokémon, and a Linking Cord needs it equipped.
    case holding(ItemKind)
    /// Traded for this species, or (with a Linking Cord) while the player has it as a friend.
    case partner(Int)
}

/// A condition the app can check. All requirements of one path must hold; any one path opens the step.
enum EvolutionRequirement: Equatable, Sendable {
    enum Tally: String, Codable, Sendable { case won, lost, played }

    case pets(Int)
    case time(DayPeriod)
    case knownMove(String, fallbackLevel: Int)
    case knownFairyMove(fallbackLevel: Int)
    case holds(ItemKind)
    case bag(ItemKind)
    case friendLine(Int)
    case friendType(String)
    case anyFriend
    case flipped
    case spun
    case tokenRain
    case longStage(percent: Int)
    case battles(Tally, Int)
    case towerChosen
    case spent(Int)
    case candies(Int)
    /// The individual's own form at this species (`PokemonForm.resolved`); a path for one form's item.
    case form(PokemonForm)
    /// An individual in this form waits for dusk (`DayPeriod.isDusk`); any other form passes.
    case duskFor(PokemonForm)
}

/// How a step picks the evolved form from the individual as it evolves, when no item or tower names it.
enum EvolutionFormPick: Equatable, Sendable {
    /// `from` at the parent becomes `gives`; any other form takes the form of the period it evolves in.
    case time(day: PokemonForm, night: PokemonForm, from: PokemonForm, gives: PokemonForm)
    /// The nature as it evolves; an individual with no nature keeps its own form.
    case nature([PokemonNature: PokemonForm])

    func form(in ctx: EvolutionContext) -> PokemonForm? {
        switch self {
        case let .time(day, night, from, gives):
            if ctx.form == from { return gives }
            return ctx.period == .day ? day : night
        case .nature(let forms):
            return ctx.nature.flatMap { forms[$0] }
        }
    }
}

/// Picks one child of a branching step when the plan is made. Never a gate: the branch is settled once.
enum EvolutionSelector: Equatable, Sendable {
    case attackAbove, defenseAbove, attackEqualsDefense
    case seedEven, seedOdd
    case never

    func matches(_ traits: EvolutionTraits?) -> Bool {
        guard let traits else { return self == .seedEven || self == .attackEqualsDefense }
        switch self {
        case .attackAbove: return traits.attack > traits.defense
        case .defenseAbove: return traits.attack < traits.defense
        case .attackEqualsDefense: return traits.attack == traits.defense
        case .seedEven: return traits.seed % 2 == 0
        case .seedOdd: return traits.seed % 2 == 1
        case .never: return false
        }
    }
}

/// The per-individual values a selector reads. Tyrogue's three branches compare Attack with Defense at Lv.20
/// (both base 35), so only the IVs and the nature decide.
struct EvolutionTraits: Equatable, Sendable {
    static let tyrogueBase = 35
    static let tyrogueLevel = 20
    let seed: UInt64
    let attack: Int
    let defense: Int

    init(seed: UInt64, ivs: PokemonIVs?, nature: PokemonNature?) {
        func stat(_ name: String, _ iv: Int) -> Int {
            let neutral = (2 * Self.tyrogueBase + iv) * Self.tyrogueLevel / 100 + 5
            let tenths = Int(((nature?.modifier(for: name) ?? 1) * 10).rounded())
            return neutral * tenths / 10
        }
        self.seed = seed
        attack = stat("attack", ivs?.attack ?? 0)
        defense = stat("defense", ivs?.defense ?? 0)
    }
}

struct EvolutionRule: Sendable {
    let species: Int
    /// The `EvolutionRules.signature` values this rule answers; the invariant test fails on any other.
    let covers: Set<String>
    var original: [EvolutionOriginal]
    /// Any one path opens the step. Empty = no gate (a selector, or a form the app does not draw).
    var paths: [[EvolutionRequirement]]
    var selector: EvolutionSelector?
    var formNotShown = false
    /// Set when a trade also reaches the step. Trade-only steps have no `paths`: growth never gets there.
    var trade: EvolutionTrade?
    /// The species this step grows from, so the card also shows on that species' own page.
    var from: Int?
    /// The form each way into this step gives: the bag item used, or the tower picked (`EvolutionProgress.tower`).
    var itemForms: [ItemKind: PokemonForm] = [:]
    var towerForms: [String: PokemonForm] = [:]
    var formPick: EvolutionFormPick?

    /// The form the step gives through `path`; nil keeps the individual's own. `ctx` is the parent as it evolves.
    func form(through path: [EvolutionRequirement], in ctx: EvolutionContext) -> PokemonForm? {
        for requirement in path {
            if case .bag(let kind) = requirement, let form = itemForms[kind] { return form }
            if requirement == .towerChosen, let tower = ctx.progress.tower, let form = towerForms[tower] { return form }
        }
        return formPick?.form(in: ctx)
    }

    /// Whether an individual in `form` at the parent species may take this step.
    func admits(parentID: Int, form: PokemonForm?) -> Bool {
        EvolutionRules.admits(species, parentID: parentID, form: form)
    }

    /// Reached only by using an item: left out of the plan while a sibling can be reached by growth.
    var isItemOnly: Bool {
        !paths.isEmpty && paths.allSatisfy { path in path.contains { if case .bag = $0 { return true } else { return false } } }
    }

    /// Reached only by a trade or the Linking Cord, whatever other ways PokéAPI lists.
    var isTradeOnly: Bool { trade != nil && paths.isEmpty }

    /// Held items any way into this species names. Evolving here uses one up, whichever way opened.
    var heldItemsUsed: Set<ItemKind> {
        var items = Set(paths.joined().compactMap { requirement -> ItemKind? in
            if case .holds(let kind) = requirement { return kind } else { return nil }
        })
        if case .holding(let kind)? = trade { items.insert(kind) }
        return items
    }

    /// `heldItemsUsed` for an individual in `form`: the trade item only when that form takes the trade.
    func heldItemsUsed(by form: PokemonForm?) -> Set<ItemKind> {
        guard case .holding(let kind)? = trade, let from,
              !EvolutionRules.admits(species, parentID: from, form: form, via: .trade) else { return heldItemsUsed }
        return heldItemsUsed.subtracting([kind])
    }

    /// This step as an individual in `form` takes it: only the ways `EvolutionRules.wayForms` opens to that form.
    func shown(to form: PokemonForm?) -> EvolutionRule {
        guard let from else { return self }
        let opens = { EvolutionRules.admits(species, parentID: from, form: form, via: $0) }
        var rule = self
        rule.paths = paths.filter { path in
            path.allSatisfy { if case .bag(let kind) = $0 { opens(.item(kind)) } else { true } }
        }
        rule.original = original.filter { Self.way(of: $0).map(opens) ?? true }
        if trade != nil, !opens(.trade) { rule.trade = nil }
        return rule
    }

    private static func way(of original: EvolutionOriginal) -> EvolutionWay? {
        switch original {
        case .useItem(let slug): ItemKind.allCases.first { $0.evolutionItemName == slug }.map(EvolutionWay.item)
        case .trade, .tradeHolding, .tradeForSpecies: .trade
        default: nil
        }
    }
}

/// One way into a species, for `EvolutionRules.wayForms`.
enum EvolutionWay: Hashable, Sendable {
    case growth, trade
    case item(ItemKind)
}

/// Maps the PokéAPI evolution conditions the XP loop cannot read to app-native conditions. Keyed by the evolved
/// species. `EvolutionRulesTests` walks `Fixtures/evolution-steps.json` and fails on a step left out.
enum EvolutionRules {
    static func rule(for species: Int) -> EvolutionRule? { byID[species] }

    /// Steps PokéAPI lists with no condition at all (Manaphy under Phione); they keep growing by XP.
    static let unconditional: Set<Int> = [490]

    /// Evolving into the key also registers the value as a second individual (Nincada → Ninjask leaves a Shedinja).
    static let companions: [Int: Int] = [291: 292]

    static let stones: Set<String> = [
        "fire-stone", "water-stone", "thunder-stone", "leaf-stone", "moon-stone", "sun-stone", "shiny-stone",
        "dusk-stone", "dawn-stone", "ice-stone",
    ]
    private static let noise: Set<String> = [
        "version_group", "is_default", "region", "required_pokemon_form", "evolved_pokemon_form", "gender", "min_level",
    ]

    /// Names one PokéAPI `evolution_details` entry by what it asks for; nil when the XP loop already covers it
    /// (a level, a level at some time of day, a stone).
    static func signature(trigger: String, keys: Set<String>, item: String?) -> String? {
        let rest = keys.subtracting(noise).subtracting(["trigger"])
        switch trigger {
        case "level-up":
            return rest.isSubset(of: ["time_of_day"]) ? nil : "level-up+" + rest.sorted().joined(separator: "+")
        case "use-item":
            let extra = rest.subtracting(["item"])
            if let item, stones.contains(item), extra.isEmpty { return nil }
            return "use-item:\(item ?? "?")" + extra.sorted().map { "+" + $0 }.joined()
        default:
            return trigger + rest.sorted().map { "+" + $0 }.joined()
        }
    }

    /// The children a plan may pick: selectors settle their branch, and item-only children wait for their item.
    static func plannable(_ options: [EvoNode], traits: EvolutionTraits?) -> [EvoNode] {
        let selected = options.filter { rule(for: $0.speciesID)?.selector != nil }
        var pool = options
        if !selected.isEmpty {
            let matching = selected.filter { rule(for: $0.speciesID)?.selector?.matches(traits) == true }
            pool = options.filter { rule(for: $0.speciesID)?.selector == nil } + matching
            if pool.isEmpty { pool = options }
        }
        let free = pool.filter { rule(for: $0.speciesID)?.isItemOnly != true }
        return free.isEmpty ? pool : free
    }

    /// The requirements that open the step into `species` right now; empty when it has no rule, nil while closed.
    static func openPath(into species: Int, in context: EvolutionContext) -> [EvolutionRequirement]? {
        guard let rule = rule(for: species) else { return [] }
        return rule.openPath(in: context)
    }

    static func pathOpenByItself(into species: Int, in context: EvolutionContext) -> [EvolutionRequirement]? {
        guard let rule = rule(for: species) else { return [] }
        return rule.pathOpenByItself(in: context)
    }

    /// The children growth can reach; an item-only child is reached by using its item on the current form.
    static func growthChildren(_ options: [EvoNode], from parentID: Int, form: PokemonForm?) -> [EvoNode] {
        options.filter { grows(into: $0.speciesID, from: parentID, form: form) }
    }

    /// The children an individual in `form` at `parentID` may evolve into at all.
    static func admitted(_ options: [EvoNode], from parentID: Int, form: PokemonForm?) -> [EvoNode] {
        options.filter { admits($0.speciesID, parentID: parentID, form: form) }
    }

    /// The parent's forms that may grow into each species; a species missing here takes every form.
    static let fromForms: [Int: Set<PokemonForm>] = [
        53: ["normal", "alola"], 195: ["normal"], 461: ["normal"], 563: ["normal"],
        862: ["galar"], 863: ["galar"], 864: ["galar"], 865: ["galar"], 866: ["galar"], 867: ["galar"],
        902: ["white-striped"], 903: ["hisui"], 904: ["hisui"], 980: ["paldea"],
    ].mapValues { Set($0.map { PokemonForm($0) }) }

    static func admits(_ species: Int, parentID: Int, form: PokemonForm?) -> Bool {
        guard let forms = fromForms[species] else { return true }
        return PokemonForm.resolved(speciesID: parentID, form: form).map(forms.contains) ?? false
    }

    /// The parent and the one parent form each way into a species is for (PokéAPI `required_pokemon_form`); a way
    /// missing here takes every form `admits` lets in.
    static let wayForms: [Int: (from: Int, forms: [EvolutionWay: PokemonForm])] = [
        28: (27, [.item(.iceStone): PokemonForm("alola")]),
        38: (37, [.item(.fireStone): PokemonForm("normal"), .item(.iceStone): PokemonForm("alola")]),
        80: (79, [.growth: PokemonForm("normal"), .item(.galaricaCuff): PokemonForm("galar")]),
        101: (100, [.item(.leafStone): PokemonForm("hisui")]),
        199: (79, [.trade: PokemonForm("normal"), .item(.galaricaWreath): PokemonForm("galar")]),
        555: (554, [.item(.iceStone): PokemonForm("galar")]),
    ]

    static func admits(_ species: Int, parentID: Int, form: PokemonForm?, via way: EvolutionWay) -> Bool {
        guard admits(species, parentID: parentID, form: form) else { return false }
        guard let gate = wayForms[species], gate.from == parentID, let only = gate.forms[way] else { return true }
        return PokemonForm.resolved(speciesID: parentID, form: form) == only
    }

    /// Whether growth alone takes an individual in `form` at `parentID` into `species`.
    static func grows(into species: Int, from parentID: Int, form: PokemonForm?) -> Bool {
        rule(for: species)?.isItemOnly != true && admits(species, parentID: parentID, form: form, via: .growth)
    }

    /// Card rules for the steps an individual in `form` at `parentID` takes only with a bag item (Galarian Slowpoke).
    static func itemSteps(from parentID: Int, form: PokemonForm?) -> [EvolutionRule] {
        wayForms.keys.sorted().compactMap { itemStep(into: $0, from: parentID, form: form) }
    }

    /// The card rule for reaching `species` only with a bag item, for an individual in `form` that grew from its parent.
    static func itemStep(into species: Int, form: PokemonForm?) -> EvolutionRule? {
        wayForms[species].flatMap { itemStep(into: species, from: $0.from, form: form) }
    }

    private static func itemStep(into species: Int, from parentID: Int, form: PokemonForm?) -> EvolutionRule? {
        guard let gate = wayForms[species], gate.from == parentID,
              !grows(into: species, from: parentID, form: form) else { return nil }
        let kinds = gate.forms.keys.compactMap { way -> ItemKind? in
            guard case .item(let kind) = way, admits(species, parentID: parentID, form: form, via: way) else { return nil }
            return kind
        }.sorted { $0.rawValue < $1.rawValue }
        guard !kinds.isEmpty else { return nil }
        return EvolutionRule(species: species, covers: [], original: kinds.compactMap { $0.evolutionItemName }.map {
            .useItem($0)
        }, paths: kinds.map { [.bag($0)] }, from: parentID)
    }

    /// At the moment of evolving, a branch chosen by a selector follows the traits as they are now (a mint
    /// changes the nature after the plan was made).
    static func resolvingSelector(_ planned: EvoNode, among siblings: [EvoNode], traits: EvolutionTraits?) -> EvoNode {
        guard let selector = rule(for: planned.speciesID)?.selector, !selector.matches(traits) else { return planned }
        return siblings.first { rule(for: $0.speciesID)?.selector?.matches(traits) == true } ?? planned
    }

    private static let byID: [Int: EvolutionRule] = Dictionary(table.map { ($0.species, $0) }, uniquingKeysWith: { a, _ in a })

    static var all: [EvolutionRule] { table.sorted { $0.species < $1.species } }
}
