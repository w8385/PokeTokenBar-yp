import Foundation
import PTBControl

/// Answers the control API's requests on the main actor (`docs/CONTROL.md`): reads build their JSON from the store,
/// writes go through `ControlActions`, the table the Slack ops use.
@MainActor
final class ControlRouter {
    static let boxPageLimit = 50
    static let boxMaxLimit = 500

    let store: CompanionStore
    let battleEntry: BattleEntryStore
    private let actions: ControlActions
    private let appVersion: String?
    private let settings: ControlSettings?

    init(store: CompanionStore, battleEntry: BattleEntryStore, actions: ControlActions, appVersion: String?,
         settings: ControlSettings? = nil) {
        self.store = store
        self.battleEntry = battleEntry
        self.actions = actions
        self.appVersion = appVersion
        self.settings = settings
    }

    func handle(_ request: ControlRequest) async -> ControlResponse {
        let actionPrefix = "/v1/actions/"
        if request.path.hasPrefix(actionPrefix) {
            guard request.method == "POST" else { return ControlResponse.refusal(405, reason: ControlReason.badRequest) }
            return await perform(kind: String(request.path.dropFirst(actionPrefix.count)), body: request.body)
        }
        if let response = await Self.battleRead(request, store: store, battleEntry: battleEntry) { return response }
        let reads: [String: (ControlRequest) -> [String: Any]] = [
            "/v1/status": { _ in self.status() },
            "/v1/eggs": { _ in EggControl.read(self.store) },
            "/v1/party": { _ in self.party() },
            "/v1/box": { self.box($0.query) },
            "/v1/bag": { _ in self.bag() },
            "/v1/shop": { _ in self.shop() },
            "/v1/kinds": { _ in self.kinds() },
            "/v1/settings": { _ in self.settings?.settingsRead(self.store) ?? ["settings": []] },
            "/v1/snapshots": { _ in self.settings?.snapshotsRead(self.store) ?? ["items": []] },
            "/v1/pokemon": { self.pokemon($0.query) },
        ]
        guard let read = reads[request.path] else { return ControlResponse.refusal(404, reason: ControlReason.notFound) }
        guard request.method == "GET" else { return ControlResponse.refusal(405, reason: ControlReason.badRequest) }
        var object = read(request)
        object["ok"] = true
        return ControlResponse.json(200, object)
    }

    // MARK: Writes

    private func perform(kind: String, body: Data) async -> ControlResponse {
        guard actions.registry[kind] != nil else {
            return ControlResponse.refusal(404, reason: ControlReason.unknownKind,
                                           extra: ["kinds": actions.registry.keys.sorted()])
        }
        guard (try? JSONSerialization.jsonObject(with: body)) is [String: Any] else {
            return ControlResponse.refusal(400, reason: ControlReason.invalidJSON)
        }
        let outcome = await actions.perform(kind: kind, payload: body, store: store)
        if let reason = outcome.reason {
            return ControlResponse.refusal(reason == ControlReason.busy ? 409 : 422, reason: reason, extra: outcome.result)
        }
        return ControlResponse.json(200, ["ok": true, "kind": kind, "result": outcome.result])
    }

    // MARK: Reads

    private func status() -> [String: Any] {
        var object: [String: Any] = [
            "api": ControlProtocol.apiVersion, "app_version": appVersion ?? NSNull(),
            "language": store.state.language.rawValue, "wallet": store.availableTokens, "bp": store.state.tower.bp,
        ]
        let candidates = BattleEntry.candidates(in: store.state)
        object["active"] = candidates.first(where: \.isRaised).map { encoded(boxLine($0)) } ?? NSNull()
        object["egg"] = store.isEgg
            ? ["id": store.state.eggID ?? NSNull(), "progress": store.eggProgress, "tokens_to_hatch": store.eggTokensToHatch,
               "tier": store.state.eggTier?.rawValue ?? NSNull()] as [String: Any]
            : NSNull()
        return object
    }

