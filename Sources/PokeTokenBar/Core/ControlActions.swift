import Foundation
import PTBControl

/// One write action. The Slack op and the local control API both run it through `apply`, so they cannot differ
/// (`docs/CONTROL.md`).
struct ControlAction {
    let kind: String
    /// One line for `ptb kinds`.
    let summary: String
    /// Offered to the bot, which queues only these; the set must match `bot/contract/remote_ops.json`.
    var slack = false
    /// `ptb` asks for `--yes` before it sends one.
    var destructive = false
    /// False leaves the write to the action itself, as a pet leaves it to the click save debounce.
    var saves = true
    let apply: RemoteOpApplier
    /// A payload that has to wait, such as an evolution, runs through `applyWaiting` instead of `apply`.
    var waits: (@MainActor @Sendable (Data) -> Bool)? = nil
    var applyWaiting: (@MainActor @Sendable (CompanionStore, Data) async -> String?)? = nil
    /// What a local caller gets back after a success.
    var result: (@MainActor @Sendable (CompanionStore, Data) -> [String: Any])? = nil
    /// Extra fields a local caller gets with a refusal, such as `retry_after`.
    var detail: (@MainActor @Sendable (CompanionStore, Data) -> [String: Any])? = nil

    @MainActor
    func waits(_ payload: Data) -> Bool {
        applyWaiting != nil && waits?(payload) == true
    }
}

/// The table of write actions.
@MainActor
enum RemoteOpAppliers {
    static func registry(battleEntry: BattleEntryStore, settings: ControlSettings? = nil) -> [String: ControlAction] {
        let actions = [
            ControlAction(kind: RemoteBuy.kind, summary: "Buy from the shop at the price you saw.", slack: true,
                          apply: { store, payload in RemoteBuy.apply(payload, store: store) },
                          result: { store, payload in
                              let bought = try? JSONDecoder().decode(RemoteBuy.Payload.self, from: payload)
                              return ["key": bought?.key ?? "", "count": bought?.count ?? 0,
                                      "wallet": store.availableTokens]
                          }),
            ControlAction(kind: RemoteLineup.kind, summary: "Set the whole battle lineup with moves and held items.",
                          slack: true,
                          apply: { [weak battleEntry] store, payload in
                              guard let battleEntry else { return RemoteOpReason.unsupported }
                              return RemoteLineup.apply(payload, store: store, battleEntry: battleEntry)
                          },
                          result: { [weak battleEntry] _, _ in
                              ["lineup": battleEntry?.slots.map(\.instanceID) ?? []]
                          }),
            ControlAction(kind: RemoteTrain.kind,
                          summary: "One training action on one Pokémon: nature, herb, capsule, patch, cap, gold_cap, form, moves, evolve.",
                          slack: true,
                          apply: { [weak battleEntry] store, payload in
                              guard let battleEntry else { return RemoteOpReason.unsupported }
                              return RemoteTrain.apply(payload, store: store, battleEntry: battleEntry)
                          },
                          waits: { payload in RemoteTrain.isEvolution(RemoteOp(id: 0, kind: RemoteTrain.kind, payload: payload)) },
                          applyWaiting: { store, payload in await RemoteTrain.evolve(payload, store: store) },
                          result: { _, payload in
                              let train = try? JSONDecoder().decode(RemoteTrain.Payload.self, from: payload)
                              return ["id": train?.id ?? "", "action": train?.action ?? ""]
                          }),
        ]
        let all = actions + eggActions() + settingsActions(settings) + boxActions(battleEntry: battleEntry)
            + battleActions(battleEntry: battleEntry)
        return Dictionary(uniqueKeysWithValues: all.map { ($0.kind, $0) })
    }

    /// The Slack ops' appliers.
    static func all(battleEntry: BattleEntryStore) -> [String: RemoteOpApplier] {
        registry(battleEntry: battleEntry).filter(\.value.slack).mapValues(\.apply)
    }
}

/// What a local write did: applied when `reason` is nil.
struct ControlOutcome {
    var reason: String?
    var result: [String: Any] = [:]
}

/// Runs the table for both paths behind one gate: an action that waits suspends the main actor, and nothing else
/// may change the state meanwhile.
@MainActor
final class ControlActions {
    let registry: [String: ControlAction]
    private(set) var isRunning = false

    init(registry: [String: ControlAction]) {
        self.registry = registry
    }

    var slackKinds: [String] { registry.values.filter(\.slack).map(\.kind).sorted() }

    /// Applies Slack ops in id order, each once. One that waits runs alone and its result is recorded before the
    /// next op starts. While another run waits, this one does nothing and the next sync retries.
    func runRemote(_ ops: [RemoteOp], store: CompanionStore) async {
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        let appliers = registry.filter(\.value.slack).mapValues(\.apply)
        var batch: [RemoteOp] = []
        for op in ops.sorted(by: { $0.id < $1.id }) where op.id > store.state.remoteOpsLastID {
            guard let action = registry[op.kind], action.slack, action.waits(op.payload),
                  let applyWaiting = action.applyWaiting
            else {
                batch.append(op)
                continue
            }
            store.applyRemoteOps(batch, appliers: appliers)
            batch = []
            let reason = await applyWaiting(store, op.payload)
            store.applyRemoteOps([op], appliers: [op.kind: { _, _ in reason }])
        }
        store.applyRemoteOps(batch, appliers: appliers)
    }

    /// Applies one local write and saves. It leaves the Slack op ids and results alone.
    func perform(kind: String, payload: Data, store: CompanionStore) async -> ControlOutcome {
        guard let action = registry[kind] else { return ControlOutcome(reason: ControlReason.unknownKind) }
        await store.prepareRemoteOps([RemoteOp(id: 0, kind: kind, payload: payload)])
        guard !isRunning else { return ControlOutcome(reason: ControlReason.busy) }
        isRunning = true
        defer { isRunning = false }
        let reason: String?
        if action.waits(payload), let applyWaiting = action.applyWaiting {
            reason = await applyWaiting(store, payload)
        } else {
            reason = action.apply(store, payload)
        }
        guard reason == nil else { return ControlOutcome(reason: reason, result: action.detail?(store, payload) ?? [:]) }
        if action.saves { store.save() }
        return ControlOutcome(reason: nil, result: action.result?(store, payload) ?? [:])
    }
}
