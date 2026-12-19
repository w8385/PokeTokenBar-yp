import XCTest
@testable import PokeTokenBar

private func levelUp(_ id: Int, _ children: [EvoNode] = []) -> EvoNode {
    EvoNode(speciesID: id, children: children, methods: [EvoMethod(trigger: "level-up")])
}

private struct AutoEvolveProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        switch baseSpeciesID {
        case 704:
            return EvoLine(baseID: 704, tree: levelUp(704, [levelUp(705, [levelUp(706)])]), rarity: .common,
                           names: [704: ["en": "Goomy"], 705: ["en": "Sliggoo"], 706: ["en": "Goodra"]])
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

/// The Settings switch off: every step that would open by itself waits for the Evolve button.
@MainActor
final class AutoEvolveSwitchTests: XCTestCase {
    nonisolated(unsafe) private var now = Date(timeIntervalSince1970: 1_800_000_000)
    private var fed: [ObjectIdentifier: Int] = [:]
    private static let lineID = "line"
    private static let sliggooID = "sliggoo"
    private static let kubfuID = "kubfu"

    private func state(lineStage: Int = 1, party extra: [String] = []) -> CompanionState {
        var state = CompanionState()
        state.installBaselineSet = true
        state.language = .en
        state.claimedTodayTokensByProvider = ["test": 0]
        state.lastDate = "d1"
        state.usedSinceInstall = 90_000_000_000
        var profile = PokemonProfile.generate(seed: 4, instanceID: Self.lineID)
        profile.level = 20
        state.active = MonState(baseID: 4, pathIDs: Array([4, 5, 6].prefix(lineStage + 1)), plannedPathIDs: [4, 5, 6],
                                stageIndex: lineStage, usedAtStage: 0, rarity: .common, totalForms: 3, profile: profile)
        var sliggoo = PokemonProfile.generate(seed: 12, instanceID: Self.sliggooID)
        sliggoo.level = 40
        state.dex = [
            DexEntry(id: Self.sliggooID, baseID: 704, finalID: 705, chainOrder: [704, 705], rarity: .common,
                     caughtAt: Date(timeIntervalSince1970: 2_000), profile: sliggoo,
                     names: [704: ["en": "Goomy"], 705: ["en": "Sliggoo"]]),
            DexEntry(id: Self.kubfuID, baseID: 891, finalID: 891, chainOrder: [891], rarity: .legendary,
                     caughtAt: Date(timeIntervalSince1970: 3_000),
                     profile: PokemonProfile.generate(seed: 13, instanceID: Self.kubfuID),
                     names: [891: ["en": "Kubfu"]]),
        ]
        state.collectedFinals = ["704:705", "891:891"]
        state.inventory[ItemKind.scrollOfWaters.rawValue] = 1
        state.party = [Self.lineID] + extra
        state.autoEvolve = false
        return state
    }

