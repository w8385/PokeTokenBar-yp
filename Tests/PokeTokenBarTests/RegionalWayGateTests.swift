import XCTest
@testable import PokeTokenBar

private let normal = PokemonForm("normal"), alola = PokemonForm("alola"), galar = PokemonForm("galar")
private let hisui = PokemonForm("hisui"), standard = PokemonForm("standard")

/// PokéAPI's Slowpoke chain as `/evolution-chain` sends it, without the fields the app doesn't decode.
private let slowpokeChainJSON = """
{"chain": {"species": {"name": "slowpoke", "url": "https://pokeapi.co/api/v2/pokemon-species/79/"},
  "evolution_details": [],
  "evolves_to": [
    {"species": {"name": "slowbro", "url": "https://pokeapi.co/api/v2/pokemon-species/80/"}, "evolves_to": [],
     "evolution_details": [
       {"trigger": {"name": "level-up"}, "item": null, "time_of_day": "", "gender": null, "held_item": null},
       {"trigger": {"name": "use-item"}, "item": {"name": "galarica-cuff"}, "time_of_day": "", "gender": null}]},
    {"species": {"name": "slowking", "url": "https://pokeapi.co/api/v2/pokemon-species/199/"}, "evolves_to": [],
     "evolution_details": [
       {"trigger": {"name": "trade"}, "item": null, "time_of_day": "", "held_item": {"name": "kings-rock"}},
       {"trigger": {"name": "use-item"}, "item": {"name": "galarica-wreath"}, "time_of_day": ""}]}]}}
"""

private func parsed(_ link: ChainLink) -> EvoNode {
    EvoNode(speciesID: PokeAPIClient.id(from: link.species.url ?? ""), children: link.evolves_to.map(parsed),
            methods: PokeAPIClient.methods(from: link.evolution_details))
}

private let slowpoke: EvoNode = {
    let chain = try! JSONDecoder().decode(ChainDTO.self, from: Data(slowpokeChainJSON.utf8))
    return parsed(chain.chain)
}()

private func stoneLine(_ base: Int, _ child: Int, levels: Bool, _ stones: String...) -> EvoNode {
    let methods = (levels ? [EvoMethod(trigger: "level-up")] : [])
        + stones.map { EvoMethod(trigger: "use-item", item: $0) }
    return EvoNode(speciesID: base, children: [EvoNode(speciesID: child, children: [], methods: methods)])
}

private let lines: [Int: EvoNode] = [
    79: slowpoke,
    27: stoneLine(27, 28, levels: true, "ice-stone"),
    37: stoneLine(37, 38, levels: false, "fire-stone", "ice-stone"),
    100: stoneLine(100, 101, levels: true, "leaf-stone"),
    554: stoneLine(554, 555, levels: true, "ice-stone"),
]

private struct WayLineProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        guard let tree = lines[baseSpeciesID] else { throw URLError(.fileDoesNotExist) }
        return EvoLine(baseID: baseSpeciesID, tree: tree, rarity: .common, names: [:])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

/// One fixture step's ways in, per parent form, as the app reads them: a stone also grows by XP.
private struct FixtureWays {
    let parent: Int
    let child: Int
    let byForm: [PokemonForm: Set<EvolutionWay>]
}

private func fixtureWays() throws -> [FixtureWays] {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/evolution-steps.json")
    let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [[String: Any]] ?? []
    let items = Dictionary(ItemKind.allCases.compactMap { kind in kind.evolutionItemName.map { ($0, kind) } },
                           uniquingKeysWith: { a, _ in a })
    return raw.compactMap { step in
        guard let parent = step["parent"] as? Int, let child = step["species"] as? Int,
              let first = PokemonForm.forms(speciesID: parent).first else { return nil }
        var byForm: [PokemonForm: Set<EvolutionWay>] = [:]
        for detail in step["details"] as? [[String: Any]] ?? [] {
            let required = detail["required_pokemon_form"] as? String
            let form = PokemonForm.forms(speciesID: parent).first { required?.hasSuffix("-\($0.rawValue)") == true }
                ?? first
            var ways: Set<EvolutionWay> = []
            switch detail["trigger"] as? String {
            case "level-up": ways.insert(.growth)
            case "trade": ways.insert(.trade)
            case "use-item":
                let slug = detail["item"] as? String ?? ""
                if let kind = items[slug] { ways.insert(.item(kind)) }
                if EvolutionRules.stones.contains(slug) { ways.insert(.growth) }
            default: break
            }
            byForm[form, default: []].formUnion(ways)
        }
        return FixtureWays(parent: parent, child: child, byForm: byForm)
    }
}

