import XCTest
@testable import PokeTokenBar

private struct GateLineProvider: PokeProviding {
    let tree: EvoNode
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: tree.speciesID, tree: tree, rarity: .common, names: [:])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

private struct FormStep {
    let parent: Int
    let child: Int
    let requiredForms: [String?]
}

private func formSteps() throws -> [FormStep] {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/evolution-steps.json")
    let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [[String: Any]] ?? []
    let gatedLooks = Set(["alola", "galar", "hisui", "paldea", "white-striped"].map { PokemonForm($0) })
    return raw.compactMap { step in
        guard let parent = step["parent"] as? Int, let child = step["species"] as? Int,
              !gatedLooks.isDisjoint(with: PokemonForm.forms(speciesID: parent)) else { return nil }
        let details = step["details"] as? [[String: Any]] ?? []
        return FormStep(parent: parent, child: child, requiredForms: details.map { $0["required_pokemon_form"] as? String })
    }
}

private func level(_ id: Int, _ children: [EvoNode] = []) -> EvoNode {
    EvoNode(speciesID: id, children: children, methods: [EvoMethod(trigger: "level-up")])
}

private let meowthLine = EvoNode(speciesID: 52, children: [level(53), level(863)])

@MainActor
final class RegionalEvolutionGateTests: XCTestCase {
    private let normal = PokemonForm("normal")
    private let alola = PokemonForm("alola")
    private let galar = PokemonForm("galar")

    func testAStepPokeAPIOpensOnlyToRegionalFormesAdmitsExactlyThoseFormes() throws {
        let restricted = try formSteps().filter { !$0.requiredForms.isEmpty && !$0.requiredForms.contains(nil) }
        XCTAssertEqual(Set(restricted.map(\.child)), [862, 863, 864, 865, 866, 867, 902, 903, 904, 980])
        for step in restricted {
            let forms = PokemonForm.forms(speciesID: step.parent)
            let named = Set(step.requiredForms.compactMap { required in
                forms.first { required?.hasSuffix("-\($0.rawValue)") == true }
            })
            XCTAssertFalse(named.isEmpty, "#\(step.child)")
            for form in forms {
                XCTAssertEqual(EvolutionRules.admits(step.child, parentID: step.parent, form: form),
                               named.contains(form), "#\(step.parent) \(form.rawValue) → #\(step.child)")
            }
            XCTAssertFalse(EvolutionRules.admits(step.child, parentID: step.parent, form: nil),
                           "an old save's usual look never takes #\(step.child)")
        }
    }

    func testTheOldEvolutionStaysWithTheUsualLookWhereTheRegionalFormeHasItsOwn() {
        let usualOnly: [(parent: Int, child: Int, admitted: [String], refused: [String])] = [
            (52, 53, ["normal", "alola"], ["galar"]), (194, 195, ["normal"], ["paldea"]),
            (215, 461, ["normal"], ["hisui"]), (562, 563, ["normal"], ["galar"]),
        ]
        for step in usualOnly {
            for form in step.admitted.map({ PokemonForm($0) }) + [nil] {
                XCTAssertTrue(EvolutionRules.admits(step.child, parentID: step.parent, form: form),
                              "#\(step.parent) \(form?.rawValue ?? "nil") → #\(step.child)")
            }
            for form in step.refused.map({ PokemonForm($0) }) {
                XCTAssertFalse(EvolutionRules.admits(step.child, parentID: step.parent, form: form),
                               "#\(step.parent) \(form.rawValue) → #\(step.child)")
            }
        }
    }

    func testEveryOtherStepOutOfARegionalSpeciesTakesEveryForm() throws {
        let gated = Set(EvolutionRules.fromForms.keys)
        XCTAssertEqual(gated, [53, 195, 461, 563, 862, 863, 864, 865, 866, 867, 902, 903, 904, 980])
        for step in try formSteps() where !gated.contains(step.child) {
            for form in [nil] + PokemonForm.forms(speciesID: step.parent) {
                XCTAssertTrue(EvolutionRules.admits(step.child, parentID: step.parent, form: form),
                              "#\(step.parent) \(form?.rawValue ?? "nil") → #\(step.child)")
            }
        }
    }

    func testAGraduateInItsUsualLookNoLongerWorksTowardARegionalEvolution() throws {
        for (parent, child, form) in [(83, 865, galar), (562, 867, galar), (211, 904, PokemonForm("hisui")),
                                      (215, 903, PokemonForm("hisui"))] {
            let rule = try XCTUnwrap(EvolutionRules.rule(for: child))
            XCTAssertTrue(rule.admits(parentID: parent, form: form), "#\(child)")
            XCTAssertFalse(rule.admits(parentID: parent, form: nil), "#\(child)")
        }
    }

