import Foundation
@testable import PTBControl
import XCTest

final class PTBCommandLineSettingsTests: XCTestCase {
    /// A fake app that answers the settings reads and records every POST.
    private final class FakeApp {
        var posts: [(path: String, payload: [String: Any])] = []
        var postReply: ControlResponse = .json(200, ["ok": true, "result": ["value": "ko"]])
        let reads: [String: [String: Any]] = [
            "/v1/kinds": ["ok": true, "kinds": ["settings", "token_set", "token_clear", "save_export", "snapshot_take"].map {
                ["kind": $0, "destructive": false] as [String: Any]
            } + ["save_import", "snapshot_restore"].map { ["kind": $0, "destructive": true] as [String: Any] }],
            "/v1/settings": ["ok": true, "settings": [
                ["key": "language", "value": "en", "allowed": ["ko", "en"], "summary": "The app language.", "writable": true],
                ["key": "ypoke_server", "value": "", "allowed": [] as [String], "summary": "The bot address.", "writable": true],
                ["key": "ypoke_token", "value": "set", "allowed": [] as [String], "summary": "Use `ptb token set`.", "writable": false],
            ]],
            "/v1/snapshots": ["ok": true, "items": [["id": "snap.json", "date": "2026-12-18T01:00:00Z", "dex_count": 3, "lifetime_tokens": 9]]],
        ]

        func send(_ request: ControlRequest) throws -> ControlResponse {
            var response: ControlResponse
            if request.method == "POST" {
                posts.append((request.path, (try? JSONSerialization.jsonObject(with: request.body)) as? [String: Any] ?? [:]))
                response = postReply
            } else if let object = reads[request.path] {
                response = .json(200, object)
            } else {
                response = .refusal(404, reason: ControlReason.notFound)
            }
            response.apiVersion = ControlProtocol.apiVersion
            return response
        }
    }

    private func run(_ app: FakeApp, _ arguments: [String], stdin: String = "") -> (code: Int32, out: String, err: String) {
        var command = PTBCommandLine(socketPath: "/tmp/ptb-test.sock", send: { try app.send($0) },
                                     readStandardInput: { Data(stdin.utf8) })
        let code = command.run(arguments)
        return (code, command.printed, command.printedErrors)
    }

    func testSettingsListsEveryKeyWithItsValueAndAllowedValues() {
        let listed = run(FakeApp(), ["settings"])
        XCTAssertEqual(listed.code, PTBCommandLine.Exit.ok)
        XCTAssertTrue(listed.out.contains("language"), listed.out)
        XCTAssertTrue(listed.out.contains("ko|en"), listed.out)
        XCTAssertTrue(listed.out.contains("(free text)"), listed.out)
        XCTAssertTrue(listed.out.contains("(read only)"), listed.out)
        XCTAssertEqual(run(FakeApp(), ["settings", "get", "language"]).out, "language  en")
    }

