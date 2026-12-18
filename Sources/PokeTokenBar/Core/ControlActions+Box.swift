import Foundation
import PTBControl

/// Box and Pokémon care from the terminal (`docs/CONTROL.md`). Local only: Slack does not queue these kinds.
/// Each kind is a gate and a run; the gate names why the app would refuse, the run is the call the UI makes.
@MainActor
enum ControlBox {
    enum Reason {
        static let gone = RemoteTrain.Reason.gone
        static let evolved = RemoteTrain.Reason.evolved
        static let tradeLocked = RemoteTrain.Reason.tradeLocked
        static let noItem = RemoteTrain.Reason.noItem
        static let noTokens = RemoteTrain.Reason.noTokens
        static let priceChanged = RemoteTrain.Reason.priceChanged
        static let unchanged = RemoteTrain.Reason.unchanged
        static let notApplicable = RemoteTrain.Reason.notApplicable
        static let noMachine = RemoteTrain.Reason.noMachine
        static let invalid = RemoteTrain.Reason.invalid
        static let wrongTarget = RemoteTrain.Reason.wrongTarget
        static let notReady = RemoteTrain.Reason.notReady
        static let everstone = RemoteTrain.Reason.everstone
        static let itemClause = RemoteLineup.Reason.itemClause
        static let noReceipt = "no_receipt"
        static let partyFull = "party_full"
        static let pinned = "pinned"
        static let hatching = "hatching"
        static let tooMany = "too_many"
        static let autoEvolve = "auto_evolve"
        static let notOwned = "not_owned"
        static let noMoves = "no_moves"
        static let lastMove = "last_move"
    }

    struct Payload: Decodable, Sendable {
        var action: String? = nil
        var id: String? = nil
        var pokemonID: Int? = nil
        var key: String? = nil
        var count: Int? = nil
        var by: Int? = nil
        var slot: Int? = nil
        var with: Int? = nil
        var move: Int? = nil
        var machine: Bool? = nil
        var all: Bool? = nil
        var tower: String? = nil
        var ball: String? = nil
        var price: Int? = nil
        var speciesID: Int? = nil
        var form: String? = nil

        enum CodingKeys: String, CodingKey {
            case action, id, key, count, by, slot, with, move, machine, all, tower, ball, price, form
            case pokemonID = "pokemon_id"
            case speciesID = "species_id"
        }
    }

    /// One kind: `gate` answers nil when `run` would go ahead; `run` answers nil when it changed the state.
    struct Kind: Sendable {
        typealias Step<T> = @MainActor @Sendable (Payload, CompanionStore, BattleEntryStore) -> T
        let kind: String
        let summary: String
        var destructive = false
        let gate: Step<String?>
        let run: Step<String?>
        let result: Step<[String: Any]>
    }

    static func decode(_ data: Data) -> Payload? { try? JSONDecoder().decode(Payload.self, from: data) }

    /// The line Pokémon being raised now; the Bag's candy and stones work on it only.
    static func lineID(_ store: CompanionStore) -> String? {
        store.isLineParked ? nil : store.state.active?.profile?.instanceID
    }

    /// The Pokémon being raised now, a graduate or the line.
    static func raisedID(_ store: CompanionStore) -> String? {
        store.raisedGraduate?.id ?? lineID(store)
    }

    static func candidate(_ id: String?, _ store: CompanionStore) -> BattleCandidate? {
        guard let id else { return nil }
        return BattleEntry.candidates(in: store.state).first { $0.id == id }
    }

    /// Gone, or changed species since the caller looked when it passed `pokemon_id`.
    static func ownerRefusal(_ payload: Payload, _ store: CompanionStore) -> String? {
        guard let candidate = candidate(payload.id, store) else { return Reason.gone }
        if let seen = payload.pokemonID,
           ResoluteKeldeo.ordinary(candidate.member.pokemonID) != ResoluteKeldeo.ordinary(seen) {
            return Reason.evolved
        }
        return nil
    }