final class RegionalWayGateRuleTests: XCTestCase {
    func testEachWayPokeAPIOpensToOneFormeAdmitsOnlyThatForme() throws {
        var differing: Set<Int> = []
        for step in try fixtureWays() {
            let sets = Array(step.byForm.values)
            guard sets.count > 1, Set(sets).count > 1 else { continue }
            let byRulePath = EvolutionRules.rule(for: step.child)?.paths.joined().contains {
                if case .form = $0 { return true } else { return false }
            } ?? false
            if byRulePath { continue }
            differing.insert(step.child)
            XCTAssertEqual(EvolutionRules.wayForms[step.child]?.from, step.parent, "#\(step.child)")
            let all = sets.reduce(Set<EvolutionWay>()) { $0.union($1) }
            for form in [nil] + PokemonForm.forms(speciesID: step.parent) {
                let own = step.byForm[PokemonForm.resolved(speciesID: step.parent, form: form) ?? normal] ?? []
                for way in all {
                    let listedForOthers = step.byForm.values.contains { $0.contains(way) }
                    let expected = own.contains(way) || !listedForOthers
                    XCTAssertEqual(EvolutionRules.admits(step.child, parentID: step.parent, form: form, via: way),
                                   expected, "#\(step.parent) \(form?.rawValue ?? "nil") → #\(step.child) \(way)")
                }
            }
        }
        XCTAssertEqual(differing, [28, 38, 80, 101, 199, 555])
        XCTAssertEqual(Set(EvolutionRules.wayForms.keys), differing)
    }

    func testOnlyAKantonianSlowpokeGrowsIntoSlowbro() {
        for (form, grows) in [(nil, [80]), (normal, [80]), (galar, [])] as [(PokemonForm?, [Int])] {
            XCTAssertEqual(EvolutionRules.growthChildren(slowpoke.children, from: 79, form: form).map(\.speciesID),
                           grows, form?.rawValue ?? "nil")
            XCTAssertEqual(EvolutionRules.admitted(slowpoke.children, from: 79, form: form).map(\.speciesID), [80, 199],
                           "every Slowpoke still has two evolutions")
        }
    }

    func testAKingsRockTradeEvolvesOnlyAKantonianSlowpoke() {
        XCTAssertEqual(slowpoke.tradeEvolution(form: normal, heldItem: .kingsRock)?.speciesID, 199)
        XCTAssertEqual(slowpoke.tradeEvolution(form: nil, heldItem: .kingsRock)?.speciesID, 199)
        XCTAssertNil(slowpoke.tradeEvolution(form: normal))
        XCTAssertNil(slowpoke.tradeEvolution(form: galar, heldItem: .kingsRock))
        XCTAssertTrue(slowpoke.evolvesByTrade(form: normal))
        XCTAssertFalse(slowpoke.evolvesByTrade(form: galar))
    }

    func testAGalarianSlowkingUsesUpNoKingsRock() throws {
        let slowking = try XCTUnwrap(EvolutionRules.rule(for: 199))
        XCTAssertEqual(slowking.heldItemsUsed(by: normal), [.kingsRock])
        XCTAssertEqual(slowking.heldItemsUsed(by: galar), [])
        XCTAssertEqual(try XCTUnwrap(EvolutionRules.rule(for: 350)).heldItemsUsed(by: nil), [.prismScale])
    }
}

@MainActor
final class RegionalWayGateStoreTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    nonisolated(unsafe) private var suites: [String] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    func testAGalarianSlowpokeGraduatesAtItsThresholdUnlessAGalaricaItemEvolvesIt() async throws {
        let galarian = try await raising(79, plan: [79], form: galar)
        XCTAssertFalse(galarian.isFinalStage)
        galarian.applyUsage(galarian.tokensToNext)
        XCTAssertNil(galarian.state.active)
        XCTAssertEqual(galarian.state.dex.last?.finalID, 79)
        XCTAssertEqual(galarian.state.dex.last?.form, galar)

