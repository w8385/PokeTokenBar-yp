import Foundation

enum AbilityCapsule {
    static let price = PokemonBalance.Price.abilityCapsule
}

enum AbilityPatch {
    static let price = PokemonBalance.Price.abilityPatch
}

enum BottleCap {
    static let price = PokemonBalance.Price.bottleCap
    static let goldPrice = PokemonBalance.Price.goldBottleCap
    static let maxIV = 31
}

enum MirrorHerb {
    static let price = PokemonBalance.Price.mirrorHerb
}

/// Which species get attacking egg moves from a Mirror Herb, parsed from the generated `EggMoveTable`.
enum EggMoves {
    static let speciesWithAttacking: Set<Int> = Set(
        EggMoveTable.speciesWithAttackingEggMoves.split(whereSeparator: { $0 == "," || $0.isNewline }).compactMap { Int($0) })

    static func hasAttacking(speciesID: Int) -> Bool { speciesWithAttacking.contains(speciesID) }
}

/// Key items that switch a species between its forms, the way an NPC team fields them.
enum FormTool {
    static let price = PokemonBalance.Price.formTool

    static func species(of kind: ItemKind) -> Set<Int>? {
        switch kind {
        case .revealGlass: [641, 642, 645, 905]
        case .dnaSplicers: [646]
        case .reinsOfUnity: [898]
        case .prisonBottle: [720]
        case .gracidea: [492]
        case .rotomCatalog: [479]
        case .meteorite: [386]
        case .redNectar, .yellowNectar, .pinkNectar, .purpleNectar: [741]
        case .nSolarizer, .nLunarizer: [800]
        case .zygardeCube: [718]
        default: nil
        }
    }

    /// The one form a Nectar or a Necrozma fusion item gives; nil for a tool that switches between all of them.
    static func form(of kind: ItemKind) -> PokemonForm? {
        switch kind {
        case .redNectar: PokemonForm("baile")
        case .yellowNectar: PokemonForm("pom-pom")
        case .pinkNectar: PokemonForm("pau")
        case .purpleNectar: PokemonForm("sensu")
        case .nSolarizer: PokemonForm("dusk")
        case .nLunarizer: PokemonForm("dawn")
        default: nil
        }
    }

    /// An N-Solarizer or N-Lunarizer also splits its fused Necrozma back.
    private static let fusions: Set<ItemKind> = [.nSolarizer, .nLunarizer]

    static func tools(forSpecies speciesID: Int) -> [ItemKind] {
        ItemKind.allCases.filter { species(of: $0)?.contains(speciesID) == true }
    }

    static func tool(forSpecies speciesID: Int) -> ItemKind? { tools(forSpecies: speciesID).first }

    /// The key items it takes to turn the species from `current` into `target`; empty when none does.
    static func tools(speciesID: Int, from current: PokemonForm?, to target: PokemonForm) -> Set<ItemKind> {
        let all = tools(forSpecies: speciesID)
        guard all.contains(where: { form(of: $0) != nil }) else { return Set(all.prefix(1)) }
        let current = PokemonForm.resolved(speciesID: speciesID, form: current)
        return Set(all.filter { form(of: $0) == target || (fusions.contains($0) && form(of: $0) == current) })
    }

    /// The species a fused form takes in, which the player must own: Solgaleo for Dusk Mane, Lunala for Dawn Wings.
    static func partner(speciesID: Int, form: PokemonForm) -> Int? {
        guard speciesID == 800 else { return nil }
        return [PokemonForm("dusk"): 791, PokemonForm("dawn"): 792][form]
    }

    /// Gracidea turns Shaymin to Sky Forme only by day; going back to Land works any time.
    static func needsDay(speciesID: Int, form: PokemonForm) -> Bool {
        speciesID == 492 && form == PokemonForm("sky")
    }
}

/// Keldeo battles and is drawn as Resolute while it knows Secret Sword, as Showdown's validator sets it.
/// Like Rayquaza's Dragon Ascent, the moves decide it and the save keeps Keldeo's own form.
enum ResoluteKeldeo {
    static let speciesID = 647
    static let pokemonID = 10024
    static let secretSword = 548

    static func pokemonID(speciesID: Int, moves: [Int]) -> Int? {
        speciesID == Self.speciesID && moves.contains(secretSword) ? pokemonID : nil
    }

    /// The same individual under either Keldeo id, as a Slack op names it by the id it was uploaded with.
    static func ordinary(_ pokemonID: Int) -> Int { pokemonID == Self.pokemonID ? speciesID : pokemonID }
}

