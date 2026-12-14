import Foundation

/// Why a Pokémon cannot join or leave the battle lineup from outside the Box page, with the Box page's rules.
enum LineupRefusal: Equatable {
    case tradeLocked, full, sameSpecies, sameItem, last
}

extension BattleEntryStore {
    /// The Pokémon `id` can stand in the lineup: eggs, stored lines and a parked line cannot.
    func canJoin(_ id: String, in store: CompanionStore) -> Bool {
        BattleEntry.candidates(in: store.state).contains { $0.id == id }
    }

    func isInLineup(_ id: String, in store: CompanionStore) -> Bool {
        BattleEntry.lineup(state: store.state, slots: slots).contains { $0.id == id }
    }

    /// Nil when `join` would put `id` in the next free slot.
    func joinRefusal(_ id: String, in store: CompanionStore) -> LineupRefusal? {
        if store.isTradeLocked(id) { return .tradeLocked }
        let ids = BattleEntry.lineup(state: store.state, slots: slots).map(\.id)
        if ids.count >= BattleEntry.maxSlots { return .full }
        if BattleEntry.speciesClash(id, replacing: nil, among: ids, state: store.state) { return .sameSpecies }
        if BattleEntry.itemClash(id, replacing: nil, among: ids, state: store.state) { return .sameItem }
        return nil
    }

    /// Nil when `leave` would take `id` out.
    func leaveRefusal(_ id: String, in store: CompanionStore) -> LineupRefusal? {
        if store.isTradeLocked(id) { return .tradeLocked }
        return BattleEntry.lineup(state: store.state, slots: slots).count <= 1 ? .last : nil
    }

    @discardableResult
    func join(_ id: String, in store: CompanionStore) -> Bool {
        guard let candidate = BattleEntry.candidates(in: store.state).first(where: { $0.id == id }),
              let entry = store.dexEntry(for: candidate) else { return false }
        let next = BattleEntry.lineup(state: store.state, slots: slots).count
        return place(entry, at: next, in: store)
    }

    @discardableResult
    func leave(_ id: String, in store: CompanionStore) -> Bool {
        guard leaveRefusal(id, in: store) == nil, isInLineup(id, in: store) else { return false }
        prune(owned: Set(BattleEntry.candidates(in: store.state).map(\.id)))
        let before = slots
        remove(id)
        return slots != before
    }
}

extension L {
    func lineupRefusal(_ refusal: LineupRefusal) -> String {
        switch refusal {
        case .tradeLocked: battleSlotLocked
        case .full: battleLineupFull(BattleEntry.maxSlots)
        case .sameSpecies: battleSpeciesClause
        case .sameItem: battleItemClause
        case .last: battleSlotLast
        }
    }
}