        let kantonian = try await raising(79, plan: [79], form: normal)
        kantonian.applyUsage(kantonian.tokensToNext)
        XCTAssertEqual(kantonian.currentSpeciesID, 80)
        XCTAssertEqual(uploaded(kantonian), 80)
    }

    func testAGalaricaCuffTurnsOnlyAGalarianSlowpokeIntoGalarianSlowbro() async throws {
        let kantonian = try await raising(79, plan: [79, 80], form: normal, bag: [.galaricaCuff: 1])
        XCTAssertFalse(kantonian.stoneFits(.galaricaCuff))
        XCTAssertEqual(kantonian.useEvolutionStone(.galaricaCuff), .wrongStone)
        XCTAssertEqual(kantonian.currentSpeciesID, 79)
        XCTAssertEqual(kantonian.itemCount(.galaricaCuff), 1)

        let galarian = try await raising(79, plan: [79], form: galar, bag: [.galaricaCuff: 1])
        XCTAssertTrue(galarian.stoneFits(.galaricaCuff))
        XCTAssertEqual(galarian.useEvolutionStone(.galaricaCuff), .evolved)
        XCTAssertEqual(galarian.currentSpeciesID, 80)
        XCTAssertEqual(galarian.state.active?.form, galar)
        XCTAssertEqual(uploaded(galarian), 10165)
        XCTAssertEqual(galarian.itemCount(.galaricaCuff), 0)
    }

    func testAGalaricaWreathTurnsOnlyAGalarianSlowpokeIntoGalarianSlowkingAndLeavesItsKingsRock() async throws {
        let kantonian = try await raising(79, plan: [79, 80], form: normal, bag: [.galaricaWreath: 1])
        XCTAssertEqual(kantonian.useEvolutionStone(.galaricaWreath), .wrongStone)
        XCTAssertEqual(kantonian.currentSpeciesID, 79)
        XCTAssertEqual(kantonian.itemCount(.galaricaWreath), 1)

        let galarian = try await raising(79, plan: [79], form: galar, bag: [.galaricaWreath: 1, .kingsRock: 1])
        let id = try XCTUnwrap(galarian.state.active?.profile?.instanceID)
        XCTAssertTrue(galarian.equip(.kingsRock, to: id))
        XCTAssertEqual(galarian.useEvolutionStone(.galaricaWreath), .evolved)
        XCTAssertEqual(galarian.currentSpeciesID, 199)
        XCTAssertEqual(galarian.state.active?.form, galar)
        XCTAssertEqual(uploaded(galarian), 10172)
        XCTAssertEqual(galarian.heldItem(of: id), .kingsRock)
        XCTAssertEqual(galarian.itemCount(.galaricaWreath), 0)
    }

    func testALinkingCordEvolvesOnlyAKantonianSlowpokeHoldingAKingsRock() async throws {
        let s = try store { state in
            state.dex = [Self.graduate("kanto", form: normal), Self.graduate("galar", form: galar),
                         Self.graduate("bare", form: galar)]
            state.heldItems["kanto"] = ItemKind.kingsRock.rawValue
            state.heldItems["galar"] = ItemKind.kingsRock.rawValue
            state.inventory[ItemKind.linkingCord.rawValue] = 3
        }
        XCTAssertEqual(RemoteTrain.cordEvolution(of: "kanto", store: s)?.pokemonID, 199)
        XCTAssertNil(RemoteTrain.cordEvolution(of: "galar", store: s))
        XCTAssertEqual(s.tradeSteps(from: 79, form: normal).map(\.species), [199])
        XCTAssertEqual(s.tradeSteps(from: 79, form: galar).map(\.species), [])

        let galarResult = await s.useLinkingCord(on: "galar")
        XCTAssertEqual(galarResult, .wrongTarget)
        XCTAssertEqual(s.state.dex.first { $0.id == "galar" }?.finalID, 79)
        XCTAssertEqual(s.heldItem(of: "galar"), .kingsRock)
        let bareResult = await s.useLinkingCord(on: "bare")
        XCTAssertEqual(bareResult, .wrongTarget, "a Galarian Slowpoke has no trade step to wait for")
        XCTAssertEqual(s.itemCount(.linkingCord), 3)

        let kantoResult = await s.useLinkingCord(on: "kanto")
        XCTAssertEqual(kantoResult, .evolved)
        XCTAssertEqual(s.state.dex.first { $0.id == "kanto" }?.finalID, 199)
        XCTAssertNil(s.heldItem(of: "kanto"))
        XCTAssertEqual(s.itemCount(.linkingCord), 2)
    }

    func testEachStoneFitsOnlyTheFormePokeAPINamesForIt() async throws {
        let cases: [(base: Int, form: PokemonForm, stone: ItemKind, into: Int?, variety: Int?)] = [
            (37, normal, .fireStone, 38, 38), (37, normal, .iceStone, nil, nil),
            (37, alola, .iceStone, 38, 10104), (37, alola, .fireStone, nil, nil),
            (27, alola, .iceStone, 28, 10102), (27, normal, .iceStone, nil, nil),
            (100, hisui, .leafStone, 101, 10232), (100, normal, .leafStone, nil, nil),
            (554, galar, .iceStone, 555, 10177), (554, standard, .iceStone, nil, nil),
        ]
        for c in cases {
            let label = "#\(c.base) \(c.form.rawValue) + \(c.stone.rawValue)"
            let s = try await raising(c.base, plan: [c.base], form: c.form, bag: [c.stone: 1])
            XCTAssertEqual(s.useEvolutionStone(c.stone), c.into == nil ? .wrongStone : .evolved, label)
            XCTAssertEqual(s.currentSpeciesID, c.into ?? c.base, label)
            XCTAssertEqual(s.itemCount(c.stone), c.into == nil ? 1 : 0, label)
            if let variety = c.variety { XCTAssertEqual(uploaded(s), variety, label) }
        }
    }

    func testEveryFormeOfTheStoneLinesStillGrowsIntoItsOwnLook() async throws {
        let cases: [(base: Int, form: PokemonForm, into: Int, variety: Int)] = [
            (37, normal, 38, 38), (37, alola, 38, 10104), (27, normal, 28, 28), (27, alola, 28, 10102),
            (100, normal, 101, 101), (100, hisui, 101, 10232), (554, standard, 555, 555), (554, galar, 555, 10177),
        ]
        for c in cases {
            let label = "#\(c.base) \(c.form.rawValue)"
            let s = try await raising(c.base, plan: [c.base], form: c.form)
            s.applyUsage(s.tokensToNext)
            XCTAssertEqual(s.currentSpeciesID, c.into, label)
            XCTAssertEqual(PokemonForm.resolved(speciesID: c.into, form: s.state.active?.form),
                           PokemonForm.resolved(speciesID: c.into, form: c.form), label)
            XCTAssertEqual(uploaded(s), c.variety, label)
        }
    }

    func testAnOldGalarianPlanThroughSlowbroIsDroppedAndOwnedSlowbroAndSlowkingStay() async throws {
        let planned = try await raising(79, plan: [79, 80], form: galar)
        XCTAssertEqual(planned.state.active?.plannedPathIDs, [79])
        let kantonian = try await raising(79, plan: [79, 80], form: normal)
        XCTAssertEqual(kantonian.state.active?.plannedPathIDs, [79, 80])

        for (species, form, variety) in [(80, galar, 10165), (199, galar, 10172), (80, normal, 80),
                                         (199, normal, 199)] {
            let owned = try await raising(79, path: [79, species], form: form)
            XCTAssertEqual(owned.currentSpeciesID, species)
            XCTAssertEqual(owned.state.active?.form, form)
            XCTAssertEqual(uploaded(owned), variety)
        }
    }

    func testTheBoxCardsShowOnlyTheWaysEachSlowpokeFormeTakes() throws {
        let s = try store { state in
            state.dex = [Self.graduate("kanto", form: normal), Self.graduate("galar", form: galar),
                         Self.graduate("bro-kanto", form: normal, chain: [79, 80]),
                         Self.graduate("bro-galar", form: galar, chain: [79, 80]),
                         Self.graduate("king-kanto", form: normal, chain: [79, 199]),
                         Self.graduate("king-galar", form: galar, chain: [79, 199])]
        }
        func cards(_ id: String) throws -> [CompanionStore.EvolutionCard] {
            let entry = try XCTUnwrap(s.state.dex.first { $0.id == id })
            return s.evolutionCards(for: entry.finalID, individual: entry)
        }
        let kingsRockTrade = [EvolutionOriginal.tradeHolding("kings-rock")]

        let kanto = try cards("kanto")
        XCTAssertEqual(kanto.map(\.rule.species), [199])
        XCTAssertEqual(kanto.first?.rule.original, kingsRockTrade)
        XCTAssertEqual(kanto.first?.rule.paths.isEmpty, true, "no Galarica Wreath for a Kantonian Slowpoke")
        XCTAssertEqual(kanto.first?.rule.trade, .holding(.kingsRock))
        XCTAssertFalse(kanto.contains { $0.itemBeforeGraduation })

        let galarian = try cards("galar")
        XCTAssertEqual(galarian.map(\.rule.species), [80, 199])
        XCTAssertEqual(galarian.map(\.rule.paths), [[[.bag(.galaricaCuff)]], [[.bag(.galaricaWreath)]]])
        XCTAssertEqual(galarian.map(\.rule.original), [[.useItem("galarica-cuff")], [.useItem("galarica-wreath")]])
        XCTAssertTrue(galarian.allSatisfy { $0.itemBeforeGraduation && $0.isNextStep && $0.rule.trade == nil })

        XCTAssertEqual(try cards("bro-kanto").map(\.rule.species), [])
        let broGalar = try cards("bro-galar")
        XCTAssertEqual(broGalar.map(\.rule.paths), [[[.bag(.galaricaCuff)]]])
        XCTAssertEqual(broGalar.map(\.isNextStep), [false])

        let kingKanto = try XCTUnwrap(try cards("king-kanto").first)
        XCTAssertEqual(kingKanto.rule.original, kingsRockTrade)
        XCTAssertEqual(kingKanto.rule.paths.isEmpty, true)
        XCTAssertEqual(kingKanto.rule.trade, .holding(.kingsRock))
        let kingGalar = try XCTUnwrap(try cards("king-galar").first)
        XCTAssertEqual(kingGalar.rule.original, [.useItem("galarica-wreath")])
        XCTAssertEqual(kingGalar.rule.paths, [[.bag(.galaricaWreath)]])
        XCTAssertNil(kingGalar.rule.trade, "a Galarian Slowking is not reached by a King's Rock trade")
    }

    func testTheStoneLineCardsStayOffForEveryForme() {
        for (parent, form) in [(37, alola), (37, normal), (27, alola), (100, hisui), (554, galar)] {
            XCTAssertEqual(EvolutionRules.itemSteps(from: parent, form: form).map(\.species), [],
                           "#\(parent) \(form.rawValue) still grows by XP")
        }
    }

    // MARK: Helpers

    private static func graduate(_ id: String, form: PokemonForm, chain: [Int] = [79]) -> DexEntry {
        var entry = DexEntry(id: id, baseID: 79, finalID: chain.last!, chainOrder: chain, rarity: .common,
                             caughtAt: Date(timeIntervalSince1970: 100), isShiny: false, nature: .adamant,
                             profile: PokemonProfile.generate(seed: 11, instanceID: id), names: [:],
                             originalTrainer: nil)
        entry.form = form
        return entry
    }

    private func uploaded(_ s: CompanionStore) -> Int? { PartyBuilder.party(from: s.state).first?.pokemonID }

    private func raising(_ baseID: Int, plan: [Int]? = nil, path: [Int]? = nil, form: PokemonForm?,
                         bag: [ItemKind: Int] = [:]) async throws -> CompanionStore {
        let pathIDs = path ?? [baseID]
        let s = try store { state in
            state.active = MonState(baseID: baseID, pathIDs: pathIDs, plannedPathIDs: plan ?? pathIDs,
                                    stageIndex: pathIDs.count - 1, usedAtStage: 0, rarity: .uncommon,
                                    totalForms: (plan ?? pathIDs).count, nature: .hardy,
                                    profile: PokemonProfile.generate(seed: 3, instanceID: "a"), form: form)
            for (kind, count) in bag { state.inventory[kind.rawValue] = count }
        }
        try await waitUntil("the line to load") {
            if s.currentLine != nil { return true }
            s.update(todayTokensByProvider: [:], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                     limitWarning: false, hasUsageData: false)
            return false
        }
        return s
    }

    private func store(_ configure: (inout CompanionState) -> Void) throws -> CompanionStore {
        var state = CompanionState()
        state.installBaselineSet = true
        configure(&state)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("way-gate-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        paths.append(dir)
        let file = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let suite = TestScratch.suiteName("way-gate")
        suites.append(suite)
        return CompanionStore(provider: WayLineProvider(), fileURL: file, rng: SeededRNG(seed: 1),
                              dittoDisguiseRollingEnabled: false,
                              defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
    }
}
