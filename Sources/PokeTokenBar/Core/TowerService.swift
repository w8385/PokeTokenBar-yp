import Foundation
import Observation

/// Talks to the bot's tower endpoints. The bot owns every run; each reply goes to `apply` with what the battle paid,
/// and the store behind it mirrors the run into the save and adds the BP.
@MainActor
@Observable
final class TowerService {
    typealias Apply = @MainActor (TowerRun, TowerGain?) -> Void
    typealias Sleep = @Sendable (Duration) async throws -> Void
    typealias Team = @MainActor () -> [PartyMember]?

    /// How long a win's result card stays up after its replay before auto mode fights on.
    static let resultDwell: Duration = .seconds(1.5)
    /// The bot can answer a 429 with a wait of 0.0.
    static let shortestRetry: Duration = .seconds(0.5)

    private(set) var isLoading = false
    private(set) var unavailable: GymService.Unavailable?
    private(set) var busy = false
    private(set) var failure: GymService.Failure?
    private(set) var runs: [TowerMode: TowerRun] = [:]
    private(set) var ranking: [TowerMode: [TowerRank]] = [:]
    private(set) var last: TowerOutcome?
    var mode: TowerMode = .entry
    /// Modes whose challenge keeps fighting after each win. Saved per mode.
    private(set) var autoModes: Set<TowerMode>
    /// The mode auto mode is fighting in right now.
    private(set) var autoRunning: TowerMode?

    @ObservationIgnored private let link: @MainActor () -> GymService.Link?
    @ObservationIgnored private let exchange: GymService.Exchange
    @ObservationIgnored private let apply: Apply
    @ObservationIgnored private let boast: @MainActor () -> Bool
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let sleep: Sleep
    @ObservationIgnored private var autoTask: Task<Void, Never>?

    init(link: @escaping @MainActor () -> GymService.Link?,
         exchange: @escaping GymService.Exchange = PartyUploader.urlSessionFetch,
         boast: @escaping @MainActor () -> Bool = { true },
         defaults: UserDefaults = .standard,
         sleep: @escaping Sleep = { try await Task.sleep(for: $0) },
         apply: @escaping Apply) {
        self.link = link
        self.exchange = exchange
        self.boast = boast
        self.defaults = defaults
        self.sleep = sleep
        self.apply = apply
        autoModes = Set(TowerMode.allCases.filter { defaults.bool(forKey: Self.autoKey($0)) })
    }

    func load() async {
        guard !isLoading else { return }
        guard let link = link(), PartyUploader.baseURL(link.server) != nil else {
            unavailable = .notLinked
            return
        }
        isLoading = true
        defer { isLoading = false }
        guard let request = Self.request(link, path: "v1/tower/record", body: nil),
              let (data, status) = try? await exchange(request) else {
            unavailable = .unreachable
            return
        }
        switch status {
        case 200:
            guard let record = try? TowerRecord.decode(data) else {
                unavailable = .botTooOld
                return
            }
            unavailable = nil
            for mode in TowerMode.allCases {
                if let run = record.modes[mode.rawValue] { take(run, gain: nil) }
                ranking[mode] = record.ranking[mode.rawValue] ?? []
            }
        case 401: unavailable = .rejected
        case 404: unavailable = .botTooOld
        default: unavailable = .unreachable
        }
    }

    /// Fights the run's next battle. `team` is the entry in `entry` mode; the bot keeps the rentals.
    @discardableResult
    func fight(_ mode: TowerMode, team: [PartyMember]?) async -> TowerOutcome? {
        let body = try? TowerBattleRequest(mode: mode.rawValue, team: mode == .entry ? team : nil, boast: boast()).encoded()
        guard let data = await send("v1/tower/battle", body: body) else { return nil }
        guard let outcome = try? TowerOutcome.decode(data) else {
            failure = .failed
            return nil
        }
        take(outcome.run, gain: outcome.gain)
        last = outcome
        return outcome
    }

    /// The challenge button: one battle, or with auto mode on for `mode`, battles until a loss, a failure or a stop.
    func challenge(_ mode: TowerMode, team: @escaping Team) {
        guard autoModes.contains(mode) else {
            Task { await fight(mode, team: team()) }
            return
        }
        autoRunning = mode
        autoTask = Task { await runAuto(mode, team: team) }
    }