    static func identity(_ payload: Payload, _ store: CompanionStore) -> [String: Any] {
        let id = payload.id ?? ""
        return ["id": id, "pokemon_id": candidate(id, store)?.member.pokemonID ?? NSNull()]
    }

    static let kinds: [Kind] = [
        undo, receipt, candy, stone, raise, representative, party, item, evolve, graduate, moves, forget, ball,
    ]

    // MARK: Shop receipts

    static let undo = Kind(
        kind: "undo", summary: "Undo a purchase made on the shop screen while its receipt is open.", destructive: true,
        gate: { payload, store, _ in
            guard let key = payload.key, let receipt = store.purchaseReceipts[key] else { return Reason.noReceipt }
            guard !store.canUndo(receipt) else { return nil }
            return store.clock() < receipt.expiresAt ? Reason.noItem : Reason.noReceipt
        },
        run: { payload, store, _ in
            guard let receipt = payload.key.flatMap({ store.purchaseReceipts[$0] }) else { return Reason.noReceipt }
            return store.undoPurchase(receipt) ? nil : Reason.noReceipt
        },
        result: { payload, store, _ in ["key": payload.key ?? "", "wallet": store.availableTokens] })

    static let receipt = Kind(
        kind: "receipt", summary: "Dismiss the shop's open purchase receipt.",
        gate: { payload, store, _ in
            payload.key.flatMap { store.purchaseReceipts[$0] } == nil ? Reason.noReceipt : nil
        },
        run: { payload, store, _ in
            guard let receipt = payload.key.flatMap({ store.purchaseReceipts[$0] }) else { return Reason.noReceipt }
            store.dismissReceipt(receipt)
            return nil
        },
        result: { payload, _, _ in ["key": payload.key ?? ""] })

    // MARK: Bag

    static let candy = Kind(
        kind: "candy", summary: "Use Rare Candies on the line Pokémon being raised.",
        gate: { payload, store, _ in
            guard payload.id != nil, payload.id == lineID(store) else { return Reason.notApplicable }
            let count = payload.count ?? 1
            guard count >= 1 else { return Reason.invalid }
            guard store.itemCount(.rareCandy) > 0 else { return Reason.noItem }
            let most = store.maxRareCandyUseCount
            guard most > 0 else { return Reason.notReady }
            return count <= most ? nil : Reason.tooMany
        },
        run: { payload, store, _ in
            store.useRareCandy(count: payload.count ?? 1) == .unavailable ? Reason.notReady : nil
        },
        result: { payload, store, _ in
            ["id": payload.id ?? "", "left": store.itemCount(.rareCandy),
             "pokemon_id": store.state.active?.currentID ?? NSNull()]
        })

    static let stone = Kind(
        kind: "stone", summary: "Use an evolution stone from the Bag on the line Pokémon being raised.",
        gate: { payload, store, _ in
            guard payload.id != nil, payload.id == lineID(store) else { return Reason.notApplicable }
            guard let kind = payload.key.flatMap(ItemKind.init(rawValue:)), kind.isEvolutionStone else {
                return Reason.invalid
            }
            guard store.itemCount(kind) > 0 else { return Reason.noItem }
            return stoneReason(store.stoneUseRefusal(kind))
        },
        run: { payload, store, _ in
            guard let kind = payload.key.flatMap(ItemKind.init(rawValue:)) else { return Reason.invalid }
            return stoneReason(store.useEvolutionStone(kind))
        },
        result: { payload, store, _ in
            ["id": payload.id ?? "", "pokemon_id": store.state.active?.currentID ?? NSNull()]
        })

    static func stoneReason(_ result: CompanionStore.StoneUseResult?) -> String? {
        switch result {
        case nil, .evolved: nil
        case .wrongStone: Reason.wrongTarget
        case .notReady, .unavailable: Reason.notReady
        case .everstone: Reason.everstone
        }
    }

    // MARK: Raising and the party

