import Foundation

/// `GET /v1/pokemon?id=`: one Box entry with what a script needs to pick arguments, and what each box action would
/// answer now. The answers come from the actions' own gates, so the read and the write cannot disagree.
extension ControlRouter {
    func pokemon(_ query: [String: String]) -> [String: Any] {
        guard let id = query["id"], let candidate = ControlBox.candidate(id, store) else { return ["pokemon": NSNull()] }
        var object = encoded(boxLine(candidate)) as? [String: Any] ?? [:]
        object["role"] = role(of: id)
        object["ball"] = store.ballSkin(of: id).rawValue
        let pokemonID = candidate.member.pokemonID
        object["moves"] = ["chosen": battleEntry.chosenMoves(for: id, pokemonID: pokemonID),
                           "machine": battleEntry.moveChoices[id]?.carried(to: pokemonID)?.machine ?? []]
        object["evolution"] = evolution(of: id)
        object["candy_max"] = id == ControlBox.lineID(store) ? store.maxRareCandyUseCount : 0
        object["actions"] = actions(for: id)
        object["equip"] = Dictionary(store.equippableBagItems.map { ref in
            (ref.inventoryKey, answer(ControlBox.item, .init(action: "equip", id: id, key: ref.inventoryKey)))
        }, uniquingKeysWith: { first, _ in first })
        object["balls"] = Dictionary(store.ballChoices.map { ball in
            (ball.rawValue, answer(ControlBox.ball, .init(action: "set", id: id, ball: ball.rawValue)))
        }, uniquingKeysWith: { first, _ in first })
        return ["pokemon": object]
    }

    private func role(of id: String) -> String {
        let state = store.state
        if id == state.raisedEntryID { return "raised" }
        if id == state.parkedPartyID { return "parked" }
        if id == state.linePartyID { return "line" }
        return state.storedLines[id] != nil ? "stored" : "graduate"
    }

    private func evolution(of id: String) -> [String: Any] {
        let isLine = id == ControlBox.lineID(store)
        let stones: [[String: Any]] = isLine
            ? store.ownedItems.filter { $0.kind.isEvolutionStone }.map { owned in
                ["key": owned.kind.rawValue, "to_species_id": store.stoneTarget(owned.kind)?.speciesID ?? NSNull(),
                 "answer": answer(ControlBox.stone, .init(id: id, key: owned.kind.rawValue))]
            }
            : []
        let cord = RemoteTrain.cordEvolution(of: id, store: store)
        return ["waiting": store.isWaitingToEvolve(id), "auto_evolve": store.state.autoEvolve,
                "towers": id == ControlBox.raisedID(store) ? store.towerChoices : [],
                "cord": cord.map { ["item": $0.item, "to_pokemon_id": $0.pokemonID] as [String: Any] } ?? NSNull(),
                "stones": stones]
    }

    private func actions(for id: String) -> [String: String] {
        typealias Payload = ControlBox.Payload
        let checks: [(String, ControlBox.Kind, Payload)] = [
            ("raise", ControlBox.raise, Payload(id: id)),
            ("party add", ControlBox.party, Payload(action: "add", id: id)),
            ("party remove", ControlBox.party, Payload(action: "remove", id: id)),
            ("party main", ControlBox.party, Payload(action: "main", id: id)),
            ("party move left", ControlBox.party, Payload(action: "move", id: id, by: -1)),
            ("party move right", ControlBox.party, Payload(action: "move", id: id, by: 1)),
            ("representative toggle", ControlBox.representative, Payload(action: "toggle", id: id)),
            ("item unequip", ControlBox.item, Payload(action: "unequip", id: id)),
            ("evolve", ControlBox.evolve, Payload(id: id)),
            ("graduate", ControlBox.graduate, Payload(id: id)),
            ("candy", ControlBox.candy, Payload(id: id, count: 1)),
            ("forget all", ControlBox.forget, Payload(id: id, all: true)),
        ]
        return Dictionary(checks.map { ($0.0, answer($0.1, $0.2)) }, uniquingKeysWith: { first, _ in first })
    }

    /// `ok`, or the reason the action would give.
    private func answer(_ kind: ControlBox.Kind, _ payload: ControlBox.Payload) -> String {
        kind.gate(payload, store, battleEntry) ?? "ok"
    }
}
