import Foundation
import PTBControl
import XCTest
@testable import PokeTokenBar

private struct ControlSettingsStubProvider: UsageProvider {
    let id: String
    let displayName: String

    func fetchDaily() async throws -> DailyUsage? { nil }
    func fetchEnrichment() async -> ProviderEnrichment { ProviderEnrichment() }
}

/// The settings, token, save-file and snapshot actions through the router, on temp stores and a throwaway defaults domain.
@MainActor
final class ControlSettingsTests: XCTestCase {
    private static let secret = "tok-secret-9f3a7c1d"

    private struct Rig {
        let store: CompanionStore
        let usage: UsageStore
        let uploader: PartyUploader
        let router: ControlRouter
        let directory: URL
    }

    private func rig(withSettings: Bool = true) async throws -> Rig {
        let fixture = try TrainingFixture(self)
        let store = try await fixture.store(TrainingFixture.state(dex: [
            TrainingFixture.graduate("pika", speciesID: 25),
            TrainingFixture.graduate("onix", speciesID: 95),
        ]))
        let directory = fixture.url.deletingLastPathComponent()
        let usage = UsageStore(providers: [ControlSettingsStubProvider(id: "stub_a", displayName: "Stub A")],
                               statusProvider: NoProviderStatus(), autoRefresh: false, defaults: fixture.defaults)
        let uploader = PartyUploader(tokenStore: PartyTokenStore(fileURL: directory.appendingPathComponent("token")),
                                     defaults: fixture.defaults, appVersion: "test", send: { _ in 200 }, partySource: { [] })
        let settings = withSettings ? ControlSettings(usage: usage, uploader: { uploader }, appVersion: "9.9.9", deviceName: "Test Mac") : nil
        let battle = BattleEntryStore(defaults: fixture.defaults)
        let actions = ControlActions(registry: RemoteOpAppliers.registry(battleEntry: battle, settings: settings))
        let router = ControlRouter(store: store, battleEntry: battle, actions: actions, appVersion: "9.9.9", settings: settings)
        return Rig(store: store, usage: usage, uploader: uploader, router: router, directory: directory)
    }

    private func settings(_ rig: Rig) async throws -> [[String: Any]] {
        let response = await rig.router.handle(ControlRequest(method: "GET", path: "/v1/settings"))
        XCTAssertEqual(response.status, 200)
        return try XCTUnwrap(response.jsonObject?["settings"] as? [[String: Any]])
    }

    private func value(_ rig: Rig, _ key: String) async throws -> String? {
        try await settings(rig).first { $0["key"] as? String == key }?["value"] as? String
    }

    private func post(_ rig: Rig, _ kind: String, _ payload: [String: Any]) async -> ControlResponse {
        let body = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
        return await rig.router.handle(ControlRequest(method: "POST", path: "/v1/actions/\(kind)", body: body))
    }

    private func set(_ rig: Rig, _ key: String, _ value: Any) async -> ControlResponse {
        await post(rig, "settings", ["key": key, "value": value])
    }

    // MARK: Settings

    func testTheListCarriesEveryKeyWithItsAllowedValues() async throws {
        let rig = try await rig()
        let entries = try await settings(rig)
        let keys = entries.compactMap { $0["key"] as? String }
        XCTAssertEqual(keys, ["growth_mode", "language", "floating_pet", "pet_faces_back", "agent_activity", "provider.stub_a",
                              "menu_bar.tokens", "menu_bar.cost", "menu_bar.growth", "menu_bar.limit", "menu_bar.limit_color",
                              "ypoke_server", "ypoke_token"])
        let language = try XCTUnwrap(entries.first { $0["key"] as? String == "language" })
        XCTAssertEqual(language["allowed"] as? [String], ["ko", "en", "ja", "es", "fr", "pt", "de", "ru"])
        XCTAssertEqual(language["value"] as? String, "en")
        XCTAssertEqual(entries.first { $0["key"] as? String == "ypoke_token" }?["writable"] as? Bool, false)
    }

    func testEachSettingRoundTripsToTheStoreTheScreenUses() async throws {
        let rig = try await rig()
        for (key, text) in [("growth_mode", "time"), ("language", "ko"), ("floating_pet", "on"), ("pet_faces_back", "on"),
                            ("agent_activity", "off"), ("provider.stub_a", "off"), ("menu_bar.tokens", "off"),
                            ("menu_bar.cost", "on"), ("menu_bar.growth", "on"), ("menu_bar.limit", "on"),
                            ("menu_bar.limit_color", "attention"), ("ypoke_server", "http://bot-host:8790")] {
            let response = await set(rig, key, text)
            XCTAssertEqual(response.status, 200, "\(key): \(String(decoding: response.body, as: UTF8.self))")
            let result = response.jsonObject?["result"] as? [String: Any]
            XCTAssertEqual(result?["value"] as? String, text, key)
            let listed = try await value(rig, key)
            XCTAssertEqual(listed, text, key)
        }
        XCTAssertEqual(rig.store.growthMode, .time)
        XCTAssertEqual(rig.store.language, .ko)
        XCTAssertEqual(rig.usage.localizationLanguage, .ko)
        XCTAssertTrue(rig.usage.floatingPetEnabled)
        XCTAssertTrue(rig.usage.alwaysFacesBack)
        XCTAssertFalse(rig.usage.floatingPetAgentActivity)
        XCTAssertFalse(rig.usage.isProviderEnabled("stub_a"))
        XCTAssertFalse(rig.usage.showTokensInMenu)
        XCTAssertTrue(rig.usage.showCostInMenu && rig.usage.showGrowthInMenu && rig.usage.showLimitInMenu)
        XCTAssertEqual(rig.usage.menuLimitColorMode, .attention)
        XCTAssertEqual(rig.uploader.serverURL, "http://bot-host:8790")
    }

