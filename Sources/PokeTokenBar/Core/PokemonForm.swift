import Foundation

/// An individual's appearance within a species: Unown's letter, Shaymin's Sky Forme, Shellos's sea.
///
/// The value belongs to the individual and is resolved per species of its line, so a Sandy Burmy
/// becomes a Sandy Wormadam while the Mothim branch keeps Mothim's single appearance. Species IDs
/// and evolution paths are unchanged; the form only selects sprites, names and collection slots.
struct PokemonForm: RawRepresentable, Codable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) { self.rawValue = rawValue }
    init(_ rawValue: String) { self.rawValue = rawValue }

    static let unownSpeciesID = 201

    /// Unown shows its letter instead of a localized form name.
    var symbol: String {
        switch rawValue {
        case "exclamation": return "!"
        case "question": return "?"
        default: return rawValue.uppercased()
        }
    }

    // MARK: Catalog

    /// `pokemonID` is the PokéAPI variety whose static PNG holds this form (`10006.png` for Sky
    /// Shaymin); nil means the static sprite is named like the animated one (`412-sandy.png`).
    /// `formID` is the PokéAPI `pokemon-form` resource that carries the localized form names.
    struct Entry: Sendable {
        /// What gives the form, as Showdown files it: only `.stored` forms belong to an individual (hatch,
        /// dex slot, save). The others are drawn while a battle, a held item or a known move gives them.
        enum Kind: Sendable { case stored, battle, heldItem, move }

        /// The animated sprite upstream: the Gen V GIF named like the form, or the Showdown GIF named like the
        /// static sprite (`.standard`); the Showdown GIF of a form Gen V never drew, on a species it did
        /// (`.showdown`: Alolan Rattata, White-Striped Basculin); a Showdown GIF spelled differently
        /// (`666-highplains`); or none, so the form is drawn with its static sprite.
        enum Animation: Sendable, Equatable { case standard, showdown, named(String), none }

        let form: PokemonForm
        let formID: Int
        let pokemonID: Int?
        let kind: Kind
        let animation: Animation
        /// The individual fights as the species itself; `pokemonID` only names its sprites (Minior's cores).
        let fightsAsSpecies: Bool
        /// Relative hatch weight within the line, before the collected-form adjustment.
        let weight: Int
        /// A fused forme (Black Kyurem, a Rider Calyrex, Dusk Mane Necrozma) is stored but only a form tool makes it.
        let hatches: Bool
        /// Upstream has `female/<pokemonID>` sprites for this variety (Hisuian Sneasel).
        let femaleArt: Bool

        init(_ rawValue: String, formID: Int, pokemonID: Int? = nil, kind: Kind = .stored,
             animation: Animation = .standard, fightsAsSpecies: Bool = false, weight: Int = 1, hatches: Bool = true,
             femaleArt: Bool = false) {
            form = PokemonForm(rawValue)
            self.formID = formID
            self.pokemonID = pokemonID
            self.kind = kind
            self.animation = animation
            self.fightsAsSpecies = fightsAsSpecies
            self.weight = weight
            self.hatches = hatches
            self.femaleArt = femaleArt
        }

        /// Drawn with the species' own `<id>.png`/`<id>.gif`, so its cache files keep the plain `<id>` names.
        var drawsPlainSprites: Bool { pokemonID == nil && animation == .standard }
    }

    /// Every catalogued species lists its default appearance first. Gender differences are not forms.
    static let catalog: [Int: [Entry]] = {
        let letters = "abcdefghijklmnopqrstuvwxyz".map(String.init) + ["exclamation", "question"]
        let unown = letters.enumerated().map { index, letter in
            Entry(letter, formID: index == 0 ? unownSpeciesID : 10000 + index)
        }
        return [
            unownSpeciesID: unown,
            19: regional(19, ("alola", 10193, 10091)), 20: regional(20, ("alola", 10194, 10092)),
            26: regional(26, ("alola", 10202, 10100)), 27: regional(27, ("alola", 10203, 10101)),
            28: regional(28, ("alola", 10204, 10102)), 37: regional(37, ("alola", 10205, 10103)),
            38: regional(38, ("alola", 10206, 10104)), 50: regional(50, ("alola", 10207, 10105)),
            51: regional(51, ("alola", 10208, 10106)),
            52: regional(52, ("alola", 10209, 10107), ("galar", 10320, 10161)),
            53: regional(53, ("alola", 10210, 10108)), 58: regional(58, ("hisui", 10398, 10229)),
            59: regional(59, ("hisui", 10399, 10230)), 74: regional(74, ("alola", 10211, 10109)),
            75: regional(75, ("alola", 10212, 10110)), 76: regional(76, ("alola", 10213, 10111)),
            77: regional(77, ("galar", 10321, 10162)), 78: regional(78, ("galar", 10322, 10163)),
            79: regional(79, ("galar", 10323, 10164)), 80: regional(80, ("galar", 10324, 10165)),
            83: regional(83, ("galar", 10325, 10166)), 88: regional(88, ("alola", 10214, 10112)),
            89: regional(89, ("alola", 10215, 10113)), 100: regional(100, ("hisui", 10400, 10231)),
            101: regional(101, ("hisui", 10401, 10232)), 103: regional(103, ("alola", 10216, 10114)),
            105: regional(105, ("alola", 10217, 10115)), 110: regional(110, ("galar", 10326, 10167)),
            122: regional(122, ("galar", 10327, 10168)),
            128: regional(128, ("paldea-combat-breed", 10419, 10250), ("paldea-blaze-breed", 10420, 10251),
                          ("paldea-aqua-breed", 10421, 10252)),
            144: regional(144, ("galar", 10328, 10169)), 145: regional(145, ("galar", 10329, 10170)),
            146: regional(146, ("galar", 10330, 10171)), 157: regional(157, ("hisui", 10402, 10233)),
            194: regional(194, ("paldea", 10422, 10253)), 199: regional(199, ("galar", 10331, 10172)),
            211: regional(211, ("hisui", 10403, 10234)), 215: regional(215, femaleArt: true, ("hisui", 10404, 10235)),
            222: regional(222, ("galar", 10332, 10173)), 263: regional(263, ("galar", 10333, 10174)),
            264: regional(264, ("galar", 10334, 10175)), 503: regional(503, ("hisui", 10405, 10236)),
            549: regional(549, ("hisui", 10406, 10237)),
            554: regional(554, default: "standard", ("galar", 10335, 10176)),
            555: regional(555, default: "standard", ("galar", 10336, 10177)) + [
                .init("zen", formID: 10067, pokemonID: 10017, kind: .battle),
                .init("galar-zen", formID: 10337, pokemonID: 10178, kind: .battle, animation: .showdown),
            ],
            562: regional(562, ("galar", 10338, 10179)), 570: regional(570, ("hisui", 10407, 10238)),
            571: regional(571, ("hisui", 10408, 10239)), 618: regional(618, ("galar", 10339, 10180)),
            628: regional(628, ("hisui", 10409, 10240)), 705: regional(705, ("hisui", 10410, 10241)),
            706: regional(706, ("hisui", 10411, 10242)), 713: regional(713, ("hisui", 10412, 10243)),
            724: regional(724, ("hisui", 10413, 10244)),
            351: [.init("normal", formID: 351), .init("sunny", formID: 10028, pokemonID: 10013, kind: .battle),
                  .init("rainy", formID: 10029, pokemonID: 10014, kind: .battle),
                  .init("snowy", formID: 10030, pokemonID: 10015, kind: .battle)],
            386: [.init("normal", formID: 386), .init("attack", formID: 10031, pokemonID: 10001),
                  .init("defense", formID: 10032, pokemonID: 10002), .init("speed", formID: 10033, pokemonID: 10003)],
            412: [.init("plant", formID: 412), .init("sandy", formID: 10034), .init("trash", formID: 10035)],
            413: [.init("plant", formID: 413), .init("sandy", formID: 10036, pokemonID: 10004),
                  .init("trash", formID: 10037, pokemonID: 10005)],
            421: [.init("overcast", formID: 421), .init("sunshine", formID: 10038, kind: .battle)],
            422: [.init("west", formID: 422), .init("east", formID: 10039)],
            423: [.init("west", formID: 423), .init("east", formID: 10040)],
            479: [.init("normal", formID: 479), .init("heat", formID: 10058, pokemonID: 10008),
                  .init("wash", formID: 10059, pokemonID: 10009), .init("frost", formID: 10060, pokemonID: 10010),
                  .init("fan", formID: 10061, pokemonID: 10011), .init("mow", formID: 10062, pokemonID: 10012)],
            487: [.init("altered", formID: 487), .init("origin", formID: 10063, pokemonID: 10007, kind: .heldItem)],
            492: [.init("land", formID: 492), .init("sky", formID: 10064, pokemonID: 10006)],
            493: [.init("normal", formID: 493)] + [
                ("fighting", 10045), ("flying", 10047), ("poison", 10052), ("ground", 10050), ("rock", 10054),
                ("bug", 10041), ("ghost", 10048), ("steel", 10055), ("fire", 10046), ("water", 10056),
                ("grass", 10049), ("electric", 10044), ("psychic", 10053), ("ice", 10051), ("dragon", 10043),
                ("dark", 10042), ("fairy", 10085),
            ].map { Entry($0, formID: $1, kind: .heldItem) },
            550: [.init("red-striped", formID: 550), .init("blue-striped", formID: 10066, pokemonID: 10016),
                  .init("white-striped", formID: 10416, pokemonID: 10247, animation: .showdown)],
            585: [.init("spring", formID: 585), .init("summer", formID: 10068),
                  .init("autumn", formID: 10069), .init("winter", formID: 10070)],
            586: [.init("spring", formID: 586), .init("summer", formID: 10071),
                  .init("autumn", formID: 10072), .init("winter", formID: 10073)],
            641: [.init("incarnate", formID: 641), .init("therian", formID: 10079, pokemonID: 10019)],
            642: [.init("incarnate", formID: 642), .init("therian", formID: 10080, pokemonID: 10020)],
            645: [.init("incarnate", formID: 645), .init("therian", formID: 10081, pokemonID: 10021)],
            646: [.init("normal", formID: 646), .init("black", formID: 10082, pokemonID: 10022, hatches: false),
                  .init("white", formID: 10083, pokemonID: 10023, hatches: false)],
            647: [.init("ordinary", formID: 647), .init("resolute", formID: 10084, pokemonID: 10024, kind: .move)],
            648: [.init("aria", formID: 648), .init("pirouette", formID: 10074, pokemonID: 10018, kind: .battle)],
            649: [.init("normal", formID: 649), .init("douse", formID: 10075, kind: .heldItem),
                  .init("shock", formID: 10076, kind: .heldItem), .init("burn", formID: 10077, kind: .heldItem),
                  .init("chill", formID: 10078, kind: .heldItem)],
            666: vivillon,
            669: flowerColors(speciesID: 669, firstFormID: 10103),
            670: flowerColors(speciesID: 670, firstFormID: 10107),
            671: flowerColors(speciesID: 671, firstFormID: 10111),
            676: [.init("natural", formID: 676), .init("heart", formID: 10115), .init("star", formID: 10116),
                  .init("diamond", formID: 10117), .init("debutante", formID: 10118), .init("matron", formID: 10119),
                  .init("dandy", formID: 10120), .init("la-reine", formID: 10121, animation: .named("676-lareine")),
                  .init("kabuki", formID: 10122), .init("pharaoh", formID: 10123)],
            710: [.init("average", formID: 710), .init("small", formID: 10126, pokemonID: 10027),
                  .init("large", formID: 10127, pokemonID: 10028), .init("super", formID: 10128, pokemonID: 10029)],
            711: [.init("average", formID: 711), .init("small", formID: 10129, pokemonID: 10030),
                  .init("large", formID: 10130, pokemonID: 10031), .init("super", formID: 10131, pokemonID: 10032)],
            718: [.init("fifty", formID: 718), .init("ten", formID: 10340, pokemonID: 10181),
                  .init("ten-power-construct", formID: 10220, pokemonID: 10118),
                  .init("fifty-power-construct", formID: 10221, pokemonID: 10119)],
            720: [.init("confined", formID: 720), .init("unbound", formID: 10188, pokemonID: 10086)],
            741: [.init("baile", formID: 741), .init("pom-pom", formID: 10225, pokemonID: 10123),
                  .init("pau", formID: 10226, pokemonID: 10124), .init("sensu", formID: 10227, pokemonID: 10125)],
            744: [.init("normal", formID: 744, weight: 3), .init("own-tempo", formID: 10310, pokemonID: 10151)],
            745: [.init("midday", formID: 745), .init("midnight", formID: 10228, pokemonID: 10126),
                  .init("dusk", formID: 10311, pokemonID: 10152)],
            774: ["red", "orange", "yellow", "green", "blue", "indigo", "violet"].enumerated().map { index, color in
                Entry(color, formID: 10255 + index, pokemonID: 10136 + index, fightsAsSpecies: true)
            },
            800: [.init("normal", formID: 800), .init("dusk", formID: 10314, pokemonID: 10155, hatches: false),
                  .init("dawn", formID: 10315, pokemonID: 10156, hatches: false)],
            801: [.init("normal", formID: 801), .init("original", formID: 10266, pokemonID: 10147)],
            854: [.init("phony", formID: 854), .init("antique", formID: 10344, animation: .none)],
            849: [.init("amped", formID: 849), .init("low-key", formID: 10343, pokemonID: 10184)],
            855: [.init("phony", formID: 855), .init("antique", formID: 10345)],
            869: alcremie,
            893: [.init("normal", formID: 893), .init("dada", formID: 10361, pokemonID: 10192, fightsAsSpecies: true)],
            925: [.init("family-of-four", formID: 925, animation: .named("925-four"), weight: 99),
                  .init("family-of-three", formID: 10426, pokemonID: 10257, animation: .named("925"),
                        fightsAsSpecies: true)],
            931: [.init("green-plumage", formID: 931), .init("blue-plumage", formID: 10429, pokemonID: 10260),
                  .init("yellow-plumage", formID: 10430, pokemonID: 10261),
                  .init("white-plumage", formID: 10431, pokemonID: 10262)],
            978: [.init("curly", formID: 978), .init("droopy", formID: 10427, pokemonID: 10258),
                  .init("stretchy", formID: 10428, pokemonID: 10259)],
            982: [.init("two-segment", formID: 982, weight: 99),
                  .init("three-segment", formID: 10424, pokemonID: 10255, fightsAsSpecies: true)],
            999: [.init("chest", formID: 999), .init("roaming", formID: 10432, pokemonID: 10263)],
            1012: [.init("counterfeit", formID: 1012), .init("artisan", formID: 10447, animation: .none)],
            1013: [.init("unremarkable", formID: 1013), .init("masterpiece", formID: 10448, animation: .none)],
            892: [.init("single-strike", formID: 892), .init("rapid-strike", formID: 10360, pokemonID: 10191)],
            898: [.init("normal", formID: 898), .init("ice", formID: 10362, pokemonID: 10193, hatches: false),
                  .init("shadow", formID: 10363, pokemonID: 10194, hatches: false)],
            905: [.init("incarnate", formID: 905), .init("therian", formID: 10418, pokemonID: 10249)],
        ]
    }()

    private static let vivillon: [Entry] = [.init("meadow", formID: 666)] + [
        ("icy-snow", 10086), ("polar", 10087), ("tundra", 10088), ("continental", 10089), ("garden", 10090),
        ("elegant", 10091), ("modern", 10092), ("marine", 10093), ("archipelago", 10094), ("high-plains", 10095),
        ("sandstorm", 10096), ("river", 10097), ("monsoon", 10098), ("savanna", 10099), ("sun", 10100),
        ("ocean", 10101), ("jungle", 10102), ("fancy", 10161), ("poke-ball", 10162),
    ].map { pattern, formID in
        let gif: [String: Entry.Animation] = ["icy-snow": .none, "high-plains": .named("666-highplains"),
                                              "poke-ball": .named("666-pokeball")]
        return Entry(pattern, formID: formID, animation: gif[pattern] ?? .standard)
    }

    private static func flowerColors(speciesID: Int, firstFormID: Int) -> [Entry] {
        [.init("red", formID: speciesID)] + ["yellow", "orange", "blue", "white"].enumerated().map { index, color in
            Entry(color, formID: firstFormID + index)
        }
    }

    /// PokéAPI numbers Strawberry Sweet's creams 10346… after the default (869); the other sweets get nine ids each.
    private static let alcremie: [Entry] = {
        let creams = ["vanilla-cream", "ruby-cream", "matcha-cream", "mint-cream", "lemon-cream", "salted-cream",
                      "ruby-swirl", "caramel-swirl", "rainbow-swirl"]
        let sweets = [("strawberry", 10345), ("berry", 10449), ("love", 10458), ("star", 10467),
                      ("clover", 10476), ("flower", 10485), ("ribbon", 10494)]
        return sweets.flatMap { sweet, firstFormID in
            creams.enumerated().map { index, cream in
                let isDefault = sweet == "strawberry" && index == 0
                return Entry("\(cream)-\(sweet)-sweet", formID: isDefault ? 869 : firstFormID + index,
                             animation: isDefault ? .standard : .named("869-\(cream)-\(sweet)"))
            }
        }
    }()

    /// A species' usual look plus its regional formes, weighted so one egg of the line in four hatches regional
    /// before the collection adjustment. Gen V never drew these formes, so they animate with Showdown GIFs.
    private static func regional(_ speciesID: Int, default name: String = "normal", femaleArt: Bool = false,
                                 _ formes: (form: String, formID: Int, pokemonID: Int)...) -> [Entry] {
        [Entry(name, formID: speciesID, weight: 3 * formes.count)] + formes.map {
            Entry($0.form, formID: $0.formID, pokemonID: $0.pokemonID,
                  animation: PokemonAssets.blackWhiteAnimatedIDs.contains(speciesID) ? .showdown : .standard,
                  femaleArt: femaleArt)
        }
    }

    /// Catalogued species whose line starts elsewhere. The individual's form is chosen at hatch,
    /// so Cherubi and Darumaka eggs already know which Cherrim or Darmanitan they will become.
    private static let lineBaseIDs: [Int: Int] = [
        20: 19, 26: 172, 28: 27, 38: 37, 51: 50, 53: 52, 59: 58, 75: 74, 76: 74, 78: 77, 80: 79, 89: 88, 101: 100,
        103: 102, 105: 104, 110: 109, 122: 439, 157: 155, 199: 79, 264: 263, 503: 501, 549: 548, 555: 554, 571: 570,
        628: 627, 705: 704, 706: 704, 713: 712, 724: 722, 413: 412, 423: 422, 586: 585, 666: 664, 670: 669, 671: 669, 711: 710, 745: 744, 849: 848, 855: 854, 869: 868,
        892: 891, 925: 924, 982: 206, 1013: 1012,
    ]

    /// Species whose form the evolution step picks (`EvolutionRule.itemForms`/`towerForms`/`formPick`), so no egg
    /// draws one of their forms.
    static let pickedAtEvolution: Set<Int> = [745, 849, 892, 1013]

    /// The forms an egg of this line may hatch in; empty when fewer than two are left, so the egg hatches plain.
    static func hatchForms(baseID: Int) -> [PokemonForm] {
        var seen = Set<PokemonForm>()
        let forms = formSpecies(baseID: baseID).filter { !pickedAtEvolution.contains($0) }
            .flatMap { entries(speciesID: $0).filter { $0.kind == .stored && $0.hatches }.map(\.form) }
            .filter { seen.insert($0).inserted }
        return forms.count > 1 ? forms : []
    }

    /// Every form the species can be drawn in, default first.
    static func entries(speciesID: Int) -> [Entry] { catalog[speciesID] ?? [] }

    /// The forms an individual of the species can carry, default first. Empty when it has a single appearance.
    static func forms(speciesID: Int) -> [PokemonForm] {
        let stored = entries(speciesID: speciesID).filter { $0.kind == .stored }
        return stored.count > 1 ? stored.map(\.form) : []
    }

    static func hasForms(speciesID: Int) -> Bool { !forms(speciesID: speciesID).isEmpty }

    /// Species of the line that change appearance with the individual's form, in line order.
    static func formSpecies(baseID: Int) -> [Int] {
        catalog.keys.filter { (lineBaseIDs[$0] ?? $0) == baseID && hasForms(speciesID: $0) }.sorted()
    }

    private static func isDrawnOnly(speciesID: Int, form: PokemonForm) -> Bool {
        entries(speciesID: speciesID).contains { $0.form == form && $0.kind != .stored }
            || HeldItemForm.isUncataloguedForm(speciesID: speciesID, form: form)
    }

    /// Everything an individual of this line can carry, default first.
    static func lineForms(baseID: Int) -> [PokemonForm] {
        var seen = Set<PokemonForm>()
        return formSpecies(baseID: baseID).flatMap(forms(speciesID:)).filter { seen.insert($0).inserted }
    }

    /// The appearance of an individual at one species: its own form when that species has it,
    /// otherwise the species default. Nil for species without forms. A form given by a battle, a held
    /// item or a move is kept for drawing; `storedForm` is the one an individual may keep.
    static func resolved(speciesID: Int, form: PokemonForm?) -> PokemonForm? {
        if let form, isDrawnOnly(speciesID: speciesID, form: form) { return form }
        return storedForm(speciesID: speciesID, form: form)
    }

    static func storedForm(speciesID: Int, form: PokemonForm?) -> PokemonForm? {
        let forms = forms(speciesID: speciesID)
        guard let first = forms.first else { return nil }
        return form.flatMap { forms.contains($0) ? $0 : nil } ?? first
    }

    /// Normalizes the form an individual stores: nil for lines without forms, and the line default
    /// for records written before this line had forms (older Unown saves keep their A).
    static func resolved(baseID: Int, form: PokemonForm?) -> PokemonForm? {
        let forms = lineForms(baseID: baseID)
        guard let first = forms.first else { return nil }
        return form.flatMap { forms.contains($0) ? $0 : nil } ?? first
    }

    static func isDefault(_ form: PokemonForm?, speciesID: Int) -> Bool {
        forms(speciesID: speciesID).first == resolved(speciesID: speciesID, form: form)
    }

    static func sortOrder(_ form: PokemonForm?, speciesID: Int) -> Int {
        guard let form else { return 0 }
        return forms(speciesID: speciesID).firstIndex(of: form) ?? 0
    }

    /// The hatch weight of a form of the line: Family of Four Maushold is 99 to Family of Three's 1.
    static func lineWeight(baseID: Int, form: PokemonForm) -> Int {
        formSpecies(baseID: baseID).flatMap(entries(speciesID:)).filter { $0.form == form }.map(\.weight).max() ?? 1
    }

    /// Chosen only after the species roll: an uncollected form weighs twice its base weight, a collected one its base.
    static func roll(_ roll: UInt64, among forms: [PokemonForm], collected: Set<PokemonForm>,
                     baseWeight: (PokemonForm) -> Int = { _ in 1 }) -> PokemonForm {
        let weights = forms.map { CollectionWeight.adjusted(2 * baseWeight($0), isCollected: collected.contains($0)) }
        var remaining = Int(roll % UInt64(weights.reduce(0, +)))
        for (form, weight) in zip(forms.dropLast(), weights) {
            remaining -= weight
            if remaining < 0 { return form }
        }
        return forms.last! // Any remaining roll belongs to the last form.
    }

    // MARK: Sprites and names

    private static func entry(speciesID: Int, form: PokemonForm?) -> Entry? {
        let resolved = resolved(speciesID: speciesID, form: form)
        return entries(speciesID: speciesID).first { $0.form == resolved }
    }

    /// Cache files and Gen V GIFs use `<id>-<form>`; a default drawn with the plain sprites keeps the plain `<id>`
    /// names (and so the cache keys of saves written before forms existed).
    static func assetName(speciesID: Int, form: PokemonForm?) -> String {
        guard let resolved = resolved(speciesID: speciesID, form: form),
              !isDefault(resolved, speciesID: speciesID) || entry(speciesID: speciesID, form: resolved)?.drawsPlainSprites == false
        else { return String(speciesID) }
        return "\(speciesID)-\(resolved.rawValue)"
    }

    /// Static PNGs of forms that are separate PokéAPI varieties live under the variety id.
    static func staticAssetName(speciesID: Int, form: PokemonForm?) -> String {
        if let pokemonID = entry(speciesID: speciesID, form: form)?.pokemonID { return String(pokemonID) }
        guard let resolved = resolved(speciesID: speciesID, form: form), !isDefault(resolved, speciesID: speciesID)
        else { return String(speciesID) }
        return "\(speciesID)-\(resolved.rawValue)"
    }

    /// The Showdown GIF name of a form, nil when upstream has none and the static sprite stands in.
    static func showdownAssetName(speciesID: Int, form: PokemonForm?) -> String? {
        switch entry(speciesID: speciesID, form: form)?.animation ?? .standard {
        case .standard, .showdown: return staticAssetName(speciesID: speciesID, form: form)
        case .named(let name): return name
        case .none: return nil
        }
    }

    /// False for a form upstream has only a static sprite for; its species may still animate.
    static func hasAnimation(speciesID: Int, form: PokemonForm?) -> Bool {
        entry(speciesID: speciesID, form: form)?.animation != Entry.Animation.none
    }

    /// Whether the animated sprite comes from the Showdown folder even though the species animates with Gen V GIFs.
    static func animatesFromShowdown(speciesID: Int, form: PokemonForm?) -> Bool {
        entry(speciesID: speciesID, form: form)?.animation == .showdown
    }

    static func hasFemaleArt(speciesID: Int, form: PokemonForm?) -> Bool {
        entry(speciesID: speciesID, form: form)?.femaleArt == true
    }

    /// PokéAPI `pokemon-form` id holding the localized form names. Nil for species without forms.
    static func formID(speciesID: Int, form: PokemonForm?) -> Int? {
        let resolved = resolved(speciesID: speciesID, form: form)
        return entries(speciesID: speciesID).first { $0.form == resolved }?.formID
    }

    /// Unown always names its letter; other species name only a non-default form.
    static func displayName(_ name: String, speciesID: Int, form: PokemonForm?, label: String?) -> String {
        guard let form = resolved(speciesID: speciesID, form: form) else { return name }
        if speciesID == unownSpeciesID { return "\(name) [\(form.symbol)]" }
        guard !isDefault(form, speciesID: speciesID), let label, !label.isEmpty else { return name }
        return "\(name) [\(label)]"
    }
}

