import Foundation

/// One line of a battle row's stats: what the bot fights with in that form.
struct BattleStatLine: Equatable, Sendable {
    enum Form: Hashable, Sendable { case normal, mega, primal, ultra, stellar }
    enum Mark: String, Sendable { case raised = "↑", lowered = "↓" }

    let form: Form
    let stats: [PokemonComputedStat]
    let raised: String?
    let lowered: String?

    func mark(of stat: String) -> Mark? {
        stat == raised ? .raised : stat == lowered ? .lowered : nil
    }
}

/// The battle tab's stat lines, computed like the bot does: level capped at `BattleEntry.battleLevel`,
/// the uploaded IVs and nature, and the base stats of the form the Pokémon fights in.
enum BattleStatPreview {
    /// The forms a lineup row is drawn in.
    struct Forms: Equatable {
        let mega: MegaStone?
        let tera: TeraForm.Sprite?
        var held: HeldItemForm? = nil
    }

    /// `megaSlotTaken`: an earlier fighter already takes the side's one Mega Evolution, so this one stays base.
    @MainActor
    static func forms(for fighter: BattleCandidate, speciesID: Int, megaSlotTaken: Bool,
                      in store: CompanionStore) -> Forms {
        let tera = store.teraForm(of: fighter.id, speciesID: speciesID)
        let held = store.heldItemForm(of: fighter.id, speciesID: speciesID)
        guard !megaSlotTaken else {
            return Forms(mega: nil, tera: store.heldItem(of: fighter.id) == .stellarCrystal ? nil : tera,
                         held: held?.takesMegaSlot == true ? nil : held)
        }
        return Forms(mega: store.megaForm(of: fighter.id, speciesID: speciesID), tera: tera, held: held)
    }

    /// A Mega form, the Stellar Crystal or a Primal orb or Ultranecrozium Z on the right species: they share the
    /// side's once-per-battle slot.
    @MainActor
    static func takesMegaSlot(_ fighter: BattleCandidate, in store: CompanionStore) -> Bool {
        let id = speciesID(of: fighter, in: store)
        let held = store.heldItem(of: fighter.id)
        return store.megaForm(of: fighter.id, speciesID: id) != nil
            || (held == .stellarCrystal && store.teraForm(of: fighter.id, speciesID: id) != nil)
            || (held.map(ItemKind.megaSlotItems.contains) == true && held?.holderSpeciesID == id)
    }

    /// The fighter that gets the side's one Mega Evolution, as the bot gives it: the first in send-in order whose
    /// form is ready. Members sitting out (`benched`) never enter.
    @MainActor
    static func megaSlotHolder(in lineup: [BattleCandidate], benched: Set<String>, store: CompanionStore) -> String? {
        lineup.first { !benched.contains($0.id) && takesMegaSlot($0, in: store) }?.id
    }

    /// A row alone, with the Mega slot free.
    @MainActor
    static func lines(for fighter: BattleCandidate, speciesID: Int, in store: CompanionStore) -> [BattleStatLine] {
        lines(for: fighter, speciesID: speciesID,
              forms: forms(for: fighter, speciesID: speciesID, megaSlotTaken: false, in: store), in: store)
    }

    @MainActor
    static func lines(for fighter: BattleCandidate, speciesID: Int, forms: Forms, in store: CompanionStore) -> [BattleStatLine] {
        lines(member: fighter.member, details: details(for: fighter, speciesID: speciesID, in: store),
              held: forms.held, mega: forms.mega, tera: forms.tera)
    }

    /// The species id of the row; the raised line's candidate carries its form's variety id instead.
    @MainActor
    static func speciesID(of fighter: BattleCandidate, in store: CompanionStore) -> Int {
        store.dexEntry(for: fighter)?.finalID ?? fighter.member.pokemonID
    }

    /// The types the row's badges show: the battle form's, else the uploaded form's, else the species'.
    @MainActor
    static func types(for fighter: BattleCandidate, speciesID: Int, in store: CompanionStore) -> [String]? {
        types(for: fighter, speciesID: speciesID,
              forms: forms(for: fighter, speciesID: speciesID, megaSlotTaken: false, in: store), in: store)
    }

    @MainActor
    static func types(for fighter: BattleCandidate, speciesID: Int, forms: Forms, in store: CompanionStore) -> [String]? {
        if let types = forms.mega?.types ?? forms.held?.types ?? forms.tera?.types {
            return types
        }
        return (details(for: fighter, speciesID: speciesID, in: store) ?? store.pokemonDetailsByID[speciesID])?.types
    }

    /// The details of the form the member is uploaded as; nil for a variety the app has no battle data for.
    @MainActor
    static func details(for fighter: BattleCandidate, speciesID: Int, in store: CompanionStore) -> PokemonDetails? {
        let entry = store.dexEntry(for: fighter)
        let form = entry?.form, gender = entry?.profile?.gender
        guard fighter.member.pokemonID == speciesID
                || FormBattleData.of(speciesID: speciesID, form: form, gender: gender) != nil
        else { return nil }
        return store.pokemonDetails(speciesID: speciesID, form: form, gender: gender)
    }

    /// `details` must be the default form the member fights in; an Origin or Crowned item replaces it, and
    /// Terapagos gets no normal line because the app has no base stats for its Terastal form.
    static func lines(member: PartyMember, details: PokemonDetails?, held: HeldItemForm?,
                      mega: MegaStone?, tera: TeraForm.Sprite?) -> [BattleStatLine] {
        guard let ivs = member.ivs else { return [] }
        let level = min(member.level, BattleEntry.battleLevel)
        let nature = member.nature.flatMap(PokemonNature.init(rawValue:))
        let raised = PokemonStatCalculator.order.first { (nature?.modifier(for: $0) ?? 1) > 1 }
        let lowered = PokemonStatCalculator.order.first { (nature?.modifier(for: $0) ?? 1) < 1 }
        func line(_ form: BattleStatLine.Form, _ baseStats: [String: Int], speciesID: Int) -> BattleStatLine {
            BattleStatLine(form: form, stats: PokemonStatCalculator.stats(
                baseStats: baseStats, speciesID: speciesID, level: level, ivs: ivs, nature: nature),
                           raised: raised, lowered: lowered)
        }
        func ordered(_ stats: [Int]) -> [String: Int] {
            Dictionary(uniqueKeysWithValues: zip(PokemonStatCalculator.order, stats))
        }

        let heldStats = held?.battleData?.baseStats, heldID = held?.pokemonID ?? 0
        let heldTakesSlot = held?.takesMegaSlot == true
        var lines: [BattleStatLine] = []
        if let heldStats, !heldTakesSlot {
            lines.append(line(.normal, heldStats, speciesID: heldID))
        } else if let details, details.speciesID != TeraForm.terapagos {
            lines.append(line(.normal, details.baseStats, speciesID: details.speciesID))
        }
        if let mega {
            lines.append(line(.mega, ordered(mega.stats), speciesID: mega.megaID))
        } else if let heldStats, heldTakesSlot {
            lines.append(line(held?.kind == .primal ? .primal : .ultra, heldStats, speciesID: heldID))
        } else if let stats = tera?.stats {
            lines.append(line(.stellar, ordered(stats), speciesID: tera?.id ?? 0))
        }
        return lines
    }
}
