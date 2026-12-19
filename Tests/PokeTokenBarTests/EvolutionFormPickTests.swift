import XCTest
@testable import PokeTokenBar

private let normal = PokemonForm("normal"), ownTempo = PokemonForm("own-tempo")
private let midday = PokemonForm("midday"), midnight = PokemonForm("midnight"), dusk = PokemonForm("dusk")
private let amped = PokemonForm("amped"), lowKey = PokemonForm("low-key")
private let redStriped = PokemonForm("red-striped"), blueStriped = PokemonForm("blue-striped")
private let whiteStriped = PokemonForm("white-striped")
private let counterfeit = PokemonForm("counterfeit"), artisan = PokemonForm("artisan")
private let unremarkable = PokemonForm("unremarkable"), masterpiece = PokemonForm("masterpiece")

private func at(minute: Int, second: Int = 0) -> Date {
    Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 12, minute: minute, second: second))!
}

private func context(_ speciesID: Int, form: PokemonForm?, at date: Date = at(minute: 3), nature: PokemonNature? = nil,
                     bag: [ItemKind: Int] = [:]) -> EvolutionContext {
    var ctx = EvolutionContext()
    ctx.form = PokemonForm.resolved(speciesID: speciesID, form: form)
    ctx.period = DayPeriod.at(date)
    ctx.isDusk = DayPeriod.isDusk(date)
    ctx.nature = nature
    ctx.bag = bag
    return ctx
}

private func rule(_ species: Int) throws -> EvolutionRule { try XCTUnwrap(EvolutionRules.rule(for: species)) }

final class EvolutionFormPickRuleTests: XCTestCase {
    func testDuskIsTheLastTwoMinutesOfEachDay() {
        XCTAssertFalse(DayPeriod.isDusk(at(minute: 7, second: 59)))
        XCTAssertTrue(DayPeriod.isDusk(at(minute: 8)))
        XCTAssertTrue(DayPeriod.isDusk(at(minute: 9, second: 59)))
        XCTAssertFalse(DayPeriod.isDusk(at(minute: 10)), "night has begun")
        XCTAssertTrue(DayPeriod.isDusk(at(minute: 28, second: 30)))
        XCTAssertFalse(DayPeriod.isDusk(at(minute: 38, second: 30)), "the end of a night is not dusk")
    }

    func testRockruffBecomesTheLycanrocOfThePeriodItEvolvesIn() throws {
        let lycanroc = try rule(745)
        for form in [nil, normal] {
            for (minute, expected) in [(3, midday), (9, midday), (15, midnight)] {
                let ctx = context(744, form: form, at: at(minute: minute))
                let path = try XCTUnwrap(lycanroc.pathOpenByItself(in: ctx), "\(String(describing: form)) :\(minute)")
                XCTAssertEqual(lycanroc.form(through: path, in: ctx), expected, ":\(minute)")
            }
        }
    }

    func testOwnTempoRockruffWaitsForDuskAndBecomesDuskLycanroc() throws {
        let lycanroc = try rule(745)
        for minute in [3, 7, 10, 15] {
            let ctx = context(744, form: ownTempo, at: at(minute: minute))
            XCTAssertFalse(lycanroc.isOpen(in: ctx), ":\(minute)")
            XCTAssertEqual(lycanroc.block(in: ctx), .dusk, ":\(minute)")
            XCTAssertFalse(lycanroc.waitsOnPlayer(in: ctx), "the clock opens it")
        }
        let ctx = context(744, form: ownTempo, at: at(minute: 9))
        let path = try XCTUnwrap(lycanroc.pathOpenByItself(in: ctx))
        XCTAssertEqual(lycanroc.form(through: path, in: ctx), dusk)
    }