    static let raise = Kind(
        kind: "raise", summary: "Raise a Box Pokémon, or take the parked line back.",
        gate: { payload, store, _ in
            guard let id = payload.id else { return Reason.invalid }
            if id == store.state.parkedPartyID {
                return store.isHatching || store.isRevealingDitto ? Reason.hatching : nil
            }
            if let refusal = ownerRefusal(payload, store) { return refusal }
            return store.canRaise(entryID: id) ? nil : raiseRefusal(id, store)
        },
        run: { payload, store, _ in
            guard let id = payload.id else { return Reason.invalid }
            if id == store.state.parkedPartyID { return store.resumeLine() ? nil : Reason.hatching }
            return store.raise(entryID: id) ? nil : Reason.notApplicable
        },
        result: { payload, store, _ in identity(payload, store) })

    /// Why `canRaise` said no; the store's answer stays the truth.
    static func raiseRefusal(_ id: String, _ store: CompanionStore) -> String {
        if id == raisedID(store) { return Reason.unchanged }
        if store.isTradeLocked(id) { return Reason.tradeLocked }
        if store.isHatching || store.isRevealingDitto { return Reason.hatching }
        if store.state.dex.first(where: { $0.id == id })?.tradeEvolutionPending == true { return Reason.notReady }
        if store.state.raisedEntryID == nil, !store.hasPinnedRoom { return Reason.partyFull }
        return Reason.notApplicable
    }

    static let party = Kind(
        kind: "party", summary: "Edit the party: add, remove (to the Box), main, move.",
        gate: { payload, store, _ in
            guard let id = payload.id else { return Reason.invalid }
            let state = store.state
            switch payload.action {
            case "add":
                if !state.isPartyFull, state.isBoxMember(id), !state.isInParty(id) { return nil }
                if state.isInParty(id) { return Reason.unchanged }
                if !state.isBoxMember(id) { return state.ownedInstanceIDs.contains(id) ? Reason.notApplicable : Reason.gone }
                return Reason.partyFull
            case "remove":
                if store.canSendToBox(id) { return nil }
                if !state.isInParty(id) { return Reason.unchanged }
                return state.pinnedPartyIDs.contains(id) ? Reason.pinned : Reason.notApplicable
            case "main":
                if store.canSetMain(id) { return nil }
                if !state.isInParty(id) { return Reason.notApplicable }
                if id == state.mainPartyID { return Reason.unchanged }
                if id == state.parkedPartyID || state.storedEggs[id] != nil { return Reason.hatching }
                return raiseRefusal(id, store)
            case "move":
                guard let by = payload.by, abs(by) == 1 else { return Reason.invalid }
                guard let from = state.party.firstIndex(of: id) else { return Reason.notApplicable }
                guard from > 0 else { return Reason.pinned }
                return from + by > 0 && from + by < state.party.count ? nil : Reason.notApplicable
            default:
                return Reason.invalid
            }
        },
        run: { payload, store, _ in
            guard let id = payload.id else { return Reason.invalid }
            let done: Bool
            switch payload.action {
            case "add": done = store.addToParty(entryID: id)
            case "remove": done = store.sendToBox(id)
            case "main": done = store.setMain(id)
            case "move": done = store.movePartyMember(id, by: payload.by ?? 0)
            default: return Reason.invalid
            }
            return done ? nil : Reason.notApplicable
        },
        result: { _, store, _ in ["party": store.state.party] })

    static let representative = Kind(
        kind: "representative", summary: "Toggle a Pokémon as the representative, or set or clear the species.",
        gate: { payload, store, _ in
            switch payload.action {
            case "toggle":
                return representativeEntry(payload.id, store) == nil ? Reason.gone : nil
            case "set":
                guard let species = payload.speciesID else { return Reason.invalid }
                let form = payload.form.map(PokemonForm.init(rawValue:))
                guard store.state.ownsSpecies(species, form: form) else { return Reason.notOwned }
                let same = store.state.representativeSpeciesID == species
                    && store.state.representativeForm == PokemonForm.storedForm(speciesID: species, form: form)
                return same ? Reason.unchanged : nil
            case "clear":
                return store.state.representativeSpeciesID == nil ? Reason.unchanged : nil
            default:
                return Reason.invalid
            }
        },
        run: { payload, store, _ in
            let done: Bool
            switch payload.action {
            case "toggle":
                guard let entry = representativeEntry(payload.id, store) else { return Reason.gone }
                done = store.toggleRepresentative(of: entry)
            case "set":
                done = store.setRepresentativeSpeciesID(payload.speciesID,
                                                        form: payload.form.map(PokemonForm.init(rawValue:)))
            case "clear":
                done = store.setRepresentativeSpeciesID(nil)
            default:
                return Reason.invalid
            }
            return done ? nil : Reason.notOwned
        },
        result: { _, store, _ in
            ["species_id": store.state.representativeSpeciesID ?? NSNull(),
             "form": store.state.representativeForm?.rawValue ?? NSNull()]
        })

