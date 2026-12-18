import XCTest
@testable import PokeTokenBar

/// Stands in for the clock: records each wait and holds it until the test passes it. Cancelling the waiting task
/// ends the wait with `CancellationError`, as `Task.sleep` does.
@MainActor
final class TowerTestSleeper {
    private(set) var waits: [Duration] = []
    private var held: CheckedContinuation<Void, Error>?

    var isHolding: Bool { held != nil }

    nonisolated var sleep: TowerService.Sleep {
        { [self] duration in try await hold(duration) }
    }

    func pass() {
        let waiting = held
        held = nil
        waiting?.resume()
    }

    private func hold(_ duration: Duration) async throws {
        waits.append(duration)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { held = $0 }
        } onCancel: {
            Task { @MainActor in self.cancel() }
        }
    }

    private func cancel() {
        let waiting = held
        held = nil
        waiting?.resume(throwing: CancellationError())
    }
}

/// Holds one battle request until `answer`, then fails it if its task was cancelled, as `URLSession` does.
@MainActor
final class TowerHeldBot {
    private let reply: Data
    private var held: CheckedContinuation<Void, Never>?

    init(reply: Data) { self.reply = reply }

    var isHolding: Bool { held != nil }

    nonisolated var exchange: GymService.Exchange {
        { [self] _ in try await respond() }
    }

    func answer() {
        held?.resume()
        held = nil
    }

    private func respond() async throws -> (Data, Int) {
        await withCheckedContinuation { held = $0 }
        try Task.checkCancellation()
        return (reply, 200)
    }
}

@MainActor
final class TowerAutoTests: XCTestCase {
    private var scratch: URL!
    private var defaults: UserDefaults!
    private let team = [PartyMember(pokemonID: 25, level: 30, shiny: false, ivs: nil)]