    private func makeStore(_ state: CompanionState) throws -> CompanionStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("auto-evolve-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: url)
        let suite = TestScratch.suiteName("auto-evolve")
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        return CompanionStore(provider: AutoEvolveProvider(), clock: { self.now }, fileURL: url,
                              rng: SeededRNG(seed: 3), dittoDisguiseRollingEnabled: false,
                              defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
    }

    private func feed(_ store: CompanionStore, _ tokens: Int) {
        let total = fed[ObjectIdentifier(store), default: 0] + tokens
        fed[ObjectIdentifier(store)] = total
        store.update(todayTokensByProvider: ["test": total], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                     limitWarning: false, hasUsageData: true)
    }

    private func loadedMain(_ state: CompanionState) async throws -> CompanionStore {
        let store = try makeStore(state)
        feed(store, 0)
        try await waitUntil("the raised line to load") { store.currentLine != nil }
        return store
    }

    private func finalID(_ store: CompanionStore, _ id: String) throws -> Int {
        try XCTUnwrap(store.state.dex.first { $0.id == id }).finalID
    }

    private func tick(_ store: CompanionStore) {
        now += 30
        store.checkEvolutionGate()
    }

    // MARK: the main

    func testOffHoldsTheMainAtAnOpenStepWhileItsXPBanks() async throws {
        let store = try await loadedMain(state())
        let threshold = store.stageThreshold(for: try XCTUnwrap(store.state.active))
        feed(store, threshold + 5)
        tick(store)

        XCTAssertEqual(store.state.active?.currentID, 5)
        XCTAssertEqual(store.state.active?.usedAtStage, threshold + 5)
        XCTAssertNil(store.justEvolvedTo)
        XCTAssertEqual(store.raisedWaitingToEvolveID, Self.lineID)
    }

    func testOffDoesNotHoldAMainShortOfItsThreshold() async throws {
        let store = try await loadedMain(state())
        feed(store, 5)

        XCTAssertNil(store.raisedWaitingToEvolveID)
        XCTAssertFalse(store.evolveOnRequest(Self.lineID))
        XCTAssertEqual(store.state.active?.currentID, 5)
    }

    func testEvolveTakesOneStepAndTheNextOneWaitsAgain() async throws {
        let store = try await loadedMain(state(lineStage: 0))
        var mon = try XCTUnwrap(store.state.active)
        let first = store.stageThreshold(for: mon)
        mon.stageIndex = 1
        let second = store.stageThreshold(for: mon)
        feed(store, first + second + 5)
        XCTAssertEqual(store.state.active?.currentID, 4)

        XCTAssertTrue(store.evolveOnRequest(Self.lineID))
        XCTAssertEqual(store.state.active?.currentID, 5)
        XCTAssertEqual(store.state.active?.usedAtStage, second + 5)
        XCTAssertEqual(store.justEvolvedTo, "Charmeleon")
        XCTAssertEqual(store.raisedWaitingToEvolveID, Self.lineID)

        XCTAssertTrue(store.evolveOnRequest(Self.lineID))
        XCTAssertEqual(store.state.active?.currentID, 6)
        XCTAssertEqual(store.state.active?.usedAtStage, 5)
    }

    func testTurningTheSwitchBackOnEvolvesTheWaitingMainOnTheNextTick() async throws {
        let store = try await loadedMain(state())
        feed(store, store.stageThreshold(for: try XCTUnwrap(store.state.active)))
        store.autoEvolve = true
        store.autoEvolve = false
        tick(store)
        XCTAssertEqual(store.state.active?.currentID, 5)

        store.autoEvolve = true
        XCTAssertEqual(store.state.active?.currentID, 5, "the step waits for the next update")
        tick(store)
        XCTAssertEqual(store.state.active?.currentID, 6)
    }

    func testAnEverstoneHolderIsNotOfferedTheEvolveButton() async throws {
        var initial = state()
        initial.heldItems[Self.lineID] = ItemKind.everstone.rawValue
        let store = try await loadedMain(initial)
        feed(store, store.stageThreshold(for: try XCTUnwrap(store.state.active)))

        XCTAssertNil(store.raisedWaitingToEvolveID)
        XCTAssertFalse(store.evolveOnRequest(Self.lineID))
        XCTAssertEqual(store.state.active?.currentID, 5)
    }

    func testARareCandyOnAHeldMainTakesTheStepsItsPreviewPromises() async throws {
        var initial = state(lineStage: 0)
        initial.inventory[ItemKind.rareCandy.rawValue] = 1
        let store = try await loadedMain(initial)
        feed(store, store.stageThreshold(for: try XCTUnwrap(store.state.active)) + 5)
        XCTAssertEqual(store.state.active?.currentID, 4)
        let plan = try XCTUnwrap(store.planRareCandyUse(count: 1))
        XCTAssertTrue(plan.evolves)

        store.useRareCandy(count: 1)

        if plan.graduates {
            XCTAssertNil(store.state.active)
        } else {
            XCTAssertEqual(store.state.active?.usedAtStage, plan.carryoverXP)
        }
    }

    func testTurningTheSwitchBackOnEvolvesAWaitingPartyGraduateOnTheTick() async throws {
        let store = try makeStore(state(party: [Self.sliggooID]))
        await store.checkPartyEvolution()
        feed(store, 2_000_000_000)
        tick(store)
        XCTAssertTrue(store.isWaitingToEvolve(Self.sliggooID))

        store.autoEvolve = true
        tick(store)
        try await waitUntil("the graduate to evolve") { (try? self.finalID(store, Self.sliggooID)) == 706 }
    }

    func testTheBoxPageEvolveButtonEvolvesTheHeldPokemon() async throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        let store = fixture.store
        store.autoEvolve = false
        store.update(todayTokensByProvider: ["claude_code": 0], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                     limitWarning: false, hasUsageData: true)
        try await waitUntil("the raised line to load") { store.currentLine != nil }
        var mon = try XCTUnwrap(store.state.active)
        mon.pathIDs = [4, 5]
        mon.plannedPathIDs = [4, 5, 6]
        mon.usedAtStage = store.stageThreshold(for: mon)
        store.state.active = mon
        let id = BoxDexFixture.raisedID
        XCTAssertEqual(store.raisedWaitingToEvolveID, id)

        let marks = try await fixture.marks(try fixture.page(id), of: id) { $0.marks[.evolve] != nil }
        XCTAssertEqual(marks.marks[.evolve]?.enabled, true)
        XCTAssertTrue(store.evolveOnRequest(id))
        XCTAssertEqual(store.state.active?.currentID, 6)
    }

