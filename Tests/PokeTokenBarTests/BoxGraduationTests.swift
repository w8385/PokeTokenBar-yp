import XCTest
@testable import PokeTokenBar

/// A stored line graduates in the Box once it has no step left and its XP is full.
final class BoxGraduationTests: StoredLineHarness {
    static let zardID = "zard"
    static let goodraID = "goodra"

    func fullXP(_ mon: MonState) -> Int { mon.phaseThreshold }

    func finalForm(_ id: String, path: [Int], seed: UInt64, short: Int = 0) -> MonState {
        var mon = storedMon(id, path: path, stage: path.count - 1, seed: seed)
        mon.usedAtStage = fullXP(mon) - short
        return mon
    }

    func graduatedState(short: Int = 0, inParty: Bool = true) -> CompanionState {
        var state = baseState()
        store(finalForm(Self.zardID, path: [4, 5, 6], seed: 61, short: short), in: &state, inParty: inParty)
        return state
    }

    func graduate(_ store: CompanionStore, _ id: String) -> DexEntry? {
        store.state.dex.first { $0.id == id && !$0.isReleased }
    }

    func testAFullMemberAtItsFinalFormGraduatesInTheBoxAndKeepsItsSlot() async throws {
        let store = try makeStore(graduatedState())
        let active = store.state.active
        await store.checkPartyEvolution()

        XCTAssertNil(store.state.storedLines[Self.zardID])
        let record = try XCTUnwrap(graduate(store, Self.zardID))
        XCTAssertEqual(record.finalID, 6)
        XCTAssertEqual(record.chainOrder, [4, 5, 6])
        XCTAssertEqual(record.profile?.level, 100)
        XCTAssertEqual(store.state.dex.filter { $0.id == Self.zardID }.count, 1, "the released record is replaced")
        XCTAssertTrue(store.state.collectedFinals.contains("4:6"))
        XCTAssertEqual(Array(store.state.party.dropFirst()), [Self.zardID], "it keeps its party slot")
        XCTAssertEqual(store.boxIndividual(id: Self.zardID)?.role, .friend)
        XCTAssertEqual(store.friendSubjects.map(\.entryID), [Self.zardID])
        XCTAssertNil(store.justGraduated, "Home belongs to the raised Pokémon")
        XCTAssertEqual(store.state.active?.profile?.instanceID, active?.profile?.instanceID)
        XCTAssertEqual(store.state.active?.usedAtStage, active?.usedAtStage)
        XCTAssertEqual(store.latestEvent?.text, store.l.boxGraduatedLine("#6"))
    }

    func testUsageThatFillsAMembersLastStageGraduatesItOnTheNextCheck() async throws {
        let store = try makeStore(graduatedState(short: 1_000))
        await store.checkPartyEvolution()
        XCTAssertNil(graduate(store, Self.zardID), "still short")

        feed(store, 1_000)
        XCTAssertEqual(try storedMon(store, Self.zardID).usedAtStage, fullXP(try storedMon(store, Self.zardID)))
        await store.checkPartyEvolution()
        XCTAssertNotNil(graduate(store, Self.zardID))
    }

    func testTheXPPastABoxGraduationGoesToNoOne() async throws {
        var state = graduatedState(short: -5_000_001)
        state.party += [Self.gradID, Self.otherGradID]
        let store = try makeStore(state)
        let growth = { (id: String) in store.state.dex.first { $0.id == id }?.profile?.growthTokens ?? -1 }
        let grad = growth(Self.gradID)
        let otherGrad = growth(Self.otherGradID)
        let active = store.state.active?.usedAtStage

        await store.checkPartyEvolution()

        XCTAssertNotNil(graduate(store, Self.zardID))
        XCTAssertEqual(growth(Self.gradID), grad)
        XCTAssertEqual(growth(Self.otherGradID), otherGrad)
        XCTAssertEqual(store.state.active?.usedAtStage, active)
    }

    func testAMemberShortOfXPStaysInTheBoxEvenAtLevel100() async throws {
        var state = graduatedState(short: 1)
        state.storedLines[Self.zardID]?.mon.profile?.level = 100
        let store = try makeStore(state)
        await store.checkPartyEvolution()
        XCTAssertNotNil(store.state.storedLines[Self.zardID], "it still needs XP to graduate")
        XCTAssertNil(graduate(store, Self.zardID))
    }

