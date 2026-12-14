import XCTest
@testable import PokeTokenBar

private struct BallLineProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: EvoNode(speciesID: 4, children: [
            EvoNode(speciesID: 5, children: [EvoNode(speciesID: 6, children: [])])]),
                rarity: .common,
                names: [4: ["en": "Charmander"], 5: ["en": "Charmeleon"], 6: ["en": "Charizard"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

@MainActor
final class BallSkinTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    nonisolated(unsafe) private var suites: [String] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    private static let lineID = "line"

    private static func graduate(_ id: String, species: Int) -> DexEntry {
        DexEntry(id: id, baseID: species, finalID: species, chainOrder: [species], rarity: .common,
                 caughtAt: Date(timeIntervalSince1970: 1_000), isShiny: false, nature: .adamant,
                 profile: PokemonProfile.generate(seed: UInt64(species), instanceID: id),
                 names: [species: ["en": "Mon \(species)"]])
    }

    static func partyState(owned balls: [BallSkin] = [], tokens: Int = 90_000_000_000) -> CompanionState {
        var state = CompanionState()
        state.installBaselineSet = true
        state.language = .en
        state.claimedTodayTokensByProvider = ["test": 0]
        state.lastDate = "d1"
        state.usedSinceInstall = tokens
        state.active = MonState(baseID: 4, pathIDs: [4, 5, 6], stageIndex: 1, usedAtStage: 50, rarity: .common,
                                totalForms: 3, profile: PokemonProfile.generate(seed: 4, instanceID: lineID))
        state.dex = [graduate("g1", species: 25), graduate("g2", species: 133)]
        state.storedEggs = ["egg-a": StoredEgg(usage: 300)]
        state.party = [lineID, "g1", "g2", "egg-a"]
        for ball in balls { state.inventory[ball.inventoryKey] = 1 }
        return state
    }

    private func makeStore(_ state: CompanionState, url: URL? = nil) throws -> CompanionStore {
        let file: URL
        if let url {
            file = url
        } else {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ball-skins-\(UUID())")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            paths.append(dir)
            file = dir.appendingPathComponent("state.json")
            try JSONEncoder().encode(state).write(to: file)
        }
        let suite = "ball-skins-\(UUID())"
        suites.append(suite)
        return CompanionStore(provider: BallLineProvider(), clock: { Date(timeIntervalSince1970: 1_800_000_000) },
                              fileURL: file, rng: SeededRNG(seed: 3), dittoDisguiseRollingEnabled: false,
                              defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
    }

    private func reloaded(_ store: CompanionStore) throws -> CompanionStore {
        store.save()
        return try makeStore(store.state, url: store.fileURL)
    }

    // MARK: Catalog

    func testEveryBallHasAnInventoryKeyThatMapsBack() {
        XCTAssertEqual(BallSkin.allCases.count, 27)
        for ball in BallSkin.allCases {
            XCTAssertEqual(BallSkin(inventoryKey: ball.inventoryKey), ball)
            XCTAssertTrue(ball.slug.hasSuffix("-ball"))
        }
        XCTAssertNil(BallSkin(inventoryKey: "rareCandy"))
        XCTAssertNil(BallSkin(inventoryKey: "ball.nothing"))
        XCTAssertNil(BallSkin(inventoryKey: "poke"))
    }

    func testPricesFollowTheTable() {
        XCTAssertEqual(BallSkin.great.price, PokemonBalance.Price.ballBasic)
        XCTAssertEqual(BallSkin.dusk.price, PokemonBalance.Price.ballSpecial)
        XCTAssertEqual(BallSkin.cherish.price, PokemonBalance.Price.ballRare)
        XCTAssertEqual(BallSkin.master.price, PokemonBalance.Price.ballMaster)
        XCTAssertEqual(ShopEntry.ball(.master).price, BallSkin.master.price)
        XCTAssertEqual(ShopEntry.ball(.master).category, .ball)
    }

    // MARK: Buying

    func testABallIsBoughtOnceAndWearingItNeverUsesItUp() throws {
        let store = try makeStore(Self.partyState())
        let wallet = store.availableTokens
        XCTAssertTrue(store.canBuy(.great))
        XCTAssertTrue(store.buy(.great))
        XCTAssertEqual(store.availableTokens, wallet - BallSkin.great.price)
        XCTAssertFalse(store.canBuy(.great))
        XCTAssertFalse(store.buy(.great))
        XCTAssertEqual(store.availableTokens, wallet - BallSkin.great.price)

        for id in [Self.lineID, "g1", "g2", "egg-a"] { XCTAssertTrue(store.setBallSkin(.great, for: id)) }
        XCTAssertEqual(store.state.inventory[BallSkin.great.inventoryKey], 1)
        XCTAssertEqual(store.wearerCount(of: .great), 4)
        XCTAssertTrue(store.sendToBox("g2"))
        XCTAssertEqual(store.wearerCount(of: .great), 4)
        XCTAssertEqual(store.wearerCount(of: .poke), 0)
        XCTAssertEqual(store.ownedBalls, [.great])
    }

    func testABallNeedsTheTokens() throws {
        let store = try makeStore(Self.partyState(tokens: BallSkin.master.price - 1))
        XCTAssertFalse(store.canBuy(.master))
        XCTAssertFalse(store.buy(.master))
        XCTAssertTrue(store.canBuy(.great))
    }

    // MARK: Wearing

    func testOnlyAnOwnedBallCanBeWorn() throws {
        let store = try makeStore(Self.partyState(owned: [.great]))
        XCTAssertFalse(store.setBallSkin(.master, for: "g1"))
        XCTAssertEqual(store.ballSkin(of: "g1"), .standard)
        XCTAssertTrue(store.setBallSkin(.great, for: "g1"))
        XCTAssertEqual(store.ballSkin(of: "g1"), .great)
    }

    func testOnlyOwnedPokemonAndEggsCanWearABall() throws {
        var state = Self.partyState(owned: [.great])
        state.dex.append({ var gone = Self.graduate("gone", species: 1); gone.releasedAt = Date(); return gone }())
        let store = try makeStore(state)
        XCTAssertFalse(store.setBallSkin(.great, for: "nobody"))
        XCTAssertFalse(store.setBallSkin(.great, for: "gone"))
        XCTAssertTrue(store.setBallSkin(.great, for: "egg-a"))
        XCTAssertTrue(store.setBallSkin(.great, for: Self.lineID))
        XCTAssertEqual(store.state.ballSkins, ["egg-a": "great", Self.lineID: "great"])
    }

    func testTakingTheBallOffGoesBackToTheDefault() throws {
        let store = try makeStore(Self.partyState(owned: [.great]))
        XCTAssertFalse(store.setBallSkin(nil, for: "g1"))
        XCTAssertTrue(store.setBallSkin(.great, for: "g1"))
        XCTAssertFalse(store.setBallSkin(.great, for: "g1"))
        XCTAssertTrue(store.setBallSkin(nil, for: "g1"))
        XCTAssertEqual(store.ballSkin(of: "g1"), .standard)
        XCTAssertTrue(store.state.ballSkins.isEmpty)
        XCTAssertEqual(store.state.inventory[BallSkin.great.inventoryKey], 1)
    }

    func testTheSkinFollowsReorderAndABoxRoundTrip() throws {
        let store = try makeStore(Self.partyState(owned: [.dusk]))
        XCTAssertTrue(store.setBallSkin(.dusk, for: "g2"))
        XCTAssertTrue(store.movePartyMember("g2", by: -1))
        XCTAssertEqual(store.state.party, [Self.lineID, "g2", "g1", "egg-a"])
        XCTAssertTrue(store.sendToBox("g2"))
        XCTAssertFalse(store.state.party.contains("g2"))
        XCTAssertEqual(store.ballSkin(of: "g2"), .dusk)
        XCTAssertTrue(store.addToParty(entryID: "g2"))
        XCTAssertEqual(try reloaded(store).ballSkin(of: "g2"), .dusk)
        XCTAssertEqual(store.ballSkin(of: "g1"), .standard)
    }

    func testTheEggsBallStaysThroughHatchAndGraduation() async throws {
        var state = Self.partyState(owned: [.love])
        state.party = [Self.lineID, "g1"]
        state.storedEggs = [:]
        let store = try makeStore(state)
        XCTAssertTrue(store.buyEgg(nil))
        let egg = try XCTUnwrap(store.state.eggID)
        XCTAssertTrue(store.setBallSkin(.love, for: egg))
        await store.hatch(baseID: 4)
        XCTAssertEqual(store.state.active?.profile?.instanceID, egg)
        XCTAssertEqual(store.ballSkin(of: egg), .love)
        XCTAssertEqual(store.graduate(), egg)
        store.save()
        XCTAssertEqual(store.ballSkin(of: egg), .love)
        XCTAssertEqual(try reloaded(store).ballSkin(of: egg), .love)
    }

    // MARK: Orphans

    func testASkinLeavesWithItsPokemonOnSave() throws {
        let store = try makeStore(Self.partyState(owned: [.great]))
        XCTAssertTrue(store.setBallSkin(.great, for: "g1"))
        XCTAssertTrue(store.setBallSkin(.great, for: "g2"))
        XCTAssertTrue(store.sendToBox("g2"))
        store.state.dex.removeAll { $0.id == "g2" }
        store.save()
        XCTAssertEqual(store.state.ballSkins, ["g1": "great"])
    }

    func testASkinLeavesWithItsEggOnSave() throws {
        let store = try makeStore(Self.partyState(owned: [.great]))
        XCTAssertTrue(store.setBallSkin(.great, for: "egg-a"))
        store.save()
        XCTAssertEqual(store.state.ballSkins, ["egg-a": "great"])
        store.state.storedEggs = [:]
        store.save()
        XCTAssertTrue(store.state.ballSkins.isEmpty)
    }

    func testUndoingTheBallPurchaseTakesItOffEveryone() throws {
        let store = try makeStore(Self.partyState())
        XCTAssertTrue(store.buy(.quick))
        XCTAssertTrue(store.setBallSkin(.quick, for: "g1"))
        XCTAssertTrue(store.setBallSkin(.quick, for: Self.lineID))
        let receipt = try XCTUnwrap(store.purchaseReceipts[BallSkin.quick.inventoryKey])
        XCTAssertTrue(store.undoPurchase(receipt))
        XCTAssertTrue(store.state.ballSkins.isEmpty)
        XCTAssertEqual(store.ballSkin(of: "g1"), .standard)
    }

    func testLoadingDropsSkinsWithoutAHolderOrABall() throws {
        var state = Self.partyState(owned: [.great])
        state.ballSkins = ["g1": "great", "gone": "great", "g2": "master", "egg-a": "great", "line": "nothing"]
        let store = try makeStore(state)
        XCTAssertEqual(store.state.ballSkins, ["g1": "great", "egg-a": "great"])
    }

    func testSanitizingKeepsWornOwnedBallsAndDropsTheRest() {
        var state = Self.partyState(owned: [.great, .net])
        state.ballSkins = ["g1": "great", Self.lineID: "net", "gone": "great", "g2": "master"]
        XCTAssertEqual(SaveTransfer.sanitized(state).ballSkins, ["g1": "great", Self.lineID: "net"])
    }

    // MARK: Save

    func testSkinsRoundTripThroughTheSaveFile() throws {
        let store = try makeStore(Self.partyState(owned: [.great, .master]))
        XCTAssertTrue(store.setBallSkin(.master, for: Self.lineID))
        XCTAssertTrue(store.setBallSkin(.great, for: "egg-a"))
        let again = try reloaded(store)
        XCTAssertEqual(again.ballSkin(of: Self.lineID), .master)
        XCTAssertEqual(again.ballSkin(of: "egg-a"), .great)
        XCTAssertEqual(again.ownedBalls, [.great, .master])
    }

    func testAnOldSaveWithoutSkinsOpensUnchanged() throws {
        let state = Self.partyState()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        XCTAssertNotNil(object.removeValue(forKey: "ballSkins"))
        let old = try JSONDecoder().decode(CompanionState.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertTrue(old.ballSkins.isEmpty)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        XCTAssertEqual(try encoder.encode(old), try encoder.encode(state))
    }

    func testImportKeepsTheSkins() throws {
        let source = try makeStore(Self.partyState(owned: [.ultra]))
        XCTAssertTrue(source.setBallSkin(.ultra, for: "g1"))
        let export = try source.exportedSaveData(appVersion: "3.50.0", deviceName: "test")

        let target = try makeStore(CompanionState())
        try target.applySave(SaveTransfer.decode(export), todayTokensByProvider: [:], todayDate: "d1",
                             hasUsageData: false)
        XCTAssertEqual(target.ballSkin(of: "g1"), .ultra)
        XCTAssertTrue(target.state.ownsBall(.ultra))
    }

    func testSnapshotRestoreKeepsTheSkins() throws {
        let store = try makeStore(Self.partyState(owned: [.ultra]))
        XCTAssertTrue(store.setBallSkin(.ultra, for: "g1"))
        let snapshot = try store.createManualSnapshot()
        XCTAssertTrue(store.setBallSkin(nil, for: "g1"))
        try store.restoreSnapshot(snapshot)
        XCTAssertEqual(store.ballSkin(of: "g1"), .ultra)
    }

    // MARK: Shop and Bag

    func testBallsHaveTheirOwnShopTabAndStayOutOfTheAllList() throws {
        let store = try makeStore(Self.partyState())
        XCTAssertEqual(store.shopEntries(in: .ball), BallSkin.forSale.map(ShopEntry.ball))
        XCTAssertTrue(store.shopCategories.contains(.ball))
        XCTAssertFalse(store.shopEntries.contains { $0.category == .ball })
    }

    func testTheBagShowsBallsOnlyOnceOneIsOwned() throws {
        let empty = try makeStore(Self.partyState())
        XCTAssertFalse(empty.bagCategories.contains(.ball))
        XCTAssertTrue(empty.ownedBalls(in: nil).isEmpty)
        XCTAssertTrue(empty.bagIsEmpty)

        let store = try makeStore(Self.partyState(owned: [.moon, .great]))
        XCTAssertFalse(store.bagIsEmpty)
        XCTAssertTrue(store.bagCategories.contains(.ball))
        XCTAssertEqual(store.ownedBalls(in: nil), [.great, .moon])
        XCTAssertEqual(store.ownedBalls(in: .ball), [.great, .moon])
        XCTAssertTrue(store.ownedBalls(in: .growth).isEmpty)
    }

    func testSearchFindsBallsByNameInAnyLanguage() throws {
        let store = try makeStore(Self.partyState())
        XCTAssertEqual(store.shopSearch("master ball").balls, [.ball(.master)])
        XCTAssertEqual(store.shopSearch("마스터볼").balls, [.ball(.master)])
        XCTAssertFalse(store.shopSearch("master ball").isEmpty)
        XCTAssertTrue(store.shopSearch("leftovers").balls.isEmpty)
    }

    func testTheBallsStayOutOfTheBotsShopAndBag() throws {
        let store = try makeStore(Self.partyState(owned: [.great]))
        XCTAssertFalse(store.remoteBag.contains { BallSkin(inventoryKey: $0.key) != nil })
        XCTAssertFalse(store.remoteShop.contains { BallSkin(inventoryKey: $0.key) != nil })
    }

    func testEveryBallHasANameInEveryLanguage() {
        for language in AppLanguage.allCases {
            let l = L(language)
            let names = BallSkin.allCases.map(l.ballName)
            XCTAssertEqual(Set(names).count, names.count, "\(language)")
            XCTAssertFalse(names.contains(""), "\(language)")
            XCTAssertEqual(l.categoryName(.ball), l.ballCategory)
        }
    }
}