    func testAMainHeldBySwitchOffersSkipButNoMoveOnCountdown() async throws {
        let store = try await loadedMain(state())
        store.autoMoveOn = true
        feed(store, store.stageThreshold(for: try XCTUnwrap(store.state.active)))

        XCTAssertTrue(store.canSkipEvolution)
        XCTAssertNil(store.stuckRaised)
        XCTAssertNil(store.moveOnStatus)
        XCTAssertTrue(store.skipEvolutionAndGraduate())
        XCTAssertEqual(try finalID(store, Self.lineID), 5)
    }

    // MARK: off the main slot

    func testOffHoldsAPartyGraduateUntilEvolveIsPressed() async throws {
        let store = try makeStore(state(party: [Self.sliggooID]))
        await store.checkPartyEvolution()
        feed(store, 2_000_000_000)
        await store.checkPartyEvolution()
        XCTAssertEqual(try finalID(store, Self.sliggooID), 705)
        XCTAssertEqual(store.state.graduateEvolution[Self.sliggooID]?.graduateXP, 2_000_000_000)
        XCTAssertTrue(store.isWaitingToEvolve(Self.sliggooID))

        XCTAssertTrue(store.evolveOnRequest(Self.sliggooID))
        XCTAssertEqual(try finalID(store, Self.sliggooID), 706)
        XCTAssertNil(store.justEvolvedTo, "the home screen belongs to the raised Pokémon")
    }

    func testOffHoldsALineParkedUnderARaisedGraduate() async throws {
        let store = try makeStore(state(party: [Self.sliggooID]))
        XCTAssertTrue(store.raise(entryID: Self.sliggooID))
        await store.checkPartyEvolution()
        feed(store, store.stageThreshold(for: try XCTUnwrap(store.state.active)))
        await store.checkPartyEvolution()
        XCTAssertEqual(store.state.active?.currentID, 5)
        XCTAssertTrue(store.isWaitingToEvolve(Self.lineID))

        XCTAssertTrue(store.evolveOnRequest(Self.lineID))
        XCTAssertEqual(store.state.active?.currentID, 6)
    }

    func testOffHoldsAStoredLineInTheParty() async throws {
        let store = try makeStore(state())
        XCTAssertTrue(store.buyEgg(nil))
        let threshold = store.stageThreshold(for: try XCTUnwrap(store.state.storedLines[Self.lineID]?.mon))
        await store.checkPartyEvolution()
        feed(store, threshold)
        await store.checkPartyEvolution()
        XCTAssertEqual(store.state.storedLines[Self.lineID]?.mon.currentID, 5)
        XCTAssertTrue(store.isWaitingToEvolve(Self.lineID))

        XCTAssertTrue(store.evolveOnRequest(Self.lineID))
        XCTAssertEqual(store.state.storedLines[Self.lineID]?.mon.currentID, 6)
        XCTAssertEqual(try finalID(store, Self.lineID), 6, "the released Pokédex record follows")
    }

    func testARaisedGraduateKeepsTheBagItemItsStepSpendsUntilEvolveIsPressed() async throws {
        let store = try makeStore(state(party: [Self.kubfuID]))
        XCTAssertTrue(store.raise(entryID: Self.kubfuID))
        await store.checkRaisedGraduateEvolution()
        XCTAssertEqual(try finalID(store, Self.kubfuID), 891)
        XCTAssertEqual(store.itemCount(.scrollOfWaters), 1)
        XCTAssertEqual(store.raisedWaitingToEvolveID, Self.kubfuID)

        XCTAssertTrue(store.evolveOnRequest(Self.kubfuID))
        XCTAssertEqual(try finalID(store, Self.kubfuID), 892)
        XCTAssertEqual(store.itemCount(.scrollOfWaters), 0)
    }

    func testAPartyGraduateWhoseStepNeedsABagItemIsNotReady() async throws {
        let store = try makeStore(state(party: [Self.kubfuID]))
        await store.checkPartyEvolution()
        feed(store, 2_000_000)

        XCTAssertFalse(store.isWaitingToEvolve(Self.kubfuID), "off the main slot it takes only steps that open by themselves")
        XCTAssertFalse(store.evolveOnRequest(Self.kubfuID))
        XCTAssertEqual(store.itemCount(.scrollOfWaters), 1)
    }

    // MARK: the save

