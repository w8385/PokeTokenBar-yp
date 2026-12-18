import Foundation
@testable import PTBControl
import XCTest

final class PTBCommandLineTests: XCTestCase {
    /// A fake app: answers GETs from `reads` and records every POST.
    private final class FakeApp {
        var reads: [String: [String: Any]] = [
            "/v1/kinds": ["ok": true, "kinds": [["kind": "buy", "destructive": false], ["kind": "lineup", "destructive": false],
                                               ["kind": "train", "destructive": false], ["kind": "release", "destructive": true]]],
            "/v1/shop": ["ok": true, "items": [["key": "rare-candy", "name": "Rare Candy", "price": 300]]],
        ]
        var posts: [(path: String, payload: [String: Any])] = []
        var queries: [String: [String: String]] = [:]
        var postReply: ControlResponse = .json(200, ["ok": true, "kind": "buy", "result": ["wallet": 700]])
        var apiVersion: Int? = ControlProtocol.apiVersion

        func send(_ request: ControlRequest) throws -> ControlResponse {
            var response: ControlResponse
            if request.method == "POST" {
                posts.append((request.path, (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any] ?? [:]))
                response = postReply
            } else if let object = reads[request.path] {
                queries[request.path] = request.query
                response = .json(200, object)
            } else {
                response = .refusal(404, reason: ControlReason.notFound)
            }
            response.apiVersion = apiVersion
            return response
        }
    }

    private func run(_ app: FakeApp, _ arguments: [String], stdin: String = "") -> (code: Int32, out: String, err: String) {
        var command = PTBCommandLine(socketPath: "/tmp/ptb-test.sock", send: { try app.send($0) },
                                     readStandardInput: { Data(stdin.utf8) })
        let code = command.run(arguments)
        return (code, command.printed, command.printedErrors)
    }

    func testANotRunningAppExitsTwo() {
        var command = PTBCommandLine(socketPath: "/tmp/none.sock", send: { _ in throw ControlClient.Failure.notRunning("/tmp/none.sock") })
        XCTAssertEqual(command.run(["status"]), PTBCommandLine.Exit.unreachable)
        XCTAssertTrue(command.printedErrors.contains("PokeTokenBar is not running"))
    }

    func testAnAppWithoutTheAPIHeaderOrAnOlderAPIExitsTwo() {
        let app = FakeApp()
        app.reads["/v1/status"] = ["ok": true]
        app.apiVersion = nil
        let missing = run(app, ["status"])
        XCTAssertEqual(missing.code, PTBCommandLine.Exit.unreachable)
        XCTAssertTrue(missing.err.contains("too old"))
        app.apiVersion = ControlProtocol.apiVersion - 1
        let older = run(app, ["status"])
        XCTAssertEqual(older.code, PTBCommandLine.Exit.unreachable)
        XCTAssertTrue(older.err.contains("Update PokeTokenBar"))
    }

    func testBuySendsTheShopPriceAndPrintsTheWallet() {
        let app = FakeApp()
        let result = run(app, ["buy", "rare-candy", "3"])
        XCTAssertEqual(result.code, PTBCommandLine.Exit.ok, result.err)
        XCTAssertEqual(app.posts.map(\.path), ["/v1/actions/buy"])
        XCTAssertEqual(app.posts[0].payload["price"] as? Int, 300)
        XCTAssertEqual(app.posts[0].payload["count"] as? Int, 3)
        XCTAssertEqual(result.out, "Bought 3 × Rare Candy for 900 tokens. Wallet: 700.")
    }

    func testARefusalExitsOneAndJSONPrintsTheBody() {
        let app = FakeApp()
        app.postReply = .refusal(422, reason: "no_tokens")
        let text = run(app, ["buy", "rare-candy"])
        XCTAssertEqual(text.code, PTBCommandLine.Exit.refused)
        XCTAssertTrue(text.err.contains(ControlReason.message(for: "no_tokens")))
        XCTAssertTrue(text.err.contains("(no_tokens)"))
        let json = run(app, ["--json", "buy", "rare-candy"])
        XCTAssertEqual(json.code, PTBCommandLine.Exit.refused)
        XCTAssertTrue(json.out.contains("\"reason\":\"no_tokens\""), json.out)
    }

    func testBuyingWhatTheShopDoesNotSellSendsNothing() {
        let app = FakeApp()
        XCTAssertEqual(run(app, ["buy", "master-ball"]).code, PTBCommandLine.Exit.refused)
        XCTAssertTrue(app.posts.isEmpty)
    }

