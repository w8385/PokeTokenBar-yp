import XCTest
@testable import PokeTokenBar

/// Every id is a two-stage common base so a hatched line has two forms (the Ditto disguise needs that).
/// Capture rates vary with the id so the weights are not flat.
private struct ScoutProvider: PokeProviding {
    var ids: [Int] = Array(1...1025)
    var offline = false

    static func captureRate(_ id: Int) -> Int { id % 7 == 0 ? 3 : (id % 3 == 0 ? 45 : 255) }

    func baseSpeciesIndex() async throws -> [BaseSpecies] {
        if offline { throw URLError(.notConnectedToInternet) }
        return ids.map { BaseSpecies(id: $0, captureRate: Self.captureRate($0)) }
    }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: baseSpeciesID,
                tree: EvoNode(speciesID: baseSpeciesID, children: [EvoNode(speciesID: baseSpeciesID + 1, children: [])]),
                rarity: .common, names: [baseSpeciesID: ["en": "M\(baseSpeciesID)"]])
    }
}

private struct ZeroRNG: RandomNumberGenerator {
    mutating func next() -> UInt64 { 0 }
}

private struct FixedRNG: RandomNumberGenerator {
    let value: UInt64
    mutating func next() -> UInt64 { value }
}

@MainActor
final class ScoutTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func url() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("scout-\(UUID().uuidString).json")
    }

    private let activeMon = "{\"baseID\":10,\"pathIDs\":[10],\"stageIndex\":0,\"usedAtStage\":200000000,"
        + "\"rarity\":\"common\",\"totalForms\":3,\"isShiny\":false}"

    /// A save holding `tickets` for the pool, a raised Pokémon (or an egg) and a full wallet.
    private func store(tickets: [String: Int] = ["scout.kanto": 1], active: Bool = true, used: Int = 50_000_000_000,
                       provider: any PokeProviding = ScoutProvider(), seed: UInt64 = 5,
                       file: URL? = nil) -> CompanionStore {
        let f = file ?? url()
        let inv = tickets.map { "\"\($0.key)\":\($0.value)" }.joined(separator: ",")
        let json = "{\"economyVersion\":3,\"installBaselineSet\":true,\"usedSinceInstall\":\(used),\"spentTokens\":0,\"lastDate\":\"d\","
            + "\"active\":\(active ? activeMon : "null"),\"dex\":[],\"collectedFinals\":[],"
            + "\"inventory\":{\(inv)}}"
        try? json.data(using: .utf8)!.write(to: f)
        return CompanionStore(provider: provider, clock: { self.now }, fileURL: f, rng: SeededRNG(seed: seed))
    }

    // MARK: 후보 뽑기

    func testKantoTicketDrawsTenDistinctSpeciesFrom1To151() async throws {
        for seed in UInt64(1)...30 {
            let s = store(seed: seed)
            let drawn = try XCTUnwrapAsync(await s.drawScout(.region(.kanto)))
            XCTAssertEqual(drawn.count, 10)
            XCTAssertEqual(Set(drawn).count, 10, "no duplicates inside one draw")
            XCTAssertTrue(drawn.allSatisfy { (1...151).contains($0) }, "seed \(seed): \(drawn)")
        }
    }

    func testEveryPoolStaysInsideItsRange() async throws {
        for pool in ScoutPool.all {
            let s = store(tickets: [pool.inventoryKey: 1])
            let drawn = try XCTUnwrapAsync(await s.drawScout(pool))
            XCTAssertEqual(drawn.count, 10)
            XCTAssertTrue(drawn.allSatisfy { pool.dexRange.contains($0) }, "\(pool.key): \(drawn)")
        }
    }

    func testRegionWithFewerThanTenShowsAllOfThem() async throws {
        let s = store(provider: ScoutProvider(ids: [1, 4, 7, 25, 200, 900]))
        let drawn = try XCTUnwrapAsync(await s.drawScout(.region(.kanto)))
        XCTAssertEqual(drawn, [1, 4, 7, 25])
    }

    func testDrawIgnoresSpeciesTheEggPoolDoesNotHave() async throws {
        // The index is the egg pool: bases only, no Ditto. A species it lacks can never be offered.
        let ids = Array(1...151).filter { $0 != PokemonOdds.dittoSpeciesID && $0 != 25 }
        for seed in UInt64(1)...20 {
            let t = store(provider: ScoutProvider(ids: ids), seed: seed)
            let drawn = try XCTUnwrapAsync(await t.drawScout(.region(.kanto)))
            XCTAssertFalse(drawn.contains(25))
            XCTAssertFalse(drawn.contains(PokemonOdds.dittoSpeciesID))
        }
    }

    func testOfflineIndexKeepsTheTicket() async {
        let s = store(provider: ScoutProvider(offline: true))
        let drawn = await s.drawScout(.region(.kanto))
        XCTAssertNil(drawn)
        XCTAssertEqual(s.scoutTicketCount(.region(.kanto)), 1)
        XCTAssertNil(s.scoutDraw(for: .region(.kanto)))
    }

    func testNoTicketNoDraw() async {
        let s = store(tickets: [:])
        let drawn = await s.drawScout(.region(.kanto))
        XCTAssertNil(drawn)
    }

    // MARK: 알은 잡기 쉬움 값 그대로, 스카우트는 제곱근

    /// An egg rolls with `SpeciesRoll.pick`'s default weighting; the first pick follows the capture-rate weights.
    func testFirstPickFollowsCaptureRateWeights() {
        let candidates = [BaseSpecies(id: 1, captureRate: 255), BaseSpecies(id: 2, captureRate: 100),
                          BaseSpecies(id: 3, captureRate: 30)]
        var rng: any RandomNumberGenerator = SeededRNG(seed: 42)
        var counts: [Int: Int] = [:]
        let rolls = 40_000
        for _ in 0..<rolls {
            let id = SpeciesRoll.pick(from: candidates, isCollected: { _ in false }, rng: &rng)!.id
            counts[id, default: 0] += 1
        }
        let total = 385.0
        for c in candidates {
            let expected = Double(c.captureRate) / total
            XCTAssertEqual(Double(counts[c.id] ?? 0) / Double(rolls), expected, accuracy: 0.01, "id \(c.id)")
        }
    }

    private var spread: [BaseSpecies] {
        [BaseSpecies(id: 1, captureRate: 255), BaseSpecies(id: 2, captureRate: 45), BaseSpecies(id: 3, captureRate: 3)]
    }

    private func picked(_ weighting: SpeciesRoll.Weighting, _ value: UInt64, collected: Set<Int> = []) -> Int? {
        var rng: any RandomNumberGenerator = FixedRNG(value: value)
        return SpeciesRoll.pick(from: spread, weighting: weighting, isCollected: { collected.contains($0) }, rng: &rng)?.id
    }

    func testEggWeightsStayLinearInCaptureRate() {
        XCTAssertEqual(SpeciesRoll.Weighting.captureRate.base(255), 255)
        XCTAssertEqual(SpeciesRoll.Weighting.captureRate.base(3), 3)
        for (value, id) in [(0, 1), (254, 1), (255, 2), (299, 2), (300, 3), (302, 3)] as [(UInt64, Int)] {
            XCTAssertEqual(picked(.captureRate, value), id, "roll \(value)")
        }
    }

    func testScoutWeightsAreTheSquareRootOfCaptureRate() {
        // sqrt(255), sqrt(45), sqrt(3) scaled by 1000: 15969, 6708, 1732.
        for (value, id) in [(0, 1), (15_968, 1), (15_969, 2), (22_676, 2), (22_677, 3), (24_408, 3)] as [(UInt64, Int)] {
            XCTAssertEqual(picked(.sqrtCaptureRate, value), id, "roll \(value)")
        }
    }

    func testScoutSharesFollowTheSquareRoot() {
        var rng: any RandomNumberGenerator = SeededRNG(seed: 42)
        var counts: [Int: Int] = [:]
        let rolls = 40_000
        for _ in 0..<rolls {
            let id = SpeciesRoll.pick(from: spread, weighting: .sqrtCaptureRate, isCollected: { _ in false }, rng: &rng)!.id
            counts[id, default: 0] += 1
        }
        let roots = spread.map { Double($0.captureRate).squareRoot() }
        for (c, root) in zip(spread, roots) {
            XCTAssertEqual(Double(counts[c.id] ?? 0) / Double(rolls), root / roots.reduce(0, +), accuracy: 0.01, "id \(c.id)")
        }
    }

    func testScoutStillHalvesCollectedLines() {
        // Species 1 collected: 15969 / 2 = 7984, then species 2 holds 6708.
        XCTAssertEqual(picked(.sqrtCaptureRate, 7_983, collected: [1]), 1)
        XCTAssertEqual(picked(.sqrtCaptureRate, 7_984, collected: [1]), 2)
    }

    /// The scout draw is `drawDistinct` with the square-root weighting, not the egg weighting.
    func testScoutDrawUsesTheSquareRootWeighting() async throws {
        let index = try await ScoutProvider().baseSpeciesIndex()
        let kanto = index.filter { (1...151).contains($0.id) && PokemonAssets.isSupported(speciesID: $0.id) }
        var differsFromEgg = false
        for seed in UInt64(1)...20 {
            let s = store(seed: seed)
            let drawn = try XCTUnwrapAsync(await s.drawScout(.region(.kanto)))
            var rng: any RandomNumberGenerator = SeededRNG(seed: seed)
            let root = SpeciesRoll.drawDistinct(from: kanto, count: 10, weighting: .sqrtCaptureRate,
                                                isCollected: { _ in false }, rng: &rng)
            rng = SeededRNG(seed: seed)
            let egg = SpeciesRoll.drawDistinct(from: kanto, count: 10, isCollected: { _ in false }, rng: &rng)
            XCTAssertEqual(drawn, root, "seed \(seed)")
            if drawn != egg { differsFromEgg = true }
        }
        XCTAssertTrue(differsFromEgg, "the two weightings must give different draws for this test to mean anything")
    }

    func testCollectedLinesWeighHalf() {
        let candidates = [BaseSpecies(id: 1, captureRate: 100), BaseSpecies(id: 2, captureRate: 100)]
        var rng: any RandomNumberGenerator = SeededRNG(seed: 9)
        var first = 0
        let rolls = 30_000
        for _ in 0..<rolls where SpeciesRoll.pick(from: candidates, isCollected: { $0 == 1 }, rng: &rng)!.id == 1 {
            first += 1
        }
        XCTAssertEqual(Double(first) / Double(rolls), 1.0 / 3.0, accuracy: 0.01)
    }

    /// With the same generator state an egg hatches the species `SpeciesRoll.pick` names with the default weighting.
    func testEggHatchUsesTheDefaultRoll() async throws {
        let provider = ScoutProvider(ids: Array(1...60))
        let index = try await provider.baseSpeciesIndex()
        for seed in UInt64(1)...12 {
            let f = url()
            let json = "{\"economyVersion\":3,\"installBaselineSet\":true,\"usedSinceInstall\":1,\"spentTokens\":0,\"lastDate\":\"d\","
                + "\"active\":null,\"dex\":[],\"collectedFinals\":[],\"eggUsage\":\(PokemonBalance.eggHatchThreshold)}"
            try json.data(using: .utf8)!.write(to: f)
            let egg = CompanionStore(provider: provider, clock: { self.now }, fileURL: f, rng: SeededRNG(seed: seed))
            await egg.hatchIfNeeded()
            var rng: any RandomNumberGenerator = SeededRNG(seed: seed)
            let expected = SpeciesRoll.pick(from: index, isCollected: { _ in false }, rng: &rng)?.id
            XCTAssertEqual(egg.state.active?.baseID, expected, "seed \(seed)")
        }
    }

    // MARK: 닫아도 같은 후보

    func testReopeningShowsTheSameDraw() async throws {
        let s = store()
        let first = try XCTUnwrapAsync(await s.drawScout(.region(.kanto)))
        let again = await s.drawScout(.region(.kanto))
        XCTAssertEqual(again, first)
    }

    func testDrawSurvivesRestart() async throws {
        let f = url()
        let s1 = store(tickets: ["scout.johto": 1], seed: 3, file: f)
        let first = try XCTUnwrapAsync(await s1.drawScout(.region(.johto)))
        let s2 = CompanionStore(provider: ScoutProvider(offline: true), clock: { self.now },
                                fileURL: f, rng: SeededRNG(seed: 99))
        XCTAssertEqual(s2.scoutDraw(for: .region(.johto)), first)
        XCTAssertEqual(s2.scoutTicketCount(.region(.johto)), 1)
    }

    func testPendingDrawRoundTripsThroughEncodeDecode() throws {
        var st = CompanionState()
        st.scoutDraws = ["kanto": [1, 4, 7], "national": [25, 150]]
        st.scoutedEgg = true
        let round = try JSONDecoder().decode(CompanionState.self, from: JSONEncoder().encode(st))
        XCTAssertEqual(round.scoutDraws, st.scoutDraws)
        XCTAssertTrue(round.scoutedEgg)
    }

    func testOldSaveWithoutScoutFieldsLoads() throws {
        let json = #"{"installBaselineSet":true,"usedSinceInstall":900,"lastDate":"d","dex":[],"inventory":{"rareCandy":2}}"#
        let s = try JSONDecoder().decode(CompanionState.self, from: Data(json.utf8))
        XCTAssertEqual(s.scoutDraws, [:])
        XCTAssertFalse(s.scoutedEgg)
        XCTAssertEqual(s.inventory["rareCandy"], 2)
    }

    func testImportedSaveDropsForeignOrOversizedDraws() {
        var st = CompanionState()
        st.scoutDraws = ["kanto": [1, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 300], "nowhere": [1], "johto": [5]]
        let clean = SaveTransfer.sanitized(st).scoutDraws
        XCTAssertEqual(clean["kanto"], [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
        XCTAssertNil(clean["nowhere"])
        XCTAssertNil(clean["johto"], "5 is not a Johto species")
    }

    // MARK: 구매

    func testScoutIsPricedAboveTheUncommonEggAndBelowTheRareOne() {
        XCTAssertGreaterThan(ScoutTicket.price, FreshEgg.price(guaranteeing: .uncommon))
        XCTAssertLessThan(ScoutTicket.price, FreshEgg.price(guaranteeing: .rare))
    }

    func testBuyingAtExactPriceWorks() {
        let s = store(tickets: [:], used: ScoutTicket.price)
        XCTAssertTrue(s.buyScoutTicket(.national))
        XCTAssertEqual(s.availableTokens, 0)
    }

    func testBuyingChargesTheWalletAndFillsTheBag() {
        let s = store(tickets: [:], used: ScoutTicket.price * 2)
        XCTAssertTrue(s.buyScoutTicket(.region(.hoenn)))
        XCTAssertEqual(s.scoutTicketCount(.region(.hoenn)), 1)
        XCTAssertEqual(s.availableTokens, ScoutTicket.price)
        XCTAssertEqual(s.ownedScoutTickets.map(\.pool), [.region(.hoenn)])
        XCTAssertEqual(s.ownedItems.count, 0, "tickets are not ItemKind items")
    }

    func testCannotBuyWithoutEnoughTokens() {
        let s = store(tickets: [:], used: ScoutTicket.price - 1)
        XCTAssertFalse(s.buyScoutTicket(.national))
        XCTAssertEqual(s.scoutTicketCount(.national), 0)
        XCTAssertEqual(s.state.spentTokens, 0)
    }

    // MARK: 고르기

    func testPickingGivesAnEggOfThatSpeciesThatHatchesNormally() async throws {
        let file = url()
        let s = store(tickets: ["scout.kanto": 2], seed: 11, file: file)
        let drawn = try XCTUnwrapAsync(await s.drawScout(.region(.kanto)))
        let target = drawn[3]
        XCTAssertTrue(s.pickScout(.region(.kanto), speciesID: target))
        XCTAssertNil(s.state.active)
        XCTAssertEqual(s.state.pendingHatchID, target)
        XCTAssertEqual(s.state.eggUsage, 0)
        XCTAssertNil(s.state.eggTier)
        XCTAssertEqual(s.scoutTicketCount(.region(.kanto)), 1)
        XCTAssertNil(s.scoutDraw(for: .region(.kanto)), "a used draw is gone; the next ticket draws fresh")
        XCTAssertEqual(s.state.dex.count, 1, "the released Pokémon stays in the dex")

        // Incubate through the saved file, as a restart would, then hatch.
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["eggUsage"] = PokemonBalance.eggHatchThreshold
        try JSONSerialization.data(withJSONObject: json).write(to: file)
        let hatching = CompanionStore(provider: ScoutProvider(), clock: { self.now }, fileURL: file, rng: SeededRNG(seed: 2))
        await hatching.hatchIfNeeded()
        XCTAssertEqual(hatching.state.active?.baseID, target)
        XCTAssertFalse(hatching.state.scoutedEgg)
    }

    func testAPickWhileIncubatingQueuesTheChosenEgg() async throws {
        let s = store(active: false)
        let egg = s.state.eggID
        let drawn = try XCTUnwrapAsync(await s.drawScout(.region(.kanto)))
        XCTAssertTrue(s.canPickScout)
        XCTAssertTrue(s.pickScout(.region(.kanto), speciesID: drawn[1]))
        XCTAssertEqual(s.scoutTicketCount(.region(.kanto)), 0)
        XCTAssertNil(s.scoutDraw(for: .region(.kanto)))
        XCTAssertEqual(s.state.eggID, egg)
        XCTAssertEqual(s.state.eggQueue.map(\.egg.pendingHatchID), [drawn[1]])
        XCTAssertEqual(s.state.eggQueue.first?.shownSpeciesID, drawn[1])
    }

    // MARK: 여러 장 한 번에

    func testABatchDrawsOneRowPerTicketAndQueuesAnEggPerRowInRowOrder() async throws {
        let kanto = ScoutPool.region(.kanto)
        let s = store(tickets: ["scout.kanto": 3], active: false)
        let rows = try XCTUnwrapAsync(await s.drawScoutRows(kanto, count: 3))
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(s.scoutRows(kanto).map(\.ids), rows)
        let picks = rows.map { $0[0] }
        let override = rows[1][1]

        XCTAssertTrue(s.pickScouts(kanto, speciesIDs: [picks[0], override, picks[2]]))
        XCTAssertEqual(s.state.eggQueue.map(\.egg.pendingHatchID), [picks[0], override, picks[2]])
        XCTAssertTrue(s.state.eggQueue.allSatisfy(\.egg.scouted))
        XCTAssertEqual(s.scoutTicketCount(kanto), 0)
        XCTAssertTrue(s.scoutRows(kanto).isEmpty)
    }

    func testABatchWithOnePickOutsideItsRowUsesNoTicket() async throws {
        let kanto = ScoutPool.region(.kanto)
        let s = store(tickets: ["scout.kanto": 2])
        let rows = try XCTUnwrapAsync(await s.drawScoutRows(kanto, count: 2))
        let outsider = try XCTUnwrap(rows[0].first { !rows[1].contains($0) })
        let line = s.state.active

        XCTAssertFalse(s.pickScouts(kanto, speciesIDs: [rows[0][0], outsider]))
        XCTAssertEqual(s.scoutTicketCount(kanto), 2)
        XCTAssertEqual(s.scoutRows(kanto).map(\.ids), rows)
        XCTAssertEqual(s.state.active, line)
        XCTAssertTrue(s.state.eggQueue.isEmpty)
    }

    func testTheDefaultPickPrefersASpeciesMissingFromTheDexThenTheRarest() throws {
        let caterpie = 10, bulbasaur = 1, articuno = 144, zapdos = 145
        let s = store()
        s.speciesIndex = SpeciesIndex(entries: try [caterpie, bulbasaur, articuno, zapdos].map { try SpeciesFacts.indexEntry($0) })
        s.state.dex = [DexEntry(id: "seen", baseID: articuno, finalID: articuno, chainOrder: [articuno], rarity: .legendary,
                                caughtAt: now, isShiny: false, nature: .adamant,
                                profile: PokemonProfile.generate(seed: 1, instanceID: "seen"), names: nil)]
        XCTAssertEqual(s.defaultScoutPick(ScoutDraw(ids: [caterpie, articuno, bulbasaur, zapdos])), zapdos,
                       "the rarest one not yet in the dex")
        XCTAssertEqual(s.defaultScoutPick(ScoutDraw(ids: [caterpie, articuno, bulbasaur])), bulbasaur)
        XCTAssertEqual(s.defaultScoutPick(ScoutDraw(ids: [articuno])), articuno, "an owned one when nothing else is offered")
        let row = ScoutDraw(ids: [caterpie, articuno, bulbasaur, zapdos])
        XCTAssertEqual(s.defaultScoutPicks([row, row, ScoutDraw(ids: [zapdos])]), [zapdos, bulbasaur, zapdos],
                       "a later row skips a species an earlier row already picks while another missing one is offered")
    }

    func testPickMustComeFromTheDraw() async throws {
        let s = store()
        let drawn = try XCTUnwrapAsync(await s.drawScout(.region(.kanto)))
        let outsider = (1...151).first { !drawn.contains($0) }!
        XCTAssertFalse(s.pickScout(.region(.kanto), speciesID: outsider))
        XCTAssertNotNil(s.state.active)
        XCTAssertEqual(s.scoutTicketCount(.region(.kanto)), 1)
    }

    func testEachRegionKeepsItsOwnPendingDraw() async throws {
        let s = store(tickets: ["scout.kanto": 1, "scout.johto": 1])
        let kanto = try XCTUnwrapAsync(await s.drawScout(.region(.kanto)))
        let johto = try XCTUnwrapAsync(await s.drawScout(.region(.johto)))
        XCTAssertTrue(kanto.allSatisfy { (1...151).contains($0) })
        XCTAssertTrue(johto.allSatisfy { (152...251).contains($0) })
        XCTAssertEqual(s.scoutDraw(for: .region(.kanto)), kanto)
    }

    // MARK: 메타몽 위장은 산 종을 가리지 않는다

    func testScoutedEggNeverHatchesAsDisguisedDitto() async throws {
        // ZeroRNG makes the 1/128 disguise roll hit every time, so only the scout flag can stop it.
        let plain = url()
        try "{\"economyVersion\":3,\"installBaselineSet\":true,\"usedSinceInstall\":1,\"spentTokens\":0,\"lastDate\":\"d\",\"active\":null,"
            .appending("\"dex\":[],\"collectedFinals\":[],\"eggUsage\":\(PokemonBalance.eggHatchThreshold),\"pendingHatchID\":5}")
            .data(using: .utf8)!.write(to: plain)
        let control = CompanionStore(provider: ScoutProvider(), clock: { self.now }, fileURL: plain,
                                     rng: ZeroRNG(), dittoDisguiseRollingEnabled: true)
        await control.hatchIfNeeded()
        XCTAssertNotNil(control.state.active?.dittoDisguise, "control: the disguise roll is live")

        let scouted = url()
        try "{\"economyVersion\":3,\"installBaselineSet\":true,\"usedSinceInstall\":1,\"spentTokens\":0,\"lastDate\":\"d\",\"active\":null,"
            .appending("\"dex\":[],\"collectedFinals\":[],\"eggUsage\":\(PokemonBalance.eggHatchThreshold),\"pendingHatchID\":5,\"scoutedEgg\":true}")
            .data(using: .utf8)!.write(to: scouted)
        let s = CompanionStore(provider: ScoutProvider(), clock: { self.now }, fileURL: scouted,
                               rng: ZeroRNG(), dittoDisguiseRollingEnabled: true)
        await s.hatchIfNeeded()
        XCTAssertEqual(s.state.active?.baseID, 5)
        XCTAssertNil(s.state.active?.dittoDisguise)
    }

    func testScoutCategoryIsAlwaysInTheShopAndInTheBagOnlyWithTickets() {
        let none = store(tickets: [:])
        XCTAssertTrue(none.shopCategories.contains(.scout))
        XCTAssertFalse(none.bagCategories.contains(.scout))
        let some = store(tickets: ["scout.kanto": 1])
        XCTAssertEqual(some.bagCategories, [.scout])
    }

    // MARK: 기존 알 구매는 그대로

    func testRegularEggPurchaseIsNotMarkedAsScouted() {
        let s = store(tickets: [:])
        XCTAssertTrue(s.buyEgg(nil))
        XCTAssertFalse(s.state.scoutedEgg)
        XCTAssertNil(s.state.pendingHatchID)
    }
}

private func XCTUnwrapAsync<T>(_ value: T?, file: StaticString = #filePath, line: UInt = #line) throws -> T {
    try XCTUnwrap(value, file: file, line: line)
}