extension PokemonForm {
    private struct StoredKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    /// Reads the first present key; saves written before other species had forms used `unownForm`.
    /// Malformed values read as nil so the caller's resolution falls back to the default form.
    static func decoded(from decoder: Decoder, keys: String...) -> PokemonForm? {
        guard let c = try? decoder.container(keyedBy: StoredKey.self) else { return nil }
        for key in keys {
            if let form = try? c.decodeIfPresent(PokemonForm.self, forKey: StoredKey(stringValue: key)) {
                return form
            }
        }
        return nil
    }
}

extension PokemonForm {
    /// Rotom, Kyurem and Calyrex have no official name for their usual look:
    /// PokéAPI only says "Forme de Motisma" or nothing at all.
    /// So are the usual looks of species with regional formes, except Darmanitan's Standard Mode.
    private static let unnamedDefaultSpecies: Set<Int> = [
        479, 646, 800, 801, 893, 898, 19, 20, 26, 27, 28, 37, 38, 50, 51, 52, 53, 58, 59, 74, 75, 76, 77, 78, 79, 80,
        83, 88, 89, 100, 101, 103, 105, 110, 122, 128, 144, 145, 146, 157, 194, 199, 211, 215, 222, 263, 264, 503,
        549, 554, 562, 570, 571, 618, 628, 705, 706, 713, 724,
    ]