    func testAMemberWithAStepLeftDoesNotGraduate() async throws {
        var state = baseState()
        var charmeleon = storedMon("meleon", path: [4, 5, 6], stage: 1, seed: 63)
        charmeleon.usedAtStage = fullXP(charmeleon)
        store(charmeleon, in: &state)
        var munchlax = storedMon("munch", path: [446, 143], seed: 64)
        munchlax.usedAtStage = fullXP(munchlax)
        store(munchlax, in: &state)
        let store = try makeStore(state)
        await store.checkPartyEvolution()
        XCTAssertEqual(try storedMon(store, "meleon").currentID, 6, "it evolves and starts its last stage")
        XCTAssertEqual(try storedMon(store, "munch").currentID, 446, "its step waits on the player")
        XCTAssertNil(graduate(store, "meleon"))
        XCTAssertNil(graduate(store, "munch"))
    }

    func testADittoInDisguiseDoesNotGraduate() async throws {
        var state = baseState()
        var ditto = finalForm("ditto", path: [4, 5, 6], seed: 65)
        ditto.dittoDisguise = 4
        store(ditto, in: &state)
        let store = try makeStore(state)
        await store.checkPartyEvolution()
        XCTAssertNotNil(store.state.storedLines["ditto"])
        XCTAssertNil(graduate(store, "ditto"))
    }

    func testAnEverstoneStopsTheStepButNotTheGraduation() async throws {
        var state = graduatedState()
        var charmeleon = storedMon("meleon", path: [4, 5, 6], stage: 1, seed: 63)
        charmeleon.usedAtStage = fullXP(charmeleon)
        store(charmeleon, in: &state)
        state.heldItems[Self.zardID] = ItemKind.everstone.rawValue
        state.heldItems["meleon"] = ItemKind.everstone.rawValue
        let store = try makeStore(state)
        await store.checkPartyEvolution()
        XCTAssertNotNil(graduate(store, Self.zardID))
        XCTAssertEqual(store.heldItem(of: Self.zardID), .everstone)
        XCTAssertEqual(try storedMon(store, "meleon").currentID, 5)
    }

    func testTwoMembersFinishingTogetherGraduateInOneNotice() async throws {
        var state = graduatedState()
        store(finalForm(Self.goodraID, path: [704, 705, 706], seed: 66), in: &state)
        let store = try makeStore(state)
        let before = store.latestEvent?.seq ?? 0
        await store.checkPartyEvolution()
        XCTAssertNotNil(graduate(store, Self.zardID))
        XCTAssertNotNil(graduate(store, Self.goodraID))
        XCTAssertEqual(store.latestEvent?.seq, before + 1)
        let text = try XCTUnwrap(store.latestEvent?.text)
        XCTAssertTrue(text.contains(store.l.boxGraduatedLine("#6")), text)
        XCTAssertTrue(text.contains(store.l.boxGraduatedLine("#706")), text)
    }

    func testASavedMemberPastItsGraduationPointGraduatesOnTheFirstPeriodicCheck() async throws {
        var state = graduatedState()
        state.storedLines[Self.zardID]?.mon.usedAtStage *= 3
        let data = try JSONEncoder().encode(state)
        let store = try makeStore(try JSONDecoder().decode(CompanionState.self, from: data))
        XCTAssertNotNil(store.state.storedLines[Self.zardID], "loading changes nothing")
        store.checkEvolutionGate()
        try await waitUntil("the stored member to graduate") { self.graduate(store, Self.zardID) != nil }
        XCTAssertNil(store.state.storedLines[Self.zardID])
    }

    func testAFullFinalFormOutsideThePartyGraduatesOnTheFirstPeriodicCheck() async throws {
        var state = graduatedState(inParty: false)
        state.storedLines[Self.zardID]?.mon.profile?.level = 100
        let store = try makeStore(state)
        XCTAssertFalse(store.state.isInParty(Self.zardID))
        store.checkEvolutionGate()
        try await waitUntil("the stored line to graduate") { self.graduate(store, Self.zardID) != nil }
        XCTAssertNil(store.state.storedLines[Self.zardID])
    }

    func testAFinalFormGraduateMemberAtLevel100IsLeftAlone() async throws {
        var state = baseState()
        var profile = PokemonProfile.generate(seed: 67, instanceID: "charizard")
        profile.level = 100
        state.dex.append(DexEntry(id: "charizard", baseID: 4, finalID: 6, chainOrder: [4, 5, 6], rarity: .common,
                                  caughtAt: Date(timeIntervalSince1970: 4_000), profile: profile))
        state.party = ["charizard"]
        let store = try makeStore(state)
        let records = store.state.dex.count
        let before = store.latestEvent?.seq
        await store.checkPartyEvolution()
        XCTAssertEqual(store.state.dex.count, records)
        XCTAssertEqual(store.state.dex.first { $0.id == "charizard" }?.finalID, 6)
        XCTAssertEqual(store.latestEvent?.seq, before)
    }
}