    func testToxtricityTakesTheFormOfItsNatureAndANatureLessToxelKeepsItsOwn() throws {
        let toxtricity = try rule(849)
        XCTAssertTrue(toxtricity.paths.isEmpty)
        XCTAssertEqual(toxtricity.form(through: [], in: context(848, form: amped, nature: .modest)), lowKey)
        XCTAssertEqual(toxtricity.form(through: [], in: context(848, form: amped, nature: .adamant)), amped)
        XCTAssertNil(toxtricity.form(through: [], in: context(848, form: amped, nature: nil)))
        let lowKeyNatures = PokemonNature.allCases.filter {
            toxtricity.form(through: [], in: context(848, form: nil, nature: $0)) == lowKey
        }
        XCTAssertEqual(Set(lowKeyNatures), [.lonely, .bold, .relaxed, .timid, .serious, .modest, .mild, .quiet, .bashful,
                                            .calm, .gentle, .careful])
    }

    func testBasculegionGrowsOnlyFromWhiteStripedBasculin() throws {
        let children = [EvoNode(speciesID: 902, children: [])]
        XCTAssertEqual(EvolutionRules.admitted(children, from: 550, form: whiteStriped).map(\.speciesID), [902])
        for form in [nil, redStriped, blueStriped] {
            XCTAssertEqual(EvolutionRules.admitted(children, from: 550, form: form).map(\.speciesID), [],
                           "\(String(describing: form))")
        }
        XCTAssertEqual(EvolutionRules.fromForms[902], [whiteStriped])
    }

    func testSinistchaNeedsTheTeacupThatFitsItsPoltchageist() throws {
        let sinistcha = try rule(1013)
        let both: [ItemKind: Int] = [.unremarkableTeacup: 1, .masterpieceTeacup: 1]
        for (form, expected) in [(counterfeit, unremarkable), (artisan, masterpiece)] {
            let ctx = context(1012, form: form, bag: both)
            let path = try XCTUnwrap(sinistcha.openPath(in: ctx))
            XCTAssertEqual(sinistcha.form(through: path, in: ctx), expected)
        }
        XCTAssertNil(sinistcha.openPath(in: context(1012, form: artisan, bag: [.unremarkableTeacup: 1])))
        XCTAssertNil(sinistcha.openPath(in: context(1012, form: counterfeit, bag: [.masterpieceTeacup: 1])))
    }

    func testEggsDrawRockruffAndPoltchageistFormsButNeverAFormTheEvolutionPicks() {
        XCTAssertEqual(PokemonForm.hatchForms(baseID: 744), [normal, ownTempo])
        XCTAssertEqual(PokemonForm.lineWeight(baseID: 744, form: normal), 3)
        XCTAssertEqual(PokemonForm.lineWeight(baseID: 744, form: ownTempo), 1)
        XCTAssertEqual(PokemonForm.hatchForms(baseID: 1012), [counterfeit, artisan])
        XCTAssertEqual(PokemonForm.hatchForms(baseID: 848), [])
        XCTAssertEqual(PokemonForm.hatchForms(baseID: 550), [redStriped, blueStriped, whiteStriped])
    }

    func testEachNewFormUploadsItsShowdownVarietyWithItsOwnBattleData() throws {
        let varieties: [(Int, PokemonForm, Int?)] = [
            (744, normal, nil), (744, ownTempo, 10151), (745, midday, nil), (745, midnight, 10126), (745, dusk, 10152),
            (849, amped, nil), (849, lowKey, 10184), (550, whiteStriped, 10247), (1012, artisan, nil),
            (1013, masterpiece, nil),
        ]
        for (speciesID, form, pokemonID) in varieties {
            XCTAssertEqual(PokemonForm.varietyID(speciesID: speciesID, form: form, gender: nil), pokemonID,
                           "#\(speciesID) \(form.rawValue)")
        }
        let battle: [(Int, [String], [Int], [String])] = [
            (10151, ["rock"], [45, 65, 40, 30, 40, 60], ["own-tempo"]),
            (10126, ["rock"], [85, 115, 75, 55, 75, 82], ["keen-eye", "vital-spirit", "no-guard"]),
            (10152, ["rock"], [75, 117, 65, 55, 65, 110], ["tough-claws"]),
            (10184, ["electric", "poison"], [75, 98, 70, 114, 70, 75], ["punk-rock", "minus", "technician"]),
            (10247, ["water"], [70, 92, 65, 80, 55, 98], ["rattled", "adaptability", "mold-breaker"]),
        ]
        for (pokemonID, types, stats, abilities) in battle {
            let data = try XCTUnwrap(FormBattleData.byPokemonID[pokemonID], "#\(pokemonID)")
            XCTAssertEqual(data.types, types, "#\(pokemonID)")
            XCTAssertEqual(PokemonStatCalculator.order.map { data.baseStats[$0] ?? 0 }, stats, "#\(pokemonID)")
            XCTAssertEqual(data.abilities.map(\.name), abilities, "#\(pokemonID)")
        }
    }
}