    /// Official names PokéAPI lacks in these languages, or gives the three Paldean Tauros breeds alike.
    private static let localFormNames: [Int: [AppLanguage: String]] = {
        let hisui: [AppLanguage: String] = [.ko: "히스이의 모습", .es: "Forma de Hisui"]
        var names = Dictionary(uniqueKeysWithValues: (10398...10413).map { ($0, hisui) })
        names[10422] = [.ko: "팔데아의 모습", .es: "Forma de Paldea", .de: "Paldea-Form"]
        let breeds = [(10419, "컴뱃종", "Combatiente", "Gefechtvariante", "コンバットしゅ"),
                      (10420, "블레이즈종", "Ardiente", "Flammenvariante", "ブレイズしゅ"),
                      (10421, "워터종", "Acuática", "Flutenvariante", "ウォーターしゅ")]
        for (id, ko, es, de, ja) in breeds {
            names[id] = [.ko: "팔데아의 모습 (\(ko))", .es: "Forma de Paldea (Variedad \(es))",
                         .de: "Paldea-Form (\(de))", .ja: "パルデアのすがた・\(ja)"]
        }
        return names
    }()

    /// PokéAPI names Zygarde's Power Construct forms exactly like its Aura Break ones.
    private static let powerConstructFormIDs: Set<Int> = [10220, 10221]
    static let powerConstruct = PokemonNameResource(kind: .ability, name: "power-construct")

