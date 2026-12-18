import Foundation
import PTBControl
import XCTest
@testable import PokeTokenBar

@MainActor
final class ControlRouterTests: XCTestCase {
    private let leftovers = ItemKind.leftovers.rawValue

    // MARK: Reads

    func testStatusCarriesTheWalletBPAndTheRaisedPokemon() async throws {
        let rig = try await rig { $0.tower.bp = 42 }
        let status = try await read(rig, "/v1/status")
        XCTAssertEqual(status["ok"] as? Bool, true)
        XCTAssertEqual(status["api"] as? Int, ControlProtocol.apiVersion)
        XCTAssertEqual(status["app_version"] as? String, "9.9.9")
        XCTAssertEqual(status["wallet"] as? Int, rig.store.availableTokens)
        XCTAssertEqual(status["bp"] as? Int, 42)
        let active = try XCTUnwrap(status["active"] as? [String: Any])
        XCTAssertEqual(active["id"] as? String, TrainingFixture.activeID)
        XCTAssertEqual(active["pokemon_id"] as? Int, 25)
        XCTAssertEqual(active["raised"] as? Bool, true)
        XCTAssertTrue(status["egg"] is NSNull)
    }

    func testStatusShowsTheEggWhileThereIsNoPokemon() async throws {
        let rig = try await rig { $0.active = nil }
        let status = try await read(rig, "/v1/status")
        XCTAssertTrue(status["active"] is NSNull)
        let egg = try XCTUnwrap(status["egg"] as? [String: Any])
        XCTAssertEqual(egg["tokens_to_hatch"] as? Int, rig.store.eggTokensToHatch)
    }

    func testPartyListsTheSlotsAndTheLineupWithIDs() async throws {
        let rig = try await rig { $0.party = [TrainingFixture.activeID, "onix"] }
        XCTAssertTrue(rig.battle.add("pika"))
        let party = try await read(rig, "/v1/party")
        let slots = try XCTUnwrap(party["party"] as? [[String: Any]])
        XCTAssertEqual(slots.map { $0["id"] as? String }, [TrainingFixture.activeID, "onix"])
        XCTAssertEqual(slots.map { $0["slot"] as? Int }, [1, 2])
        XCTAssertEqual(slots[1]["pokemon_id"] as? Int, 95)
        let lineup = try XCTUnwrap(party["lineup"] as? [[String: Any]])
        XCTAssertEqual(lineup.compactMap { $0["id"] as? String }, ["pika"])
        XCTAssertEqual(lineup.first?["name"] as? String, "Pikachu")
    }

    func testTheBoxFiltersByQueryAndIDAndPages() async throws {
        let rig = try await rig()
        let all = try await read(rig, "/v1/box")
        XCTAssertEqual(all["total"] as? Int, 6)
        let onix = try await read(rig, "/v1/box", ["q": "onix"])
        XCTAssertEqual((onix["items"] as? [[String: Any]])?.compactMap { $0["id"] as? String }, ["onix"])
        let byNumber = try await read(rig, "/v1/box", ["q": "25"])
        XCTAssertEqual(byNumber["total"] as? Int, 2)
        let byID = try await read(rig, "/v1/box", ["id": "pie,hoopa"])
        XCTAssertEqual(Set((byID["items"] as? [[String: Any]])?.compactMap { $0["id"] as? String } ?? []), ["pie", "hoopa"])
        let page = try await read(rig, "/v1/box", ["offset": "4", "limit": "5"])
        XCTAssertEqual((page["items"] as? [Any])?.count, 2)
        XCTAssertEqual(page["total"] as? Int, 6)
        XCTAssertEqual(page["limit"] as? Int, 5)
    }

    func testOddBoxPagingIsClampedNotTrapped() async throws {
        let rig = try await rig()
        let cases: [([String: String], offset: Int, limit: Int, count: Int)] = [
            (["offset": "-1", "limit": "0"], 0, 1, 1),
            (["limit": "-5"], 0, 1, 1),
            (["offset": "999999"], 999_999, 50, 0),
            (["offset": "x", "limit": "y"], 0, 50, 6),
            (["limit": "100000"], 0, 500, 6),
        ]
        for (query, offset, limit, count) in cases {
            let page = try await read(rig, "/v1/box", query)
            XCTAssertEqual(page["offset"] as? Int, offset, "\(query)")
            XCTAssertEqual(page["limit"] as? Int, limit, "\(query)")
            XCTAssertEqual((page["items"] as? [Any])?.count, count, "\(query)")
        }
    }