    func setAuto(_ on: Bool, for mode: TowerMode) {
        if on { autoModes.insert(mode) } else { autoModes.remove(mode) }
        defaults.set(on, forKey: Self.autoKey(mode))
        if !on, autoRunning == mode { stopAuto() }
    }

    /// The failure to show: a 429 that auto mode is waiting out is not one.
    var shownFailure: GymService.Failure? {
        if autoRunning != nil, case .rateLimited = failure { return nil }
        return failure
    }

    /// Ends auto mode. A battle already sent still finishes, so the bot's reply and its BP are kept.
    func stopAuto() {
        autoTask?.cancel()
        autoTask = nil
        autoRunning = nil
    }

    /// How long a won battle stays on screen: its replay, then `resultDwell`.
    static func dwell(after outcome: TowerOutcome) -> Duration {
        (GymReplay(outcome.battle)?.playTime ?? .zero) + resultDwell
    }

    private func runAuto(_ mode: TowerMode, team: @escaping Team) async {
        defer {
            if !Task.isCancelled {
                autoRunning = nil
                autoTask = nil
            }
        }
        while !Task.isCancelled {
            let fought = await Task { await fight(mode, team: mode == .entry ? team() : nil) }.value
            if Task.isCancelled { return }
            let wait: Duration
            if let fought {
                guard fought.battle.won else { return }
                wait = Self.dwell(after: fought)
            } else if case .rateLimited(let seconds) = failure {
                wait = max(.seconds(seconds), Self.shortestRetry)
            } else {
                return
            }
            do { try await sleep(wait) } catch { return }
        }
    }

    private static func autoKey(_ mode: TowerMode) -> String { "towerAuto.\(mode.rawValue)" }

    enum RentalChange: Equatable, Sendable {
        /// Three different indexes of the offer.
        case pick([Int])
        /// Team slot `give` takes the just-beaten trainer's member `take`.
        case swap(give: Int, take: Int)
    }

    /// The rental run after `change`; with none, a run without a team gets its offer of six.
    func rental(_ change: RentalChange? = nil) async {
        var body: [String: Any] = [:]
        switch change {
        case .pick(let indexes): body["pick"] = indexes
        case .swap(let give, let take): body["swap"] = ["give": give, "take": take]
        case nil: break
        }
        guard let data = await send("v1/tower/rental", body: try? JSONSerialization.data(withJSONObject: body)),
              let run = try? TowerRun.decode(data) else { return }
        take(run, gain: nil)
    }

    /// Ends the mode's run: the streak goes back to 0 and the entry can change again. Ends auto mode in it too.
    func quit(_ mode: TowerMode) async {
        if autoRunning == mode { stopAuto() }
        let body = try? JSONEncoder().encode(["mode": mode.rawValue])
        guard let data = await send("v1/tower/quit", body: body), let run = try? TowerRun.decode(data) else { return }
        take(run, gain: nil)
    }

    func dismissResult() {
        last = nil
        failure = nil
    }

    private func take(_ run: TowerRun, gain: TowerGain?) {
        guard let mode = TowerMode(rawValue: run.mode) else { return }
        runs[mode] = run
        apply(run, gain)
    }

    /// Posts `body` and returns the reply of a 200. Anything else sets `failure`; a 409 (the run moved on elsewhere)
    /// reloads the record so the screen shows where the bot stands.
    private func send(_ path: String, body: Data?) async -> Data? {
        failure = nil
        guard !busy, let link = link(), let request = Self.request(link, path: path, body: body) else { return nil }
        busy = true
        defer { busy = false }
        guard let (data, status) = try? await exchange(request) else {
            failure = .unreachable
            return nil
        }
        switch status {
        case 200: return data
        case 400, 409: failure = .refused(GymService.message(in: data) ?? "")
        case 401: unavailable = .rejected; failure = .failed
        case 404: failure = .botTooOld
        case 429: failure = .rateLimited(retryAfter: GymService.retryAfter(in: data))
        default: failure = .failed
        }
        if status == 409 {
            busy = false
            await load()
        }
        return nil
    }

    /// The first battle against a trainer makes the bot fetch its foes' moves, so the timeout is long.
    nonisolated static func request(_ link: GymService.Link, path: String, body: Data?) -> URLRequest? {
        guard let base = PartyUploader.baseURL(link.server) else { return nil }
        var request = URLRequest(url: base.appending(path: path), timeoutInterval: body == nil ? 10 : 20)
        request.setValue("Bearer \(link.token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        return request
    }
}
