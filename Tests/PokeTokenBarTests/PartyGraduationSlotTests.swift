import XCTest
@testable import PokeTokenBar

private func node(_ id: Int, _ children: [EvoNode] = []) -> EvoNode {
    EvoNode(speciesID: id, children: children, methods: [EvoMethod(trigger: "level-up")])
}

private struct SlotLineProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        if baseSpeciesID == 446 {
            return EvoLine(baseID: 446, tree: node(446, [node(143)]), rarity: .common,
                           names: [446: ["en": "Munchlax"], 143: ["en": "Snorlax"]])
        }
        return EvoLine(baseID: 4, tree: node(4, [node(5, [node(6)])]), rarity: .common,
                       names: [4: ["en": "Charmander"], 5: ["en": "Charmeleon"], 6: ["en": "Charizard"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

/// Which slots move when the main changes: the new main takes slot 1 and no one else moves.
@MainActor
final class PartyGraduationSlotTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    nonisolated(unsafe) private var suites: [String] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    private static let lineID = "line"
    private static let boxFive = ["g1", "g2", "g3", "g4", "g5"]

    private static func graduate(_ id: String, species: Int) -> DexEntry {
        DexEntry(id: id, baseID: species, finalID: species, chainOrder: [species], rarity: .common,
                 caughtAt: Date(timeIntervalSince1970: 1_000), isShiny: false, nature: .adamant,
                 profile: PokemonProfile.generate(seed: UInt64(species), instanceID: id),
                 names: [species: ["en": "Mon \(species)"]])
    }

    private static func lineMon(stage: Int) -> MonState {
        let path = Array([4, 5, 6].prefix(stage + 1))
        return MonState(baseID: 4, pathIDs: path, plannedPathIDs: [4, 5, 6], stageIndex: stage, usedAtStage: 0,
                        rarity: .common, totalForms: 3, profile: PokemonProfile.generate(seed: 4, instanceID: lineID))
    }

    private static func state(stage: Int = 2, graduates: [String] = boxFive, party: [String]? = nil,
                              mode: GrowthMode = .token) -> CompanionState {
        var state = CompanionState()
        state.installBaselineSet = true
        state.language = .en
        state.claimedTodayTokensByProvider = ["test": 0]
        state.lastDate = "d1"
        state.usedSinceInstall = 90_000_000_000
        state.growthMode = mode
        state.active = lineMon(stage: stage)
        state.dex = graduates.enumerated().map { graduate($1, species: 25 + $0) }
        state.party = party ?? [lineID] + graduates.prefix(5)
        return state
    }

    private func makeStore(_ state: CompanionState, clock: @escaping @Sendable () -> Date = {
        Date(timeIntervalSince1970: 1_800_000_000)
    }) throws -> CompanionStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("party-grad-slot-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        paths.append(dir)
        let url = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: url)
        return CompanionStore(provider: SlotLineProvider(), clock: clock, fileURL: url, rng: SeededRNG(seed: 3),
                              dittoDisguiseRollingEnabled: false, defaults: try defaults())
    }

    private func defaults() throws -> UserDefaults {
        let suite = "party-grad-slot-\(UUID())"
        suites.append(suite)
        return try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    private func reloaded(_ store: CompanionStore) throws -> CompanionStore {
        store.save()
        return CompanionStore(provider: SlotLineProvider(), clock: { Date(timeIntervalSince1970: 1_800_000_000) },
                              fileURL: store.fileURL, rng: SeededRNG(seed: 3), dittoDisguiseRollingEnabled: false,
                              defaults: try defaults())
    }

    private func loadedStore(_ state: CompanionState) async throws -> CompanionStore {
        let store = try makeStore(state)
        await store.loadCurrentLine()
        XCTAssertNotNil(store.currentLine)
        return store
    }

    private func assertGraduatedToTheBox(_ store: CompanionStore, rest: [String],
                                         file: StaticString = #filePath, line: UInt = #line) throws {
        let egg = try XCTUnwrap(store.state.eggID, file: file, line: line)
        XCTAssertNil(store.state.active, file: file, line: line)
        XCTAssertEqual(store.state.party, [egg] + rest, file: file, line: line)
        XCTAssertTrue(store.state.dex.contains { $0.id == Self.lineID && !$0.isReleased }, file: file, line: line)
        XCTAssertEqual(store.boxIndividual(id: Self.lineID)?.role, .graduated, file: file, line: line)
        XCTAssertTrue(store.partyCandidates.contains { $0.id == Self.lineID }, file: file, line: line)
    }

    // MARK: Graduation

    func testAFullPartyGraduationSendsTheGraduateToTheBoxAndKeepsSlotsTwoToSix() async throws {
        let store = try await loadedStore(Self.state())
        store.applyUsage(store.tokensToNext)
        try assertGraduatedToTheBox(store, rest: Self.boxFive)
        try assertGraduatedToTheBox(try reloaded(store), rest: Self.boxFive)
    }

    func testAGraduationWithAFreeSlotLeavesTheSlotFree() async throws {
        let store = try await loadedStore(Self.state(party: [Self.lineID, "g1", "g2"]))
        store.applyUsage(store.tokensToNext)
        try assertGraduatedToTheBox(store, rest: ["g1", "g2"])
    }

    func testAMidLineEvolutionMovesNoOne() async throws {
        let store = try await loadedStore(Self.state(stage: 0))
        store.applyUsage(store.tokensToNext)
        XCTAssertEqual(store.state.active?.currentID, 5)
        XCTAssertEqual(store.state.party, [Self.lineID] + Self.boxFive)
    }

    func testATimeModeGraduationKeepsSlotsTwoToSixBeforeTheThrottledSave() async throws {
        let store = try await loadedStore(Self.state(mode: .time))
        var uptime: TimeInterval = 1_000
        store.creditActiveTime(uptime: uptime, idle: 1, present: true)
        let threshold = store.stageThreshold(for: try XCTUnwrap(store.state.active))
        store.state.active?.usedAtStage = threshold - 1
        var writes = 0
        store.didWriteSave = { writes += 1 }
        uptime += 1
        store.creditActiveTime(uptime: uptime, idle: 1, present: true)
        try assertGraduatedToTheBox(store, rest: Self.boxFive)
        XCTAssertEqual(writes, 1, "the graduation is written in the same tick")
        try assertGraduatedToTheBox(try reloaded(store), rest: Self.boxFive)
    }

    func testSkippingAnEvolutionGraduatesIntoTheBoxToo() async throws {
        var state = Self.state()
        state.active = nil
        state.eggID = Self.lineID
        let store = try makeStore(state)
        await store.hatch(baseID: 446)
        XCTAssertEqual(store.state.active?.profile?.instanceID, Self.lineID)
        store.applyUsage(store.tokensToNext)
        XCTAssertTrue(store.skipEvolutionAndGraduate())
        let egg = try XCTUnwrap(store.state.eggID)
        XCTAssertEqual(store.state.party, [egg] + Self.boxFive)
        XCTAssertNotNil(store.state.graduateEvolution[Self.lineID], "its progress goes with it to the Box")
    }

    func testTheGraduateKeepsItsBallInTheBoxAndCanRejoin() async throws {
        var state = Self.state(party: [Self.lineID, "g1", "g2"])
        state.inventory[BallSkin.master.inventoryKey] = 1
        state.ballSkins[Self.lineID] = BallSkin.master.rawValue
        let store = try await loadedStore(state)
        store.applyUsage(store.tokensToNext)
        XCTAssertFalse(store.state.isInParty(Self.lineID))
        XCTAssertEqual(store.state.ballSkin(of: Self.lineID), .master)
        XCTAssertTrue(FloatingPetController.layoutIDs(store.state)(Self.lineID), "its floating settings are kept")
        XCTAssertEqual(store.state.dex.first { $0.id == Self.lineID }?.profile?.level, 100)
        XCTAssertTrue(store.addToParty(entryID: Self.lineID))
        let egg = try XCTUnwrap(store.state.eggID)
        XCTAssertEqual(store.state.party, [egg, "g1", "g2", Self.lineID])
        XCTAssertEqual(try reloaded(store).state.ballSkin(of: Self.lineID), .master)
    }

    // MARK: Other main changes

    func testRaisingAPartyMemberSwapsItWithTheMain() throws {
        let store = try makeStore(Self.state())
        XCTAssertTrue(store.setMain("g3"))
        XCTAssertEqual(store.state.party, ["g3", "g1", "g2", Self.lineID, "g4", "g5"])
        XCTAssertTrue(store.setMain(Self.lineID))
        XCTAssertEqual(store.state.party, [Self.lineID, "g1", "g2", "g3", "g4", "g5"])
    }

    func testRaisingABoxGraduateIntoAFullPartyMovesTheLineToTheLastBoxMembersSlot() throws {
        let store = try makeStore(Self.state(graduates: Self.boxFive + ["g6"]))
        XCTAssertTrue(store.raise(entryID: "g6"))
        XCTAssertEqual(store.state.party, ["g6", "g1", "g2", "g3", "g4", Self.lineID])
    }

    func testRaisingABoxGraduateWithAFreeSlotMovesTheLineToIt() throws {
        let store = try makeStore(Self.state(party: [Self.lineID, "g1", "g2"]))
        XCTAssertTrue(store.raise(entryID: "g4"))
        XCTAssertEqual(store.state.party, ["g4", "g1", "g2", Self.lineID])
    }

    func testRaisingAnotherBoxGraduateKeepsTheFirstOneInAFreeSlot() throws {
        let store = try makeStore(Self.state(party: [Self.lineID, "g1"]))
        XCTAssertTrue(store.raise(entryID: "g4"))
        XCTAssertTrue(store.raise(entryID: "g5"))
        XCTAssertEqual(store.state.party, ["g5", "g1", Self.lineID, "g4"])
    }

    func testRaisingAStoredLineInTheBallsSwapsItWithTheMain() throws {
        var state = Self.state(party: [Self.lineID, "g1", "kept", "g2"])
        var kept = Self.lineMon(stage: 1)
        kept.profile = PokemonProfile.generate(seed: 9, instanceID: "kept")
        state.storedLines["kept"] = StoredLine(mon: kept, spentAtStore: 0)
        let store = try makeStore(state)
        XCTAssertTrue(store.setMain("kept"))
        XCTAssertEqual(store.state.party, ["kept", "g1", Self.lineID, "g2"])
        XCTAssertNotNil(store.state.storedLines[Self.lineID])
    }

    func testTakingAWaitingEggSwapsItWithTheRaisedGraduate() throws {
        var state = Self.state(party: [Self.lineID, "g1", "g2"])
        state.storedEggs = ["egg-a": StoredEgg(usage: 700)]
        state.party = [Self.lineID, "g1", "egg-a", "g2"]
        let store = try makeStore(state)
        XCTAssertTrue(store.setMain("g2"))
        XCTAssertEqual(store.state.party, ["g2", "g1", "egg-a", Self.lineID])
        XCTAssertTrue(store.setMain("egg-a"))
        XCTAssertEqual(store.state.party, ["egg-a", "g1", "g2", Self.lineID])
    }

    func testAMoveOnEggInAFullPartySendsTheStuckLineToTheBoxInItsPlace() throws {
        let store = try makeStore(Self.state())
        store.storeActiveForNewEgg(tier: nil, pendingHatchID: nil)
        let egg = try XCTUnwrap(store.state.eggID)
        XCTAssertEqual(store.state.party, [egg] + Self.boxFive)
        XCTAssertNotNil(store.state.storedLines[Self.lineID])
    }

    func testABoughtEggInAFullPartySendsTheLineToTheBoxAndKeepsEveryOtherSlot() throws {
        let store = try makeStore(Self.state())
        XCTAssertTrue(store.buyEgg(nil))
        let egg = try XCTUnwrap(store.state.eggID)
        XCTAssertEqual(store.state.party, [egg] + Self.boxFive)
        XCTAssertNotNil(store.state.storedLines[Self.lineID])
    }
}