    func testBooleansAcceptJSONBooleansAndTheYPokeServerCanBeCleared() async throws {
        let rig = try await rig()
        let turnedOn = await set(rig, "floating_pet", true)
        XCTAssertEqual(turnedOn.status, 200)
        XCTAssertTrue(rig.usage.floatingPetEnabled)
        let turnedOff = await set(rig, "floating_pet", "false")
        XCTAssertEqual(turnedOff.status, 200)
        XCTAssertFalse(rig.usage.floatingPetEnabled)
        _ = await set(rig, "ypoke_server", "http://bot-host:8790")
        let cleared = await set(rig, "ypoke_server", "")
        XCTAssertEqual(cleared.status, 200)
        XCTAssertEqual(rig.uploader.serverURL, "")
    }

    func testAnInvalidValueIsRefusedAndNothingChanges() async throws {
        let rig = try await rig()
        for (key, text) in [("growth_mode", "fast"), ("language", "xx"), ("floating_pet", "maybe"), ("menu_bar.limit_color", "none"),
                            ("ypoke_server", "not a url"), ("ypoke_server", "ftp://bot-host"), ("nonexistent", "on"),
                            ("ypoke_token", "anything"), ("provider.unknown", "on")] {
            let response = await set(rig, key, text)
            XCTAssertEqual(response.status, 422, key)
            XCTAssertEqual(response.jsonObject?["reason"] as? String, "invalid", key)
        }
        let missing = await post(rig, "settings", ["key": "language"])
        XCTAssertEqual(missing.jsonObject?["reason"] as? String, "invalid")
        XCTAssertEqual(rig.store.language, .en)
        XCTAssertEqual(rig.store.growthMode, .token)
        XCTAssertFalse(rig.usage.floatingPetEnabled)
        XCTAssertEqual(rig.uploader.serverURL, "")
        XCTAssertFalse(rig.uploader.hasToken)
    }

    func testTheKindsWithoutASettingsContextAreUnsupported() async throws {
        let rig = try await rig(withSettings: false)
        let response = await set(rig, "language", "ko")
        XCTAssertEqual(response.jsonObject?["reason"] as? String, "unsupported")
        XCTAssertEqual(rig.store.language, .en)
    }

    // MARK: Token

    func testTheTokenIsStoredAndNeverAppearsInAnyResponse() async throws {
        let rig = try await rig()
        var bodies: [Data] = []
        let saved = await post(rig, "token_set", ["token": Self.secret])
        bodies.append(saved.body)
        XCTAssertEqual(saved.status, 200)
        XCTAssertEqual((saved.jsonObject?["result"] as? [String: Any])?["token"] as? String, "set")
        XCTAssertTrue(rig.uploader.hasToken)
        XCTAssertEqual(PartyTokenStore(fileURL: rig.directory.appendingPathComponent("token")).load(), Self.secret)
        let refused = await post(rig, "token_set", ["token": "has a space \(Self.secret)"])
        bodies.append(refused.body)
        XCTAssertEqual(refused.jsonObject?["reason"] as? String, "invalid")
        for path in ["/v1/settings", "/v1/status", "/v1/party", "/v1/box", "/v1/bag", "/v1/shop", "/v1/kinds", "/v1/snapshots"] {
            bodies.append(await rig.router.handle(ControlRequest(method: "GET", path: path)).body)
        }
        bodies.append(await set(rig, "ypoke_token", Self.secret).body)
        for body in bodies {
            XCTAssertFalse(String(decoding: body, as: UTF8.self).contains(Self.secret))
        }
        let shown = try await value(rig, "ypoke_token")
        XCTAssertEqual(shown, "set")
    }