extension ItemKind {
    /// Used on one picked Pokémon from its Box page.
    var isTrainingItem: Bool { self == .mint || trainingSlug != nil }

    /// PokéAPI item name, used for both the sprite and the lore.
    var trainingSlug: String? {
        switch self {
        case .abilityCapsule: "ability-capsule"
        case .abilityPatch: "ability-patch"
        case .bottleCap: "bottle-cap"
        case .goldBottleCap: "gold-bottle-cap"
        case .revealGlass: "reveal-glass"
        case .dnaSplicers: "dna-splicers"
        case .reinsOfUnity: "reins-of-unity"
        case .prisonBottle: "prison-bottle"
        case .gracidea: "gracidea"
        case .rotomCatalog: "rotom-catalog"
        case .meteorite: "meteorite"
        case .redNectar: "red-nectar"
        case .yellowNectar: "yellow-nectar"
        case .pinkNectar: "pink-nectar"
        case .purpleNectar: "purple-nectar"
        case .nSolarizer: "n-solarizer--merge"
        case .nLunarizer: "n-lunarizer--merge"
        case .zygardeCube: "zygarde-cube"
        case .mirrorHerb: "mirror-herb"
        default: nil
        }
    }
}

/// Battle data of the forms that are separate PokéAPI varieties, keyed by that variety's `pokemon_id`.
/// The species details only describe the default form.
struct FormBattleData: Sendable, Equatable {
    let types: [String]
    let baseStats: [String: Int]
    let abilities: [PokemonAbilityOption]

    private init(_ types: [String], _ stats: [Int], ability: String) {
        self.init(types, stats, abilities: [ability])
    }

    private init(_ types: [String], _ stats: [Int], ability: String, hidden: String) {
        self.types = types
        baseStats = Dictionary(uniqueKeysWithValues: zip(PokemonStatCalculator.order, stats))
        abilities = [PokemonAbilityOption(name: ability, slot: 1, isHidden: false),
                     PokemonAbilityOption(name: hidden, slot: 3, isHidden: true)]
    }

    /// `abilities` in PokéAPI slot order; with three, the third is the hidden one.
    private init(_ types: [String], _ stats: [Int], abilities: [String]) {
        self.types = types
        baseStats = Dictionary(uniqueKeysWithValues: zip(PokemonStatCalculator.order, stats))
        self.abilities = abilities.enumerated().map { index, name in
            PokemonAbilityOption(name: name, slot: index + 1, isHidden: abilities.count == 3 && index == 2)
        }
    }