    func testKleavorWyrdeerAndUrsalunaHaveNoRegionalPreEvolutionToGate() {
        for (parent, child) in [(123, 900), (234, 899), (217, 901)] {
            XCTAssertFalse(PokemonForm.hasForms(speciesID: parent), "#\(parent)")
            XCTAssertNil(EvolutionRules.fromForms[child], "#\(child)")
        }
    }

    func testGrowthOffersEachMeowthOnlyItsOwnEvolution() {
        for (form, expected) in [(nil, [53]), (normal, [53]), (alola, [53]), (galar, [863])] as [(PokemonForm?, [Int])] {
            XCTAssertEqual(EvolutionRules.admitted(meowthLine.children, from: 52, form: form).map(\.speciesID), expected,
                           form?.rawValue ?? "nil")
        }
    }

    func testAnOldPlanTowardPerrserkerTurnsToPersianUnlessTheMeowthIsGalarian() async throws {
        let kanto = try await loaded(MonState(baseID: 52, pathIDs: [52], plannedPathIDs: [52, 863], stageIndex: 0,
                                              usedAtStage: 0, rarity: .common, totalForms: 2))
        XCTAssertEqual(kanto.plannedPathIDs, [52, 53])
        let galarian = try await loaded(MonState(baseID: 52, pathIDs: [52], plannedPathIDs: [52, 863], stageIndex: 0,
                                                 usedAtStage: 0, rarity: .common, totalForms: 2, form: galar))
        XCTAssertEqual(galarian.plannedPathIDs, [52, 863])
        let fresh = try await loaded(MonState(baseID: 52, pathIDs: [52], plannedPathIDs: [52], stageIndex: 0,
                                              usedAtStage: 0, rarity: .common, totalForms: 1, form: galar))
        XCTAssertEqual(fresh.plannedPathIDs, [52, 863])
    }

    func testAPerrserkerRaisedFromAKantonianMeowthStaysAPerrserker() async throws {
        let owned = try await loaded(MonState(baseID: 52, pathIDs: [52, 863], plannedPathIDs: [52, 863], stageIndex: 1,
                                              usedAtStage: 0, rarity: .common, totalForms: 2))
        XCTAssertEqual(owned.pathIDs, [52, 863])
        XCTAssertEqual(owned.currentID, 863)
    }

    func testTheLineShowsOnlyTheEvolutionTheFormeCanTake() async throws {
        let farfetchd = EvoNode(speciesID: 83, children: [level(865)])
        for (form, next) in [(nil, nil), (galar, 865)] as [(PokemonForm?, Int?)] {
            let store = try await loadedStore(MonState(baseID: 83, pathIDs: [83], stageIndex: 0, usedAtStage: 0,
                                                       rarity: .common, totalForms: 1, form: form), tree: farfetchd)
            XCTAssertEqual(store.isFinalStage, next == nil, form?.rawValue ?? "nil")
            XCTAssertEqual(store.lineNodes.dropFirst().map(\.content), next.map { [.species($0)] } ?? [],
                           form?.rawValue ?? "nil")
        }
        for (form, next) in [(nil, 53), (galar, 863)] as [(PokemonForm?, Int)] {
            let store = try await loadedStore(MonState(baseID: 52, pathIDs: [52], stageIndex: 0, usedAtStage: 0,
                                                       rarity: .common, totalForms: 1, form: form))
            XCTAssertEqual(store.lineNodes.dropFirst().map(\.content), [.species(next)], form?.rawValue ?? "nil")
        }
    }

    private func loaded(_ mon: MonState) async throws -> MonState {
        let store = try await loadedStore(mon)
        return try XCTUnwrap(store.state.active)
    }

    private func loadedStore(_ mon: MonState, tree: EvoNode = meowthLine) async throws -> CompanionStore {
        var state = CompanionState()
        state.installBaselineSet = true
        state.active = mon
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("regional-gate-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let suite = TestScratch.suiteName("regional-gate")
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let store = CompanionStore(provider: GateLineProvider(tree: tree), fileURL: file,
                                   rng: SeededRNG(seed: 1), dittoDisguiseRollingEnabled: false,
                                   defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
        await store.loadCurrentLine()
        return store
    }
}
