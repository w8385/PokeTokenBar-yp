import Foundation
import PTBControl
import XCTest
@testable import PokeTokenBar

/// Kanto offers only these, so every row holds the same four and the default pick needs the species index.
private struct EggsProvider: PokeProviding {
    static let ids = [1, 10, 144, 145]

    func baseSpeciesIndex() async throws -> [BaseSpecies] { Self.ids.map { BaseSpecies(id: $0, captureRate: 45) } }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: baseSpeciesID, tree: EvoNode(speciesID: baseSpeciesID, children: []), rarity: .common,
                names: [baseSpeciesID: ["en": "M\(baseSpeciesID)"]])
    }
}

/// Posts one action to `store` through the local control router, as `ptb` does.
@MainActor
func postControlAction(_ store: CompanionStore, _ kind: String, _ payload: [String: Any] = [:]) async throws
    -> ControlResponse {
    let suite = TestScratch.suiteName("control-post")
    defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
    let battle = BattleEntryStore(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
    let router = ControlRouter(store: store, battleEntry: battle,
                               actions: ControlActions(registry: RemoteOpAppliers.registry(battleEntry: battle)),
                               appVersion: "9.9.9")
    let body = try JSONSerialization.data(withJSONObject: payload)
    return await router.handle(ControlRequest(method: "POST", path: "/v1/actions/\(kind)", body: body))
}

/// The egg kinds through the local control path, on temp saves.
@MainActor
final class ControlEggsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let kanto = ScoutPool.region(.kanto)
    private let legendaries: Set<Int> = [144, 145]

    private struct Rig {
        let store: CompanionStore
        let url: URL
        let router: ControlRouter
    }

    /// An incubating egg (or a raised Pokémon), a full wallet and `inventory`. Never the user's save.
    private func rig(active: Bool = false, used: Int = 50_000_000_000, inventory: [String: Int] = [:],
                     withIndex: Bool = true) throws -> Rig {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("control-eggs-\(UUID().uuidString).json")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        let mon = "{\"baseID\":10,\"pathIDs\":[10],\"stageIndex\":0,\"usedAtStage\":0,"
            + "\"rarity\":\"common\",\"totalForms\":1,\"isShiny\":false}"
        let json = "{\"economyVersion\":3,\"installBaselineSet\":true,\"usedSinceInstall\":\(used),\"spentTokens\":0,"
            + "\"lastDate\":\"d\",\"active\":\(active ? mon : "null"),\"dex\":[],\"collectedFinals\":[],\"pendingHatchID\":1}"
        try Data(json.utf8).write(to: url)
        let store = CompanionStore(provider: EggsProvider(), clock: { self.now }, fileURL: url, rng: SeededRNG(seed: 9))
        store.state.inventory = inventory
        if withIndex {
            store.speciesIndex = SpeciesIndex(entries: try EggsProvider.ids.map { try SpeciesFacts.indexEntry($0) })
        }
        let suite = TestScratch.suiteName("ControlEggsTests")
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let battle = BattleEntryStore(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
        let actions = ControlActions(registry: RemoteOpAppliers.registry(battleEntry: battle))
        return Rig(store: store, url: url,
                   router: ControlRouter(store: store, battleEntry: battle, actions: actions, appVersion: "9.9.9"))
    }

    private func post(_ rig: Rig, _ kind: String, _ payload: [String: Any] = [:]) async -> (status: Int, object: [String: Any]) {
        let body = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
        let response = await rig.router.handle(ControlRequest(method: "POST", path: "/v1/actions/\(kind)", body: body))
        return (response.status, response.jsonObject ?? [:])
    }

    private func assertRefused(_ rig: Rig, _ kind: String, _ payload: [String: Any] = [:], _ reason: String,
                               file: StaticString = #filePath, line: UInt = #line) async {
        let before = rig.store.state
        let answer = await post(rig, kind, payload)
        XCTAssertEqual(answer.status, 422, "\(kind) \(payload)", file: file, line: line)
        XCTAssertEqual(answer.object["reason"] as? String, reason, "\(kind) \(payload)", file: file, line: line)
        XCTAssertNotNil(ControlReason.messages[reason], "\(reason) has no message", file: file, line: line)
        XCTAssertEqual(rig.store.state, before, "a refused \(kind) changes nothing", file: file, line: line)
    }

    private func onDisk(_ url: URL) throws -> CompanionState {
        try JSONDecoder().decode(CompanionState.self, from: Data(contentsOf: url))
    }

    private func read(_ rig: Rig) async throws -> [String: Any] {
        let response = await rig.router.handle(ControlRequest(method: "GET", path: "/v1/eggs"))
        XCTAssertEqual(response.status, 200)
        return try XCTUnwrap(response.jsonObject)
    }

    // MARK: Read

    func testTheEggsReadShowsTheEggTheQueueTicketsPricesAndPrizes() async throws {
        let rig = try rig(inventory: ["scout.kanto": 2, HiddenBossPrize.eggKey(150): 1])
        XCTAssertTrue(rig.store.buyEggs(.rare, count: 1))
        let eggs = try await read(rig)
        let egg = try XCTUnwrap(eggs["egg"] as? [String: Any])
        XCTAssertEqual(egg["tokens_to_hatch"] as? Int, rig.store.eggTokensToHatch)
        XCTAssertTrue(egg["species_id"] is NSNull, "a shop egg's species stays hidden")
        XCTAssertEqual((eggs["queue"] as? [[String: Any]])?.map { $0["tier"] as? String }, ["rare"])
        let shop = try XCTUnwrap(eggs["shop"] as? [[String: Any]])
        XCTAssertEqual(shop.map { $0["tier"] as? String }, ["plain", "uncommon", "rare"])
        XCTAssertEqual(shop.last?["price"] as? Int, rig.store.eggsPrice(.rare, count: 1))
        let scout = try XCTUnwrap(eggs["scout"] as? [[String: Any]])
        XCTAssertEqual(scout.first?["ticket"] as? String, "kanto")
        XCTAssertEqual(scout.first?["count"] as? Int, 2)
        XCTAssertEqual((eggs["prize_eggs"] as? [[String: Any]])?.first?["key"] as? String, "shiny-egg:150")
        XCTAssertEqual(eggs["can_add_eggs"] as? Bool, true)
    }

    func testReadingTheHatchedCardLeavesItForTheDismiss() async throws {
        let rig = try rig()
        rig.store.state.unseenHatches = [HatchRecord(id: "h", chain: [1, 2], names: ["A", "B"], isShiny: true,
                                                     destination: .party)]
        let eggs = try await read(rig)
        XCTAssertEqual((eggs["hatched"] as? [[String: Any]])?.first?["final_id"] as? Int, 2)
        XCTAssertEqual(rig.store.state.unseenHatches.count, 1, "a read never takes the card")

        let dismissed = await post(rig, "hatched_dismiss")
        XCTAssertEqual(dismissed.status, 200)
        XCTAssertTrue(rig.store.state.unseenHatches.isEmpty)
        XCTAssertTrue(rig.store.hatchSummary.isEmpty)
        XCTAssertTrue(try onDisk(rig.url).unseenHatches.isEmpty)
        await assertRefused(rig, "hatched_dismiss", [:], RemoteTrain.Reason.unchanged)
    }

    // MARK: Buy

    func testBuyingWhileAnEggIncubatesQueuesTheEggsAndChargesTheirTotal() async throws {
        let rig = try rig()
        let egg = rig.store.state.eggID
        let wallet = rig.store.availableTokens
        let price = rig.store.eggsPrice(.uncommon, count: 1)
        let answer = await post(rig, "egg_buy", ["tier": "uncommon", "count": 3, "price": price])
        XCTAssertEqual(answer.status, 200)
        XCTAssertEqual(rig.store.state.eggID, egg, "the incubating egg keeps its slot")
        XCTAssertEqual(rig.store.state.eggQueue.map(\.egg.tier), [.uncommon, .uncommon, .uncommon])
        XCTAssertEqual(rig.store.availableTokens, wallet - 3 * price)
        XCTAssertEqual((answer.object["result"] as? [String: Any])?["queued"] as? Int, 3)
        XCTAssertEqual(try onDisk(rig.url).eggQueue.count, 3)
    }

    func testBuyingRefusesWhatTheShopWould() async throws {
        let rig = try rig()
        let price = rig.store.eggsPrice(nil, count: 1)
        await assertRefused(rig, "egg_buy", ["tier": "plain", "price": price + 1], RemoteBuy.Reason.priceChanged)
        await assertRefused(rig, "egg_buy", ["tier": "legendary"], RemoteBuy.Reason.notSold)
        await assertRefused(rig, "egg_buy", ["tier": "golden"], RemoteBuy.Reason.invalid)
        await assertRefused(rig, "egg_buy", ["count": 11], RemoteBuy.Reason.invalid)
        await assertRefused(rig, "egg_buy", ["count": 0], RemoteBuy.Reason.invalid)

        let poor = try self.rig(used: price - 1)
        await assertRefused(poor, "egg_buy", [:], RemoteBuy.Reason.noTokens)
    }

    func testAParkedLineRefusesEveryNewEgg() async throws {
        let rig = try rig(inventory: ["scout.kanto": 1, HiddenBossPrize.eggKey(150): 1])
        rig.store.state.dex = [DexEntry(id: "r", baseID: 1, finalID: 3, chainOrder: [1, 2, 3], rarity: .common,
                                        caughtAt: now, profile: PokemonProfile.generate(seed: 3, instanceID: "r"))]
        rig.store.state.raisedEntryID = "r"
        XCTAssertFalse(rig.store.canAddEggs)
        await assertRefused(rig, "egg_buy", [:], EggControl.Reason.lineParked)
        await assertRefused(rig, "prize_hatch", ["species_id": 150], EggControl.Reason.lineParked)
        await assertRefused(rig, "scout_auto", ["ticket": "kanto"], EggControl.Reason.lineParked)
    }

    // MARK: Scout

    func testADrawReturnsTheRowsWithTheDefaultPickAndUsesNoTicket() async throws {
        let rig = try rig(inventory: ["scout.kanto": 2])
        let answer = await post(rig, "scout_draw", ["ticket": "kanto", "count": 2])
        XCTAssertEqual(answer.status, 200)
        let rows = try XCTUnwrap((answer.object["result"] as? [String: Any])?["rows"] as? [[String: Any]])
        XCTAssertEqual(rows.map { $0["row"] as? Int }, [1, 2])
        XCTAssertEqual(rows.compactMap { $0["default"] as? Int }, rig.store.defaultScoutPicks(rig.store.scoutRows(kanto)))
        XCTAssertEqual(Set(rows.compactMap { $0["default"] as? Int }), legendaries,
                       "the species index picks the rarest missing species, not the first offer")
        XCTAssertEqual(rig.store.scoutTicketCount(kanto), 2)
        XCTAssertEqual(try onDisk(rig.url).scoutDraws["kanto"]?.count, EggsProvider.ids.count)
    }

    func testADrawNeedsTheTicketsAndTheSpeciesIndex() async throws {
        let rig = try rig(inventory: ["scout.kanto": 1])
        await assertRefused(rig, "scout_draw", ["ticket": "johto"], EggControl.Reason.noTicket)
        await assertRefused(rig, "scout_draw", ["ticket": "kanto", "count": 2], EggControl.Reason.noTicket)
        await assertRefused(rig, "scout_draw", ["ticket": "atlantis"], RemoteBuy.Reason.invalid)

        let offline = try self.rig(inventory: ["scout.kanto": 1], withIndex: false)
        await assertRefused(offline, "scout_draw", ["ticket": "kanto"], RemoteTrain.Reason.noData)
        XCTAssertEqual(offline.store.scoutTicketCount(kanto), 1)
    }

    func testAPickTakesOneOfferPerRowAndRefusesAnythingElse() async throws {
        let rig = try rig(inventory: ["scout.kanto": 2])
        _ = await post(rig, "scout_draw", ["ticket": "kanto", "count": 1])
        let row = try XCTUnwrap(rig.store.scoutRows(kanto).first?.ids)
        await assertRefused(rig, "scout_pick", ["ticket": "kanto", "picks": [151]], EggControl.Reason.notOffered)
        await assertRefused(rig, "scout_pick", ["ticket": "kanto", "picks": [row[0], row[1]]], EggControl.Reason.notDrawn)
        await assertRefused(rig, "scout_pick", ["ticket": "kanto", "picks": [row[0], row[1], row[2]]],
                            EggControl.Reason.noTicket)
        await assertRefused(rig, "scout_pick", ["ticket": "kanto", "picks": []], RemoteBuy.Reason.invalid)

        let answer = await post(rig, "scout_pick", ["ticket": "scout.kanto", "picks": [row[2]]])
        XCTAssertEqual(answer.status, 200)
        XCTAssertEqual(rig.store.state.eggQueue.map(\.shownSpeciesID), [row[2]])
        XCTAssertEqual(rig.store.scoutTicketCount(kanto), 1)
    }

    func testScoutAutoQueuesAnEggPerTicketWithTheDefaultPicksInOneCall() async throws {
        let rig = try rig(inventory: ["scout.kanto": 3])
        let answer = await post(rig, "scout_auto", ["ticket": "kanto", "count": 2])
        XCTAssertEqual(answer.status, 200)
        let result = try XCTUnwrap(answer.object["result"] as? [String: Any])
        let queued = rig.store.state.eggQueue.compactMap(\.shownSpeciesID)
        XCTAssertEqual(result["picked"] as? [Int], queued)
        XCTAssertEqual(Set(queued), legendaries, "two rows take the two missing legendaries, not the first offers")
        XCTAssertTrue(rig.store.state.eggQueue.allSatisfy(\.egg.scouted))
        XCTAssertEqual(rig.store.scoutTicketCount(kanto), 1)
        XCTAssertEqual(result["tickets_left"] as? Int, 1)
        XCTAssertEqual(try onDisk(rig.url).eggQueue.compactMap(\.shownSpeciesID), queued)
        await assertRefused(rig, "scout_auto", ["ticket": "kanto", "count": 2], EggControl.Reason.noTicket)
    }

    // MARK: Prize egg

    func testAPrizeEggJoinsTheQueueShinyAndNeedsOneInTheBag() async throws {
        let rig = try rig(inventory: [HiddenBossPrize.eggKey(150): 1])
        let answer = await post(rig, "prize_hatch", ["species_id": 150])
        XCTAssertEqual(answer.status, 200)
        XCTAssertEqual(rig.store.state.eggQueue.map(\.shownSpeciesID), [150])
        XCTAssertEqual(rig.store.state.eggQueue.first?.egg.shiny, true)
        XCTAssertEqual(rig.store.prizeEggCount(speciesID: 150), 0)
        await assertRefused(rig, "prize_hatch", ["species_id": 150], RemoteTrain.Reason.noItem)
    }

    // MARK: Home buttons

    func testPetGrowsLikeClicksAndLeavesTheWriteToTheClickSave() async throws {
        let rig = try rig(active: true)
        let twin = try self.rig(active: true)
        var writes = 0
        rig.store.didWriteSave = { writes += 1 }
        rig.store.clickSaveDelay = .zero
        let answer = await post(rig, "pet", ["count": 10])
        XCTAssertEqual(answer.status, 200)
        for _ in 0..<10 { twin.store.growByClick() }
        XCTAssertEqual(rig.store.state.active?.usedAtStage, twin.store.state.active?.usedAtStage)
        XCTAssertEqual(rig.store.state.active?.evolution.pets, 10, "each pet counts toward a pet evolution")
        XCTAssertEqual(rig.store.state.clickGrowth, 10 * ClickGrowth.tokensPerClick)
        XCTAssertEqual(writes, 0, "a pet waits for the click save like a click does")
        try await waitUntil("the click save") { writes > 0 }
        XCTAssertEqual(writes, 1)
        XCTAssertEqual(try onDisk(rig.url).clickGrowth, 10 * ClickGrowth.tokensPerClick)

        await assertRefused(rig, "pet", ["count": EggControl.maxPets + 1], RemoteBuy.Reason.invalid)
        await assertRefused(rig, "pet", ["count": 0], RemoteBuy.Reason.invalid)
    }

    func testPettingAnEggWarmsItLikeAClickAndWaitsForTheClickSave() async throws {
        let rig = try rig()
        let twin = try self.rig()
        var writes = 0
        rig.store.didWriteSave = { writes += 1 }
        rig.store.clickSaveDelay = .zero
        XCTAssertLessThan(ClickGrowth.tokensPerClick, rig.store.eggHatchThreshold)
        let pet = await post(rig, "pet", ["count": 1])
        XCTAssertEqual(pet.status, 200)
        twin.store.growByClick()
        XCTAssertEqual(rig.store.state.eggUsage, twin.store.state.eggUsage)
        XCTAssertEqual(rig.store.state.clickGrowth, twin.store.state.clickGrowth)
        XCTAssertEqual(writes, 0)
        try await waitUntil("the click save") { writes > 0 }
        XCTAssertEqual(try onDisk(rig.url).eggUsage, ClickGrowth.tokensPerClick)
    }

    func testPettingAnEggPastItsThresholdHatchesIt() async throws {
        let rig = try rig()
        let pets = (rig.store.eggHatchThreshold + ClickGrowth.tokensPerClick - 1) / ClickGrowth.tokensPerClick
        let petted = await post(rig, "pet", ["count": pets])
        XCTAssertEqual(petted.status, 200)
        try await waitUntil("the egg to hatch") { rig.store.state.active != nil }
        XCTAssertNotNil(try onDisk(rig.url).active)
    }

    func testPrayingCountsOnlyOverAnEgg() async throws {
        let rig = try rig()
        let answer = await post(rig, "pray")
        XCTAssertEqual(answer.status, 200)
        XCTAssertEqual((answer.object["result"] as? [String: Any])?["prayers"] as? Int, 1)
        let raised = try self.rig(active: true)
        await assertRefused(raised, "pray", [:], RemoteTrain.Reason.notApplicable)
    }

    func testTheHomeButtonsRefuseWhenHomeDoesNotShowThem() async throws {
        let rig = try rig(active: true)
        await assertRefused(rig, "turn", ["gesture": "flip"], RemoteTrain.Reason.notApplicable)
        await assertRefused(rig, "turn", ["gesture": "roll"], RemoteBuy.Reason.invalid)
        await assertRefused(rig, "keep_waiting", [:], RemoteTrain.Reason.notApplicable)
        rig.store.state.idleHintDismissed = true
        await assertRefused(rig, "hint_dismiss", [:], RemoteTrain.Reason.unchanged)
    }

    func testDismissingTheIdleHintHidesIt() async throws {
        let rig = try rig(active: true)
        rig.store.state.growthMode = .token
        rig.store.state.idleHintDismissed = false
        rig.store.state.lastUsageAt = now.addingTimeInterval(-PokemonBalance.idleTokenHintAfter - 1)
        rig.store.state.tokenModeSince = nil
        XCTAssertTrue(rig.store.showsIdleTokenHint)
        let answer = await post(rig, "hint_dismiss")
        XCTAssertEqual(answer.status, 200)
        XCTAssertFalse(rig.store.showsIdleTokenHint)
        XCTAssertTrue(try onDisk(rig.url).idleHintDismissed)
    }

    func testEveryEggKindIsLocalOnly() throws {
        let kinds = RemoteOpAppliers.eggActions()
        XCTAssertEqual(kinds.count, 11)
        XCTAssertTrue(kinds.allSatisfy { !$0.slack && !$0.destructive })
    }
}