    func testAnOldSaveWithoutTheFieldEvolvesAutomatically() throws {
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state())) as? [String: Any])
        XCTAssertEqual(object.removeValue(forKey: "autoEvolve") as? Bool, false)
        let decoded = try JSONDecoder().decode(CompanionState.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertTrue(decoded.autoEvolve)
    }

    func testTheSwitchIsSavedAndReadBack() throws {
        var initial = state()
        initial.autoEvolve = true
        let store = try makeStore(initial)
        store.autoEvolve = false
        let reloaded = try JSONDecoder().decode(CompanionState.self, from: Data(contentsOf: store.fileURL))
        XCTAssertFalse(reloaded.autoEvolve)
    }
}

private func plainNode(_ id: Int, _ children: [EvoNode] = [], item: String? = nil, trade: Bool = false) -> EvoNode {
    let method = trade ? EvoMethod(trigger: "trade") : item.map { EvoMethod(trigger: "use-item", item: $0) }
        ?? EvoMethod(trigger: "level-up")
    return EvoNode(speciesID: id, children: children, methods: [method])
}

private struct TreeProvider: PokeProviding {
    let tree: EvoNode
    var rarity = Rarity.common
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: tree.speciesID, tree: tree, rarity: rarity, names: [:])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [BaseSpecies(id: tree.speciesID, captureRate: 255)] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

/// What the player does on purpose still evolves with the switch off; a hatch overflow does not.
@MainActor
final class AutoEvolveExplicitTests: XCTestCase {
    private func store(tree: EvoNode, rarity: Rarity = .common, state: CompanionState = CompanionState(),
                       inventory: [ItemKind: Int] = [:]) throws -> CompanionStore {
        var state = state
        state.installBaselineSet = true
        state.autoEvolve = false
        for (kind, count) in inventory { state.inventory[kind.rawValue] = count }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("auto-evolve-explicit-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let suite = TestScratch.suiteName("auto-evolve-explicit")
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        return CompanionStore(provider: TreeProvider(tree: tree, rarity: rarity),
                              clock: { Date(timeIntervalSince1970: 1_700_000_000) }, fileURL: file,
                              rng: SeededRNG(seed: 1), dittoDisguiseRollingEnabled: false,
                              defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
    }

    func testAHatchWhoseOverflowOpensAStepWaits() async throws {
        let s = try store(tree: plainNode(1, [plainNode(2, [plainNode(3)])]))
        s.update(todayTokensByProvider: ["test": 0], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                 limitWarning: false, hasUsageData: true)
        s.update(todayTokensByProvider: ["test": 2_700_000], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                 limitWarning: false, hasUsageData: true)
        await s.hatchIfNeeded()

        let mon = try XCTUnwrap(s.state.active)
        XCTAssertEqual(mon.stageIndex, 0)
        XCTAssertGreaterThanOrEqual(mon.usedAtStage, s.stageThreshold(for: mon))
        XCTAssertEqual(s.raisedWaitingToEvolveID, mon.profile?.instanceID)
    }

    func testAnEvolutionStoneStillEvolves() async throws {
        let s = try store(tree: plainNode(1, [plainNode(2, item: "fire-stone")]), inventory: [.fireStone: 1])
        await s.hatch(baseID: 1)
        XCTAssertEqual(s.useEvolutionStone(.fireStone), .evolved)
        XCTAssertEqual(s.currentSpeciesID, 2)
    }

    func testARareCandyStillEvolves() async throws {
        let s = try store(tree: plainNode(1, [plainNode(2, [plainNode(3)])]), rarity: .legendary,
                          inventory: [.rareCandy: 1])
        await s.hatch(baseID: 1)
        XCTAssertEqual(s.planRareCandyUse(count: 1)?.evolves, true)
        XCTAssertEqual(s.useRareCandy(count: 1), .evolved)
        XCTAssertEqual(s.currentSpeciesID, 2)
    }

    func testALinkingCordStillEvolves() async throws {
        var state = CompanionState()
        var entry = DexEntry(baseID: 92, finalID: 93, chainOrder: [92, 93], rarity: .common, caughtAt: nil,
                             profile: PokemonProfile.generate(seed: 7, instanceID: "haunter"))
        entry.id = "haunter"
        state.dex = [entry]
        let s = try store(tree: plainNode(92, [plainNode(93, [plainNode(94, trade: true)])]), state: state,
                          inventory: [.linkingCord: 1])

        let result = await s.useLinkingCord(on: "haunter")
        XCTAssertEqual(result, .evolved)
        XCTAssertEqual(s.state.dex.first?.finalID, 94)
    }
}
