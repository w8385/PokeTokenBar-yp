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
        10091: .init(["dark", "normal"], [30, 56, 35, 25, 35, 72], abilities: ["gluttony", "hustle", "thick-fat"]),
        10092: .init(["dark", "normal"], [75, 71, 70, 40, 80, 77], abilities: ["gluttony", "hustle", "thick-fat"]),
        10100: .init(["electric", "psychic"], [60, 85, 50, 95, 85, 110], ability: "surge-surfer"),
        10101: .init(["ice", "steel"], [50, 75, 90, 10, 35, 40], ability: "snow-cloak", hidden: "slush-rush"),
        10102: .init(["ice", "steel"], [75, 100, 120, 25, 65, 65], ability: "snow-cloak", hidden: "slush-rush"),
        10103: .init(["ice"], [38, 41, 40, 50, 65, 65], ability: "snow-cloak", hidden: "snow-warning"),
        10104: .init(["ice", "fairy"], [73, 67, 75, 81, 100, 109], ability: "snow-cloak", hidden: "snow-warning"),
        10105: .init(["ground", "steel"], [10, 55, 30, 35, 45, 90],
                     abilities: ["sand-veil", "tangling-hair", "sand-force"]),
        10106: .init(["ground", "steel"], [35, 100, 60, 50, 70, 110],
                     abilities: ["sand-veil", "tangling-hair", "sand-force"]),
        10107: .init(["dark"], [40, 35, 35, 50, 40, 90], abilities: ["pickup", "technician", "rattled"]),
        10161: .init(["steel"], [50, 65, 55, 40, 40, 40], abilities: ["pickup", "tough-claws", "unnerve"]),
        10108: .init(["dark"], [65, 60, 60, 75, 65, 115], abilities: ["fur-coat", "technician", "rattled"]),
        10229: .init(["fire", "rock"], [60, 75, 45, 65, 50, 55], abilities: ["intimidate", "flash-fire", "rock-head"]),
        10230: .init(["fire", "rock"], [95, 115, 80, 95, 80, 90], abilities: ["intimidate", "flash-fire", "rock-head"]),
        10109: .init(["rock", "electric"], [40, 80, 100, 30, 30, 20],
                     abilities: ["magnet-pull", "sturdy", "galvanize"]),
        10110: .init(["rock", "electric"], [55, 95, 115, 45, 45, 35],
                     abilities: ["magnet-pull", "sturdy", "galvanize"]),
        10111: .init(["rock", "electric"], [80, 120, 130, 55, 65, 45],
                     abilities: ["magnet-pull", "sturdy", "galvanize"]),
        10162: .init(["psychic"], [50, 85, 55, 65, 65, 90], abilities: ["run-away", "pastel-veil", "anticipation"]),
        10163: .init(["psychic", "fairy"], [65, 100, 70, 80, 80, 105],
                     abilities: ["run-away", "pastel-veil", "anticipation"]),
        10164: .init(["psychic"], [90, 65, 65, 40, 40, 15], abilities: ["gluttony", "own-tempo", "regenerator"]),
        10165: .init(["poison", "psychic"], [95, 100, 95, 100, 70, 30],
                     abilities: ["quick-draw", "own-tempo", "regenerator"]),
        10166: .init(["fighting"], [52, 95, 55, 58, 62, 55], ability: "steadfast", hidden: "scrappy"),
        10112: .init(["poison", "dark"], [80, 80, 50, 40, 50, 25],
                     abilities: ["poison-touch", "gluttony", "power-of-alchemy"]),
        10113: .init(["poison", "dark"], [105, 105, 75, 65, 100, 50],
                     abilities: ["poison-touch", "gluttony", "power-of-alchemy"]),
        10231: .init(["electric", "grass"], [40, 30, 50, 55, 55, 100],
                     abilities: ["soundproof", "static", "aftermath"]),
        10232: .init(["electric", "grass"], [60, 50, 70, 80, 80, 150],
                     abilities: ["soundproof", "static", "aftermath"]),
        10114: .init(["grass", "dragon"], [95, 105, 85, 125, 75, 45], ability: "frisk", hidden: "harvest"),
        10115: .init(["fire", "ghost"], [60, 80, 110, 50, 80, 45],
                     abilities: ["cursed-body", "lightning-rod", "rock-head"]),
        10167: .init(["poison", "fairy"], [65, 90, 120, 85, 70, 60],
                     abilities: ["levitate", "neutralizing-gas", "misty-surge"]),
        10168: .init(["ice", "psychic"], [50, 65, 65, 90, 90, 100],
                     abilities: ["vital-spirit", "screen-cleaner", "ice-body"]),
        10250: .init(["fighting"], [75, 110, 105, 30, 70, 100], abilities: ["intimidate", "anger-point", "cud-chew"]),
        10251: .init(["fighting", "fire"], [75, 110, 105, 30, 70, 100],
                     abilities: ["intimidate", "anger-point", "cud-chew"]),
        10252: .init(["fighting", "water"], [75, 110, 105, 30, 70, 100],
                     abilities: ["intimidate", "anger-point", "cud-chew"]),
        10169: .init(["psychic", "flying"], [90, 85, 85, 125, 100, 95], ability: "competitive"),
        10170: .init(["fighting", "flying"], [90, 125, 90, 85, 90, 100], ability: "defiant"),
        10171: .init(["dark", "flying"], [90, 85, 90, 100, 125, 90], ability: "berserk"),
        10233: .init(["fire", "ghost"], [73, 84, 78, 119, 85, 95], ability: "blaze", hidden: "frisk"),
        10253: .init(["poison", "ground"], [55, 45, 45, 25, 25, 15],
                     abilities: ["poison-point", "water-absorb", "unaware"]),
        10172: .init(["poison", "psychic"], [95, 65, 80, 110, 110, 30],
                     abilities: ["curious-medicine", "own-tempo", "regenerator"]),
        10234: .init(["dark", "poison"], [65, 95, 85, 55, 55, 85],
                     abilities: ["poison-point", "swift-swim", "intimidate"]),
        10235: .init(["fighting", "poison"], [55, 95, 55, 35, 75, 115],
                     abilities: ["inner-focus", "keen-eye", "pickpocket"]),
        10173: .init(["ghost"], [60, 55, 100, 65, 100, 30], ability: "weak-armor", hidden: "cursed-body"),
        10174: .init(["dark", "normal"], [38, 30, 41, 30, 41, 60], abilities: ["pickup", "gluttony", "quick-feet"]),
        10175: .init(["dark", "normal"], [78, 70, 61, 50, 61, 100], abilities: ["pickup", "gluttony", "quick-feet"]),
        10236: .init(["water", "dark"], [90, 108, 80, 100, 65, 85], ability: "torrent", hidden: "sharpness"),
        10237: .init(["grass", "fighting"], [70, 105, 75, 50, 75, 105],
                     abilities: ["chlorophyll", "hustle", "leaf-guard"]),
        10176: .init(["ice"], [70, 90, 45, 15, 45, 50], ability: "hustle", hidden: "inner-focus"),
        10177: .init(["ice"], [105, 140, 55, 30, 55, 95], ability: "gorilla-tactics", hidden: "zen-mode"),
        10178: .init(["ice", "fire"], [105, 160, 55, 30, 55, 135], ability: "gorilla-tactics", hidden: "zen-mode"),
        10179: .init(["ground", "ghost"], [38, 55, 85, 30, 65, 30], ability: "wandering-spirit"),
        10238: .init(["normal", "ghost"], [35, 60, 40, 85, 40, 70], ability: "illusion"),
        10239: .init(["normal", "ghost"], [55, 100, 60, 125, 60, 110], ability: "illusion"),
        10180: .init(["ground", "steel"], [109, 81, 99, 66, 84, 32], ability: "mimicry"),
        10240: .init(["psychic", "flying"], [110, 83, 70, 112, 70, 65],
                     abilities: ["keen-eye", "sheer-force", "tinted-lens"]),
        10241: .init(["steel", "dragon"], [58, 75, 83, 83, 113, 40], abilities: ["sap-sipper", "shell-armor", "gooey"]),
        10242: .init(["steel", "dragon"], [80, 100, 100, 110, 150, 60],
                     abilities: ["sap-sipper", "shell-armor", "gooey"]),
        10243: .init(["ice", "rock"], [95, 127, 184, 34, 36, 38], abilities: ["strong-jaw", "ice-body", "sturdy"]),
        10244: .init(["grass", "fighting"], [88, 112, 80, 95, 95, 60], ability: "overgrow", hidden: "scrappy"),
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
