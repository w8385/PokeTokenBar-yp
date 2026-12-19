import XCTest
@testable import PokeTokenBar

private struct ConsumableLineProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: EvoNode(speciesID: 4, children: []), rarity: .common, names: [4: ["en": "Charmander"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

@MainActor
final class BallConsumableTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    nonisolated(unsafe) private var suites: [String] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    private func makeStore(_ state: CompanionState, url: URL? = nil) throws -> CompanionStore {
        let file: URL
        if let url {
            file = url
        } else {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ball-consumable-\(UUID())")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            paths.append(dir)
            file = dir.appendingPathComponent("state.json")
            try JSONEncoder().encode(state).write(to: file)
        }
        let suite = TestScratch.suiteName("ball-consumable")
        suites.append(suite)
        return CompanionStore(provider: ConsumableLineProvider(), clock: { Date(timeIntervalSince1970: 1_800_000_000) },
                              fileURL: file, rng: SeededRNG(seed: 3), dittoDisguiseRollingEnabled: false,
                              defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
    }

    private func reloaded(_ store: CompanionStore) throws -> CompanionStore {
        store.save()
        return try makeStore(store.state, url: store.fileURL)
    }

    private static func state(_ counts: [BallSkin: Int] = [:]) -> CompanionState {
        var state = BallSkinTests.partyState()
        for (ball, count) in counts { state.inventory[ball.inventoryKey] = count }
        return state
    }

    // MARK: Buying

    func testBuyingTheSameBallTwiceStacksInTheBag() throws {
        let store = try makeStore(Self.state())
        let wallet = store.availableTokens
        XCTAssertTrue(store.buy(.great))
        XCTAssertTrue(store.canBuy(.great))
        XCTAssertTrue(store.buy(.great))
        XCTAssertEqual(store.ballCount(.great), 2)
        XCTAssertEqual(store.availableTokens, wallet - 2 * BallSkin.great.price)
        XCTAssertEqual(store.baggedBalls, [.great])
    }

    // MARK: Spending

    func testWearingABallUsesOneFromTheBag() throws {
        let store = try makeStore(Self.state([.great: 2]))
        XCTAssertTrue(store.setBallSkin(.great, for: "g1"))
        XCTAssertEqual(store.ballCount(.great), 1)
        XCTAssertTrue(store.setBallSkin(.great, for: "egg-a"))
        XCTAssertEqual(store.ballCount(.great), 0)
        XCTAssertNil(store.state.inventory[BallSkin.great.inventoryKey])
        XCTAssertEqual(store.wearerCount(of: .great), 2)
    }

    func testPickingTheBallItAlreadyWearsSpendsNothing() throws {
        let store = try makeStore(Self.state([.great: 2]))
        XCTAssertTrue(store.setBallSkin(.great, for: "g1"))
        XCTAssertFalse(store.setBallSkin(.great, for: "g1"))
        XCTAssertEqual(store.ballCount(.great), 1)
    }

    func testSwitchingSpendsTheNewBallAndDoesNotRefundTheOld() throws {
        let store = try makeStore(Self.state([.great: 1, .quick: 1]))
        XCTAssertTrue(store.setBallSkin(.great, for: "g1"))
        XCTAssertTrue(store.setBallSkin(.quick, for: "g1"))
        XCTAssertEqual(store.ballSkin(of: "g1"), .quick)
        XCTAssertEqual(store.ballCount(.quick), 0)
        XCTAssertEqual(store.ballCount(.great), 0)
        XCTAssertFalse(store.ownedBalls.contains(.great))
    }

    func testTakingTheBallOffRefundsNothing() throws {
        let store = try makeStore(Self.state([.great: 1]))
        XCTAssertTrue(store.setBallSkin(.great, for: "g1"))
        XCTAssertTrue(store.setBallSkin(nil, for: "g1"))
        XCTAssertEqual(store.ballSkin(of: "g1"), .standard)
        XCTAssertEqual(store.ballCount(.great), 0)
        XCTAssertTrue(store.ownedBalls.isEmpty)
    }

    func testABallWithNoneLeftCannotBePicked() throws {
        let store = try makeStore(Self.state([.great: 1]))
        XCTAssertTrue(store.setBallSkin(.great, for: "g1"))
        XCTAssertFalse(store.canPick(.great, for: "g2"))
        XCTAssertFalse(store.setBallSkin(.great, for: "g2"))
        XCTAssertEqual(store.ballSkin(of: "g2"), .standard)
        XCTAssertEqual(store.ballChoices, [.poke, .great])
        XCTAssertTrue(store.canPick(.great, for: "g1"))
        XCTAssertTrue(store.canPick(.poke, for: "g2"))
        XCTAssertFalse(store.setBallSkin(.master, for: "g2"))
    }

    func testAWornBallCanNoLongerBeUndone() throws {
        let store = try makeStore(Self.state())
        XCTAssertTrue(store.buy(.quick))
        let wallet = store.availableTokens
        XCTAssertTrue(store.setBallSkin(.quick, for: "g1"))
        let receipt = try XCTUnwrap(store.purchaseReceipts[BallSkin.quick.inventoryKey])
        XCTAssertFalse(store.undoPurchase(receipt))
        XCTAssertEqual(store.availableTokens, wallet)
        XCTAssertEqual(store.ballSkin(of: "g1"), .quick)
    }

    // MARK: Worn balls are kept

    func testWearingTheLastBallKeepsItThroughSaveReloadAndSanitize() throws {
        let store = try makeStore(Self.state([.great: 1]))
        XCTAssertTrue(store.setBallSkin(.great, for: "g1"))
        let again = try reloaded(store)
        XCTAssertEqual(again.ballSkin(of: "g1"), .great)
        XCTAssertEqual(SaveTransfer.sanitized(again.state).ballSkins, ["g1": "great"])
    }

    func testAnOldSaveKeepsItsWornBallsAndOneSpareOfEach() throws {
        var state = Self.state([.great: 1, .master: 1])
        state.ballSkins = ["g1": "great", "g2": "great", "egg-a": "master", "line": "master"]
        let store = try makeStore(state)
        let again = try reloaded(store)
        XCTAssertEqual(again.state.ballSkins, state.ballSkins)
        XCTAssertEqual(again.ballCount(.great), 1)
        XCTAssertEqual(again.ballCount(.master), 1)
        XCTAssertEqual(again.baggedBalls, [.great, .master])
        XCTAssertTrue(again.setBallSkin(.master, for: "g1"))
        XCTAssertEqual(again.ballCount(.master), 0)
    }

    // MARK: Bag

    func testTheBagListsOnlyBallsWithASpare() throws {
        let store = try makeStore(Self.state([.great: 1, .moon: 1]))
        XCTAssertTrue(store.setBallSkin(.great, for: "g1"))
        XCTAssertEqual(store.baggedBalls(in: nil), [.moon])
        XCTAssertEqual(store.baggedBalls(in: .ball), [.moon])
        XCTAssertEqual(store.ownedBalls, [.great, .moon])
        XCTAssertTrue(store.setBallSkin(.moon, for: "g2"))
        XCTAssertTrue(store.bagIsEmpty)
        XCTAssertFalse(store.bagCategories.contains(.ball))
        XCTAssertEqual(store.ballChoices, [.poke, .great, .moon])
    }

    // MARK: Picker copy

    func testThePickerRowsSayTheCountOrThatTheBallIsNotInTheBag() {
        let l = L(.en)
        XCTAssertEqual(l.ballChoiceTitle(.poke, spare: 1, isWorn: false), "Poké Ball")
        XCTAssertEqual(l.ballChoiceTitle(.great, spare: 2, isWorn: false), "Great Ball ×2")
        XCTAssertEqual(l.ballChoiceTitle(.great, spare: 0, isWorn: true), "Great Ball")
        XCTAssertEqual(l.ballChoiceTitle(.great, spare: 0, isWorn: false), "Great Ball — Not in the Bag · buy in the Shop")
        XCTAssertEqual(L(.ko).ballChoiceTitle(.great, spare: 0, isWorn: false), "슈퍼볼 — 가방에 없어요 · 상점에서 사요")
    }

    func testThePickerSaysPickingSpendsTheBallInEveryLanguage() {
        let spend: [AppLanguage: String] = [
            .ko: "고르면 가방에서 1개를 써요. 쓰던 볼은 돌아오지 않아요.",
            .en: "Picking a ball uses 1 from the Bag. The old ball is not returned.",
            .ja: "選ぶとバッグから1個使います。前のボールは戻りません。",
        ]
        for (language, line) in spend { XCTAssertEqual(L(language).ballSpendNote, line) }
        for strings in [AppLanguage.allCases.map { L($0).ballSpendNote }, AppLanguage.allCases.map { L($0).ballNotInBag },
                        AppLanguage.allCases.map { L($0).ballDescription }] {
            XCTAssertEqual(strings.count, 8)
            XCTAssertEqual(Set(strings).count, strings.count)
            XCTAssertFalse(strings.contains(""))
        }
    }
}