    func testBagAndShopUseTheAppLanguage() async throws {
        let rig = try await rig(inventory: [leftovers: 2])
        let bag = try await read(rig, "/v1/bag")
        let line = try XCTUnwrap((bag["items"] as? [[String: Any]])?.first { $0["key"] as? String == leftovers })
        XCTAssertEqual(line["count"] as? Int, 2)
        XCTAssertEqual(line["name"] as? String, L(.en).itemName(.leftovers))
        XCTAssertEqual(line["held_item"] as? String, "leftovers")
        let shop = try await read(rig, "/v1/shop")
        let mint = try XCTUnwrap((shop["items"] as? [[String: Any]])?.first { $0["key"] as? String == "mint" })
        XCTAssertEqual(mint["price"] as? Int, try shopPrice(rig, "mint"))
        XCTAssertEqual(mint["name"] as? String, L(.en).itemName(.mint))
        XCTAssertEqual(rig.store.remoteBag.first { $0.key == leftovers }?.name, L(.ko).itemName(.leftovers))
    }

    func testKindsListsTheTable() async throws {
        let rig = try await rig()
        let object = try await read(rig, "/v1/kinds")
        let kinds = try XCTUnwrap(object["kinds"] as? [[String: Any]])
        let names = kinds.compactMap { $0["kind"] as? String }
        XCTAssertEqual(names, names.sorted())
        XCTAssertEqual(Set(names), Set(rig.actions.registry.keys))
        let slack = kinds.filter { $0["slack"] as? Bool == true }
        XCTAssertEqual(slack.compactMap { $0["kind"] as? String }, ["buy", "lineup", "train"])
        XCTAssertTrue(slack.allSatisfy { $0["destructive"] as? Bool == false })
    }

    // MARK: Writes

    func testABuyRunsLocallySavesAndLeavesTheSlackBookkeeping() async throws {
        let rig = try await rig()
        let price = try shopPrice(rig, ItemKind.rareCandy.rawValue)
        let response = await rig.router.handle(post("buy", ["key": ItemKind.rareCandy.rawValue, "count": 2, "price": price]))
        XCTAssertEqual(response.status, 200)
        let result = try XCTUnwrap(response.jsonObject?["result"] as? [String: Any])
        XCTAssertEqual(result["count"] as? Int, 2)
        XCTAssertEqual(result["wallet"] as? Int, rig.store.availableTokens)
        XCTAssertEqual(rig.store.state.inventory[ItemKind.rareCandy.rawValue], 2)
        XCTAssertEqual(rig.store.state.remoteOpsLastID, 0)
        XCTAssertTrue(rig.store.state.remoteOpResults.isEmpty)
        rig.store.flushPendingSave()
        XCTAssertEqual(rig.fixture.reload().state.inventory[ItemKind.rareCandy.rawValue], 2)
    }

    func testALineupRunsLocally() async throws {
        let rig = try await rig(inventory: [leftovers: 1])
        let response = await rig.router.handle(post("lineup", ["members": [
            ["id": "onix", "pokemon_id": 95, "moves": [], "machine": [], "item": leftovers],
            ["id": "pika", "pokemon_id": 25, "moves": [], "machine": [], "item": NSNull()],
        ]]))
        XCTAssertEqual(response.status, 200)
        XCTAssertEqual((response.jsonObject?["result"] as? [String: Any])?["lineup"] as? [String], ["onix", "pika"])
        XCTAssertEqual(rig.battle.slots.map(\.instanceID), ["onix", "pika"])
        XCTAssertEqual(rig.store.state.heldItems["onix"], leftovers)
    }

    func testATrainingRunsLocally() async throws {
        let rig = try await rig(inventory: ["mint": 1])
        let response = await rig.router.handle(post("train", ["action": "nature", "id": "pika", "pokemon_id": 25,
                                                               "nature": "timid"]))
        XCTAssertEqual(response.status, 200)
        XCTAssertEqual(rig.store.trainable(id: "pika")?.nature, .timid)
        XCTAssertEqual(rig.store.itemCount(.mint), 0)
    }