    func testSettingsSetSendsTheKeyAndValue() {
        let app = FakeApp()
        let result = run(app, ["settings", "set", "language", "ko"])
        XCTAssertEqual(result.code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(app.posts.first?.path, "/v1/actions/settings")
        XCTAssertEqual(app.posts.first?.payload["key"] as? String, "language")
        XCTAssertEqual(app.posts.first?.payload["value"] as? String, "ko")
    }

    func testAnInvalidValueNamesTheAllowedValues() {
        let app = FakeApp()
        app.postReply = .refusal(422, reason: "invalid")
        let result = run(app, ["settings", "set", "language", "xx"])
        XCTAssertEqual(result.code, PTBCommandLine.Exit.refused)
        XCTAssertTrue(result.err.contains("allowed for language: ko, en"), result.err)
    }

    func testAnUnknownOrReadOnlyKeyIsRefusedWithoutAPost() {
        let app = FakeApp()
        let unknown = run(app, ["settings", "set", "nope", "on"])
        XCTAssertEqual(unknown.code, PTBCommandLine.Exit.refused)
        XCTAssertTrue(unknown.err.contains("settings: language, ypoke_server, ypoke_token"), unknown.err)
        let readOnly = run(app, ["settings", "set", "ypoke_token", "abc"])
        XCTAssertEqual(readOnly.code, PTBCommandLine.Exit.refused)
        XCTAssertFalse(readOnly.err.contains("abc"))
        XCTAssertTrue(app.posts.isEmpty)
    }

    func testTheTokenIsReadFromStandardInputAndNeverPrinted() {
        let app = FakeApp()
        let result = run(app, ["token", "set"], stdin: "tok-secret-1\n")
        XCTAssertEqual(result.code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(app.posts.first?.path, "/v1/actions/token_set")
        XCTAssertEqual(app.posts.first?.payload["token"] as? String, "tok-secret-1")
        XCTAssertFalse((result.out + result.err).contains("tok-secret-1"))
        let json = run(app, ["--json", "token", "set"], stdin: "tok-secret-1")
        XCTAssertFalse((json.out + json.err).contains("tok-secret-1"))
    }

    func testTheTokenIsNeverAnArgument() {
        let app = FakeApp()
        XCTAssertEqual(run(app, ["token", "set", "tok-secret-1"]).code, PTBCommandLine.Exit.usage)
        XCTAssertEqual(run(app, ["token", "set"], stdin: "  \n").code, PTBCommandLine.Exit.usage)
        XCTAssertTrue(app.posts.isEmpty)
        XCTAssertEqual(run(app, ["token", "clear"]).code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(app.posts.first?.path, "/v1/actions/token_clear")
    }

    func testImportAndRestoreNeedYesAndExportAndTakeDoNot() {
        let app = FakeApp()
        let noYes = run(app, ["save", "import", "/tmp/save.json"])
        XCTAssertEqual(noYes.code, PTBCommandLine.Exit.refused)
        XCTAssertTrue(noYes.err.contains("--yes"), noYes.err)
        XCTAssertEqual(run(app, ["snapshot", "restore", "snap.json"]).code, PTBCommandLine.Exit.refused)
        XCTAssertTrue(app.posts.isEmpty)
        XCTAssertEqual(run(app, ["--yes", "save", "import", "/tmp/save.json"]).code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(run(app, ["--yes", "snapshot", "restore", "snap.json"]).code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(app.posts.map(\.path), ["/v1/actions/save_import", "/v1/actions/snapshot_restore"])
        XCTAssertEqual(app.posts.last?.payload["id"] as? String, "snap.json")
        XCTAssertEqual(run(app, ["save", "export", "/tmp/save.json"]).code, PTBCommandLine.Exit.ok)
        XCTAssertEqual(run(app, ["snapshot", "take"]).code, PTBCommandLine.Exit.ok)
    }

    func testAPathIsMadeAbsoluteBeforeItLeavesTheCLI() {
        let app = FakeApp()
        _ = run(app, ["save", "export", "relative/save.json", "--overwrite"])
        let path = app.posts.first?.payload["path"] as? String
        XCTAssertEqual(path, FileManager.default.currentDirectoryPath + "/relative/save.json")
        XCTAssertEqual(app.posts.first?.payload["overwrite"] as? Bool, true)
        _ = run(app, ["save", "export", "~/save.json"])
        XCTAssertEqual(app.posts.last?.payload["path"] as? String, NSHomeDirectory() + "/save.json")
        XCTAssertEqual(app.posts.last?.payload["overwrite"] as? Bool, false)
    }

    func testSnapshotListShowsTheIdsAndBadUsageExits64() {
        let app = FakeApp()
        XCTAssertTrue(run(app, ["snapshot", "list"]).out.contains("snap.json"))
        XCTAssertEqual(run(app, ["snapshot"]).code, PTBCommandLine.Exit.usage)
        XCTAssertEqual(run(app, ["save", "export"]).code, PTBCommandLine.Exit.usage)
        XCTAssertEqual(run(app, ["settings", "set", "language"]).code, PTBCommandLine.Exit.usage)
    }
}
