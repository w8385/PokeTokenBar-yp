import XCTest
@testable import PokeTokenBar

private func levelUp(_ id: Int, _ children: [EvoNode] = []) -> EvoNode {
    EvoNode(speciesID: id, children: children, methods: [EvoMethod(trigger: "level-up")])
}

private struct SaveSkipProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: levelUp(4, [levelUp(5, [levelUp(6)])]), rarity: .common,
                names: [4: ["en": "Charmander"], 5: ["en": "Charmeleon"], 6: ["en": "Charizard"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

@MainActor
final class SaveSkipTests: XCTestCase {
    nonisolated(unsafe) private var dirs: [URL] = []
    nonisolated(unsafe) private var suites: [String] = []
    override func tearDown() {
        for dir in dirs { try? FileManager.default.removeItem(at: dir) }
        for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    nonisolated(unsafe) private var now = Date(timeIntervalSince1970: 1_800_000_000)
    private static let lineID = "line"
    private static let pikachuID = "pika"
    private static let sliggooID = "sliggoo"

    private func baseState(usedAtStage: Int = 0) -> CompanionState {
        var state = CompanionState()
        state.installBaselineSet = true
        state.language = .en
        state.claimedTodayTokensByProvider = ["test": 0]
        state.lastDate = "d1"
        state.tokenModeSince = Date(timeIntervalSince1970: 1_000)
        state.active = MonState(baseID: 4, pathIDs: [4], plannedPathIDs: [4, 5, 6], stageIndex: 0,
                                usedAtStage: usedAtStage, rarity: .common, totalForms: 3,
                                profile: PokemonProfile.generate(seed: 4, instanceID: Self.lineID))
        state.dex = [
            DexEntry(id: Self.pikachuID, baseID: 25, finalID: 25, chainOrder: [25], rarity: .common,
                     caughtAt: Date(timeIntervalSince1970: 1_000),
                     profile: PokemonProfile.generate(seed: 11, instanceID: Self.pikachuID),
                     names: [25: ["en": "Pikachu"]]),
            DexEntry(id: Self.sliggooID, baseID: 704, finalID: 705, chainOrder: [704, 705], rarity: .common,
                     caughtAt: Date(timeIntervalSince1970: 2_000),
                     profile: PokemonProfile.generate(seed: 12, instanceID: Self.sliggooID),
                     names: [704: ["en": "Goomy"], 705: ["en": "Sliggoo"]]),
        ]
        state.collectedFinals = ["25:25", "704:705"]
        state.party = [Self.lineID, Self.pikachuID]
        return state
    }

    private func makeStore(_ state: CompanionState) throws -> (CompanionStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("save-skip-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        dirs.append(dir)
        let url = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: url)
        let suite = "save-skip-\(UUID())"
        suites.append(suite)
        let store = CompanionStore(provider: SaveSkipProvider(), clock: { self.now }, fileURL: url,
                                   rng: SeededRNG(seed: 3), dittoDisguiseRollingEnabled: false,
                                   defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
        return (store, url)
    }

    /// A store whose state has been written once, with a write counter attached.
    private func settledStore(_ state: CompanionState? = nil) throws -> (CompanionStore, URL, () -> Int) {
        let (store, url) = try makeStore(state ?? baseState())
        refresh(store, ["test": 0])
        var writes = 0
        store.didWriteSave = { writes += 1 }
        return (store, url, { writes })
    }

    private func refresh(_ store: CompanionStore, _ tokens: [String: Int], date: String = "d1") {
        now += 120
        store.update(todayTokensByProvider: tokens, todayDate: date, monthTotal: 0, burnTier: .normal,
                     limitWarning: false, hasUsageData: true, timeSinceLastUsage: 1)
    }

    private func onDisk(_ url: URL) throws -> CompanionState {
        try JSONDecoder().decode(CompanionState.self, from: Data(contentsOf: url))
    }

    private func growth(_ state: CompanionState, _ id: String) throws -> Int {
        try XCTUnwrap(state.dex.first { $0.id == id }?.profile?.growthTokens)
    }

    // MARK: no change

    func testAHundredUnchangedRefreshesWriteNothing() throws {
        let (store, url, writes) = try settledStore()
        let before = try Data(contentsOf: url)
        for _ in 0..<100 { refresh(store, ["test": 0]) }
        XCTAssertEqual(writes(), 0)
        XCTAssertEqual(try Data(contentsOf: url), before)
    }

    func testOneRealRefreshThenThreeRepeatsWritesOnce() throws {
        let (store, _, writes) = try settledStore()
        refresh(store, ["test": 5_000])
        let afterGrowth = writes()
        XCTAssertGreaterThanOrEqual(afterGrowth, 1)
        for _ in 0..<3 { refresh(store, ["test": 5_000]) }
        XCTAssertEqual(writes(), afterGrowth, "the repeats change nothing")
    }

    // MARK: every change is still written

    func testTheFirstRefreshAfterLaunchWritesWhatLaunchChanged() throws {
        var state = baseState()
        state.tokenModeSince = nil
        let (store, url) = try makeStore(state)
        XCTAssertNil(try onDisk(url).tokenModeSince)
        var writes = 0
        store.didWriteSave = { writes += 1 }
        refresh(store, ["test": 0])
        XCTAssertEqual(writes, 1)
        XCTAssertEqual(try onDisk(url).tokenModeSince, store.state.tokenModeSince)
    }

    func testUsageGrowsThePartyOnDisk() throws {
        let (store, url, writes) = try settledStore()
        let before = try growth(store.state, Self.pikachuID)
        refresh(store, ["test": 5_000])
        XCTAssertGreaterThanOrEqual(writes(), 1)
        XCTAssertEqual(try growth(onDisk(url), Self.pikachuID), before + 5_000)
        XCTAssertEqual(try onDisk(url).usedSinceInstall, store.state.usedSinceInstall)
    }

    func testLedgerChangesWithoutNewTokensAreWritten() throws {
        let (store, url, writes) = try settledStore()

        refresh(store, ["test": 0, "other": 7])
        XCTAssertEqual(writes(), 1, "a new provider is seeded")
        XCTAssertEqual(try onDisk(url).claimedTodayTokensByProvider, ["test": 0, "other": 7])

        refresh(store, ["test": 0, "other": 3])
        XCTAssertEqual(writes(), 2, "a provider that went down is rebased")
        XCTAssertEqual(try onDisk(url).claimedTodayTokensByProvider?["other"], 3)

        refresh(store, ["test": 0, "other": 0], date: "d2")
        XCTAssertEqual(writes(), 3, "a new day with no usage yet moves the date")
        XCTAssertEqual(try onDisk(url).lastDate, "d2")
    }

    func testAChangeMadeWithoutASaveIsWrittenByTheNextRefresh() throws {
        let (store, url, writes) = try settledStore()
        store.state.inventory["rare-candy"] = 3
        refresh(store, ["test": 0])
        XCTAssertEqual(writes(), 1)
        XCTAssertEqual(try onDisk(url).inventory["rare-candy"], 3)
    }

    func testAFailedWriteIsRetriedByTheNextRefresh() throws {
        let (store, url, writes) = try settledStore()
        let dir = url.deletingLastPathComponent()
        try FileManager.default.removeItem(at: dir)
        refresh(store, ["test": 5_000])
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let attempts = writes()
        refresh(store, ["test": 5_000])
        XCTAssertEqual(writes(), attempts + 1)
        XCTAssertEqual(try onDisk(url).usedSinceInstall, store.state.usedSinceInstall)
    }

    func testAnEvolutionIsWritten() async throws {
        var state = baseState()
        let threshold = try XCTUnwrap(state.active?.phaseThreshold)
        state.active?.usedAtStage = threshold - 1_000
        let (store, url, _) = try settledStore(state)
        try await waitUntil("the line to load") { store.currentLine != nil }
        refresh(store, ["test": 5_000])
        XCTAssertEqual(store.state.active?.stageIndex, 1)
        XCTAssertEqual(try onDisk(url).active?.stageIndex, 1)
    }

    func testCandyIsWrittenAndNoCandyWritesNothing() async throws {
        var state = baseState()
        state.inventory[ItemKind.rareCandy.rawValue] = 2
        let (store, url, writes) = try settledStore(state)
        try await waitUntil("the line to load") { store.currentLine != nil }
        let loaded = writes()
        XCTAssertNotEqual(store.useRareCandy(), .unavailable)
        XCTAssertEqual(writes(), loaded + 1)
        XCTAssertEqual(try onDisk(url).inventory[ItemKind.rareCandy.rawValue], 1)
        XCTAssertEqual(try onDisk(url).active?.usedAtStage, store.state.active?.usedAtStage)
        refresh(store, ["test": 0])
        XCTAssertEqual(writes(), loaded + 1)

        store.state.inventory[ItemKind.rareCandy.rawValue] = 0
        refresh(store, ["test": 0])
        let settled = writes()
        XCTAssertEqual(store.useRareCandy(), .unavailable)
        refresh(store, ["test": 0])
        XCTAssertEqual(writes(), settled)
    }

    func testPettingIsWritten() async throws {
        let (store, url, writes) = try settledStore()
        store.clickSaveDelay = .zero
        store.growByClick()
        try await waitUntil("the click save") { writes() >= 1 }
        XCTAssertEqual(try onDisk(url).clickGrowth, store.state.clickGrowth)
        let settled = writes()
        refresh(store, ["test": 0])
        XCTAssertEqual(writes(), settled)
    }

    func testPartyEditsAreWritten() throws {
        let (store, url, writes) = try settledStore()
        XCTAssertTrue(store.addToParty(entryID: Self.sliggooID))
        XCTAssertEqual(writes(), 1)
        XCTAssertEqual(try onDisk(url).party, [Self.lineID, Self.pikachuID, Self.sliggooID])
        XCTAssertTrue(store.movePartyMember(Self.sliggooID, by: -1))
        XCTAssertEqual(try onDisk(url).party, [Self.lineID, Self.sliggooID, Self.pikachuID])
        XCTAssertTrue(store.sendToBox(Self.pikachuID))
        XCTAssertEqual(try onDisk(url).party, [Self.lineID, Self.sliggooID])
        let settled = writes()
        refresh(store, ["test": 0])
        XCTAssertEqual(writes(), settled)
    }

    func testTimeModeCreditHeldByTheThrottleIsWrittenByTheNextRefresh() throws {
        let (store, url, writes) = try settledStore()
        store.setGrowthMode(.time)
        XCTAssertEqual(try onDisk(url).growthMode, .time)
        var uptime: TimeInterval = 1_000
        store.creditActiveTime(uptime: uptime, idle: 1, present: true)
        uptime += 1
        store.creditActiveTime(uptime: uptime, idle: 1, present: true)
        uptime += 1
        store.creditActiveTime(uptime: uptime, idle: 1, present: true)
        XCTAssertLessThan(try onDisk(url).timeCredit, store.state.timeCredit, "held by the throttle")
        let held = writes()
        refresh(store, ["test": 0])
        XCTAssertEqual(writes(), held + 1)
        XCTAssertEqual(try onDisk(url).timeCredit, store.state.timeCredit)
        refresh(store, ["test": 0])
        XCTAssertEqual(writes(), held + 1)
    }

    func testRemoteOpsAreWritten() throws {
        let (store, url, writes) = try settledStore()
        store.applyRemoteOps([RemoteOp(id: 1, kind: "test_count", payload: Data())],
                             appliers: ["test_count": { _, _ in nil }])
        XCTAssertEqual(writes(), 1)
        XCTAssertEqual(try onDisk(url).remoteOpsLastID, 1)
        refresh(store, ["test": 0])
        XCTAssertEqual(writes(), 1)
    }

    func testAnImportIsWrittenAndThenSettles() throws {
        let (store, url, writes) = try settledStore()
        var imported = baseState()
        imported.dex.removeLast()
        imported.inventory["poke-ball"] = 9
        let envelope = SaveEnvelope(format: SaveEnvelope.formatID, schema: SaveEnvelope.schemaVersion,
                                    appVersion: "3.52.0", exportedAt: now, sourceDevice: "Mac", state: imported)
        try store.applySave(envelope, todayTokensByProvider: ["test": 0], todayDate: "d1", hasUsageData: true)
        XCTAssertGreaterThanOrEqual(writes(), 1)
        XCTAssertEqual(try onDisk(url).inventory["poke-ball"], 9)
        XCTAssertEqual(try onDisk(url).dex.count, 1)
        refresh(store, ["test": 0])
        let settled = writes()
        refresh(store, ["test": 0])
        XCTAssertEqual(writes(), settled)
    }
}

/// Opt-in timings on a copy of a real save: PTB_AUDIT_SAVE=<copy> swift test -c release -Xswiftc -enable-testing
/// --filter SavePathPerfTests
@MainActor
final class SavePathPerfTests: XCTestCase {
    private func ms(_ seconds: Double) -> String { String(format: "%.2fms", seconds * 1000) }

    private func time(_ n: Int, _ body: () -> Void) -> Double {
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<n { body() }
        return (CFAbsoluteTimeGetCurrent() - start) / Double(n)
    }

    private struct Offline: PokeProviding {
        func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
        func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
        func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    }

    nonisolated(unsafe) private var now = Date()

    private func makeStore(from source: URL) throws -> CompanionStore {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("save-perf-\(UUID()).json")
        try FileManager.default.copyItem(at: source, to: scratch)
        addTeardownBlock { try? FileManager.default.removeItem(at: scratch) }
        return CompanionStore(provider: Offline(), clock: { self.now }, fileURL: scratch,
                              defaults: try XCTUnwrap(UserDefaults(suiteName: "save-perf-\(UUID())")))
    }

    func testSavePathTimings() throws {
        guard let path = ProcessInfo.processInfo.environment["PTB_AUDIT_SAVE"] else { throw XCTSkip("no save") }
        let source = URL(fileURLWithPath: path)
        for partySize in [6, 1] {
            let s = try makeStore(from: source)
            s.state.party = Array(s.state.party.prefix(partySize))
            s.save()
            let save = time(20) { s.save() }
            let dexSkip = time(50) { s.checkDexCompletions() }
            let dexMiss = time(20) { s.lastDexProgressInput = nil; s.checkDexCompletions() }
            let compare = time(200) { _ = s.state == s.lastWrittenState }
            let unshared = try JSONDecoder().decode(CompanionState.self, from: JSONEncoder().encode(s.state))
            XCTAssertEqual(s.state, unshared)
            let deepCompare = time(50) { _ = s.state == unshared }
            let subjects = time(50) { s.refreshPartySubjects() }
            var writes = 0
            s.didWriteSave = { writes += 1 }
            let today = s.state.claimedTodayTokensByProvider ?? [:]
            let key = try XCTUnwrap(today.keys.sorted().first)
            let date = s.state.lastDate
            var bump = 0
            let n = 100
            func refresh() {
                now += 120
                var tokens = today
                tokens[key, default: 0] += bump
                s.update(todayTokensByProvider: tokens, todayDate: date, monthTotal: 0, burnTier: .normal,
                         limitWarning: false, hasUsageData: true, timeSinceLastUsage: 1)
            }
            let grow = time(n) { bump += 5_000; refresh() }
            let growWrites = writes
            let idle = time(n) { refresh() }
            print("SAVEPATH party=\(partySize) save()=\(ms(save)) checkDex skip=\(ms(dexSkip)) miss=\(ms(dexMiss)) "
                  + "state==lastWritten=\(ms(compare)) state==decodedCopy=\(ms(deepCompare)) refreshPartySubjects=\(ms(subjects)) "
                  + "update(+5k)=\(ms(grow)) writes=\(growWrites)/\(n) "
                  + "update(no change)=\(ms(idle)) writes=\(writes - growWrites)/\(n)")
        }
    }
}