    func testARefusalSaysWhyAndChangesNothing() async throws {
        let rig = try await rig()
        let before = rig.store.state
        let price = try shopPrice(rig, ItemKind.rareCandy.rawValue)
        let response = await rig.router.handle(post("buy", ["key": ItemKind.rareCandy.rawValue, "count": 1, "price": price + 1]))
        XCTAssertEqual(response.status, 422)
        XCTAssertEqual(response.jsonObject?["ok"] as? Bool, false)
        XCTAssertEqual(response.jsonObject?["reason"] as? String, RemoteBuy.Reason.priceChanged)
        XCTAssertEqual(response.jsonObject?["message"] as? String, ControlReason.message(for: RemoteBuy.Reason.priceChanged))
        XCTAssertEqual(rig.store.state.inventory, before.inventory)
        XCTAssertEqual(rig.store.state.spentTokens, before.spentTokens)
    }

    func testAnUnknownKindListsTheKinds() async throws {
        let rig = try await rig()
        let response = await rig.router.handle(post("hatch", [:]))
        XCTAssertEqual(response.status, 404)
        XCTAssertEqual(response.jsonObject?["reason"] as? String, ControlReason.unknownKind)
        XCTAssertTrue(Set(response.jsonObject?["kinds"] as? [String] ?? []).isSuperset(of: ["buy", "lineup", "train"]))
    }

    func testMalformedJSONAndUnknownPathsAreRefused() async throws {
        let rig = try await rig()
        let malformed = await rig.router.handle(ControlRequest(method: "POST", path: "/v1/actions/buy", body: Data("[1".utf8)))
        XCTAssertEqual(malformed.status, 400)
        XCTAssertEqual(malformed.jsonObject?["reason"] as? String, ControlReason.invalidJSON)
        let array = await rig.router.handle(ControlRequest(method: "POST", path: "/v1/actions/buy", body: Data("[1]".utf8)))
        XCTAssertEqual(array.jsonObject?["reason"] as? String, ControlReason.invalidJSON)
        let missing = await rig.router.handle(ControlRequest(method: "GET", path: "/v1/nothing"))
        XCTAssertEqual(missing.status, 404)
        XCTAssertEqual(missing.jsonObject?["reason"] as? String, ControlReason.notFound)
        let wrongMethod = await rig.router.handle(ControlRequest(method: "GET", path: "/v1/actions/buy"))
        XCTAssertEqual(wrongMethod.status, 405)
        let postRead = await rig.router.handle(ControlRequest(method: "POST", path: "/v1/status"))
        XCTAssertEqual(postRead.status, 405)
    }

    // MARK: Slack and local agree

    func testSlackAndLocalLeaveTheSameStateForTheSamePayloads() async throws {
        let slack = try await rig(inventory: [leftovers: 1])
        let local = try await rig(inventory: [leftovers: 1])
        let price = try shopPrice(slack, "mint")
        let payloads: [(String, [String: Any])] = [
            ("buy", ["key": "mint", "count": 1, "price": price]),
            ("train", ["action": "nature", "id": "pika", "pokemon_id": 25, "nature": "timid"]),
            ("lineup", ["members": [["id": "onix", "pokemon_id": 95, "moves": [], "machine": [], "item": leftovers],
                                    ["id": "pika", "pokemon_id": 25, "moves": [], "machine": [], "item": NSNull()]]]),
            ("train", ["action": "moves", "id": "onix", "pokemon_id": 95, "moves": [33, 88]]),
            ("buy", ["key": "mint", "count": 1, "price": price + 5]),
        ]
        let sync = RemoteOpsSync(store: slack.store, actions: slack.actions)
        let ops = payloads.enumerated().map { index, item in
            RemoteOp(id: index + 1, kind: item.0, payload: Self.data(item.1))
        }
        await sync.prepare(ops)
        await sync.apply(ops)
        var localReasons: [String?] = []
        for (kind, payload) in payloads {
            localReasons.append(await local.router.handle(post(kind, payload)).jsonObject?["reason"] as? String)
        }

        XCTAssertEqual(slack.store.state.remoteOpResults.map(\.reason), localReasons)
        XCTAssertEqual(localReasons, [nil, nil, nil, nil, RemoteBuy.Reason.priceChanged])
        XCTAssertEqual(slack.store.state.inventory, local.store.state.inventory)
        XCTAssertEqual(slack.store.state.heldItems, local.store.state.heldItems)
        XCTAssertEqual(slack.store.state.spentTokens, local.store.state.spentTokens)
        XCTAssertEqual(slack.store.state.dex.map(\.nature), local.store.state.dex.map(\.nature))
        XCTAssertEqual(slack.battle.slots.map(\.instanceID), local.battle.slots.map(\.instanceID))
        XCTAssertEqual(slack.battle.moveChoices, local.battle.moveChoices)
        XCTAssertEqual(local.battle.moveChoices["onix"]?.moves, [33, 88])
    }

