import XCTest
@testable import PokeTokenBar

/// Kanto bases with regional forms, so a draw rolls a form for every candidate.
private struct RegionalScoutProvider: PokeProviding, SpeciesIndexProviding {
    static let ids = [19, 27, 37, 50, 52]

    func baseSpeciesIndex() async throws -> [BaseSpecies] {
        try Self.ids.map { BaseSpecies(id: $0, captureRate: try SpeciesFacts.fact($0).captureRate) }
    }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: baseSpeciesID,
                tree: EvoNode(speciesID: baseSpeciesID, children: [EvoNode(speciesID: baseSpeciesID + 1, children: [])]),
                rarity: .common, names: [baseSpeciesID: try SpeciesFacts.names(baseSpeciesID)])
    }
    func speciesIndex() async throws -> SpeciesIndex {
        SpeciesIndex(entries: try Self.ids.map { try SpeciesFacts.indexEntry($0) })
    }
}

@MainActor
final class ScoutFormTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private let kanto = ScoutPool.region(.kanto)

    private func store(seed: UInt64, file: URL? = nil) -> CompanionStore {
        let f = file ?? FileManager.default.temporaryDirectory.appendingPathComponent("scout-form-\(UUID()).json")
        if file == nil {
            var state = CompanionState()
            state.installBaselineSet = true
            state.usedSinceInstall = 50_000_000_000
            state.inventory = [kanto.inventoryKey: 1]
            state.active = MonState(baseID: 10, pathIDs: [10], stageIndex: 0, usedAtStage: 0, rarity: .common, totalForms: 3)
            try? JSONEncoder().encode(state).write(to: f)
        }
        return CompanionStore(provider: RegionalScoutProvider(), clock: { self.now }, fileURL: f, rng: SeededRNG(seed: seed))
    }

    private func hatch(_ s: CompanionStore) async {
        s.state.eggUsage = PokemonBalance.eggHatchThreshold
        await s.hatchIfNeeded()
    }

    func testEveryCandidateHatchesInTheFormItsCardShows() async throws {
        var regionalHatched = 0
        for seed in UInt64(1)...24 {
            for index in RegionalScoutProvider.ids.indices {
                let s = store(seed: seed)
                await s.loadSpeciesIndexIfNeeded()
                let drawn = await s.drawScout(kanto)
                let ids = try XCTUnwrap(drawn)
                let pick = try XCTUnwrap(s.scoutPicks(kanto, ids).first { $0.id == ids[index] })
                let shown = try XCTUnwrap(pick.species.form, "a line with forms shows one on its card")
                XCTAssertTrue(s.pickScout(kanto, speciesID: pick.id))
                XCTAssertEqual(s.state.pendingForm, shown, "seed \(seed) #\(pick.id)")
                await hatch(s)
                XCTAssertEqual(s.state.active?.baseID, pick.id)
                XCTAssertEqual(s.state.active?.form, shown, "seed \(seed) #\(pick.id) hatched another form")
                if !PokemonForm.isDefault(shown, speciesID: pick.id) { regionalHatched += 1 }
            }
        }
        XCTAssertGreaterThan(regionalHatched, 0, "some card must show a regional form, or this test never reaches it")
    }

    func testARegionalCardNamesAndTypesThatForm() async throws {
        for seed in UInt64(1)...40 {
            let s = store(seed: seed)
            s.setLanguage(.en)
            await s.loadSpeciesIndexIfNeeded()
            let drawn = await s.drawScout(kanto)
            let ids = try XCTUnwrap(drawn)
            guard let vulpix = s.scoutPicks(kanto, ids).first(where: { $0.id == 37 }),
                  vulpix.species.form?.rawValue == "alola" else { continue }
            XCTAssertNotEqual(vulpix.species.name, "Vulpix", "the card names the Alolan form")
            XCTAssertEqual(vulpix.types, s.types(speciesID: 37, form: vulpix.species.form, gender: nil))
            XCTAssertTrue(vulpix.types.contains("ice"), "\(vulpix.types)")
            return
        }
        XCTFail("no seed drew an Alolan Vulpix")
    }

    func testTheShownFormSurvivesARestart() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("scout-form-\(UUID()).json")
        var state = CompanionState()
        state.installBaselineSet = true
        state.usedSinceInstall = 50_000_000_000
        state.inventory = [kanto.inventoryKey: 1]
        state.active = MonState(baseID: 10, pathIDs: [10], stageIndex: 0, usedAtStage: 0, rarity: .common, totalForms: 3)
        try JSONEncoder().encode(state).write(to: file)
        let first = store(seed: 3, file: file)
        let drawn = await first.drawScout(kanto)
        let ids = try XCTUnwrap(drawn)
        let shown = ids.map { first.scoutForm(kanto, speciesID: $0) }
        let reopened = store(seed: 99, file: file)
        XCTAssertEqual(ids.map { reopened.scoutForm(kanto, speciesID: $0) }, shown)
    }

    func testADrawSavedBeforeFormsWereStoredHatchesTheDefaultFormItShows() async throws {
        let s = store(seed: 4)
        s.state.scoutDraws[kanto.key] = [37]
        s.state.scoutDrawForms = [:]
        let shown = s.scoutForm(kanto, speciesID: 37)
        XCTAssertTrue(PokemonForm.isDefault(shown, speciesID: 37))
        XCTAssertTrue(s.pickScout(kanto, speciesID: 37))
        await hatch(s)
        XCTAssertEqual(s.state.active?.form, shown)
    }

    func testAScoutedEggWaitingInThePartyHatchesInTheFormItsCardShows() async throws {
        for seed in UInt64(1)...40 {
            let s = store(seed: seed)
            await s.loadSpeciesIndexIfNeeded()
            let drawn = await s.drawScout(kanto)
            let ids = try XCTUnwrap(drawn)
            guard let pick = s.scoutPicks(kanto, ids).first(where: {
                !PokemonForm.isDefault($0.species.form, speciesID: $0.id)
            }) else { continue }
            XCTAssertTrue(s.pickScout(kanto, speciesID: pick.id))
            let egg = try XCTUnwrap(s.state.eggID)
            s.stashLineEgg()
            XCTAssertEqual(s.state.storedEggs[egg]?.pendingForm, pick.species.form)
            XCTAssertTrue(s.setMain(egg))
            XCTAssertEqual(s.state.pendingHatchID, pick.id)
            XCTAssertTrue(s.state.scoutedEgg)
            await hatch(s)
            XCTAssertEqual(s.state.active?.baseID, pick.id)
            XCTAssertEqual(s.state.active?.form, pick.species.form)
            return
        }
        XCTFail("no seed drew a regional form")
    }

    func testAPickClearsTheDrawnForms() async throws {
        let s = store(seed: 5)
        let drawn = await s.drawScout(kanto)
        let ids = try XCTUnwrap(drawn)
        XCTAssertNotNil(s.state.scoutDrawForms[kanto.key])
        XCTAssertTrue(s.pickScout(kanto, speciesID: ids[0]))
        XCTAssertNil(s.state.scoutDrawForms[kanto.key])
    }

    func testImportKeepsOnlyHatchableFormsOfDrawnCandidates() {
        var state = CompanionState()
        state.scoutDraws = ["kanto": [37, 52]]
        state.scoutDrawForms = ["kanto": ["37": PokemonForm(rawValue: "alola"), "52": PokemonForm(rawValue: "nowhere"),
                                          "19": PokemonForm(rawValue: "alola")],
                                "johto": ["37": PokemonForm(rawValue: "alola")]]
        let clean = SaveTransfer.sanitized(state).scoutDrawForms
        XCTAssertEqual(clean, ["kanto": ["37": PokemonForm(rawValue: "alola")]])
    }
}
