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

        let form: PokemonForm
        let formID: Int
        let pokemonID: Int?
        let kind: Kind

        init(_ rawValue: String, formID: Int, pokemonID: Int? = nil, kind: Kind = .stored) {
            form = PokemonForm(rawValue)
            self.formID = formID
            self.pokemonID = pokemonID
            self.kind = kind
        }
    }

    /// Every catalogued species lists its default appearance first; that one keeps the plain
    /// `<id>.png`/`<id>.gif` sprites. Only forms with an animated sprite are listed: Gen V GIFs, or
    /// Showdown GIFs named by the variety id. Gender differences are not forms.
    static let catalog: [Int: [Entry]] = {
        let letters = "abcdefghijklmnopqrstuvwxyz".map(String.init) + ["exclamation", "question"]
        let unown = letters.enumerated().map { index, letter in
            Entry(letter, formID: index == 0 ? unownSpeciesID : 10000 + index)
        }
        return [
            unownSpeciesID: unown,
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
            550: [.init("red-striped", formID: 550), .init("blue-striped", formID: 10066, pokemonID: 10016)],
            555: [.init("standard", formID: 555), .init("zen", formID: 10067, pokemonID: 10017, kind: .battle)],
            585: [.init("spring", formID: 585), .init("summer", formID: 10068),
                  .init("autumn", formID: 10069), .init("winter", formID: 10070)],
            586: [.init("spring", formID: 586), .init("summer", formID: 10071),
                  .init("autumn", formID: 10072), .init("winter", formID: 10073)],
            641: [.init("incarnate", formID: 641), .init("therian", formID: 10079, pokemonID: 10019)],
            642: [.init("incarnate", formID: 642), .init("therian", formID: 10080, pokemonID: 10020)],
            645: [.init("incarnate", formID: 645), .init("therian", formID: 10081, pokemonID: 10021)],
            646: [.init("normal", formID: 646), .init("black", formID: 10082, pokemonID: 10022),
                  .init("white", formID: 10083, pokemonID: 10023)],
            647: [.init("ordinary", formID: 647), .init("resolute", formID: 10084, pokemonID: 10024, kind: .move)],
            648: [.init("aria", formID: 648), .init("pirouette", formID: 10074, pokemonID: 10018, kind: .battle)],
            649: [.init("normal", formID: 649), .init("douse", formID: 10075, kind: .heldItem),
                  .init("shock", formID: 10076, kind: .heldItem), .init("burn", formID: 10077, kind: .heldItem),
                  .init("chill", formID: 10078, kind: .heldItem)],
            720: [.init("confined", formID: 720), .init("unbound", formID: 10188, pokemonID: 10086)],
            892: [.init("single-strike", formID: 892), .init("rapid-strike", formID: 10360, pokemonID: 10191)],
            898: [.init("normal", formID: 898), .init("ice", formID: 10362, pokemonID: 10193),
                  .init("shadow", formID: 10363, pokemonID: 10194)],
            905: [.init("incarnate", formID: 905), .init("therian", formID: 10418, pokemonID: 10249)],
        ]
    }()

    /// Catalogued species whose line starts elsewhere. The individual's form is chosen at hatch,
    /// so Cherubi and Darumaka eggs already know which Cherrim or Darmanitan they will become.
    private static let lineBaseIDs: [Int: Int] = [413: 412, 423: 422, 586: 585, 892: 891]

    /// Lines whose form the evolution step picks (`EvolutionRule.itemForms`/`towerForms`), so their eggs draw none.
    private static let pickedAtEvolution: Set<Int> = [891]

    /// The forms an egg of this line may hatch in; empty when the line has none or its evolution picks the form.
    static func hatchForms(baseID: Int) -> [PokemonForm] {
        pickedAtEvolution.contains(baseID) ? [] : lineForms(baseID: baseID)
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

    /// Chosen only after the species roll: uncollected forms weigh 2, collected forms weigh 1.
    static func roll(_ roll: UInt64, among forms: [PokemonForm], collected: Set<PokemonForm>) -> PokemonForm {
        let weights = forms.map { CollectionWeight.adjusted(2, isCollected: collected.contains($0)) }
        var remaining = Int(roll % UInt64(weights.reduce(0, +)))
        for (form, weight) in zip(forms.dropLast(), weights) {
            remaining -= weight
            if remaining < 0 { return form }
        }
        return forms.last! // Any remaining roll belongs to the last form.
    }

    // MARK: Sprites and names

    /// Animated GIFs and cache files use `<id>-<form>`; the default keeps the plain `<id>` names
    /// (and so the cache keys of saves written before forms existed).
    static func assetName(speciesID: Int, form: PokemonForm?) -> String {
        guard let form = resolved(speciesID: speciesID, form: form), !isDefault(form, speciesID: speciesID) else {
            return String(speciesID)
        }
        return "\(speciesID)-\(form.rawValue)"
    }

    /// Static PNGs of forms that are separate PokéAPI varieties live under the variety id.
    static func staticAssetName(speciesID: Int, form: PokemonForm?) -> String {
        let resolved = resolved(speciesID: speciesID, form: form)
        if let pokemonID = entries(speciesID: speciesID).first(where: { $0.form == resolved })?.pokemonID {
            return String(pokemonID)
        }
        return assetName(speciesID: speciesID, form: form)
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
    private static let unnamedDefaultSpecies: Set<Int> = [479, 646, 898]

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
        forms(speciesID: speciesID).compactMap { nameResource(speciesID: speciesID, form: $0) }
    }

    /// Localized form name ("Forme Céleste"), Unown's letter, or the identifier until PokéAPI answers.
    /// Nil for species without forms.
    @MainActor
    static func label(speciesID: Int, form: PokemonForm?, language: AppLanguage,
                      names: PokemonNameDisplayStore = .shared) -> String? {
        guard let form = resolved(speciesID: speciesID, form: form) else { return nil }
        if speciesID == unownSpeciesID { return form.symbol }
        if hasUnnamedDefault(speciesID: speciesID, form: form) { return L(language).normalForm }
        let translations = nameResource(speciesID: speciesID, form: form).flatMap { names.names[$0] }
        return translations.flatMap(language.resolveName) ?? PokemonNameLocalization.identifier(form.rawValue)
    }

    @MainActor
    static func displayName(_ name: String, speciesID: Int, form: PokemonForm?, language: AppLanguage) -> String {
        displayName(name, speciesID: speciesID, form: form,
                    label: label(speciesID: speciesID, form: form, language: language))
    }
}
