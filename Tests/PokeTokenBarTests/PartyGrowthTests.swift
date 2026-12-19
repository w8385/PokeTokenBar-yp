import XCTest
@testable import PokeTokenBar

private func levelUp(_ id: Int, _ children: [EvoNode] = []) -> EvoNode {
    EvoNode(speciesID: id, children: children, methods: [EvoMethod(trigger: "level-up")])
}

private struct PartyGrowthProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        switch baseSpeciesID {
        case 704:
            return EvoLine(baseID: 704, tree: levelUp(704, [levelUp(705, [levelUp(706)])]), rarity: .common,
                           names: [704: ["en": "Goomy"], 705: ["en": "Sliggoo"], 706: ["en": "Goodra"]])
        case 25:
            return EvoLine(baseID: 25, tree: levelUp(25), rarity: .common, names: [25: ["en": "Pikachu"]])
        case 891:
            return EvoLine(baseID: 891, tree: levelUp(891, [levelUp(892)]), rarity: .legendary,
                           names: [891: ["en": "Kubfu"], 892: ["en": "Urshifu"]])
        default:
            return EvoLine(baseID: 4, tree: levelUp(4, [levelUp(5, [levelUp(6)])]), rarity: .common,
                           names: [4: ["en": "Charmander"], 5: ["en": "Charmeleon"], 6: ["en": "Charizard"]])
        }
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

