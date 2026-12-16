import XCTest
@testable import PokeTokenBar

@MainActor
final class ClickGrowthTests: XCTestCase {
    private final class Clock { var now = Date(timeIntervalSince1970: 1_700_000_000) }

    private let line = EvoLine(
        baseID: 1,
        tree: EvoNode(speciesID: 1, children: [EvoNode(speciesID: 2, children: [EvoNode(speciesID: 3, children: [])])]),
        rarity: .common,
        names: [1: ["en": "P1"], 2: ["en": "P2"], 3: ["en": "P3"]])

    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("click-\(UUID().uuidString).json")
    }

    private func freshEgg(clock: Clock, url: URL? = nil) -> CompanionStore {
        let url = url ?? tempURL()
        let json = "{\"installBaselineSet\":true,\"usedSinceInstall\":0,\"spentTokens\":0,"
            + "\"lastDate\":\"d\",\"active\":null,\"dex\":[],\"collectedFinals\":[],\"eggUsage\":0,\"pendingHatchID\":1}"
        try? json.data(using: .utf8)!.write(to: url)
        return CompanionStore(provider: StubProvider(value: line), clock: { clock.now }, fileURL: url,
                              rng: SeededRNG(seed: 7))
    }

    func testClickGrowsTheEggWithoutTouchingUsageOrWallet() {
        let clock = Clock()
        let store = freshEgg(clock: clock)
        XCTAssertEqual(store.growByClick(), ClickGrowth.tokensPerClick)
        XCTAssertEqual(store.state.eggUsage, ClickGrowth.tokensPerClick)
        XCTAssertEqual(store.state.clickGrowth, ClickGrowth.tokensPerClick)
        XCTAssertEqual(store.state.usedSinceInstall, 0)
    }

    func testClicksKeepCountingPastTheOldDailyLimit() {
        let clock = Clock()
        let store = freshEgg(clock: clock)
        for _ in 0..<250 { store.growByClick() }
        XCTAssertEqual(store.state.clickGrowth, 250 * ClickGrowth.tokensPerClick)
    }

    func testRapidClicksWithNoTimePassingAllCount() {
        let clock = Clock()
        let store = freshEgg(clock: clock)
        for click in 1...10 {
            XCTAssertEqual(store.growByClick(), ClickGrowth.tokensPerClick, "click \(click)")
        }
        XCTAssertEqual(store.state.eggUsage, 10 * ClickGrowth.tokensPerClick)
        XCTAssertEqual(store.state.clickGrowth, 10 * ClickGrowth.tokensPerClick)
    }

    func testOverlappingXPFlashesAddUpAndOnlyTheLastOneHides() {
        var flash = XPFlash()
        let first = flash.show(ClickGrowth.tokensPerClick)
        let second = flash.show(ClickGrowth.tokensPerClick)
        XCTAssertEqual(flash.amount, 2 * ClickGrowth.tokensPerClick)
        flash.hide(first)
        XCTAssertTrue(flash.isShown, "an older flash must not hide a newer one")
        flash.hide(second)
        XCTAssertFalse(flash.isShown)
        _ = flash.show(500)
        XCTAssertEqual(flash.amount, 500, "a flash after the badge hid starts from zero")
    }

    func testSaveWithTheOldDailyCountStillLoadsAndKeepsCounting() throws {
        let clock = Clock()
        let url = tempURL()
        let json = "{\"installBaselineSet\":true,\"usedSinceInstall\":0,\"spentTokens\":0,"
            + "\"lastDate\":\"d\",\"active\":null,\"dex\":[],\"collectedFinals\":[],\"eggUsage\":0,\"pendingHatchID\":1,"
            + "\"clickGrowth\":540000,\"clickDay\":\"2026-11-12\",\"clicksToday\":200}"
        try XCTUnwrap(json.data(using: .utf8)).write(to: url)
        let store = CompanionStore(provider: StubProvider(value: line), clock: { clock.now }, fileURL: url,
                                   rng: SeededRNG(seed: 7))
        XCTAssertEqual(store.state.clickGrowth, 540_000)
        XCTAssertEqual(store.growByClick(), ClickGrowth.tokensPerClick)
        store.flushPendingSave()

        let reloaded = CompanionStore(provider: StubProvider(value: line), clock: { clock.now }, fileURL: url,
                                      rng: SeededRNG(seed: 7))
        XCTAssertEqual(reloaded.state.clickGrowth, 540_000 + ClickGrowth.tokensPerClick)
    }

    func testImportCarriesClickGrowth() {
        var imported = CompanionState()
        imported.clickGrowth = 5_000_000
        let rebased = SaveTransfer.rebasedForThisDevice(imported, current: CompanionState(), todayTokensByProvider: [:],
                                                        todayDate: "2026-11-12", hasUsageData: false)
        XCTAssertEqual(rebased.clickGrowth, 5_000_000)
    }

    func testSanitizeClampsClickGrowth() {
        var state = CompanionState()
        state.clickGrowth = -5
        XCTAssertEqual(SaveTransfer.sanitized(state).clickGrowth, 0)
    }

    // MARK: Coalesced click saves

    private func onDisk(_ url: URL) throws -> CompanionState {
        try JSONDecoder().decode(CompanionState.self, from: Data(contentsOf: url))
    }

    /// The state as sorted JSON with each store's random UUIDs numbered in order of appearance.
    private func canonical(_ state: CompanionState) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        var json = String(decoding: try encoder.encode(state), as: UTF8.self)
        let uuid = /[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}/
        var numbers: [Substring: Int] = [:]
        for match in json.matches(of: uuid) where numbers[match.output] == nil {
            numbers[match.output] = numbers.count
        }
        json.replace(uuid) { "uuid-\(numbers[$0.output]!)" }
        return json
    }

    /// A raised graduate at its final form: a click neither hatches nor evolves anything.
    private var raisedState: CompanionState {
        var state = CompanionState()
        state.installBaselineSet = true
        state.dex = [DexEntry(id: "r", baseID: 1, finalID: 3, chainOrder: [1, 2, 3], rarity: .common,
                              caughtAt: Date(timeIntervalSince1970: 1_700_000_000),
                              profile: PokemonProfile.generate(seed: 3, instanceID: "r"))]
        state.raisedEntryID = "r"
        state.pendingHatchID = 1
        return state
    }

    private func pair(_ state: CompanionState? = nil, prepare: (CompanionStore) async -> Void = { _ in }) async throws
        -> [(store: CompanionStore, url: URL)] {
        var stores: [(CompanionStore, URL)] = []
        for _ in 0..<2 {
            let url = tempURL()
            if let state { try JSONEncoder().encode(state).write(to: url) }
            let store = state == nil ? freshEgg(clock: Clock(), url: url)
                : CompanionStore(provider: StubProvider(value: line), clock: { Clock().now }, fileURL: url,
                                 rng: SeededRNG(seed: 7))
            await prepare(store)
            stores.append((store, url))
        }
        return stores
    }

    private func assertBurstThenFlushMatchesASavePerClick(_ stores: [(store: CompanionStore, url: URL)], clicks: Int,
                                                          file: StaticString = #filePath, line: UInt = #line) throws {
        let (perClick, burst) = (stores[0], stores[1])
        for _ in 0..<clicks {
            perClick.store.growByClick()
            perClick.store.save()
        }
        for _ in 0..<clicks { burst.store.growByClick() }
        burst.store.flushPendingSave()
        XCTAssertEqual(try canonical(onDisk(burst.url)), try canonical(onDisk(perClick.url)), file: file, line: line)
        XCTAssertEqual(try onDisk(burst.url), burst.store.state, file: file, line: line)
    }

    func testEggBurstThenFlushSavesTheSameStateAsASavePerClick() async throws {
        try assertBurstThenFlushMatchesASavePerClick(try await pair(), clicks: 25)
    }

    func testActiveBurstAcrossAnEvolutionSavesTheSameStateAsASavePerClick() async throws {
        let stores = try await pair { await $0.hatch(baseID: 1) }
        let clicks = stores[0].store.tokensToNext / ClickGrowth.tokensPerClick + 3
        try assertBurstThenFlushMatchesASavePerClick(stores, clicks: clicks)
        XCTAssertEqual(stores[1].store.currentSpeciesID, 2)
    }

    func testRaisedBurstThenFlushSavesTheSameStateAsASavePerClick() async throws {
        let stores = try await pair(raisedState)
        XCTAssertNotNil(stores[0].store.state.raisedEntry)
        try assertBurstThenFlushMatchesASavePerClick(stores, clicks: 25)
    }

    func testABurstOfClicksWritesOnceAfterTheDelay() async throws {
        let stores = try await pair(raisedState)
        let store = try XCTUnwrap(stores.first)
        var writes = 0
        store.store.didWriteSave = { writes += 1 }
        store.store.clickSaveDelay = .zero
        for _ in 0..<10 { store.store.growByClick() }
        XCTAssertEqual(writes, 0, "clicks change the state at once and leave the write for later")
        try await waitUntil("the click save") { writes > 0 }
        XCTAssertEqual(writes, 1)
        XCTAssertEqual(try onDisk(store.url).clickGrowth, 10 * ClickGrowth.tokensPerClick)
    }

    func testTheClickThatEvolvesIsWrittenAtOnce() async throws {
        let url = tempURL()
        let store = freshEgg(clock: Clock(), url: url)
        await store.hatch(baseID: 1)
        var clicks = 0
        while store.currentSpeciesID == 1, clicks < 5_000 {
            clicks += 1
            store.growByClick()
        }
        XCTAssertEqual(store.currentSpeciesID, 2)
        XCTAssertEqual(try onDisk(url).active?.currentID, 2)
    }

    func testClickingAloneGraduatesACommonLine() async {
        let clock = Clock()
        let store = freshEgg(clock: clock)
        var clicks = 0
        while store.state.dex.isEmpty, clicks < 5_000 {
            clicks += 1
            store.growByClick()
            if store.state.active == nil, store.state.eggUsage >= store.eggHatchThreshold {
                await store.hatchIfNeeded()
            }
        }
        XCTAssertLessThan(clicks, 5_000)
        XCTAssertEqual(store.state.dex.first?.finalID, 3)
    }
}