    // MARK: Through the socket and the CLI

    func testTheCLIReadsAndWritesThroughARealSocket() async throws {
        let rig = try await rig()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ptb-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent(ControlProtocol.socketName).path
        let router = rig.router
        let server = ControlServer(path: path) { await router.handle($0) }
        try server.start()
        defer { server.stop() }

        let status = await Task.detached { PTBCommandLine.main(arguments: ["status", "--json"], environment: ["PTB_SOCKET": path]) }.value
        XCTAssertEqual(status.code, PTBCommandLine.Exit.ok, status.err)
        XCTAssertTrue(status.out.contains("\"wallet\""))
        let buy = await Task.detached { PTBCommandLine.main(arguments: ["buy", "mint", "2"], environment: ["PTB_SOCKET": path]) }.value
        XCTAssertEqual(buy.code, PTBCommandLine.Exit.ok, buy.err)
        XCTAssertTrue(buy.out.hasPrefix("Bought 2 × "), buy.out)
        XCTAssertEqual(rig.store.itemCount(.mint), 2)
        let refused = await Task.detached { PTBCommandLine.main(arguments: ["buy", "no-such-item"], environment: ["PTB_SOCKET": path]) }.value
        XCTAssertEqual(refused.code, PTBCommandLine.Exit.refused)
    }

    // MARK: Helpers

    private struct Rig {
        let fixture: TrainingFixture
        let store: CompanionStore
        let battle: BattleEntryStore
        let actions: ControlActions
        let router: ControlRouter
    }

    private func rig(inventory: [String: Int] = [:], _ edit: (inout CompanionState) -> Void = { _ in }) async throws -> Rig {
        let fixture = try TrainingFixture(self)
        var state = TrainingFixture.state(dex: [
            TrainingFixture.graduate("pika", speciesID: 25),
            TrainingFixture.graduate("onix", speciesID: 95),
            TrainingFixture.graduate("thund", speciesID: 642, form: PokemonForm("incarnate")),
            TrainingFixture.graduate("pie", speciesID: 10),
            TrainingFixture.graduate("hoopa", speciesID: 720),
        ], inventory: inventory)
        edit(&state)
        let store = try await fixture.store(state)
        let battle = BattleEntryStore(defaults: fixture.defaults)
        let actions = ControlActions(registry: RemoteOpAppliers.registry(battleEntry: battle))
        return Rig(fixture: fixture, store: store, battle: battle, actions: actions,
                   router: ControlRouter(store: store, battleEntry: battle, actions: actions, appVersion: "9.9.9"))
    }

    private func read(_ rig: Rig, _ path: String, _ query: [String: String] = [:]) async throws -> [String: Any] {
        let response = await rig.router.handle(ControlRequest(method: "GET", path: path, query: query))
        XCTAssertEqual(response.status, 200)
        return try XCTUnwrap(response.jsonObject)
    }

    private func shopPrice(_ rig: Rig, _ key: String) throws -> Int {
        try XCTUnwrap(rig.store.remoteShop.first { $0.key == key }).price
    }

    private func post(_ kind: String, _ payload: [String: Any]) -> ControlRequest {
        ControlRequest(method: "POST", path: "/v1/actions/\(kind)", body: Self.data(payload))
    }

    private static func data(_ payload: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
    }
}