private final class Clock: @unchecked Sendable { var now = at(minute: 3) }

private let lines: [Int: EvoLine] = [
    744: EvoLine(baseID: 744, tree: EvoNode(speciesID: 744, children: [EvoNode(speciesID: 745, children: [])]),
                 rarity: .uncommon, names: [:]),
    848: EvoLine(baseID: 848, tree: EvoNode(speciesID: 848, children: [EvoNode(speciesID: 849, children: [])]),
                 rarity: .uncommon, names: [:]),
    550: EvoLine(baseID: 550, tree: EvoNode(speciesID: 550, children: [EvoNode(speciesID: 902, children: [])]),
                 rarity: .uncommon, names: [:]),
    891: EvoLine(baseID: 891, tree: EvoNode(speciesID: 891, children: [EvoNode(speciesID: 892, children: [])]),
                 rarity: .uncommon, names: [:]),
    1012: EvoLine(baseID: 1012, tree: EvoNode(speciesID: 1012, children: [EvoNode(speciesID: 1013, children: [], methods: [
        EvoMethod(trigger: "use-item", item: "unremarkable-teacup"),
        EvoMethod(trigger: "use-item", item: "masterpiece-teacup"),
    ])]), rarity: .uncommon, names: [:]),
]

private struct FormPickProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        guard let line = lines[baseSpeciesID] else { throw URLError(.fileDoesNotExist) }
        return line
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