    static func representativeEntry(_ id: String?, _ store: CompanionStore) -> DexEntry? {
        guard let id else { return nil }
        if let entry = store.boxEntry(id: id) { return entry }
        return id == store.state.linePartyID ? store.activeDexEntry : nil
    }

    // MARK: Held items

    static let item = Kind(
        kind: "item", summary: "Equip a held item or Mega Stone from the Bag, or unequip it.",
        gate: { payload, store, battleEntry in
            guard let id = payload.id else { return Reason.invalid }
            guard store.state.ownedInstanceIDs.contains(id) else { return Reason.gone }
            if payload.pokemonID != nil, let refusal = ownerRefusal(payload, store) { return refusal }
            guard !store.isTradeLocked(id) else { return Reason.tradeLocked }
            switch payload.action {
            case "equip":
                guard let key = payload.key else { return Reason.invalid }
                guard store.state.heldItems[id] != key else { return Reason.unchanged }
                guard store.equippableBagItems.contains(where: { $0.inventoryKey == key }) else {
                    return (store.state.inventory[key] ?? 0) > 0 ? Reason.notApplicable : Reason.noItem
                }
                let clash = BattleEntry.equipClash(key, onto: id, state: store.state, slots: battleEntry.slots)
                return clash ? Reason.itemClause : nil
            case "unequip":
                return store.state.heldItems[id] == nil ? Reason.unchanged : nil
            default:
                return Reason.invalid
            }
        },
        run: { payload, store, _ in
            guard let id = payload.id else { return Reason.invalid }
            switch payload.action {
            case "equip":
                guard let ref = store.equippableBagItems.first(where: { $0.inventoryKey == payload.key }) else {
                    return Reason.noItem
                }
                return store.equip(ref, to: id) ? nil : Reason.notApplicable
            case "unequip":
                return store.unequip(from: id) ? nil : Reason.unchanged
            default:
                return Reason.invalid
            }
        },
        result: { payload, store, _ in
            ["id": payload.id ?? "", "item_key": payload.id.flatMap { store.state.heldItems[$0] } ?? NSNull()]
        })

    // MARK: Evolution

    static let evolve = Kind(
        kind: "evolve", summary: "Evolve a Pokémon waiting at an open step, or pick the tower its step asks for.",
        gate: { payload, store, _ in
            guard let id = payload.id else { return Reason.invalid }
            if let refusal = ownerRefusal(payload, store) { return refusal }
            if payload.action == "tower" {
                guard id == raisedID(store) else { return Reason.notApplicable }
                let choices = store.towerChoices
                guard !choices.isEmpty else {
                    return store.raisedEvolutionProgress?.tower != nil ? Reason.unchanged : Reason.notApplicable
                }
                return payload.tower.map(choices.contains) == true ? nil : Reason.invalid
            }
            guard payload.action == nil || payload.action == "evolve" else { return Reason.invalid }
            if store.isWaitingToEvolve(id) { return nil }
            if store.isTradeLocked(id) { return Reason.tradeLocked }
            if store.state.autoEvolve { return Reason.autoEvolve }
            return store.holdsEverstone(id) ? Reason.everstone : Reason.notReady
        },
        run: { payload, store, _ in
            guard let id = payload.id else { return Reason.invalid }
            if payload.action == "tower", let tower = payload.tower {
                store.chooseTower(tower)
                return nil
            }
            return store.evolveOnRequest(id) ? nil : Reason.notReady
        },
        result: { payload, store, _ in
            var result = identity(payload, store)
            if payload.action == "tower" { result["tower"] = payload.tower ?? NSNull() }
            return result
        })