    static let byPokemonID: [Int: FormBattleData] = [
        10001: .init(["psychic"], [50, 180, 20, 180, 20, 150], ability: "pressure"),
        10002: .init(["psychic"], [50, 70, 160, 70, 160, 90], ability: "pressure"),
        10003: .init(["psychic"], [50, 95, 90, 95, 90, 180], ability: "pressure"),
        10004: .init(["bug", "ground"], [60, 79, 105, 59, 85, 36], ability: "anticipation", hidden: "overcoat"),
        10005: .init(["bug", "steel"], [60, 69, 95, 69, 95, 36], ability: "anticipation", hidden: "overcoat"),
        10006: .init(["grass", "flying"], [100, 103, 75, 120, 75, 127], ability: "serene-grace"),
        10007: .init(["ghost", "dragon"], [150, 120, 100, 120, 100, 90], ability: "levitate"),
        10008: .init(["electric", "fire"], [50, 65, 107, 105, 107, 86], ability: "levitate"),
        10009: .init(["electric", "water"], [50, 65, 107, 105, 107, 86], ability: "levitate"),
        10010: .init(["electric", "ice"], [50, 65, 107, 105, 107, 86], ability: "levitate"),
        10011: .init(["electric", "flying"], [50, 65, 107, 105, 107, 86], ability: "levitate"),
        10012: .init(["electric", "grass"], [50, 65, 107, 105, 107, 86], ability: "levitate"),
        10013: .init(["fire"], [70, 70, 70, 70, 70, 70], ability: "forecast"),
        10014: .init(["water"], [70, 70, 70, 70, 70, 70], ability: "forecast"),
        10015: .init(["ice"], [70, 70, 70, 70, 70, 70], ability: "forecast"),
        10016: .init(["water"], [70, 92, 65, 80, 55, 98], abilities: ["rock-head", "adaptability", "mold-breaker"]),
        10017: .init(["fire", "psychic"], [105, 30, 105, 140, 105, 55], ability: "sheer-force", hidden: "zen-mode"),
        10018: .init(["normal", "fighting"], [100, 128, 90, 77, 77, 128], ability: "serene-grace"),
        10024: .init(["water", "fighting"], [91, 72, 90, 129, 90, 108], ability: "justified"),
        10019: .init(["flying"], [79, 100, 80, 110, 90, 121], ability: "regenerator"),
        10020: .init(["electric", "flying"], [79, 105, 70, 145, 80, 101], ability: "volt-absorb"),
        10021: .init(["ground", "flying"], [89, 145, 90, 105, 80, 91], ability: "intimidate"),
        10249: .init(["fairy", "flying"], [74, 115, 110, 135, 100, 46], ability: "overcoat"),
        10086: .init(["psychic", "dark"], [80, 160, 60, 170, 130, 80], ability: "magician"),
        10022: .init(["dragon", "ice"], [125, 170, 100, 120, 90, 95], ability: "teravolt"),
        10023: .init(["dragon", "ice"], [125, 120, 90, 170, 100, 95], ability: "turboblaze"),
        10191: .init(["fighting", "water"], [100, 130, 100, 63, 60, 97], ability: "unseen-fist"),
        10193: .init(["psychic", "ice"], [100, 165, 150, 85, 130, 50], ability: "as-one-glastrier"),
        10194: .init(["psychic", "ghost"], [100, 85, 80, 165, 100, 150], ability: "as-one-spectrier"),
        10025: .init(["psychic"], [74, 48, 76, 83, 81, 104], abilities: ["keen-eye", "infiltrator", "competitive"]),
        10186: .init(["psychic", "normal"], [70, 55, 65, 95, 105, 85],
                     abilities: ["own-tempo", "synchronize", "psychic-surge"]),
        10248: .init(["water", "ghost"], [120, 92, 65, 100, 75, 78],
                     abilities: ["swift-swim", "adaptability", "mold-breaker"]),
        10254: .init(["normal"], [115, 90, 70, 59, 90, 65], abilities: ["aroma-veil", "gluttony", "thick-fat"]),
        10077: .init(["water"], [100, 150, 90, 180, 160, 90], ability: "primordial-sea"),
        10078: .init(["ground", "fire"], [100, 180, 160, 150, 90, 90], ability: "desolate-land"),
        10155: .init(["psychic", "steel"], [97, 157, 127, 113, 109, 77], ability: "prism-armor"),
        10156: .init(["psychic", "ghost"], [97, 113, 109, 157, 127, 77], ability: "prism-armor"),
        10157: .init(["psychic", "dragon"], [97, 167, 97, 167, 97, 129], ability: "neuroforce"),
        10123: .init(["electric", "flying"], [75, 70, 70, 98, 70, 93], ability: "dancer"),
        10124: .init(["psychic", "flying"], [75, 70, 70, 98, 70, 93], ability: "dancer"),
        10125: .init(["ghost", "flying"], [75, 70, 70, 98, 70, 93], ability: "dancer"),
        10181: .init(["dragon", "ground"], [54, 100, 71, 61, 85, 115], ability: "aura-break"),
        10118: .init(["dragon", "ground"], [54, 100, 71, 61, 85, 115], ability: "power-construct"),
        10119: .init(["dragon", "ground"], [108, 100, 121, 81, 95, 95], ability: "power-construct"),
        10245: .init(["steel", "dragon"], [100, 100, 120, 150, 120, 90], ability: "pressure", hidden: "telepathy"),
        10246: .init(["water", "dragon"], [90, 100, 100, 150, 120, 120], ability: "pressure", hidden: "telepathy"),
        10188: .init(["fairy", "steel"], [92, 150, 115, 80, 115, 148], ability: "intrepid-sword"),
        10189: .init(["fighting", "steel"], [92, 120, 140, 80, 140, 128], ability: "dauntless-shield"),
        10027: .init(["ghost", "grass"], [44, 66, 70, 44, 55, 56], abilities: ["pickup", "frisk", "insomnia"]),
        10028: .init(["ghost", "grass"], [54, 66, 70, 44, 55, 46], abilities: ["pickup", "frisk", "insomnia"]),
        10029: .init(["ghost", "grass"], [59, 66, 70, 44, 55, 41], abilities: ["pickup", "frisk", "insomnia"]),
        10030: .init(["ghost", "grass"], [55, 85, 122, 58, 75, 99], abilities: ["pickup", "frisk", "insomnia"]),
        10031: .init(["ghost", "grass"], [75, 95, 122, 58, 75, 69], abilities: ["pickup", "frisk", "insomnia"]),
        10032: .init(["ghost", "grass"], [85, 100, 122, 58, 75, 54], abilities: ["pickup", "frisk", "insomnia"]),
        10260: .init(["normal", "flying"], [82, 96, 51, 45, 51, 92], abilities: ["intimidate", "hustle", "guts"]),
        10261: .init(["normal", "flying"], [82, 96, 51, 45, 51, 92],
                     abilities: ["intimidate", "hustle", "sheer-force"]),
        10262: .init(["normal", "flying"], [82, 96, 51, 45, 51, 92],
                     abilities: ["intimidate", "hustle", "sheer-force"]),
        10263: .init(["ghost"], [45, 30, 25, 75, 45, 80], ability: "run-away"),
        10147: .init(["steel", "fairy"], [80, 95, 115, 130, 115, 65], ability: "soul-heart"),
        10258: .init(["dragon", "water"], [68, 50, 60, 120, 95, 82], ability: "commander", hidden: "storm-drain"),
        10259: .init(["dragon", "water"], [68, 50, 60, 120, 95, 82], ability: "commander", hidden: "storm-drain"),
        10247: .init(["water"], [70, 92, 65, 80, 55, 98], abilities: ["rattled", "adaptability", "mold-breaker"]),
        10151: .init(["rock"], [45, 65, 40, 30, 40, 60], ability: "own-tempo"),
        10126: .init(["rock"], [85, 115, 75, 55, 75, 82], abilities: ["keen-eye", "vital-spirit", "no-guard"]),
        10152: .init(["rock"], [75, 117, 65, 55, 65, 110], ability: "tough-claws"),
        10184: .init(["electric", "poison"], [75, 98, 70, 114, 70, 75], abilities: ["punk-rock", "minus", "technician"]),
    ]