@MainActor
final class EvolutionFormPickStoreTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    nonisolated(unsafe) private var suites: [String] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    private func store(_ state: CompanionState, clock: Clock = Clock()) throws -> CompanionStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("form-pick-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        paths.append(dir)
        let file = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let suite = TestScratch.suiteName("form-pick")
        suites.append(suite)
        return CompanionStore(provider: FormPickProvider(), clock: { clock.now }, fileURL: file, rng: SeededRNG(seed: 1),
                              dittoDisguiseRollingEnabled: false,
                              defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
    }

    private func raising(_ baseID: Int, plan: [Int], form: PokemonForm?, nature: PokemonNature? = .hardy,
                         clock: Clock = Clock()) async throws -> CompanionStore {
        var state = CompanionState()
        state.installBaselineSet = true
        state.active = MonState(baseID: baseID, pathIDs: [baseID], plannedPathIDs: plan, stageIndex: 0, usedAtStage: 0,
                                rarity: .uncommon, totalForms: plan.count, nature: nature,
                                profile: PokemonProfile.generate(seed: 3, instanceID: "a"), form: form)
        let s = try store(state, clock: clock)
        try await waitUntil("the line to load") {
            if s.currentLine != nil { return true }
            s.update(todayTokensByProvider: [:], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                     limitWarning: false, hasUsageData: false)
            return false
        }
        return s
    }

    private func uploaded(_ s: CompanionStore) -> Int? { PartyBuilder.party(from: s.state).first?.pokemonID }

    func testARaisedRockruffBecomesTheLycanrocOfThePeriod() async throws {
        for (minute, form, pokemonID) in [(3, midday, 745), (15, midnight, 10126)] {
            let clock = Clock()
            clock.now = at(minute: minute)
            let s = try await raising(744, plan: [744, 745], form: normal, clock: clock)
            s.applyUsage(s.tokensToNext)
            XCTAssertEqual(s.currentSpeciesID, 745, ":\(minute)")
            XCTAssertEqual(s.state.active?.form, form, ":\(minute)")
            XCTAssertEqual(uploaded(s), pokemonID, ":\(minute)")
        }
    }

    func testAnOwnTempoRockruffWaitsForDuskThenBecomesDuskLycanroc() async throws {
        let clock = Clock()
        let s = try await raising(744, plan: [744, 745], form: ownTempo, clock: clock)
        XCTAssertEqual(uploaded(s), 10151)
        s.applyUsage(s.tokensToNext)
        XCTAssertEqual(s.currentSpeciesID, 744, "midday is not dusk")
        clock.now = at(minute: 15)
        s.applyUsage(1)
        XCTAssertEqual(s.currentSpeciesID, 744, "night is not dusk")
        clock.now = at(minute: 28, second: 30)
        s.applyUsage(1)
        XCTAssertEqual(s.currentSpeciesID, 745)
        XCTAssertEqual(s.state.active?.form, dusk)
        XCTAssertEqual(uploaded(s), 10152)
    }

    func testToxelTakesTheToxtricityFormOfItsNature() async throws {
        for (nature, form, pokemonID) in [(PokemonNature.modest, lowKey, 10184), (.adamant, amped, 849)] {
            let s = try await raising(848, plan: [848, 849], form: nil, nature: nature)
            s.applyUsage(s.tokensToNext)
            XCTAssertEqual(s.currentSpeciesID, 849, "\(nature)")
            XCTAssertEqual(s.state.active?.form, form, "\(nature)")
            XCTAssertEqual(uploaded(s), pokemonID, "\(nature)")
        }
    }

    func testTheHomeLineDrawsTheNextFormTheEvolutionGives() async throws {
        let raised: [(base: Int, form: PokemonForm?, nature: PokemonNature, minute: Int, tower: String?)] = [
            (848, nil, .modest, 3, nil), (848, nil, .adamant, 3, nil),
            (744, normal, .hardy, 15, nil), (744, ownTempo, .hardy, 3, nil),
            (891, nil, .hardy, 3, "waters"), (891, nil, .hardy, 3, "darkness"),
        ]
        for mon in raised {
            let child = mon.base + 1
            let clock = Clock()
            clock.now = at(minute: mon.minute)
            let s = try await raising(mon.base, plan: [mon.base, child], form: mon.form, nature: mon.nature,
                                      clock: clock)
            s.state.active?.evolution.tower = mon.tower
            let shown = try XCTUnwrap(s.lineNodes.last)
            XCTAssertEqual(shown.content, .species(child))
            let drawn = PokemonForm.resolved(speciesID: child, form: shown.form ?? s.currentForm)
            if mon.form == ownTempo { clock.now = at(minute: 9) }
            s.applyUsage(s.tokensToNext)
            XCTAssertEqual(s.currentSpeciesID, child, "\(mon)")
            XCTAssertEqual(drawn, PokemonForm.resolved(speciesID: child, form: s.state.active?.form), "\(mon)")
        }
    }

    func testANatureLessToxelBecomesAmpedToxtricity() async throws {
        let s = try await raising(848, plan: [848, 849], form: nil, nature: nil)
        s.applyUsage(s.tokensToNext)
        XCTAssertEqual(s.currentSpeciesID, 849)
        XCTAssertEqual(PokemonForm.resolved(speciesID: 849, form: s.state.active?.form), amped)
        XCTAssertEqual(uploaded(s), 849)
    }

    func testAWhiteStripedBasculinKeepsItsBasculegionPlanAndOthersAreReplannedToGraduate() async throws {
        let white = try await raising(550, plan: [550, 902], form: whiteStriped)
        XCTAssertEqual(white.state.active?.plannedPathIDs, [550, 902])
        XCTAssertEqual(uploaded(white), 10247)
        for form in [redStriped, blueStriped] {
            let s = try await raising(550, plan: [550, 902], form: form)
            XCTAssertEqual(s.state.active?.plannedPathIDs, [550], "\(form.rawValue)")
            XCTAssertEqual(s.state.active?.totalForms, 1, "\(form.rawValue)")
            s.applyUsage(s.tokensToNext)
            XCTAssertNil(s.state.active, "\(form.rawValue) graduates as Basculin")
            XCTAssertEqual(s.state.dex.last?.finalID, 550, "\(form.rawValue)")
        }
    }

    func testAPoltchageistEvolvesOnlyWithItsOwnTeacupIntoTheMatchingSinistcha() async throws {
        for (form, fits, wrong, sinistcha) in [(counterfeit, ItemKind.unremarkableTeacup, ItemKind.masterpieceTeacup, unremarkable),
                                               (artisan, .masterpieceTeacup, .unremarkableTeacup, masterpiece)] {
            let s = try await raising(1012, plan: [1012], form: form)
            s.state.inventory[fits.rawValue] = 1
            s.state.inventory[wrong.rawValue] = 1
            XCTAssertEqual(s.useEvolutionStone(wrong), .notReady, form.rawValue)
            XCTAssertEqual(s.itemCount(wrong), 1, "the wrong teacup stays in the bag")
            XCTAssertEqual(s.currentSpeciesID, 1012)
            XCTAssertEqual(s.useEvolutionStone(fits), .evolved, form.rawValue)
            XCTAssertEqual(s.currentSpeciesID, 1013)
            XCTAssertEqual(s.state.active?.form, sinistcha)
            XCTAssertEqual(s.itemCount(fits), 0)
        }
    }

    func testOwnedLycanrocToxtricityAndBasculegionKeepTheFormsTheyHad() throws {
        var state = CompanionState()
        state.installBaselineSet = true
        let date = Date(timeIntervalSince1970: 0)
        state.dex = [
            DexEntry(id: "l", baseID: 744, finalID: 745, chainOrder: [744, 745], rarity: .uncommon, caughtAt: date),
            DexEntry(id: "t", baseID: 848, finalID: 849, chainOrder: [848, 849], rarity: .uncommon, caughtAt: date,
                     nature: .modest),
            DexEntry(id: "b", baseID: 550, finalID: 902, chainOrder: [550, 902], rarity: .uncommon, caughtAt: date,
                     form: redStriped),
            DexEntry(id: "n", baseID: 744, finalID: 745, chainOrder: [744, 745], rarity: .uncommon, caughtAt: date,
                     form: midnight),
        ]
        let s = try store(state)
        func entry(_ id: String) throws -> DexEntry { try XCTUnwrap(s.state.dex.first { $0.id == id }) }
        XCTAssertEqual(PokemonForm.resolved(speciesID: 745, form: try entry("l").form), midday)
        XCTAssertEqual(PokemonForm.varietyID(speciesID: 745, form: try entry("l").form, gender: nil), nil)
        XCTAssertEqual(PokemonForm.resolved(speciesID: 849, form: try entry("t").form), amped)
        XCTAssertEqual(PokemonForm.varietyID(speciesID: 849, form: try entry("t").form, gender: nil), nil)
        XCTAssertEqual(try entry("b").finalID, 902)
        XCTAssertEqual(try entry("n").form, midnight, "a picked form survives the save round trip")
    }
}

