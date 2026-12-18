import Foundation
@testable import PTBControl
import XCTest

/// The box commands of `ptb` against a fake app: which kind and payload each sends, and what it prints.
final class PTBCommandLineBoxTests: XCTestCase {
    private final class FakeApp {
        var reads: [String: [String: Any]] = [:]
        var posts: [(path: String, payload: [String: Any])] = []
        var queries: [String: [String: String]] = [:]

        func send(_ request: ControlRequest) throws -> ControlResponse {
            var response: ControlResponse
            if request.method == "POST" {
                posts.append((request.path, (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any] ?? [:]))
                response = .json(200, ["ok": true, "result": [:]])
            } else if let object = reads[request.path] {
                queries[request.path] = request.query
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


    private func boxApp() -> FakeApp {
        let app = FakeApp()
        let destructive: Set = ["undo", "graduate", "forget"]
        let box = ["undo", "receipt", "candy", "stone", "raise", "representative", "party", "item", "evolve", "graduate",
                   "moves", "forget", "ball"]
        app.reads["/v1/kinds"] = ["ok": true, "kinds": (["buy", "lineup", "train"] + box).map {
            ["kind": $0, "destructive": destructive.contains($0)]
        }]
        app.reads["/v1/pokemon"] = ["ok": true, "pokemon": [
            "id": "a", "pokemon_id": 95, "name": "Onix", "level": 30, "role": "graduate", "item_key": NSNull(),
            "ball": "poke", "moves": ["chosen": [33, 88], "machine": []],
            "evolution": ["waiting": false, "towers": ["waters"]], "actions": ["raise": "ok", "graduate": "not_applicable"],
        ]]
        return app
    }

    func testBoxCommandsSendTheirKindAndPayload() {
        let cases: [([String], String, [String: Any])] = [
            (["party", "add", "a"], "party", ["action": "add", "id": "a"]),
            (["party", "remove", "a"], "party", ["action": "remove", "id": "a"]),
            (["party", "main", "a"], "party", ["action": "main", "id": "a"]),
            (["party", "move", "a", "right"], "party", ["action": "move", "id": "a", "by": 1]),
            (["raise", "a"], "raise", ["id": "a"]),
            (["representative", "toggle", "a"], "representative", ["action": "toggle", "id": "a"]),
            (["representative", "set", "25", "alola"], "representative", ["action": "set", "species_id": 25, "form": "alola"]),
            (["representative", "clear"], "representative", ["action": "clear"]),
            (["item", "equip", "a", "leftovers"], "item", ["action": "equip", "id": "a", "key": "leftovers"]),
            (["item", "unequip", "a"], "item", ["action": "unequip", "id": "a"]),
            (["candy", "a"], "candy", ["id": "a", "count": 1]),
            (["candy", "a", "3"], "candy", ["id": "a", "count": 3]),
            (["stone", "a", "fireStone"], "stone", ["id": "a", "key": "fireStone"]),
            (["evolve", "a"], "evolve", ["id": "a"]),
            (["evolve", "a", "--tower", "waters"], "evolve", ["action": "tower", "id": "a", "tower": "waters"]),
            (["graduate", "a", "--yes"], "graduate", ["id": "a"]),
            (["moves", "set", "a", "33", "tm:89"], "train",
             ["action": "moves", "id": "a", "pokemon_id": 95, "moves": [33, 89], "machine": [89]]),
            (["moves", "choose", "a", "2", "tm:85"], "moves",
             ["action": "choose", "id": "a", "slot": 2, "move": 85, "machine": true]),
            (["moves", "swap", "a", "1", "2"], "moves", ["action": "swap", "id": "a", "slot": 1, "with": 2]),
            (["forget", "a", "2", "--yes"], "forget", ["id": "a", "slot": 2]),
            (["forget", "a", "--all", "--yes"], "forget", ["id": "a", "all": true]),
            (["ball", "buy", "great"], "ball", ["action": "buy", "ball": "great"]),
            (["ball", "set", "a", "great"], "ball", ["action": "set", "id": "a", "ball": "great"]),
            (["undo", "mint", "--yes"], "undo", ["key": "mint"]),
            (["receipt", "dismiss", "mint"], "receipt", ["key": "mint"]),
        ]
        for (arguments, kind, payload) in cases {
            let app = boxApp()
            let result = run(app, arguments)
            XCTAssertEqual(result.code, PTBCommandLine.Exit.ok, "\(arguments): \(result.err)")
            XCTAssertEqual(app.posts.map(\.path), ["/v1/actions/\(kind)"], "\(arguments)")
            XCTAssertEqual(app.posts.first.map { NSDictionary(dictionary: $0.payload) }, NSDictionary(dictionary: payload),
                           "\(arguments)")
            XCTAssertTrue(result.out.hasPrefix("Done: "), "\(arguments): \(result.out)")
        }
    }

    func testBoxDestructiveCommandsNeedYesAndBadArgumentsAreUsage() {
        for arguments in [["graduate", "a"], ["forget", "a", "1"], ["forget", "a", "--all"], ["undo", "mint"]] {
            let app = boxApp()
            let result = run(app, arguments)
            XCTAssertEqual(result.code, PTBCommandLine.Exit.refused, "\(arguments)")
            XCTAssertTrue(result.err.contains("--yes"), "\(arguments): \(result.err)")
            XCTAssertTrue(app.posts.isEmpty, "\(arguments)")
        }
        for arguments in [["party", "move", "a", "up"], ["moves", "set", "a", "x"], ["candy", "a", "many"],
                          ["evolve", "a", "--to", "6"], ["receipt", "a"], ["representative", "set", "pikachu"],
                          ["moves", "choose", "a", "slot", "1"], ["forget", "a"], ["ball", "a"], ["pokemon"]] {
            let app = boxApp()
            XCTAssertEqual(run(app, arguments).code, PTBCommandLine.Exit.usage, "\(arguments)")
            XCTAssertTrue(app.posts.isEmpty, "\(arguments)")
        }
    }

    func testPokemonAndMovesPrintTheEntry() {
        let app = boxApp()
        let pokemon = run(app, ["pokemon", "a"])
        XCTAssertEqual(pokemon.code, PTBCommandLine.Exit.ok, pokemon.err)
        XCTAssertEqual(app.queries["/v1/pokemon"], ["id": "a"])
        XCTAssertEqual(pokemon.out, """
        Onix #95 Lv 30 · graduate · id a
        Item    -   Ball poke
        Moves   33 88
        Evolve  -
        Towers  waters
        Actions
          graduate              not_applicable
          raise                 ok
        """)
        XCTAssertEqual(run(app, ["moves", "a"]).out, "33 88")
        app.reads["/v1/pokemon"] = ["ok": true, "pokemon": NSNull()]
        let gone = run(app, ["pokemon", "b"])
        XCTAssertEqual(gone.code, PTBCommandLine.Exit.refused)
        XCTAssertTrue(gone.err.contains("gone"), gone.err)
    }
}
