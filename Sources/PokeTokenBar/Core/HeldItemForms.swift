import Foundation

/// The forme a held item gives its own species, as the bot builds the combatant: a Primal orb or Ultranecrozium Z
/// at entry, an Origin or rusted item for the whole battle, Arceus' plate, Genesect's drive and Silvally's memory.
/// Display only: the save keeps the individual's species and form.
struct HeldItemForm: Equatable, Sendable {
    enum Kind: Sendable { case primal, ultra, origin, crowned, plate, drive, memory }

    let kind: Kind
    /// The PokéAPI variety the bot fights as; nil when the forme is only an appearance of the species.
    let pokemonID: Int?
    /// The appearance drawn by name instead of the variety sprite.
    let form: PokemonForm?
    /// nil when the forme keeps the species' types (Genesect's drives).
    let types: [String]?

    static let arceus = 493
    static let genesect = 649
    static let silvally = 773

    /// `args.form` of the item in `data/battle/items.json`.
    static let varietyIDs: [ItemKind: Int] = [
        .blueOrb: 10077, .redOrb: 10078, .ultranecroziumZ: 10157, .adamantCrystal: 10245, .lustrousGlobe: 10246,
        .griseousCore: 10007, .rustedSword: 10188, .rustedShield: 10189,
    ]

    /// Showdown Ultra Bursts only Dusk Mane and Dawn Wings Necrozma (`args.holders` in `data/battle/items.json`).
    static let ultraBurstHolderIDs: Set<Int> = [10155, 10156]

    static var animatedSpriteIDs: Set<Int> { Set(varietyIDs.values) }

    /// Primal Reversion and Ultra Burst take the side's one Mega Evolution.
    var takesMegaSlot: Bool { kind == .primal || kind == .ultra }
    var battleData: FormBattleData? { pokemonID.flatMap { FormBattleData.byPokemonID[$0] } }
    /// The variety sprite, unless the species' catalog draws the same forme by name (Giratina's Origin Forme).
    var spriteID: Int? { form == nil ? pokemonID : nil }

    /// `pokemonID` is the holder's variety; nil for the species itself.
    static func of(_ item: ItemKind?, speciesID: Int, pokemonID: Int? = nil) -> HeldItemForm? {
        guard let item else { return nil }
        if item == .ultranecroziumZ, !ultraBurstHolderIDs.contains(pokemonID ?? speciesID) { return nil }
        if speciesID == arceus, let type = item.plateType {
            return HeldItemForm(kind: .plate, pokemonID: nil, form: PokemonForm(type), types: [type])
        }
        if speciesID == silvally, let type = item.memoryType {
            return HeldItemForm(kind: .memory, pokemonID: nil, form: PokemonForm(type), types: [type])
        }
        if speciesID == genesect, ItemKind.drives.contains(item) {
            return HeldItemForm(kind: .drive, pokemonID: nil,
                                form: PokemonForm(String(item.rawValue.dropLast("Drive".count))), types: nil)
        }
        guard let pokemonID = varietyIDs[item], item.holderSpeciesID == speciesID else { return nil }
        let kind: Kind = ItemKind.primalOrbs.contains(item) ? .primal
            : item == .ultranecroziumZ ? .ultra
            : ItemKind.originItems.contains(item) ? .origin : .crowned
        return HeldItemForm(kind: kind, pokemonID: pokemonID,
                            form: PokemonForm.entries(speciesID: speciesID).first { $0.pokemonID == pokemonID }?.form,
                            types: FormBattleData.byPokemonID[pokemonID]?.types)
    }

    /// Silvally's memory formes are drawn by name but are not catalog forms: no egg hatches them and the dex has no
    /// slots for them.
    static func isUncataloguedForm(speciesID: Int, form: PokemonForm) -> Bool {
        speciesID == silvally && ItemKind.memories.contains { $0.memoryType == form.rawValue }
    }
}
