import XCTest
@testable import PokeTokenBar

private struct CharmanderLineProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: EvoNode(speciesID: 4, children: [
            EvoNode(speciesID: 5, children: [EvoNode(speciesID: 6, children: [])])]),
                rarity: .common,
                names: [4: try SpeciesFacts.names(4), 5: try SpeciesFacts.names(5), 6: try SpeciesFacts.names(6)])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

@MainActor
final class EggQueueTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    nonisolated(unsafe) private var suites: [String] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    private static let mainEgg = "egg-main"

    private static func graduate(_ id: String, species: Int) -> DexEntry {
        DexEntry(id: id, baseID: species, finalID: species, chainOrder: [species], rarity: .common,
                 caughtAt: Date(timeIntervalSince1970: 1_000), isShiny: false, nature: .adamant,
                 profile: PokemonProfile.generate(seed: UInt64(species), instanceID: id),
                 names: [species: ["en": "Mon \(species)"]])
    }

    /// A Charmander egg ready to hatch with `carry` tokens past the hatch line, `friends` graduates beside it in
    /// the party and `queued` eggs waiting behind it.
    private static func readyState(carry: Int = 0, friends: Int = 0, queued: [QueuedEgg] = []) -> CompanionState {
        var state = CompanionState()
        state.installBaselineSet = true
        state.language = .en
        state.claimedTodayTokensByProvider = ["test": 0]
        state.lastDate = "d1"
        state.usedSinceInstall = 90_000_000_000
        state.eggID = mainEgg
        state.eggUsage = PokemonBalance.eggHatchThreshold + carry
        state.pendingHatchID = 4
        let graduates = (0..<friends).map { "g\($0)" }
        state.dex = graduates.enumerated().map { graduate($1, species: 25 + $0) }
        state.party = [mainEgg] + graduates
        state.eggQueue = queued
        return state
    }

    private static func queued(_ id: String, tier: Rarity? = nil) -> QueuedEgg {
        QueuedEgg(id: id, egg: StoredEgg(tier: tier))
    }

    private static var firstStage: Int {
        PokemonBalance.phaseThreshold(rarity: .common, totalForms: 3, stageIndex: 0, growthMultiplier: 1)
    }

    private func makeStore(_ state: CompanionState) throws -> CompanionStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("egg-queue-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        paths.append(dir)
        let url = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: url)
        let suite = TestScratch.suiteName("egg-queue")
        suites.append(suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return CompanionStore(provider: CharmanderLineProvider(), clock: { Date(timeIntervalSince1970: 1_800_000_000) },
                              fileURL: url, rng: SeededRNG(seed: 3), dittoDisguiseRollingEnabled: false,
                              defaults: defaults)
    }

    // MARK: 대기열 → 부화 → 다음 알

    func testAHatchHandsMainToTheNextQueuedEggAndTheHatchlingTakesTheFirstFreeSlot() async throws {
        let store = try makeStore(Self.readyState(friends: 2, queued: [Self.queued("q1", tier: .uncommon),
                                                                       Self.queued("q2")]))
        await store.hatchIfNeeded()

        XCTAssertNil(store.state.active, "no click between eggs: the next egg is main")
        XCTAssertEqual(store.state.eggID, "q1")
        XCTAssertEqual(store.state.eggTier, .uncommon)
        XCTAssertEqual(store.state.eggUsage, 0)
        XCTAssertEqual(store.state.eggQueue.map(\.id), ["q2"])
        let record = try XCTUnwrap(store.state.unseenHatches.last)
        XCTAssertEqual(record.chain, [4])
        XCTAssertEqual(record.destination, .party)
        XCTAssertEqual(store.state.party.first, "q1")
        XCTAssertTrue(store.state.isInParty(record.id))
        XCTAssertEqual(store.state.storedLines[record.id]?.mon.baseID, 4, "the hatchling keeps its line")
        XCTAssertEqual(store.displayState, .egg)
    }

    func testEachQueuedEggHatchesInTurnIntoItsOwnSlot() async throws {
        let scouted = QueuedEgg(id: "q1", egg: StoredEgg(pendingHatchID: 4, scouted: true))
        let store = try makeStore(Self.readyState(friends: 2, queued: [scouted, Self.queued("q2")]))
        await store.hatchIfNeeded()
        store.state.eggUsage = PokemonBalance.eggHatchThreshold
        await store.hatchIfNeeded()

        let records = store.state.unseenHatches
        XCTAssertEqual(records.map(\.destination), [.party, .party])
        XCTAssertEqual(Set(records.map(\.id)).count, 2)
        XCTAssertEqual(store.state.eggID, "q2")
        XCTAssertTrue(store.state.eggQueue.isEmpty)
        XCTAssertEqual(store.state.party.count, 5)
        XCTAssertTrue(records.allSatisfy { store.state.isInParty($0.id) })
    }

    func testWithAFullPartyEachHatchlingGoesToTheBox() async throws {
        let store = try makeStore(Self.readyState(friends: 5, queued: [Self.queued("q1"), Self.queued("q2")]))
        await store.hatchIfNeeded()

        let record = try XCTUnwrap(store.state.unseenHatches.last)
        XCTAssertEqual(record.destination, .box)
        XCTAssertFalse(store.state.isInParty(record.id))
        XCTAssertNotNil(store.state.storedLines[record.id])
        XCTAssertEqual(store.state.party, ["q1", "g0", "g1", "g2", "g3", "g4"])
    }

    func testWithAnEmptyQueueTheHatchlingStaysMain() async throws {
        let store = try makeStore(Self.readyState())
        await store.hatchIfNeeded()

        XCTAssertEqual(store.state.active?.baseID, 4)
        XCTAssertEqual(store.state.unseenHatches.map(\.destination), [.main])
    }

    /// A full party, two eggs waiting and enough carry-over to graduate the hatchling: it goes to the Pokédex, the
    /// next egg takes main once (not twice), keeps the species it was scouted for, and nothing goes to the Box.
    func testAHatchlingThatGraduatesInItsCarryOverHandsMainToExactlyOneQueuedEgg() async throws {
        let scouted = QueuedEgg(id: "q1", egg: StoredEgg(pendingHatchID: 7, scouted: true))
        let store = try makeStore(Self.readyState(carry: 1_000_000_000_000, friends: 5,
                                                  queued: [scouted, Self.queued("q2")]))
        await store.hatchIfNeeded()

        let record = try XCTUnwrap(store.state.unseenHatches.last)
        XCTAssertEqual(record.destination, .graduated)
        XCTAssertEqual(record.chain, [4, 5, 6])
        XCTAssertEqual(store.state.eggID, "q1")
        XCTAssertEqual(store.state.pendingHatchID, 7, "the seated egg keeps the species its card showed")
        XCTAssertTrue(store.state.scoutedEgg)
        XCTAssertEqual(store.state.eggQueue.map(\.id), ["q2"])
        XCTAssertNil(store.state.active)
        XCTAssertTrue(store.state.storedLines.isEmpty, "nothing was stored in the Box")
        XCTAssertEqual(store.state.party.count, 6)
        XCTAssertEqual(store.latestEvent?.text,
                       store.l.notifHatchGrewBody("Charmander", into: ["Charmeleon", "Charizard"], graduated: true))
    }

    // MARK: 이월 진화 문구

    func testACarryOverEvolutionNamesTheWholeChainAndTheFinalPokemon() async throws {
        let store = try makeStore(Self.readyState(carry: Self.firstStage))
        await store.hatchIfNeeded()

        XCTAssertEqual(store.state.active?.currentID, 5)
        let text = try XCTUnwrap(store.latestEvent?.text)
        XCTAssertEqual(text, store.l.notifHatchGrewBody("Charmander", into: ["Charmeleon"], graduated: false))
        XCTAssertTrue(text.contains("Charmeleon"), "the final Pokémon is named, not only the base")
        let record = try XCTUnwrap(store.state.unseenHatches.last)
        XCTAssertEqual(record.chain, [4, 5])
        XCTAssertEqual(record.names, ["Charmander", "Charmeleon"])
        XCTAssertEqual(record.finalID, 5)
    }

    func testAHatchlingThatEvolvesInItsCarryOverGoesToThePartyAsTheEvolvedForm() async throws {
        let store = try makeStore(Self.readyState(carry: Self.firstStage, friends: 2,
                                                  queued: [Self.queued("q1", tier: .rare)]))
        await store.hatchIfNeeded()

        let record = try XCTUnwrap(store.state.unseenHatches.last)
        XCTAssertEqual(record.chain, [4, 5])
        XCTAssertEqual(record.destination, .party)
        XCTAssertEqual(store.state.storedLines[record.id]?.mon.currentID, 5)
        XCTAssertEqual(store.state.eggID, "q1")
        XCTAssertEqual(store.state.eggTier, .rare)
        XCTAssertEqual(store.latestEvent?.text,
                       store.l.notifHatchGrewBody("Charmander", into: ["Charmeleon"], graduated: false))
        XCTAssertEqual(store.displayState, .egg)
        XCTAssertNil(store.celebration, "the carry-over evolution's burst does not play over the next egg")
    }

    func testTheKoreanChainLineNamesTheFinalPokemon() {
        let ko = L(.ko)
        XCTAssertEqual(ko.notifHatchGrewBody("피카츄", into: ["라이츄"], graduated: false),
                       "알에서 피카츄가 태어나 바로 라이츄로 진화했어요.")
    }

    // MARK: 자리를 비운 사이 요약

    func testOpeningThePopoverMovesEveryHatchSinceTheLastOpenToTheSummary() async throws {
        let store = try makeStore(Self.readyState(friends: 1, queued: [Self.queued("q1")]))
        await store.hatchIfNeeded()
        let records = store.state.unseenHatches
        XCTAssertEqual(records.count, 1)

        store.setAttended(true)
        XCTAssertEqual(store.hatchSummary, records)
        XCTAssertTrue(store.state.unseenHatches.isEmpty)

        store.setAttended(false)
        store.setAttended(true)
        XCTAssertTrue(store.hatchSummary.isEmpty, "the next open shows only hatches since the last one")
    }

    // MARK: 여러 개 사기

    func testBuyingSeveralEggsChargesTheirTotalAndQueuesThemAll() throws {
        let store = try makeStore(Self.readyState(carry: -1))
        let price = try XCTUnwrap(store.price(of: .egg(nil)))
        let wallet = store.availableTokens
        XCTAssertEqual(store.eggsPrice(nil, count: 3), price * 3)
        XCTAssertTrue(store.buyEggs(nil, count: 3))
        XCTAssertEqual(store.availableTokens, wallet - price * 3)
        XCTAssertEqual(store.state.eggQueue.count, 3)
        XCTAssertEqual(store.state.eggID, Self.mainEgg)
    }

    func testAPurchaseTheWalletCannotCoverSpendsNothing() throws {
        var state = Self.readyState(carry: -1)
        state.spentTokens = 0
        let store = try makeStore(state)
        let price = try XCTUnwrap(store.price(of: .egg(nil)))
        store.state.spentTokens = store.availableTokens - price * 2
        XCTAssertEqual(store.affordableEggCount(nil), 2)
        XCTAssertFalse(store.canBuyEggs(nil, count: 3))
        XCTAssertFalse(store.buyEggs(nil, count: 3))
        XCTAssertFalse(store.buyEggs(nil, count: 0))
        XCTAssertFalse(store.buyEggs(nil, count: CompanionStore.maxEggsPerPurchase + 1))
        XCTAssertEqual(store.availableTokens, price * 2)
        XCTAssertTrue(store.state.eggQueue.isEmpty)
    }

    func testBuyingSeveralWithARaisedPokemonSwapsInTheFirstAndQueuesTheRest() throws {
        var state = Self.readyState(carry: -1)
        state.eggID = nil
        state.eggUsage = 0
        state.pendingHatchID = nil
        state.active = MonState(baseID: 4, pathIDs: [4, 5, 6], stageIndex: 1, usedAtStage: 50, rarity: .common,
                                totalForms: 3, profile: PokemonProfile.generate(seed: 4, instanceID: "line"))
        state.party = ["line"]
        let store = try makeStore(state)
        XCTAssertTrue(store.buyEggs(nil, count: 3))
        XCTAssertNil(store.state.active)
        XCTAssertNotNil(store.state.eggID)
        XCTAssertEqual(store.state.eggQueue.count, 2)
        XCTAssertNotNil(store.state.storedLines["line"])
    }

    // MARK: 가져온 세이브

    func testAnImportedQueueDropsDuplicateIdsUsageAndTiersTheShopDoesNotSell() throws {
        var state = Self.readyState()
        state.eggQueue = [
            QueuedEgg(id: Self.mainEgg, egg: StoredEgg()),
            QueuedEgg(id: "a", egg: StoredEgg(usage: 999, tier: .legendary)),
            QueuedEgg(id: "a", egg: StoredEgg()),
            QueuedEgg(id: "b", egg: StoredEgg(scouted: true, shiny: true)),
        ]
        let clean = SaveTransfer.sanitized(state)
        XCTAssertEqual(clean.eggQueue.map(\.id), ["a", "b"])
        XCTAssertEqual(clean.eggQueue[0].egg.usage, 0)
        XCTAssertNil(clean.eggQueue[0].egg.tier)
        XCTAssertFalse(clean.eggQueue[1].egg.scouted, "no species, so nothing was scouted")
        XCTAssertFalse(clean.eggQueue[1].egg.shiny)
    }
}