    static let graduate = Kind(
        kind: "graduate", summary: "Skip the waiting evolution: the line Pokémon graduates in its current form.",
        destructive: true,
        gate: { payload, store, _ in
            guard payload.id != nil, payload.id == lineID(store) else { return Reason.notApplicable }
            if store.canSkipEvolution { return nil }
            return store.holdsEverstone(payload.id) ? Reason.everstone : Reason.notReady
        },
        run: { _, store, _ in store.skipEvolutionAndGraduate() ? nil : Reason.notReady },
        result: { payload, store, _ in ["id": payload.id ?? "", "line_id": lineID(store) ?? NSNull()] })

    // MARK: Moves

    /// The chosen moves an edit starts from; empty while the server's defaults are in use.
    static func chosenMoves(_ payload: Payload, _ store: CompanionStore, _ battleEntry: BattleEntryStore)
        -> (candidate: BattleCandidate, moves: [Int])? {
        guard let candidate = candidate(payload.id, store) else { return nil }
        return (candidate, battleEntry.chosenMoves(for: candidate.id, pokemonID: candidate.member.pokemonID))
    }

    /// The move screen drops choices of Pokémon no longer owned before each edit.
    static func pruneMoves(_ store: CompanionStore, _ battleEntry: BattleEntryStore) {
        battleEntry.prune(owned: Set(BattleEntry.candidates(in: store.state).map(\.id)))
    }

    static func movesResult(_ payload: Payload, _ store: CompanionStore, _ battleEntry: BattleEntryStore)
        -> [String: Any] {
        guard let candidate = candidate(payload.id, store) else { return ["id": payload.id ?? ""] }
        return ["id": candidate.id,
                "moves": battleEntry.chosenMoves(for: candidate.id, pokemonID: candidate.member.pokemonID)]
    }

    static let moves = Kind(
        kind: "moves", summary: "Choose a move for a slot, or swap two slots, in a Pokémon's chosen moves.",
        gate: { payload, store, battleEntry in
            if let refusal = ownerRefusal(payload, store) { return refusal }
            guard let chosen = chosenMoves(payload, store, battleEntry) else { return Reason.gone }
            guard !chosen.moves.isEmpty else { return Reason.noMoves }
            guard let slot = payload.slot, (1...BattleEntry.maxMoves).contains(slot) else { return Reason.invalid }
            switch payload.action {
            case "choose":
                guard let move = payload.move, move > 0 else { return Reason.invalid }
                guard slot <= chosen.moves.count + 1 || chosen.moves.contains(move) else { return Reason.invalid }
                if payload.machine == true, !store.ownsTM(move) { return Reason.noMachine }
                return chosen.moves.firstIndex(of: move) == slot - 1 ? Reason.unchanged : nil
            case "swap":
                guard let with = payload.with, chosen.moves.indices.contains(slot - 1),
                      chosen.moves.indices.contains(with - 1) else { return Reason.invalid }
                return with == slot ? Reason.unchanged : nil
            default:
                return Reason.invalid
            }
        },
        run: { payload, store, battleEntry in
            pruneMoves(store, battleEntry)
            guard let chosen = chosenMoves(payload, store, battleEntry), let slot = payload.slot else {
                return Reason.gone
            }
            let id = chosen.candidate.id, pokemonID = chosen.candidate.member.pokemonID
            let done: Bool
            switch payload.action {
            case "choose":
                done = battleEntry.chooseMove(payload.move ?? 0, at: slot - 1, for: id, pokemonID: pokemonID,
                                              current: chosen.moves, isMachine: payload.machine == true)
            case "swap":
                done = battleEntry.swapMoves(slot - 1, (payload.with ?? 0) - 1, for: id, pokemonID: pokemonID,
                                             current: chosen.moves)
            default:
                return Reason.invalid
            }
            return done ? nil : Reason.unchanged
        },
        result: movesResult)