    private func party() -> [String: Any] {
        let candidates = Dictionary(BattleEntry.candidates(in: store.state).map { ($0.id, $0) },
                                    uniquingKeysWith: { first, _ in first })
        let slots: [[String: Any]] = store.state.party.enumerated().map { index, id in
            var slot: [String: Any] = ["slot": index + 1, "id": id]
            if let candidate = candidates[id] {
                slot.merge(encoded(boxLine(candidate)) as? [String: Any] ?? [:]) { current, _ in current }
                slot["egg"] = false
            } else {
                slot["egg"] = store.state.storedEggs[id] != nil || id == store.state.eggID
            }
            return slot
        }
        let lineup: [Any] = BattleEntry.party(state: store.state, slots: battleEntry.slots,
                                              moveChoices: battleEntry.moveChoices,
                                              rentalSpeciesID: battleEntry.rentalSpeciesID).map { member in
            var object = encoded(member) as? [String: Any] ?? [:]
            if let id = member.id, let candidate = candidates[id] { object["name"] = name(of: candidate) }
            return object
        }
        return ["party": slots, "lineup": lineup]
    }

    /// `q` matches a name, an id or a Pokédex number; `id` takes a comma-separated list of ids.
    private func box(_ query: [String: String]) -> [String: Any] {
        var lines = BattleEntry.candidates(in: store.state).map(boxLine)
        if let ids = query["id"].map({ Set($0.split(separator: ",").map(String.init)) }) {
            lines = lines.filter { ids.contains($0.id) }
        }
        let text = (query["q"] ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        if !text.isEmpty {
            lines = lines.filter { line in
                line.name.lowercased().contains(text) || line.id.lowercased() == text
                    || Int(text).map { $0 == line.speciesId || $0 == line.pokemonId } == true
            }
        }
        let offset = max(0, Int(query["offset"] ?? "") ?? 0)
        let limit = min(Self.boxMaxLimit, max(1, Int(query["limit"] ?? "") ?? Self.boxPageLimit))
        let page = lines.dropFirst(offset).prefix(limit)
        return ["total": lines.count, "offset": offset, "limit": limit, "items": page.map(encoded)]
    }

    private func bag() -> [String: Any] {
        ["wallet": store.availableTokens, "items": store.bagLines(in: store.state.language).map(encoded)]
    }

    private func shop() -> [String: Any] {
        ["wallet": store.availableTokens, "items": store.shopLines(in: store.state.language).map(encoded)]
    }

    private func kinds() -> [String: Any] {
        ["kinds": actions.registry.values.sorted { $0.kind < $1.kind }.map { action in
            ["kind": action.kind, "summary": action.summary, "slack": action.slack, "destructive": action.destructive]
        }]
    }

    // MARK: Lines

    struct BoxLine: Encodable {
        let id: String
        let pokemonId: Int
        let speciesId: Int
        let name: String
        let level: Int
        let shiny: Bool
        let nature: String?
        let ability: String?
        /// The inventory key of the held item, the key `lineup` takes.
        let itemKey: String?
        let raised: Bool
        let inParty: Bool
        let inLineup: Bool
        let tradeLocked: Bool
    }

    func boxLine(_ candidate: BattleCandidate) -> BoxLine {
        BoxLine(id: candidate.id, pokemonId: candidate.member.pokemonID, speciesId: candidate.speciesID,
                name: name(of: candidate), level: candidate.member.level, shiny: candidate.member.shiny,
                nature: candidate.member.nature, ability: candidate.member.ability,
                itemKey: store.state.heldItems[candidate.id], raised: candidate.isRaised,
                inParty: store.state.isInParty(candidate.id),
                inLineup: battleEntry.slots.contains { $0.instanceID == candidate.id },
                tradeLocked: store.isTradeLocked(candidate.id))
    }

    private func name(of candidate: BattleCandidate) -> String {
        guard let entry = candidate.dexEntry else { return store.displayName }
        return store.formDisplayName(store.dexEntryName(entry), speciesID: entry.finalID, form: entry.form)
    }

    func encoded<T: Encodable>(_ value: T) -> Any {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        guard let data = try? encoder.encode(value), let object = try? JSONSerialization.jsonObject(with: data)
        else { return NSNull() }
        return object
    }
}
