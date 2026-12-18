import Foundation
@testable import PTBControl
import XCTest

final class PTBCommandLineEggsTests: XCTestCase {
    private static let eggKinds = ["egg_buy", "scout_draw", "scout_pick", "scout_auto", "prize_hatch", "pet", "pray",
                                   "turn", "keep_waiting", "hint_dismiss", "hatched_dismiss"]

    /// A fake app: answers GETs from `reads` and records every POST.
    private final class FakeApp {
        var reads: [String: [String: Any]] = [
            "/v1/kinds": ["ok": true, "kinds": PTBCommandLineEggsTests.eggKinds.map { ["kind": $0, "destructive": false] }],
            "/v1/eggs": ["ok": true,
                         "shop": [["tier": "plain", "price": 100], ["tier": "rare", "price": 900]],
                         "scout": [["ticket": "johto", "count": 1, "rows": []],
                                   ["ticket": "kanto", "count": 3,
                                    "rows": [["row": 1, "default": 4], ["row": 2, "default": 7]]]],
                         "hatched": [["names": ["A", "B"], "shiny": true, "destination": "party"]]],
        ]
        var posts: [(path: String, payload: [String: Any])] = []
        var result: [String: Any] = [:]

        func send(_ request: ControlRequest) throws -> ControlResponse {
            var response: ControlResponse
            if request.method == "POST" {
                posts.append((request.path, (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any] ?? [:]))
                response = .json(200, ["ok": true, "result": result])
            } else if let object = reads[request.path] {
                response = .json(200, object)
            } else {
                response = .refusal(404, reason: ControlReason.notFound)
            }
            response.apiVersion = ControlProtocol.apiVersion
            return response
        }
    }

    private func run(_ app: FakeApp, _ arguments: [String]) -> (code: Int32, out: String, err: String) {
        var command = PTBCommandLine(socketPath: "/tmp/ptb-test.sock", send: { try app.send($0) })
        let code = command.run(arguments)
        return (code, command.printed, command.printedErrors)
    }

    func testEggBuySendsTheTierCountAndThePriceFromTheEggsRead() {
        let app = FakeApp()
        XCTAssertEqual(run(app, ["egg", "buy", "rare", "2"]).code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(run(app, ["egg", "buy", "3"]).code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(app.posts.map(\.path), ["/v1/actions/egg_buy", "/v1/actions/egg_buy"])
        XCTAssertEqual(app.posts[0].payload["tier"] as? String, "rare")
        XCTAssertEqual(app.posts[0].payload["count"] as? Int, 2)
        XCTAssertEqual(app.posts[0].payload["price"] as? Int, 900)
        XCTAssertEqual(app.posts[1].payload["tier"] as? String, "plain")
        XCTAssertEqual(app.posts[1].payload["count"] as? Int, 3)
        XCTAssertEqual(run(app, ["egg", "buy", "legendary"]).code, PTBCommandLine.Exit.refused)
        XCTAssertEqual(app.posts.count, 2, "a tier the shop does not list is refused before any write")
    }

    func testScoutPickFillsTheRowsLeftOutWithTheirDefault() {
        let app = FakeApp()
        XCTAssertEqual(run(app, ["scout", "pick", "scout.kanto", "2=150"]).code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(app.posts.last?.payload["ticket"] as? String, "kanto")
        XCTAssertEqual(app.posts.last?.payload["picks"] as? [Int], [4, 150])
        XCTAssertEqual(run(app, ["scout", "pick", "1=25"]).code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(app.posts.last?.payload["ticket"] as? String, "kanto", "the first pool with drawn rows")
        XCTAssertEqual(app.posts.last?.payload["picks"] as? [Int], [25])

        let past = run(app, ["scout", "pick", "johto", "2=1"])
        XCTAssertEqual(past.code, PTBCommandLine.Exit.refused)
        XCTAssertTrue(past.err.contains("not_drawn"), past.err)
        XCTAssertEqual(run(app, ["scout", "pick", "kanto"]).code, PTBCommandLine.Exit.usage)
        XCTAssertEqual(run(app, ["scout", "pick", "kanto", "1=x"]).code, PTBCommandLine.Exit.usage)
        XCTAssertEqual(app.posts.count, 2)
    }

    func testScoutDrawAndAutoTakeAnOptionalTicketAndCount() {
        let app = FakeApp()
        app.result = ["picked": [4, 7], "tickets_left": 1, "queued": 2]
        let auto = run(app, ["scout", "auto", "kanto", "2"])
        XCTAssertEqual(auto.code, PTBCommandLine.Exit.ok)
        XCTAssertTrue(auto.out.hasPrefix("Picked #4, #7."), auto.out)
        XCTAssertEqual(run(app, ["scout", "draw"]).code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(app.posts.map(\.path), ["/v1/actions/scout_auto", "/v1/actions/scout_draw"])
        XCTAssertEqual(app.posts[0].payload["count"] as? Int, 2)
        XCTAssertEqual(app.posts[1].payload["ticket"] as? String, "johto", "the first pool the bag holds")
        XCTAssertEqual(app.posts[1].payload["count"] as? Int, 1)
        XCTAssertEqual(run(app, ["scout", "auto", "kanto", "0"]).code, PTBCommandLine.Exit.usage)
    }

    func testTheHomeButtonsSendTheirKinds() {
        let app = FakeApp()
        for arguments in [["pet", "5"], ["pray"], ["turn", "spin"], ["keep", "waiting"], ["hint", "dismiss"],
                          ["hatched", "--dismiss"], ["prize", "hatch", "shiny-egg:150"], ["prize", "hatch", "251"]] {
            XCTAssertEqual(run(app, arguments).code, PTBCommandLine.Exit.ok, "\(arguments)")
        }
        XCTAssertEqual(app.posts.map { String($0.path.dropFirst("/v1/actions/".count)) },
                       ["pet", "pray", "turn", "keep_waiting", "hint_dismiss", "hatched_dismiss", "prize_hatch", "prize_hatch"])
        XCTAssertEqual(app.posts[0].payload["count"] as? Int, 5)
        XCTAssertEqual(app.posts[2].payload["gesture"] as? String, "spin")
        XCTAssertEqual(app.posts.suffix(2).map { $0.payload["species_id"] as? Int }, [150, 251])

        for arguments in [["pet", "x"], ["pet", "0"], ["turn", "roll"], ["keep"], ["egg"], ["prize", "hatch"]] {
            XCTAssertEqual(run(app, arguments).code, PTBCommandLine.Exit.usage, "\(arguments)")
        }
        XCTAssertEqual(app.posts.count, 8)
    }

    func testEggsAndHatchedPrintTheRead() {
        let app = FakeApp()
        let eggs = run(app, ["eggs"])
        XCTAssertEqual(eggs.code, PTBCommandLine.Exit.ok)
        XCTAssertTrue(eggs.out.contains("kanto ×3 (2 drawn)"), eggs.out)
        let hatched = run(app, ["hatched"])
        XCTAssertEqual(hatched.out, "A → B shiny · party")
        XCTAssertTrue(PTBCommandLine.usage.contains("  scout auto [TICKET] [N]"))
    }
}