final class EvolutionFormPickBoxTests: StoredLineHarness {
    private func boxedRockruff(form: PokemonForm?, at date: Date) async throws -> CompanionStore {
        now = date
        var state = baseState()
        var rockruff = storedMon("rockruff", path: [744, 745])
        rockruff.form = form
        rockruff.usedAtStage = rockruff.phaseThreshold
        store(rockruff, in: &state)
        let store = try makeStore(state)
        await store.checkPartyEvolution()
        return store
    }

    private func released(_ store: CompanionStore, _ id: String) throws -> DexEntry {
        try XCTUnwrap(store.state.dex.first { $0.id == id })
    }

    func testABoxRockruffTakesTheFormOfThePeriodItEvolvesIn() async throws {
        for (date, form) in [(at(minute: 3), midday), (at(minute: 13), midnight)] {
            let store = try await boxedRockruff(form: nil, at: date)
            let mon = try storedMon(store, "rockruff")
            XCTAssertEqual(mon.currentID, 745)
            XCTAssertEqual(mon.form, form)
            XCTAssertEqual(try released(store, "rockruff").form, form, "the Box line's Pokédex record follows")
        }
    }

    func testABoxOwnTempoRockruffWaitsForDuskAndBecomesDusk() async throws {
        for minute in [3, 13] {
            let store = try await boxedRockruff(form: ownTempo, at: at(minute: minute))
            XCTAssertEqual(try storedMon(store, "rockruff").currentID, 744, "minute \(minute)")
        }
        let store = try await boxedRockruff(form: ownTempo, at: at(minute: 28, second: 30))
        XCTAssertEqual(try storedMon(store, "rockruff").currentID, 745)
        XCTAssertEqual(try storedMon(store, "rockruff").form, dusk)
        XCTAssertEqual(try released(store, "rockruff").form, dusk)
    }