    func testClearingTheTokenRemovesItAndAnEmptyTokenIsRefused() async throws {
        let rig = try await rig()
        _ = await post(rig, "token_set", ["token": Self.secret])
        let empty = await post(rig, "token_set", ["token": "  "])
        XCTAssertEqual(empty.jsonObject?["reason"] as? String, "invalid")
        XCTAssertTrue(rig.uploader.hasToken)
        let cleared = await post(rig, "token_clear", [:])
        XCTAssertEqual(cleared.status, 200)
        XCTAssertFalse(rig.uploader.hasToken)
        XCTAssertNil(PartyTokenStore(fileURL: rig.directory.appendingPathComponent("token")).load())
        let shown = try await value(rig, "ypoke_token")
        XCTAssertEqual(shown, "not set")
    }

    // MARK: Save files and snapshots

    func testExportThenImportRestoresTheSaveOnATempStore() async throws {
        let rig = try await rig()
        let file = rig.directory.appendingPathComponent("export.json")
        let exported = await post(rig, "save_export", ["path": file.path])
        XCTAssertEqual(exported.status, 200)
        XCTAssertEqual(try SaveTransfer.decode(Data(contentsOf: file)).state.dex.count, 2)
        let again = await post(rig, "save_export", ["path": file.path])
        XCTAssertEqual(again.jsonObject?["reason"] as? String, "exists")
        let overwritten = await post(rig, "save_export", ["path": file.path, "overwrite": true])
        XCTAssertEqual(overwritten.status, 200)

        rig.store.state.dex.removeAll { $0.id == "onix" }
        XCTAssertEqual(rig.store.state.dex.count, 1)
        let imported = await post(rig, "save_import", ["path": file.path])
        XCTAssertEqual(imported.status, 200)
        XCTAssertEqual((imported.jsonObject?["result"] as? [String: Any])?["dex_count"] as? Int, 2)
        XCTAssertEqual(rig.store.state.dex.count, 2)
        let backups = try FileManager.default.contentsOfDirectory(atPath: rig.directory.path)
            .filter { $0.hasPrefix(SaveTransfer.backupFilePrefix) }
        XCTAssertEqual(backups.count, 1)
    }

    func testImportRefusesABadPathAFileThatIsNotASaveAndAMissingFile() async throws {
        let rig = try await rig()
        let junk = rig.directory.appendingPathComponent("junk.json")
        try Data("{\"hello\": 1}".utf8).write(to: junk)
        let notASave = await post(rig, "save_import", ["path": junk.path])
        XCTAssertEqual(notASave.jsonObject?["reason"] as? String, "invalid_save")
        let missing = await post(rig, "save_import", ["path": rig.directory.appendingPathComponent("none.json").path])
        XCTAssertEqual(missing.jsonObject?["reason"] as? String, "file_error")
        let relative = await post(rig, "save_import", ["path": "junk.json"])
        XCTAssertEqual(relative.jsonObject?["reason"] as? String, "invalid")
        let export = await post(rig, "save_export", ["path": "relative.json"])
        XCTAssertEqual(export.jsonObject?["reason"] as? String, "invalid")
        XCTAssertEqual(rig.store.state.dex.count, 2)
    }

    func testSnapshotsTakeListAndRestore() async throws {
        let rig = try await rig()
        let taken = await post(rig, "snapshot_take", [:])
        XCTAssertEqual(taken.status, 200)
        let id = try XCTUnwrap((taken.jsonObject?["result"] as? [String: Any])?["id"] as? String)
        XCTAssertFalse(id.isEmpty)
        let list = await rig.router.handle(ControlRequest(method: "GET", path: "/v1/snapshots"))
        let items = try XCTUnwrap(list.jsonObject?["items"] as? [[String: Any]])
        XCTAssertEqual(items.first?["id"] as? String, id)
        XCTAssertEqual(items.first?["dex_count"] as? Int, 2)

        rig.store.state.dex.removeAll { $0.id == "onix" }
        let unknown = await post(rig, "snapshot_restore", ["id": "missing.json"])
        XCTAssertEqual(unknown.jsonObject?["reason"] as? String, "no_snapshot")
        let traversal = await post(rig, "snapshot_restore", ["id": "../../etc/passwd"])
        XCTAssertEqual(traversal.jsonObject?["reason"] as? String, "no_snapshot")
        let restored = await post(rig, "snapshot_restore", ["id": id])
        XCTAssertEqual(restored.status, 200)
        XCTAssertEqual(rig.store.state.dex.count, 2)
    }

    func testOnlyImportAndRestoreAreDestructive() async throws {
        let rig = try await rig()
        let response = await rig.router.handle(ControlRequest(method: "GET", path: "/v1/kinds"))
        let kinds = try XCTUnwrap(response.jsonObject?["kinds"] as? [[String: Any]])
        let mine = ["settings", "token_set", "token_clear", "save_export", "save_import", "snapshot_take", "snapshot_restore"]
        for kind in mine {
            let entry = try XCTUnwrap(kinds.first { $0["kind"] as? String == kind }, kind)
            XCTAssertEqual(entry["destructive"] as? Bool, ["save_import", "snapshot_restore"].contains(kind), kind)
            XCTAssertEqual(entry["slack"] as? Bool, false, kind)
        }
    }
}
