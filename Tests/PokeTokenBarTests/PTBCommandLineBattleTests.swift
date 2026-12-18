import Foundation
@testable import PTBControl
import XCTest

/// `ptb` battle commands against a fake app: the fight loop, the rate-limit wait, `--follow` and `--yes`.
final class PTBCommandLineBattleTests: XCTestCase {
    func testTowerFightDashNPrintsALinePerBattleAndStopsAtALoss() {
        let app = FakeApp()
        app.postReplies = [Self.fight(won: true, battle: 1), Self.fight(won: true, battle: 2), Self.fight(won: false, battle: 3)]
        let (code, out, _) = run(app, ["tower", "fight", "-n", "5"])
        XCTAssertEqual(code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(app.posts.count, 3)
        XCTAssertEqual(out.components(separatedBy: "\n").count, 3)
        XCTAssertTrue(out.hasPrefix("Won battle 1"))
    }

    func testTowerFightWaitsOutTheRateLimitAndSendsAgain() {
        let app = FakeApp()
        app.postReplies = [.refusal(422, reason: "rate_limited", extra: ["retry_after": 2.5]), Self.fight(won: true, battle: 1)]
        var paused: [Double] = []
        let (code, out, _) = run(app, ["tower", "fight"]) { $0.pause = { paused.append($0) } }
        XCTAssertEqual(code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(paused, [2.5])
        XCTAssertEqual(app.posts.count, 2)
        XCTAssertTrue(out.hasPrefix("Won battle 1"))
    }

    func testTowerAutoFollowPrintsEachNewBattleUntilAutoStops() {
        let app = FakeApp()
        let first = Self.fightObject(won: true, battle: 1), second = Self.fightObject(won: false, battle: 2)
        app.towerReads = [["ok": true, "last": NSNull(), "auto_running": NSNull()],
                          ["ok": true, "last": first, "auto_running": "entry"],
                          ["ok": true, "last": first, "auto_running": "entry"],
                          ["ok": true, "last": second, "auto_running": NSNull()]]
        app.postReplies = [.json(200, ["ok": true, "kind": "tower", "result": ["auto": true]])]
        var lines: [String] = []
        let (code, _, _) = run(app, ["tower", "auto", "--follow"]) { command in
            command.pause = { _ in }
            command.stream = { lines.append($0) }
        }
        XCTAssertEqual(code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(lines.count, 4)
        XCTAssertTrue(lines[1].hasPrefix("Won battle 1"))
        XCTAssertTrue(lines[2].hasPrefix("Lost battle 2"))
        XCTAssertEqual(lines[3], "Auto mode stopped.")
        XCTAssertTrue(app.towerReads.isEmpty)
    }

    func testDestructiveBattleCommandsNeedYesAndExchangeSendsTheSeenPrice() {
        let app = FakeApp()
        XCTAssertEqual(run(app, ["tower_quit", "rental"]).code, PTBCommandLine.Exit.refused)
        XCTAssertEqual(run(app, ["miracle", "cancel"]).code, PTBCommandLine.Exit.refused)
        XCTAssertTrue(app.posts.isEmpty)
        app.towerReads = [["ok": true, "goods": [["key": "rare-candy", "bp": 48, "can_exchange": true]]]]
        app.postReplies = [.json(200, ["ok": true, "kind": "bp_exchange", "result": ["count": 2, "bp_spent": 96, "bp": 4]])]
        let (code, out, _) = run(app, ["bp_exchange", "rare-candy", "2", "--yes"])
        XCTAssertEqual(code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(app.posts.first?.payload["bp"] as? Int, 48)
        XCTAssertEqual(out, "Exchanged 2 × rare-candy for 96 BP. BP left: 4.")
    }

    // MARK: Helpers

    private static func fightObject(won: Bool, battle: Int) -> [String: Any] {
        ["mode": "entry", "won": won, "battle": battle, "streak": won ? battle : 0, "best": battle, "bp": battle,
         "summary": "\(won ? "Won" : "Lost") battle \(battle) against Climber Haram in 7 turns"]
    }

    private static func fight(won: Bool, battle: Int) -> ControlResponse {
        .json(200, ["ok": true, "kind": "tower", "result": fightObject(won: won, battle: battle)])
    }

    /// The app side of `ptb`: battle kinds, scripted `/v1/tower` reads and POST replies in order.
    private final class FakeApp {
        var towerReads: [[String: Any]] = []
        var postReplies: [ControlResponse] = []
        var posts: [(path: String, payload: [String: Any])] = []

        func send(_ request: ControlRequest) -> ControlResponse {
            var response: ControlResponse
            switch (request.method, request.path) {
            case ("GET", "/v1/kinds"):
                let destructive: Set<String> = ["tower_quit", "bp_exchange", "miracle_cancel"]
                response = .json(200, ["ok": true, "kinds": PTBCommandLine.battleCommands.sorted().map {
                    ["kind": $0, "destructive": destructive.contains($0)]
                }])
            case ("GET", "/v1/tower") where !towerReads.isEmpty:
                response = .json(200, towerReads.removeFirst())
            case ("POST", _) where !postReplies.isEmpty:
                posts.append((request.path, (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any] ?? [:]))
                response = postReplies.removeFirst()
            default:
                response = .refusal(404, reason: ControlReason.notFound)
            }
            response.apiVersion = ControlProtocol.apiVersion
            return response
        }
    }

    private func run(_ app: FakeApp, _ arguments: [String],
                     _ setUp: (inout PTBCommandLine) -> Void = { _ in }) -> (code: Int32, out: String, err: String) {
        var command = PTBCommandLine(socketPath: "/tmp/ptb-battle-test.sock", send: { app.send($0) })
        setUp(&command)
        let code = command.run(arguments)
        return (code, command.printed, command.printedErrors)
    }
}