    func testARaisedGraduateRockruffTakesTheFormOfThePeriodItEvolvesIn() async throws {
        for (date, form, variety) in [(at(minute: 3), midday, nil as Int?), (at(minute: 13), midnight, 10126),
                                      (at(minute: 28, second: 30), dusk, 10152)] {
            now = date
            var state = baseState()
            var rockruff = graduate("rockruff", species: 744, seed: 41, caught: 4_000)
            if form == dusk { rockruff.form = ownTempo }
            state.dex.append(rockruff)
            state.raisedEntryID = "rockruff"
            state.parkedSpentTokens = 0
            let store = try makeStore(state)
            await store.checkRaisedGraduateEvolution()
            let entry = try released(store, "rockruff")
            XCTAssertEqual(entry.finalID, 745, "\(form)")
            XCTAssertEqual(entry.form, form)
            XCTAssertEqual(PokemonForm.varietyID(speciesID: 745, form: entry.form, gender: nil), variety)
        }
    }

    func testABoxBasculinWithAnOldBasculegionPlanGraduatesUnlessWhiteStriped() async throws {
        for (form, graduates) in [(redStriped, true), (blueStriped, true), (whiteStriped, false)] {
            var state = baseState()
            var basculin = storedMon("basculin", path: [550, 902])
            basculin.form = form
            basculin.usedAtStage = basculin.phaseThreshold
            store(basculin, in: &state)
            let store = try makeStore(state)
            await store.checkPartyEvolution()
            let kept = store.state.dex.first { $0.id == "basculin" && !$0.isReleased }
            XCTAssertEqual(store.state.storedLines["basculin"] == nil, graduates, "\(form)")
            XCTAssertEqual(kept?.finalID, graduates ? 550 : nil, "\(form)")
            XCTAssertNotEqual(store.state.storedLines["basculin"]?.mon.currentID, 902, "\(form)")
        }
    }

    func testARaisedGraduateBasculinCanGrowOnlyWhenWhiteStriped() async throws {
        for (form, grows) in [(redStriped, false), (blueStriped, false), (whiteStriped, true)] {
            var state = baseState()
            var basculin = graduate("basculin", species: 550, seed: 42, caught: 4_000)
            basculin.form = form
            state.dex.append(basculin)
            state.raisedEntryID = "basculin"
            state.parkedSpentTokens = 0
            let store = try makeStore(state)
            await store.checkRaisedGraduateEvolution()
            let line = try XCTUnwrap(store.raisedGraduateLine, "\(form)")
            let entry = try XCTUnwrap(store.state.dex.first { $0.id == "basculin" })
            XCTAssertEqual(store.graduateOptions(entry, in: line).map(\.speciesID), grows ? [902] : [], "\(form)")
            XCTAssertEqual(entry.finalID, 550)
        }
    }
}

final class EvolutionFormPickHatchTests: StoredLineHarness {
    func testABasculinEggPlansBasculegionOnlyWhenWhiteStriped() async throws {
        for (form, plan) in [(redStriped, [550]), (blueStriped, [550]), (whiteStriped, [550, 902])] {
            var state = baseState()
            state.active = nil
            state.pendingHatchID = 550
            state.pendingForm = form
            let store = try makeStore(state)
            store.state.eggUsage = store.eggHatchThreshold
            await store.hatchIfNeeded()
            let active = try XCTUnwrap(store.state.active, "\(form)")
            XCTAssertEqual(active.form, form)
            XCTAssertEqual(active.plannedPathIDs, plan, "\(form)")
        }
    }
}