@MainActor
final class PartyGrowthTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    nonisolated(unsafe) private var suites: [String] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    nonisolated(unsafe) private var now = Date(timeIntervalSince1970: 1_800_000_000)
    private var fed: [ObjectIdentifier: Int] = [:]
    private static let lineID = "line"
    private static let pikachuID = "pika"
    private static let sliggooID = "sliggoo"
    private static let waitingEggID = "egg-2"
    private static let used = 90_000_000_000

    private func baseState(lineStage: Int = 1) -> CompanionState {
        var state = CompanionState()
        state.installBaselineSet = true
        state.language = .en
        state.claimedTodayTokensByProvider = ["test": 0]
        state.lastDate = "d1"
        state.usedSinceInstall = Self.used
        var profile = PokemonProfile.generate(seed: 4, instanceID: Self.lineID)
        profile.level = 20
        state.active = MonState(baseID: 4, pathIDs: Array([4, 5, 6].prefix(lineStage + 1)), plannedPathIDs: [4, 5, 6],
                                stageIndex: lineStage, usedAtStage: 0, rarity: .common, totalForms: 3, profile: profile)
        var pikachu = PokemonProfile.generate(seed: 11, instanceID: Self.pikachuID)
        pikachu.level = 30
        var sliggoo = PokemonProfile.generate(seed: 12, instanceID: Self.sliggooID)
        sliggoo.level = 40
        state.dex = [
            DexEntry(id: Self.pikachuID, baseID: 25, finalID: 25, chainOrder: [25], rarity: .common,
                     caughtAt: Date(timeIntervalSince1970: 1_000), profile: pikachu, names: [25: ["en": "Pikachu"]]),
            DexEntry(id: Self.sliggooID, baseID: 704, finalID: 705, chainOrder: [704, 705], rarity: .common,
                     caughtAt: Date(timeIntervalSince1970: 2_000), profile: sliggoo,
                     names: [704: ["en": "Goomy"], 705: ["en": "Sliggoo"]]),
        ]
        state.collectedFinals = ["25:25", "704:705"]
        return state
    }

    private func party(_ ids: String..., lineStage: Int = 1) -> CompanionState {
        var state = baseState(lineStage: lineStage)
        state.party = [Self.lineID] + ids
        return state
    }

    private func makeStore(_ state: CompanionState) throws -> CompanionStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("party-growth-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        paths.append(dir)
        let url = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: url)
        let suite = TestScratch.suiteName("party-growth")
        suites.append(suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return CompanionStore(provider: PartyGrowthProvider(), clock: { self.now }, fileURL: url,
                              rng: SeededRNG(seed: 3), dittoDisguiseRollingEnabled: false, defaults: defaults)
    }

    private func feed(_ store: CompanionStore, _ tokens: Int) {
        let total = fed[ObjectIdentifier(store), default: 0] + tokens
        fed[ObjectIdentifier(store)] = total
        store.update(todayTokensByProvider: ["test": total], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                     limitWarning: false, hasUsageData: true)
    }

    private func entry(_ store: CompanionStore, _ id: String) throws -> DexEntry {
        try XCTUnwrap(store.state.dex.first { $0.id == id })
    }

    private func growth(_ store: CompanionStore, _ id: String) throws -> Int {
        try XCTUnwrap(entry(store, id).profile?.growthTokens)
    }

    private func json<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try XCTUnwrap(String(data: encoder.encode(value), encoding: .utf8))
    }

    // MARK: who grows

    func testEveryPartyPokemonTakesTheWholeIncreaseAndTheMainIsUnchanged() throws {
        let alone = try makeStore(party())
        let together = try makeStore(party(Self.pikachuID, Self.sliggooID))
        let pikachu = try growth(together, Self.pikachuID)
        let sliggoo = try growth(together, Self.sliggooID)
        feed(alone, 4_000_001)
        feed(together, 4_000_001)

        XCTAssertEqual(try json(together.state.active), try json(alone.state.active))
        XCTAssertEqual(try growth(together, Self.pikachuID), pikachu + 4_000_001)
        XCTAssertEqual(try growth(together, Self.sliggooID), sliggoo + 4_000_001)
        XCTAssertEqual(try growth(alone, Self.pikachuID), pikachu, "outside the party")
        XCTAssertEqual(try growth(alone, Self.sliggooID), sliggoo, "outside the party")
    }

    func testTheWalletGoesUpOnceHoweverManyGrow() throws {
        let alone = try makeStore(party())
        let together = try makeStore(party(Self.pikachuID, Self.sliggooID))
        feed(alone, 4_000_001)
        feed(together, 4_000_001)

        XCTAssertEqual(together.state.usedSinceInstall, Self.used + 4_000_001)
        XCTAssertEqual(together.availableTokens, alone.availableTokens)
        XCTAssertEqual(together.state.claimedTodayTokensByProvider, ["test": 4_000_001])
    }

    func testARaisedGraduateIsNotAlsoCreditedAsAPartner() throws {
        let store = try makeStore(party(Self.pikachuID, Self.sliggooID))
        XCTAssertTrue(store.raise(entryID: Self.pikachuID))
        let pikachu = try growth(store, Self.pikachuID)
        let sliggoo = try growth(store, Self.sliggooID)
        feed(store, 3_000_000)

        XCTAssertEqual(try growth(store, Self.pikachuID), pikachu + 3_000_000)
        XCTAssertEqual(try growth(store, Self.sliggooID), sliggoo + 3_000_000)
    }

    func testAMainThatGraduatesInsideAnIncreaseIsCreditedOnce() async throws {
        let store = try makeStore(party(Self.pikachuID, lineStage: 2))
        feed(store, 0)
        try await waitUntil("the raised line to load") { store.currentLine != nil }
        let threshold = store.stageThreshold(for: try XCTUnwrap(store.state.active))
        let pikachu = try growth(store, Self.pikachuID)
        feed(store, threshold + 5_000_000)

        XCTAssertNil(store.state.active)
        XCTAssertEqual(try growth(store, Self.lineID), PokemonBalance.graduationTotal(.common))
        XCTAssertEqual(try growth(store, Self.pikachuID), pikachu + threshold + 5_000_000,
                       "the XP past the graduation goes to no one")
    }

    func testActiveTimeGrowsThePartyAndFillsTheWalletOnce() throws {
        var state = party(Self.pikachuID)
        state.growthMode = .time
        let store = try makeStore(state)
        let pikachu = try growth(store, Self.pikachuID)
        var uptime: TimeInterval = 100
        var credited = 0
        for _ in 0..<4 {
            uptime += 30
            now += 30
            credited += store.creditActiveTime(uptime: uptime, idle: 1, present: true)
        }

        XCTAssertGreaterThan(credited, 0)
        XCTAssertEqual(store.state.timeCredit, credited)
        XCTAssertEqual(store.state.active?.usedAtStage, credited)
        XCTAssertEqual(try growth(store, Self.pikachuID), pikachu + credited)
    }

    // MARK: the parked line

    func testALineParkedUnderARaisedGraduateBanksTheWholeIncrease() throws {
        let store = try makeStore(party())
        XCTAssertTrue(store.raise(entryID: Self.pikachuID))
        let before = try XCTUnwrap(store.state.active)
        feed(store, 3_000_000)

        let after = try XCTUnwrap(store.state.active)
        XCTAssertEqual(after.usedAtStage, before.usedAtStage + 3_000_000)
        XCTAssertEqual(after.stageIndex, before.stageIndex)
        XCTAssertGreaterThan(try XCTUnwrap(after.profile?.growthTokens), try XCTUnwrap(before.profile?.growthTokens))
    }

    func testAParkedLineTakesItsStepsButGraduatesOnlyOnceItIsRaisedAgain() async throws {
        let store = try makeStore(party())
        XCTAssertTrue(store.raise(entryID: Self.pikachuID))
        await store.checkPartyEvolution()
        XCTAssertNotNil(store.partyLines[4])

        feed(store, store.stageThreshold(for: try XCTUnwrap(store.state.active)))
        XCTAssertEqual(store.state.active?.currentID, 6)
        XCTAssertNil(store.justEvolvedTo, "the home screen belongs to the raised Pokémon")

        feed(store, store.stageThreshold(for: try XCTUnwrap(store.state.active)) + 1)
        await store.checkPartyEvolution()
        XCTAssertEqual(store.state.active?.currentID, 6)
        XCTAssertFalse(store.state.dex.contains { $0.id == Self.lineID })

        XCTAssertTrue(store.resumeLine())
        try await waitUntil("the raised line to graduate") { store.state.active == nil }
        XCTAssertEqual(try entry(store, Self.lineID).finalID, 6)
    }

    // MARK: eggs

    func testTheEggBeingIncubatedTakesTheIncreaseAndSoDoesTheParty() throws {
        var state = party(Self.pikachuID)
        state.active = nil
        state.party = [Self.pikachuID]
        let store = try makeStore(state)
        let pikachu = try growth(store, Self.pikachuID)
        feed(store, 3_000_000)

        XCTAssertEqual(store.state.eggUsage, 3_000_000)
        XCTAssertEqual(try growth(store, Self.pikachuID), pikachu + 3_000_000)
    }

    func testAnEggWaitingInThePartyTakesNothing() throws {
        var state = party(Self.waitingEggID)
        state.storedEggs[Self.waitingEggID] = StoredEgg(usage: 300)
        let store = try makeStore(state)
        XCTAssertEqual(store.state.party, [Self.lineID, Self.waitingEggID])
        feed(store, 3_000_000)

        XCTAssertEqual(store.state.storedEggs[Self.waitingEggID]?.usage, 300)
        XCTAssertEqual(store.state.active?.usedAtStage, 3_000_000)
    }

    func testAnEggParkedUnderARaisedGraduateTakesNothing() throws {
        var state = baseState()
        state.active = nil
        let store = try makeStore(state)
        XCTAssertTrue(store.raise(entryID: Self.pikachuID))
        let pikachu = try growth(store, Self.pikachuID)
        feed(store, 3_000_000)

        XCTAssertEqual(store.state.eggUsage, 0)
        XCTAssertEqual(try growth(store, Self.pikachuID), pikachu + 3_000_000)
    }

    func testTheOldPokemonKeepsGrowingInItsSlotWhileTheNewEggIncubates() throws {
        let store = try makeStore(party())
        XCTAssertTrue(store.buyEgg(nil))
        XCTAssertTrue(store.state.party.contains(Self.lineID))
        let before = try XCTUnwrap(store.state.storedLines[Self.lineID]?.mon)
        let egg = store.state.eggUsage
        feed(store, 4_000_000)

        XCTAssertNil(store.state.active)
        XCTAssertEqual(store.state.eggUsage, egg + 4_000_000)
        XCTAssertEqual(store.state.storedLines[Self.lineID]?.mon.usedAtStage, before.usedAtStage + 4_000_000)
    }

    // MARK: evolving

    func testAGraduateInThePartyEvolvesUnderTheGraduateGateWithoutTheHomeCelebration() async throws {
        let store = try makeStore(party(Self.sliggooID))
        await store.checkPartyEvolution()
        XCTAssertEqual(try entry(store, Self.sliggooID).finalID, 705, "Goodra needs rain or a long stage")
        XCTAssertNotNil(store.partyLines[704])

        feed(store, 2_000_000)
        XCTAssertEqual(store.state.graduateEvolution[Self.sliggooID]?.graduateXP, 2_000_000)
        XCTAssertEqual(try entry(store, Self.sliggooID).finalID, 705)

        feed(store, 2_000_000_000)
        XCTAssertEqual(try entry(store, Self.sliggooID).finalID, 706)
        XCTAssertTrue(store.state.collectedFinals.contains("704:706"))
        XCTAssertNil(store.justEvolvedTo, "the home screen belongs to the raised Pokémon")
    }

    func testAGraduateOutsideThePartyDoesNotEvolveOnTheTick() async throws {
        var state = party()
        var progress = EvolutionProgress(spentBaseline: 0)
        progress.graduateXP = 2_000_000_000
        state.graduateEvolution[Self.sliggooID] = progress
        let store = try makeStore(state)
        await store.checkPartyEvolution()
        XCTAssertEqual(try entry(store, Self.sliggooID).finalID, 705)
    }

    func testAPartyGraduateWhoseSavedProgressIsEnoughEvolvesOnTheTick() async throws {
        var state = party(Self.sliggooID)
        var progress = EvolutionProgress(spentBaseline: 0)
        progress.graduateXP = 2_000_000_000
        state.graduateEvolution[Self.sliggooID] = progress
        let store = try makeStore(state)
        await store.checkPartyEvolution()
        XCTAssertEqual(try entry(store, Self.sliggooID).finalID, 706)
        XCTAssertNil(store.justEvolvedTo)
    }

    func testAGraduateBanksItsEvolutionXPBeforeItsLineHasLoaded() throws {
        var state = party(Self.sliggooID)
        var progress = EvolutionProgress(spentBaseline: 0)
        progress.graduateXP = 5
        state.graduateEvolution[Self.sliggooID] = progress
        let store = try makeStore(state)
        feed(store, 2_000_000)

        XCTAssertNil(store.partyLines[704])
        XCTAssertEqual(store.state.graduateEvolution[Self.sliggooID]?.graduateXP, 2_000_005)
    }

    func testAGraduateListedForATradeBanksXPButEvolvesOnlyOnceTheTradeIsOver() async throws {
        let store = try makeStore(party(Self.sliggooID))
        await store.checkPartyEvolution()
        store.lockForTrade(Self.sliggooID)
        feed(store, 2_000_000_000)
        await store.checkPartyEvolution()
        XCTAssertEqual(try entry(store, Self.sliggooID).finalID, 705)
        XCTAssertEqual(store.state.graduateEvolution[Self.sliggooID]?.graduateXP, 2_000_000_000)

        store.setTradeLocked([])
        await store.checkPartyEvolution()
        XCTAssertEqual(try entry(store, Self.sliggooID).finalID, 706)
    }

    private static let kubfuID = "kubfu"

    private func kubfuStore() throws -> CompanionStore {
        var state = party(Self.kubfuID)
        state.dex.append(DexEntry(id: Self.kubfuID, baseID: 891, finalID: 891, chainOrder: [891], rarity: .legendary,
                                  caughtAt: Date(timeIntervalSince1970: 3_000),
                                  profile: PokemonProfile.generate(seed: 13, instanceID: Self.kubfuID),
                                  names: [891: ["en": "Kubfu"]]))
        state.inventory[ItemKind.scrollOfWaters.rawValue] = 1
        return try makeStore(state)
    }

    func testAGraduateOffTheMainSlotLeavesTheBagItemItsStepWouldSpend() async throws {
        let store = try kubfuStore()
        await store.checkPartyEvolution()
        XCTAssertNotNil(store.partyLines[891])
        feed(store, 2_000_000)
        await store.checkPartyEvolution()

        XCTAssertEqual(try entry(store, Self.kubfuID).finalID, 891)
        XCTAssertEqual(store.itemCount(.scrollOfWaters), 1)
    }

    func testTheSameGraduateSpendsTheItemOnceItIsTheMain() async throws {
        let store = try kubfuStore()
        XCTAssertTrue(store.raise(entryID: Self.kubfuID))
        await store.checkRaisedGraduateEvolution()

        XCTAssertEqual(try entry(store, Self.kubfuID).finalID, 892)
        XCTAssertEqual(store.itemCount(.scrollOfWaters), 0)
    }

    func testAParkedLineThatTakesTwoStepsInOneIncreaseKeepsItsLevelInStep() async throws {
        let store = try makeStore(party(lineStage: 0))
        XCTAssertTrue(store.raise(entryID: Self.pikachuID))
        await store.checkPartyEvolution()
        var second = try XCTUnwrap(store.state.active)
        let first = store.stageThreshold(for: second)
        second.stageIndex = 1
        feed(store, first + store.stageThreshold(for: second) + 5)

        let after = try XCTUnwrap(store.state.active)
        XCTAssertEqual(after.currentID, 6)
        XCTAssertEqual(after.usedAtStage, 5)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(after.profile?.growthTokens), CompanionStore.reconstructedGrowthTokens(
            rarity: .common, totalForms: 3, completedStages: 2, currentStageUsage: 0))
    }

    func testAFinalFormGraduateOnlyLevels() async throws {
        let store = try makeStore(party(Self.pikachuID))
        await store.checkPartyEvolution()
        let level = try XCTUnwrap(entry(store, Self.pikachuID).profile?.level)
        feed(store, 2_000_000_000)
        XCTAssertEqual(try entry(store, Self.pikachuID).finalID, 25)
        XCTAssertGreaterThan(try XCTUnwrap(entry(store, Self.pikachuID).profile?.level), level)
        XCTAssertNil(store.state.graduateEvolution[Self.pikachuID])
    }
}