    func testLineupSetKeepsMovesAndTakesItemOverrides() {
        let app = FakeApp()
        app.reads["/v1/box"] = ["ok": true, "items": [
            ["id": "a", "pokemon_id": 6, "item_key": "leftovers"],
            ["id": "b", "pokemon_id": 25],
            ["id": "c", "pokemon_id": 94, "item_key": "choice-scarf"],
        ]]
        app.reads["/v1/party"] = ["ok": true, "lineup": [["id": "a", "pokemon_id": 6, "moves": [53, 89], "machine": [89]],
                                                         ["id": "c", "pokemon_id": 93, "moves": [1]]]]
        let result = run(app, ["lineup", "set", "a", "b@leftovers", "c@none"])
        XCTAssertEqual(result.code, PTBCommandLine.Exit.ok, result.err)
        XCTAssertEqual(app.queries["/v1/box"]?["id"], "a,b,c")
        let members = app.posts[0].payload["members"] as? [[String: Any]] ?? []
        XCTAssertEqual(members.map { $0["id"] as? String }, ["a", "b", "c"])
        XCTAssertEqual(members[0]["moves"] as? [Int], [53, 89])
        XCTAssertEqual(members[0]["machine"] as? [Int], [89])
        XCTAssertEqual(members[0]["item"] as? String, "leftovers")
        XCTAssertEqual(members[1]["item"] as? String, "leftovers")
        XCTAssertEqual(members[2]["moves"] as? [Int], [], "the lineup's moves were for an earlier species")
        XCTAssertTrue(members[2]["item"] is NSNull)
    }

    func testTrainFillsThePokemonIDAndReadsJSONValues() {
        let app = FakeApp()
        app.reads["/v1/box"] = ["ok": true, "items": [["id": "x", "pokemon_id": 95, "name": "Onix"]]]
        let result = run(app, ["train", "moves", "x", "moves=[33,88]", "price=1200", "nature=timid"])
        XCTAssertEqual(result.code, PTBCommandLine.Exit.ok, result.err)
        let payload = app.posts[0].payload
        XCTAssertEqual(payload["action"] as? String, "moves")
        XCTAssertEqual(payload["pokemon_id"] as? Int, 95)
        XCTAssertEqual(payload["moves"] as? [Int], [33, 88])
        XCTAssertEqual(payload["price"] as? Int, 1200)
        XCTAssertEqual(payload["nature"] as? String, "timid")
        XCTAssertEqual(result.out, "Done: moves on Onix.")
    }

    func testADestructiveKindNeedsYes() {
        let app = FakeApp()
        let refused = run(app, ["call", "release", #"{"id":"a"}"#])
        XCTAssertEqual(refused.code, PTBCommandLine.Exit.refused)
        XCTAssertTrue(refused.err.contains("--yes"))
        XCTAssertTrue(app.posts.isEmpty)
        XCTAssertEqual(run(app, ["--yes", "call", "release", #"{"id":"a"}"#]).code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(app.posts.map(\.path), ["/v1/actions/release"])
    }

    func testCallReadsStandardInputAndNamesUnknownKinds() {
        let app = FakeApp()
        XCTAssertEqual(run(app, ["call", "buy", "-"], stdin: #"{"key":"k","count":1,"price":1}"#).code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(app.posts.first?.payload["key"] as? String, "k")
        let unknown = run(app, ["call", "hatch", "{}"])
        XCTAssertEqual(unknown.code, PTBCommandLine.Exit.refused)
        XCTAssertTrue(unknown.err.contains("buy, lineup, train, release"), unknown.err)
    }

    func testBadUsageExits64() {
        let app = FakeApp()
        XCTAssertEqual(run(app, []).code, PTBCommandLine.Exit.usage)
        XCTAssertEqual(run(app, ["fly"]).code, PTBCommandLine.Exit.usage)
        XCTAssertEqual(run(app, ["buy"]).code, PTBCommandLine.Exit.usage)
        XCTAssertEqual(run(app, ["call", "buy", "[1]"]).code, PTBCommandLine.Exit.usage)
        XCTAssertEqual(run(app, ["--help"]).code, PTBCommandLine.Exit.ok)
    }

    func testTheSocketFlagAndEnvironmentPickThePath() {
        let missing = PTBCommandLine.main(arguments: ["--socket", "/tmp/ptb-flag-none.sock", "status"], environment: [:])
        XCTAssertEqual(missing.code, PTBCommandLine.Exit.unreachable)
        XCTAssertTrue(missing.err.contains("/tmp/ptb-flag-none.sock"))
        let state = PTBCommandLine.main(arguments: ["status"], environment: ["PTB_STATE_DIR": "/tmp/ptb-state-none"])
        XCTAssertTrue(state.err.contains("/tmp/ptb-state-none/control.sock"))
    }

    func testStatusTextNamesTheRaisedPokemonAndTheEgg() {
        let text = PTBCommandLine.statusText(["app_version": "3.2.0", "api": 1, "wallet": 10, "bp": 2,
                                              "active": ["name": "Pikachu", "pokemon_id": 25, "level": 7, "id": "p", "shiny": true],
                                              "egg": ["progress": 0.5, "tokens_to_hatch": 40, "tier": "rare"]])
        XCTAssertEqual(text, """
        PokeTokenBar 3.2.0 · control API 1
        Wallet  10 tokens
        BP      2
        Raising Pikachu #25 Lv 7 shiny (id p)
        Egg     50% · 40 tokens to hatch · rare
        """)
    }
}