    override func setUp() async throws {
        scratch = FileManager.default.temporaryDirectory.appendingPathComponent("tower-auto-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defaults = UserDefaults(suiteName: "tower-auto-\(UUID())")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: scratch)
    }

    private func store() throws -> CompanionStore {
        var state = CompanionState()
        state.installBaselineSet = true
        let file = scratch.appendingPathComponent("state-\(UUID()).json")
        try JSONEncoder().encode(state).write(to: file)
        return CompanionStore(provider: TowerAutoProvider(), fileURL: file)
    }

    private func service(_ bot: TowerFakeBot, store: CompanionStore, sleeper: TowerTestSleeper) -> TowerService {
        TowerService(link: { GymService.Link(server: "http://bot-host:8790", token: "synthetic") }, exchange: bot.exchange,
                     defaults: defaults, sleep: sleeper.sleep,
                     apply: { run, gain in store.applyTower(run, gain: gain) })
    }

    private func autoService(_ bot: TowerFakeBot, mode: TowerMode = .entry,
                             sleeper: TowerTestSleeper) throws -> TowerService {
        let service = service(bot, store: try store(), sleeper: sleeper)
        service.setAuto(true, for: mode)
        return service
    }

    private func win(_ battle: Int, mode: String = "entry", extra: [String: Any] = [:]) -> (Data, Int) {
        (TowerFixtures.battle(won: true, battle: battle, best: battle, bp: 1, mode: mode, extra: extra), 200)
    }

    private func loss(_ battle: Int, mode: String = "entry") -> (Data, Int) {
        (TowerFixtures.battle(won: false, battle: battle, best: battle - 1, bp: 0, mode: mode), 200)
    }

    private func rateLimited(_ seconds: Double) -> (Data, Int) {
        (try! JSONSerialization.data(withJSONObject: ["ok": false, "error": "rate_limited", "retry_after": seconds]), 429)
    }

    private func battles(_ bot: TowerFakeBot) -> Int {
        bot.requests.filter { $0.url?.path == "/v1/tower/battle" }.count
    }

    /// Waits until the loop either holds a wait or has ended.
    private func settle(_ service: TowerService, _ sleeper: TowerTestSleeper) async throws {
        try await waitUntil("the auto loop to wait or end") { sleeper.isHolding || service.autoRunning == nil }
    }

    func testAWinFightsTheNextBattleAfterItsResultHasShown() async throws {
        let bot = TowerFakeBot()
        bot.replies["/v1/tower/battle"] = [win(1), win(2), loss(3)]
        let sleeper = TowerTestSleeper()
        let service = try autoService(bot, sleeper: sleeper)

        service.challenge(.entry, team: { [team] in team })
        XCTAssertEqual(service.autoRunning, .entry)
        try await settle(service, sleeper)
        XCTAssertEqual(battles(bot), 1)
        XCTAssertEqual(sleeper.waits, [TowerService.resultDwell])
        XCTAssertEqual(service.last?.battle.won, true, "the win stays on screen during the wait")

        sleeper.pass()
        try await waitUntil("the second wait") { sleeper.waits.count == 2 && sleeper.isHolding }
        XCTAssertEqual(battles(bot), 2)
        XCTAssertEqual((try bot.body(of: 1)["team"] as? [[String: Any]])?.first?["pokemon_id"] as? Int, 25)
    }

    func testALossEndsAutoModeAndLeavesItsResult() async throws {
        let bot = TowerFakeBot()
        bot.replies["/v1/tower/battle"] = [win(1), loss(2)]
        let sleeper = TowerTestSleeper()
        let service = try autoService(bot, sleeper: sleeper)

        service.challenge(.entry, team: { [team] in team })
        try await settle(service, sleeper)
        sleeper.pass()
        try await waitUntil("the loss") { service.last?.battle.won == false }
        try await settle(service, sleeper)

        XCTAssertNil(service.autoRunning)
        XCTAssertEqual(sleeper.waits.count, 1, "no wait and no rematch after the loss")
        XCTAssertEqual(battles(bot), 2)
        XCTAssertEqual(service.last?.battle.won, false)
        XCTAssertTrue(service.autoModes.contains(.entry), "the toggle stays on for the next run")
    }

    func testAFailureEndsAutoModeAndKeepsTheFailureOnScreen() async throws {
        for status in [400, 401, 404, 500] {
            let bot = TowerFakeBot()
            bot.replies["/v1/tower/battle"] = [(Data(#"{"ok":false,"error":"no"}"#.utf8), status)]
            let sleeper = TowerTestSleeper()
            let service = try autoService(bot, sleeper: sleeper)

            service.challenge(.entry, team: { [team] in team })
            try await settle(service, sleeper)

            XCTAssertNil(service.autoRunning, "\(status)")
            XCTAssertNotNil(service.failure, "\(status)")
            XCTAssertEqual(sleeper.waits, [], "\(status)")
            XCTAssertEqual(battles(bot), 1, "\(status)")
        }
    }

    func testStopEndsTheWaitAndFightsNoMore() async throws {
        let bot = TowerFakeBot()
        bot.replies["/v1/tower/battle"] = [win(1), win(2)]
        let sleeper = TowerTestSleeper()
        let service = try autoService(bot, sleeper: sleeper)

        service.challenge(.entry, team: { [team] in team })
        try await settle(service, sleeper)
        service.stopAuto()

        XCTAssertNil(service.autoRunning)
        try await waitUntil("the wait to end") { !sleeper.isHolding }
        XCTAssertEqual(battles(bot), 1)
        XCTAssertEqual(service.last?.battle.won, true)
    }

    func testStopDuringABattleKeepsItsReplyAndItsBP() async throws {
        let bot = TowerHeldBot(reply: win(1).0)
        let sleeper = TowerTestSleeper()
        let store = try store()
        let service = TowerService(link: { GymService.Link(server: "http://bot-host:8790", token: "synthetic") },
                                   exchange: bot.exchange, defaults: defaults, sleep: sleeper.sleep,
                                   apply: { run, gain in store.applyTower(run, gain: gain) })
        service.setAuto(true, for: .entry)

        service.challenge(.entry, team: { [team] in team })
        try await waitUntil("the battle to be sent") { bot.isHolding }
        service.stopAuto()
        bot.answer()
        try await waitUntil("the reply") { !service.busy }

        XCTAssertNil(service.failure)
        XCTAssertEqual(service.last?.battle.won, true)
        XCTAssertEqual(store.state.tower.bp, 1)
        XCTAssertEqual(sleeper.waits, [], "no wait after a stop")
    }

    func testEndingTheRunDuringTheWaitStopsAutoModeAndStartsNoNewRun() async throws {
        let bot = TowerFakeBot()
        bot.replies["/v1/tower/battle"] = [win(1), win(1)]
        bot.replies["/v1/tower/quit"] = [(try JSONSerialization.data(withJSONObject: TowerFixtures.run(streak: 0, best: 1)), 200)]
        let sleeper = TowerTestSleeper()
        let service = try autoService(bot, sleeper: sleeper)

        service.challenge(.entry, team: { [team] in team })
        try await settle(service, sleeper)
        await service.quit(.entry)

        XCTAssertNil(service.autoRunning)
        try await waitUntil("the wait to end") { !sleeper.isHolding }
        XCTAssertEqual(battles(bot), 1)
    }

    func testTurningTheToggleOffStopsTheRunningMode() async throws {
        let bot = TowerFakeBot()
        bot.replies["/v1/tower/battle"] = [win(1, mode: "rental"), win(2, mode: "rental")]
        let sleeper = TowerTestSleeper()
        let service = try autoService(bot, mode: .rental, sleeper: sleeper)

        service.challenge(.rental, team: { nil })
        try await settle(service, sleeper)
        service.setAuto(false, for: .entry)
        XCTAssertEqual(service.autoRunning, .rental, "the other mode's toggle leaves it running")
        service.setAuto(false, for: .rental)

        XCTAssertNil(service.autoRunning)
        try await waitUntil("the wait to end") { !sleeper.isHolding }
        XCTAssertEqual(battles(bot), 1)
    }

    func testA429WaitsWhatTheBotSaysThenFightsOn() async throws {
        let bot = TowerFakeBot()
        bot.replies["/v1/tower/battle"] = [rateLimited(4.2), rateLimited(0.0), loss(1)]
        let sleeper = TowerTestSleeper()
        let service = try autoService(bot, sleeper: sleeper)

        service.challenge(.entry, team: { [team] in team })
        try await settle(service, sleeper)
        XCTAssertEqual(sleeper.waits, [.seconds(4.2)])
        XCTAssertEqual(service.autoRunning, .entry)
        XCTAssertEqual(service.failure, .rateLimited(retryAfter: 4.2))
        XCTAssertNil(service.shownFailure, "a 429 auto mode waits out is not shown as a failure")
        sleeper.pass()
        try await waitUntil("the second 429's wait") { sleeper.waits.count == 2 && sleeper.isHolding }
        XCTAssertEqual(sleeper.waits.last, TowerService.shortestRetry, "a 0.0 retry still waits a little")
        sleeper.pass()
        try await waitUntil("the battle after the waits") { service.last != nil }
        try await settle(service, sleeper)

        XCTAssertEqual(battles(bot), 3)
        XCTAssertNil(service.autoRunning)
    }

    func testARentalWinFightsOnWithTheSameTeamAndSkipsTheSwap() async throws {
        let bot = TowerFakeBot()
        let rentals = ["team": TowerTests.rentals([6, 143, 9]), "beaten": TowerTests.rentals([65, 130, 3])]
        bot.replies["/v1/tower/battle"] = [win(1, mode: "rental", extra: rentals), loss(2, mode: "rental")]
        let sleeper = TowerTestSleeper()
        let service = try autoService(bot, mode: .rental, sleeper: sleeper)

        service.challenge(.rental, team: { nil })
        try await settle(service, sleeper)
        XCTAssertNotNil(service.runs[.rental]?.beaten, "the swap was on offer")
        sleeper.pass()
        try await waitUntil("the loss") { service.last?.battle.won == false }
        try await settle(service, sleeper)

        XCTAssertEqual(bot.requests.map { $0.url?.path }, ["/v1/tower/battle", "/v1/tower/battle"])
        XCTAssertNil(try bot.body(of: 1)["team"])
    }

    func testTheToggleIsOffByDefaultAndSavedPerMode() throws {
        let bot = TowerFakeBot()
        let sleeper = TowerTestSleeper()
        let store = try store()
        XCTAssertEqual(service(bot, store: store, sleeper: sleeper).autoModes, [])

        service(bot, store: store, sleeper: sleeper).setAuto(true, for: .rental)
        XCTAssertEqual(service(bot, store: store, sleeper: sleeper).autoModes, [.rental])

        let both = service(bot, store: store, sleeper: sleeper)
        both.setAuto(true, for: .entry)
        both.setAuto(false, for: .rental)
        XCTAssertEqual(service(bot, store: store, sleeper: sleeper).autoModes, [.entry])
    }

    func testWithTheToggleOffAChallengeFightsOnce() async throws {
        let bot = TowerFakeBot()
        bot.replies["/v1/tower/battle"] = [win(1), win(2)]
        let sleeper = TowerTestSleeper()
        let service = service(bot, store: try store(), sleeper: sleeper)

        service.challenge(.entry, team: { [team] in team })
        XCTAssertNil(service.autoRunning)
        try await waitUntil("the battle") { service.last != nil }

        XCTAssertEqual(battles(bot), 1)
        XCTAssertEqual(sleeper.waits, [])
    }

    func testAWinStaysUpForItsReplayAndThenTheDwell() throws {
        var body = try XCTUnwrap(JSONSerialization.jsonObject(
            with: TowerFixtures.battle(won: true, battle: 1, best: 1, bp: 1)) as? [String: Any])
        body["events"] = GymFixtures.replayEvents
        body["turns"] = 5
        let outcome = try TowerOutcome.decode(JSONSerialization.data(withJSONObject: body))

        XCTAssertEqual(TowerService.dwell(after: outcome), .seconds(5 * GymReplay.slowestTurn) + TowerService.resultDwell)
    }
}

private struct TowerAutoProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}