    static let forget = Kind(
        kind: "forget", summary: "Forget one chosen move, or all of them (back to the server's defaults).",
        destructive: true,
        gate: { payload, store, battleEntry in
            if let refusal = ownerRefusal(payload, store) { return refusal }
            guard let chosen = chosenMoves(payload, store, battleEntry) else { return Reason.gone }
            if payload.all == true { return chosen.moves.isEmpty ? Reason.unchanged : nil }
            guard !chosen.moves.isEmpty else { return Reason.noMoves }
            guard let slot = payload.slot, chosen.moves.indices.contains(slot - 1) else { return Reason.invalid }
            return chosen.moves.count > 1 ? nil : Reason.lastMove
        },
        run: { payload, store, battleEntry in
            pruneMoves(store, battleEntry)
            guard let chosen = chosenMoves(payload, store, battleEntry) else { return Reason.gone }
            if payload.all == true {
                battleEntry.resetMoves(for: chosen.candidate.id)
                return nil
            }
            let done = battleEntry.forgetMove(at: (payload.slot ?? 0) - 1, for: chosen.candidate.id,
                                              pokemonID: chosen.candidate.member.pokemonID, current: chosen.moves)
            return done ? nil : Reason.lastMove
        },
        result: movesResult)

    // MARK: Ball skins

    /// A ball by name (`great`) or Bag key; `standard` is the plain ball everyone has.
    static func ballSkin(_ name: String?) -> BallSkin? {
        guard let name else { return nil }
        if name == "standard" { return .standard }
        return BallSkin(rawValue: name) ?? BallSkin.allCases.first { $0.inventoryKey == name }
    }

    static let ball = Kind(
        kind: "ball", summary: "Buy a ball skin, or put a Pokémon or egg in one.",
        gate: { payload, store, _ in
            guard let ball = ballSkin(payload.ball) else { return Reason.invalid }
            switch payload.action {
            case "buy":
                guard ball != .standard else { return Reason.invalid }
                if let seen = payload.price, seen != ball.price { return Reason.priceChanged }
                return store.canBuy(ball) ? nil : Reason.noTokens
            case "set":
                guard let id = payload.id, store.state.ballSkinHolderIDs.contains(id) else { return Reason.gone }
                guard store.ballSkin(of: id) != ball else { return Reason.unchanged }
                return store.canPick(ball, for: id) ? nil : Reason.noItem
            default:
                return Reason.invalid
            }
        },
        run: { payload, store, _ in
            guard let ball = ballSkin(payload.ball) else { return Reason.invalid }
            switch payload.action {
            case "buy":
                guard store.buy(ball) else { return Reason.noTokens }
                if let receipt = store.purchaseReceipts[ball.inventoryKey] { store.dismissReceipt(receipt) }
                return nil
            case "set":
                return store.setBallSkin(ball, for: payload.id ?? "") ? nil : Reason.unchanged
            default:
                return Reason.invalid
            }
        },
        result: { payload, store, _ in
            guard let ball = ballSkin(payload.ball) else { return [:] }
            var result: [String: Any] = ["ball": ball.rawValue, "bag": store.ballCount(ball),
                                         "wallet": store.availableTokens]
            if let id = payload.id { result["id"] = id }
            return result
        })
}

extension RemoteOpAppliers {
    static func boxActions(battleEntry: BattleEntryStore) -> [ControlAction] {
        ControlBox.kinds.map { kind in
            ControlAction(kind: kind.kind, summary: kind.summary, destructive: kind.destructive,
                          apply: { [weak battleEntry] store, data in
                              guard let battleEntry else { return RemoteOpReason.unsupported }
                              guard let payload = ControlBox.decode(data) else { return ControlBox.Reason.invalid }
                              if let refusal = kind.gate(payload, store, battleEntry) { return refusal }
                              return kind.run(payload, store, battleEntry)
                          },
                          result: { [weak battleEntry] store, data in
                              guard let battleEntry, let payload = ControlBox.decode(data) else { return [:] }
                              return kind.result(payload, store, battleEntry)
                          })
        }
    }
}