    private static func hasUnnamedDefault(speciesID: Int, form: PokemonForm?) -> Bool {
        unnamedDefaultSpecies.contains(speciesID) && isDefault(form, speciesID: speciesID)
    }

    /// PokéAPI resource with the localized name of the form this species shows.
    /// Unown and the unnamed usual looks need none.
    static func nameResource(speciesID: Int, form: PokemonForm?) -> PokemonNameResource? {
        guard speciesID != unownSpeciesID, !hasUnnamedDefault(speciesID: speciesID, form: form),
              let id = formID(speciesID: speciesID, form: form) else { return nil }
        return PokemonNameResource(kind: .pokemonForm, name: String(id))
    }

    /// Every form of the species, for pickers that label all of them.
    static func nameResources(speciesID: Int) -> [PokemonNameResource] {
        let forms = forms(speciesID: speciesID).compactMap { nameResource(speciesID: speciesID, form: $0) }
        return forms.contains { powerConstructFormIDs.contains(Int($0.name) ?? 0) } ? forms + [powerConstruct] : forms
    }

    /// Localized form name ("Forme Céleste"), Unown's letter, or the identifier until PokéAPI answers.
    /// Nil for species without forms.
    @MainActor
    static func label(speciesID: Int, form: PokemonForm?, language: AppLanguage,
                      names: PokemonNameDisplayStore = .shared) -> String? {
        guard let form = resolved(speciesID: speciesID, form: form) else { return nil }
        if speciesID == unownSpeciesID { return form.symbol }
        if hasUnnamedDefault(speciesID: speciesID, form: form) { return L(language).normalForm }
        if let local = formID(speciesID: speciesID, form: form).flatMap({ localFormNames[$0]?[language] }) {
            return local
        }
        let resource = nameResource(speciesID: speciesID, form: form)
        let identifier = PokemonNameLocalization.identifier(form.rawValue)
        guard let name = resource.flatMap({ names.names[$0] }).flatMap(language.resolveName) else { return identifier }
        guard let id = resource.flatMap({ Int($0.name) }), powerConstructFormIDs.contains(id) else { return name }
        return names.names[powerConstruct].flatMap(language.resolveName).map { "\(name) · \($0)" } ?? identifier
    }

    @MainActor
    static func displayName(_ name: String, speciesID: Int, form: PokemonForm?, language: AppLanguage) -> String {
        displayName(name, speciesID: speciesID, form: form,
                    label: label(speciesID: speciesID, form: form, language: language))
    }
}
