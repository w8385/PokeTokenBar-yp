import XCTest
@testable import PokeTokenBar

private struct RefundProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

@MainActor
final class ExpShareRefundTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    nonisolated(unsafe) private var suites: [String] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    private static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private static let used = 500_000_000
    private static let spent = 100_000_000
    private static let first = 60_000_000
    private static let both = 180_000_000

    private func currentState() -> CompanionState {
        var state = CompanionState()
        state.installBaselineSet = true
        state.language = .en
        state.claimedTodayTokensByProvider = ["test": 0]
        state.lastDate = "d1"
        state.usedSinceInstall = Self.used
        state.spentTokens = Self.spent
        state.active = MonState(baseID: 4, pathIDs: [4, 5, 6], stageIndex: 1, usedAtStage: 0, rarity: .common,
                                totalForms: 3, profile: PokemonProfile.generate(seed: 4, instanceID: "line"))
        state.dex = ["grad", "other"].enumerated().map { index, id in
            DexEntry(id: id, baseID: 25 + index, finalID: 25 + index, chainOrder: [25 + index], rarity: .common,
                     caughtAt: Date(timeIntervalSince1970: 1_000), profile: PokemonProfile.generate(seed: 11, instanceID: id))
        }
        state.inventory = [ItemKind.rareCandy.rawValue: 3]
        return state
    }

    /// `version` nil is a save from before the party.
    private func oldSave(bag: Int?, attached: [String] = [], version: Int? = 1) throws -> [String: Any] {
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(currentState())) as? [String: Any])
        var inventory = object["inventory"] as? [String: Any] ?? [:]
        inventory[ExpShareRefund.inventoryKey] = bag
        object["inventory"] = inventory
        object["expShareHolders"] = attached
        object["expShareTakenOff"] = ["other"]
        object["expShareRefund"] = nil
        object["partyVersion"] = version
        return object
    }

    private func decode(_ object: [String: Any]) throws -> CompanionState {
        try JSONDecoder().decode(CompanionState.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private func object(_ state: CompanionState) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
    }

    private func oldExport(bag: Int?, attached: [String] = []) throws -> Data {
        let data = try SaveTransfer.encode(state: currentState(), appVersion: "3.50.0", deviceName: "Old Mac", now: Self.now)
        var envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        envelope["state"] = try oldSave(bag: bag, attached: attached)
        return try JSONSerialization.data(withJSONObject: envelope)
    }

    private func makeStore(_ save: [String: Any]) throws -> (store: CompanionStore, url: URL, defaults: UserDefaults) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("exp-share-refund-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        paths.append(dir)
        let url = dir.appendingPathComponent("companion-state.json")
        try JSONSerialization.data(withJSONObject: save).write(to: url)
        let suite = TestScratch.suiteName("exp-share-refund")
        suites.append(suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return (open(url, defaults), url, defaults)
    }

    private func open(_ url: URL, _ defaults: UserDefaults) -> CompanionStore {
        CompanionStore(provider: RefundProvider(), clock: { Self.now }, fileURL: url, rng: SeededRNG(seed: 3),
                       dittoDisguiseRollingEnabled: false, defaults: defaults)
    }

    // MARK: decoding

    func testAnOldSaveGetsThePriceOfEveryCopyBack() throws {
        let cases: [(bag: Int?, attached: [String], refund: Int)] = [
            (nil, [], 0), (0, [], 0),
            (1, [], Self.first), (0, ["grad"], Self.first),
            (2, [], Self.both), (1, ["grad"], Self.both), (0, ["grad", "other"], Self.both),
        ]
        for (bag, attached, refund) in cases {
            let state = try decode(oldSave(bag: bag, attached: attached))
            XCTAssertEqual(state.expShareRefund, refund, "bag \(bag ?? -1), attached \(attached)")
            XCTAssertEqual(state.usedSinceInstall, Self.used)
            XCTAssertEqual(state.spentTokens, Self.spent)
        }
    }

    func testTheItemAndItsHolderRecordsLeaveTheSave() throws {
        let state = try decode(oldSave(bag: 1, attached: ["grad"]))
        XCTAssertEqual(state.inventory, [ItemKind.rareCandy.rawValue: 3])
        XCTAssertEqual(state.partyVersion, CompanionState.currentPartyVersion)
        let saved = try object(state)
        XCTAssertNil(saved["expShareHolders"])
        XCTAssertNil(saved["expShareTakenOff"])
        XCTAssertEqual(saved["expShareRefund"] as? Int, Self.both)
    }

    func testASaveFromBeforeThePartyIsRefundedToo() throws {
        XCTAssertEqual(try decode(oldSave(bag: 1, version: nil)).expShareRefund, Self.first)
        XCTAssertEqual(try decode(oldSave(bag: 0, attached: ["grad", "other"], version: 0)).expShareRefund, Self.both)
    }

    func testMoreCopiesThanTheShopSoldAreRefundedAsTwo() throws {
        XCTAssertEqual(try decode(oldSave(bag: 9, attached: ["grad", "other", "x", "y"])).expShareRefund, Self.both)
        XCTAssertEqual(try decode(oldSave(bag: Int.max, attached: ["grad"])).expShareRefund, Self.both)
        XCTAssertEqual(try decode(oldSave(bag: -3)).expShareRefund, 0)
    }

    func testAMigratedSaveKeepsItsRefundAndIsNotRefundedAgain() throws {
        let migrated = try decode(oldSave(bag: 1, attached: ["grad"]))
        let again = try decode(object(migrated))
        XCTAssertEqual(again.expShareRefund, Self.both)
        XCTAssertEqual(try object(again) as NSDictionary, try object(migrated) as NSDictionary)
    }

    func testACurrentSaveIsLeftAsItIs() throws {
        var state = currentState()
        state.expShareRefund = Self.first
        XCTAssertEqual(try decode(object(state)).expShareRefund, Self.first)
        XCTAssertEqual(try decode(object(currentState())).expShareRefund, 0)
    }

    func testAnImportedRefundIsHeldToWhatTheShopCharged() {
        var state = currentState()
        state.expShareRefund = Int.max
        XCTAssertEqual(SaveTransfer.sanitized(state).expShareRefund, Self.both)
        state.expShareRefund = -5
        XCTAssertEqual(SaveTransfer.sanitized(state).expShareRefund, 0)
        state.expShareRefund = Self.first
        XCTAssertEqual(SaveTransfer.sanitized(state).expShareRefund, Self.first)
    }

    // MARK: the wallet

    func testAnOldSaveOnDiskIsRefundedAtLaunchAndWrittenBackWithoutTheItem() throws {
        let (store, url, defaults) = try makeStore(oldSave(bag: 1, attached: ["grad"]))
        XCTAssertEqual(store.availableTokens, Self.used - Self.spent + Self.both)
        XCTAssertEqual(store.itemCount(.rareCandy), 3)
        store.save()

        let written = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        XCTAssertEqual(written["expShareRefund"] as? Int, Self.both)
        XCTAssertNil((written["inventory"] as? [String: Any])?[ExpShareRefund.inventoryKey])
        XCTAssertNil(written["expShareHolders"])
        XCTAssertEqual(open(url, defaults).availableTokens, Self.used - Self.spent + Self.both)
    }

    func testASaveWithoutAnExpShareKeepsItsWallet() throws {
        let (store, _, _) = try makeStore(oldSave(bag: nil))
        XCTAssertEqual(store.availableTokens, Self.used - Self.spent)
    }

    func testTheRefundSpendsLikeAnyOtherToken() throws {
        var save = try oldSave(bag: 1)
        save["spentTokens"] = Self.used
        let (store, _, _) = try makeStore(save)
        XCTAssertEqual(store.availableTokens, Self.first)
        let price = try XCTUnwrap(store.price(of: .rareCandy))
        XCTAssertTrue(store.buy(.rareCandy))
        XCTAssertEqual(store.availableTokens, Self.first - price)
        XCTAssertEqual(store.state.expShareRefund, Self.first)
    }

    // MARK: import and restore

    func testImportingTheSameOldSaveTwiceLeavesTheSameWallet() throws {
        let (store, _, _) = try makeStore(try object(currentState()))
        XCTAssertEqual(store.availableTokens, Self.used - Self.spent)
        let export = try oldExport(bag: 2)

        try store.applySave(SaveTransfer.decode(export), todayTokensByProvider: [:], todayDate: "d1", hasUsageData: false)
        let wallet = store.availableTokens
        XCTAssertEqual(store.state.expShareRefund, Self.both)
        XCTAssertNil(store.state.inventory[ExpShareRefund.inventoryKey])
        XCTAssertTrue(store.buy(.rareCandy))

        try store.applySave(SaveTransfer.decode(export), todayTokensByProvider: [:], todayDate: "d1", hasUsageData: false)
        XCTAssertEqual(store.availableTokens, wallet)
        XCTAssertEqual(store.state.expShareRefund, Self.both)
    }

    func testRestoringAnOldSnapshotRefundsOnce() throws {
        let (store, _, _) = try makeStore(try object(currentState()))
        let snapshot = try store.createManualSnapshot()
        try oldExport(bag: 1, attached: ["grad"]).write(to: snapshot.fileURL)

        try store.restoreSnapshot(snapshot)
        let wallet = store.availableTokens
        XCTAssertEqual(store.state.expShareRefund, Self.both)

        try store.restoreSnapshot(snapshot)
        XCTAssertEqual(store.availableTokens, wallet)
        XCTAssertEqual(store.state.expShareRefund, Self.both)
    }
}