    static func of(speciesID: Int, form: PokemonForm?, gender: PokemonGender?) -> FormBattleData? {
        PokemonForm.varietyID(speciesID: speciesID, form: form, gender: gender).flatMap { byPokemonID[$0] }
    }

    /// The ability this individual has in its current form: the form's option with the same slot, else its first.
    static func abilityName(speciesID: Int, form: PokemonForm?, profile: PokemonProfile) -> String? {
        guard let data = of(speciesID: speciesID, form: form, gender: profile.gender) else { return profile.abilityName }
        let option = data.abilities.first { $0.slot == profile.abilitySlot && $0.isHidden == profile.abilityIsHidden }
            ?? data.abilities.first
        return option?.name
    }
}

extension PokemonDetails {
    /// These details with the types, base stats and abilities of a form that is its own variety.
    func applying(_ form: FormBattleData?) -> PokemonDetails {
        guard let form else { return self }
        return PokemonDetails(speciesID: speciesID, name: name, height: height, weight: weight,
                              baseExperience: baseExperience, genderRate: genderRate, types: form.types,
                              baseStats: form.baseStats, abilities: form.abilities, moves: moves)
    }
}

/// The classic nature chart: rows raise a stat, columns lower one, and the diagonal changes nothing.
enum NatureGrid {
    static let stats = ["attack", "defense", "special-attack", "special-defense", "speed"]

    static let rows: [[PokemonNature]] = stats.map { up in
        stats.map { down in
            PokemonNature.allCases.first { nature in
                up == down ? isNeutral(nature) && neutralIndex(nature) == stats.firstIndex(of: up)
                           : nature.modifier(for: up) > 1 && nature.modifier(for: down) < 1
            }!
        }
    }

    private static func isNeutral(_ nature: PokemonNature) -> Bool {
        stats.allSatisfy { nature.modifier(for: $0) == 1 }
    }

    private static let neutralOrder: [PokemonNature] = [.hardy, .docile, .bashful, .quirky, .serious]
    private static func neutralIndex(_ nature: PokemonNature) -> Int? { neutralOrder.firstIndex(of: nature) }

    /// The raised and lowered stat, or nil for a neutral nature.
    static func change(of nature: PokemonNature) -> (up: String, down: String)? {
        guard let up = stats.first(where: { nature.modifier(for: $0) > 1 }),
              let down = stats.first(where: { nature.modifier(for: $0) < 1 }) else { return nil }
        return (up, down)
    }
}
