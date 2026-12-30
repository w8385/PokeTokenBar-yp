import XCTest
@testable import PokeTokenBar

/// Each line's grade comes from `SpeciesGrades` alone: draw weight, premium-egg candidates and the badge.
@MainActor
final class SpeciesGradeTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    // MARK: The table

    /// Base lines are the national dex minus every species something evolves into, per the PokéAPI snapshot.
    func testEveryBaseLineHasExactlyOneGradeAndDittoHasNone() throws {
        struct Step: Decodable { let species: Int }
        let evolved = Set(try fixture("evolution-steps", as: [Step].self).map(\.species))
        // The snapshot lists Manaphy (490) as bred from Phione; it is its own line.
        let bases = Set(1...1025).subtracting(evolved).subtracting([PokemonOdds.dittoSpeciesID]).union([490])
        let listed = [SpeciesGrades.common, SpeciesGrades.uncommon, SpeciesGrades.rare, SpeciesGrades.legendary]
            .flatMap { $0 }

        XCTAssertEqual(listed.count, 540)
        XCTAssertEqual(listed.count, Set(listed).count, "a line is listed under two grades")
        XCTAssertEqual(Set(listed), bases)
        XCTAssertNil(SpeciesGrades.grade(baseID: PokemonOdds.dittoSpeciesID))
        XCTAssertEqual(Rarity.ofLine(baseID: PokemonOdds.dittoSpeciesID), .rare)
    }

    func testTheLegendaryGradeIsExactlyTheFlaggedLegendaryAndMythicalLines() throws {
        let flagged = try fixture("legendary-base-lines", as: [Int].self)
        XCTAssertEqual(flagged.count, 88)
        XCTAssertEqual(SpeciesGrades.legendary.sorted(), flagged)
    }

    // MARK: Draw weight

    func testEveryLineOfAGradeWeighsTheSame() {
        for (id, grade) in SpeciesGrades.byBaseID {
            XCTAssertEqual(Rarity.ofLine(baseID: id).drawWeight, grade.drawWeight, "id \(id)")
        }
        XCTAssertEqual(Rarity.allCases.map(\.drawWeight), [100, 50, 30, 4])
    }

    /// Counts the real roll over every value of one full cycle, so the shares are exact.
    func testPlainEggSharesWithNothingCollected() {
        let index = SpeciesGrades.byBaseID.keys.sorted().map { BaseSpecies(id: $0) }
        var rng: any RandomNumberGenerator = SequentialRNG()
        var drawn: [Rarity: Int] = [:]
        for _ in 0..<31_172 {
            let id = SpeciesRoll.pick(from: index, isCollected: { _ in false }, rng: &rng)!.id
            drawn[Rarity.ofLine(baseID: id), default: 0] += 1
        }
        XCTAssertEqual(drawn, [.common: 20_400, .uncommon: 7_450, .rare: 2_970, .legendary: 352])
    }

    func testPremiumEggCandidatesPerGrade() {
        func candidates(atLeast tier: Rarity) -> Int {
            SpeciesGrades.byBaseID.values.filter { $0.sortRank >= tier.sortRank }.count
        }
        XCTAssertEqual(candidates(atLeast: .common), 540)
        XCTAssertEqual(candidates(atLeast: .uncommon), 336)
        XCTAssertEqual(candidates(atLeast: .rare), 187)
    }

    // MARK: Ditto

    func testDittoHidesInOneOf128CommonHatchesBeforeThePlayerOwnsOne() async {
        let disguise = await disguiseOfAHatch(roll: 128, owningDitto: false)
        XCTAssertEqual(disguise, 10)
    }

    func testDittoHidesInOneOf256CommonHatchesOnceOneIsInThePokedex() async {
        let at128 = await disguiseOfAHatch(roll: 128, owningDitto: true)
        XCTAssertNil(at128)
        let at256 = await disguiseOfAHatch(roll: 256, owningDitto: true)
        XCTAssertEqual(at256, 10)
    }

    // MARK: Pokémon saved under the old grades

    /// Charmander was saved as uncommon and is rare now. It keeps the uncommon growth cost.
    func testASavedPokemonShowsTheNewGradeAndKeepsItsProgressAndThreshold() throws {
        let file = TestScratch.file("grade-saved", extension: "json")
        let active = #"{"baseID":4,"pathIDs":[4],"stageIndex":0,"usedAtStage":2000000,"rarity":"uncommon","totalForms":3}"#
        try save(to: file, active: active, dex: "")
        let store = self.store(at: file)
        let threshold = PokemonBalance.phaseThreshold(rarity: .uncommon, totalForms: 3, stageIndex: 0)

        XCTAssertEqual(store.rarity, .rare)
        XCTAssertEqual(store.collectedDexSpecies(groupForms: true).map(\.rarity), [.rare])
        XCTAssertEqual(store.activeDexEntry?.shownRarity, .rare)
        XCTAssertEqual(store.state.active?.phaseThreshold, threshold)
        XCTAssertEqual(store.state.active?.usedAtStage, 2_000_000)

        let written = try JSONDecoder().decode(CompanionState.self, from: JSONEncoder().encode(store.state))
        XCTAssertEqual(written.active?.rarity, .uncommon, "the save keeps the stored grade")
    }

    func testTwoCopiesSavedUnderDifferentGradesShowOne() throws {
        let file = TestScratch.file("grade-copies", extension: "json")
        let dex = [("a", "uncommon"), ("b", "rare")].map { id, rarity in
            #"{"id":"\#(id)","baseID":4,"finalID":4,"chainOrder":[4],"rarity":"\#(rarity)","isShiny":false}"#
        }.joined(separator: ",")
        try save(to: file, active: "null", dex: dex)
        let store = self.store(at: file)

        XCTAssertEqual(store.state.dex.map(\.rarity), [.uncommon, .rare])
        XCTAssertEqual(store.state.dex.map(\.shownRarity), [.rare, .rare])
        XCTAssertEqual(store.boxIndividuals.map(\.entry.shownRarity), [.rare, .rare])
    }

    // MARK: Fixtures

    private func fixture<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/\(name).json")
        return try JSONDecoder().decode(type, from: Data(contentsOf: file))
    }

    private func save(to file: URL, active: String, dex: String) throws {
        let json = "{\"economyVersion\":3,\"installBaselineSet\":true,\"usedSinceInstall\":10000000,\"spentTokens\":0,"
            + "\"lastDate\":\"d\",\"active\":\(active),\"dex\":[\(dex)],\"collectedFinals\":[],"
            + "\"eggUsage\":\(PokemonBalance.eggHatchThreshold)}"
        try Data(json.utf8).write(to: file)
    }

    private func store(at file: URL, rng: any RandomNumberGenerator = SeededRNG(seed: 1),
                       rollsDitto: Bool = false) -> CompanionStore {
        CompanionStore(provider: CommonLineProvider(), clock: { self.now }, fileURL: file, rng: rng,
                       dittoDisguiseRollingEnabled: rollsDitto)
    }

    /// Hatches Caterpie with every RNG roll fixed to `roll`, and returns what a disguised Ditto would pose as.
    private func disguiseOfAHatch(roll: UInt64, owningDitto: Bool) async -> Int? {
        let file = TestScratch.file("grade-ditto", extension: "json")
        let ditto = #"{"id":"d","baseID":132,"finalID":132,"chainOrder":[132],"rarity":"rare","isShiny":false}"#
        try? save(to: file, active: "null", dex: owningDitto ? ditto : "")
        let store = self.store(at: file, rng: RepeatingRNG(value: roll), rollsDitto: true)
        await store.hatchIfNeeded()
        XCTAssertEqual(store.state.active?.baseID, 10)
        return store.state.active?.dittoDisguise
    }
}

private struct CommonLineProvider: PokeProviding {
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [BaseSpecies(id: 10)] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { BaseSpecies(id: id) }
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: baseSpeciesID,
                tree: EvoNode(speciesID: baseSpeciesID, children: [EvoNode(speciesID: baseSpeciesID + 1, children: [])]),
                rarity: .common, names: [:])
    }
}

private struct SequentialRNG: RandomNumberGenerator {
    private var value: UInt64 = 0
    mutating func next() -> UInt64 {
        defer { value += 1 }
        return value
    }
}

private struct RepeatingRNG: RandomNumberGenerator {
    let value: UInt64
    mutating func next() -> UInt64 { value }
}
