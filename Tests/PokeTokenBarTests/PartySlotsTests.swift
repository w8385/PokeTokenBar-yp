import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct PartyLineProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: EvoNode(speciesID: 4, children: [
            EvoNode(speciesID: 5, children: [EvoNode(speciesID: 6, children: [])])]),
                rarity: .common,
                names: [4: ["en": "Charmander"], 5: ["en": "Charmeleon"], 6: ["en": "Charizard"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

@MainActor
final class PartySlotsTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    nonisolated(unsafe) private var suites: [String] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    private static let lineID = "line"

    private static func graduate(_ id: String, species: Int = 25) -> DexEntry {
        DexEntry(id: id, baseID: species, finalID: species, chainOrder: [species], rarity: .common,
                 caughtAt: Date(timeIntervalSince1970: 1_000), isShiny: false, nature: .adamant,
                 profile: PokemonProfile.generate(seed: UInt64(species), instanceID: id),
                 names: [species: ["en": "Mon \(species)"]])
    }

    private static func lineMon(_ id: String = lineID) -> MonState {
        MonState(baseID: 4, pathIDs: [4, 5, 6], stageIndex: 1, usedAtStage: 50, rarity: .common, totalForms: 3,
                 profile: PokemonProfile.generate(seed: 4, instanceID: id))
    }

    private static func lineState(graduates: [String] = []) -> CompanionState {
        var state = CompanionState()
        state.installBaselineSet = true
        state.language = .en
        state.claimedTodayTokensByProvider = ["test": 0]
        state.lastDate = "d1"
        state.usedSinceInstall = 90_000_000_000
        state.active = lineMon()
        state.dex = graduates.enumerated().map { graduate($1, species: 25 + $0) }
        return state
    }

    /// A save written before the party: no `party`, `partyVersion`, `eggID` or `storedEggs`, friends in
    /// `friendEntryIDs` with stored lines prefixed.
    private static func legacyDecode(_ state: CompanionState, friends: [String]?) throws -> CompanionState {
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        for key in ["party", "partyVersion", "eggID", "storedEggs"] { object[key] = nil }
        if let friends { object["friendEntryIDs"] = friends }
        return try JSONDecoder().decode(CompanionState.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private func makeStore(_ state: CompanionState) throws -> CompanionStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("party-slots-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        paths.append(dir)
        let url = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: url)
        let suite = TestScratch.suiteName("party-slots")
        suites.append(suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return CompanionStore(provider: PartyLineProvider(), clock: { Date(timeIntervalSince1970: 1_800_000_000) },
                              fileURL: url, rng: SeededRNG(seed: 3), dittoDisguiseRollingEnabled: false,
                              defaults: defaults)
    }

    private func reloaded(_ store: CompanionStore) throws -> CompanionStore {
        store.save()
        let suite = TestScratch.suiteName("party-slots")
        suites.append(suite)
        return CompanionStore(provider: PartyLineProvider(), clock: { Date(timeIntervalSince1970: 1_800_000_000) },
                              fileURL: store.fileURL, rng: SeededRNG(seed: 3), dittoDisguiseRollingEnabled: false,
                              defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
    }

    // MARK: Migration of old saves

    func testAnOldSaveWithOnlyTheLineHasAPartyOfOne() throws {
        let state = try Self.legacyDecode(Self.lineState(), friends: nil)
        XCTAssertEqual(state.party, [Self.lineID])
        XCTAssertEqual(state.partyVersion, CompanionState.currentPartyVersion)
    }

    func testAnOldSaveKeepsTheLineFirstThenItsFriendsInOrder() throws {
        var old = Self.lineState(graduates: ["g1", "g2"])
        old.storedLines["kept"] = StoredLine(mon: Self.lineMon("kept"), spentAtStore: 0)
        let state = try Self.legacyDecode(old, friends: ["g2", "stored:kept"])
        XCTAssertEqual(state.party, [Self.lineID, "g2", "kept"])
    }

    func testAnOldEggSaveGetsAnEggIDInSlotOne() throws {
        var old = Self.lineState(graduates: ["g1"])
        old.active = nil
        let state = try Self.legacyDecode(old, friends: ["g1"])
        let egg = try XCTUnwrap(state.eggID)
        XCTAssertEqual(state.party, [egg, "g1"])
    }

    func testAnOldSaveRaisingAGraduateKeepsTheParkedLineBesideIt() throws {
        var old = Self.lineState(graduates: ["g1", "g2"])
        old.raisedEntryID = "g1"
        let state = try Self.legacyDecode(old, friends: ["g2"])
        XCTAssertEqual(state.party, ["g1", Self.lineID, "g2"])
        XCTAssertEqual(state.partnerBoxIDs, ["g2"])
    }

    func testAnOldSaveDropsFriendsItNoLongerOwns() throws {
        let state = try Self.legacyDecode(Self.lineState(graduates: ["g1"]), friends: ["gone", "stored:gone", "g1"])
        XCTAssertEqual(state.party, [Self.lineID, "g1"])
    }

    func testASaveAlreadyOnPartiesIgnoresALeftoverFriendList() throws {
        var current = Self.lineState(graduates: ["g1"])
        current.party = [Self.lineID]
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(current)) as? [String: Any])
        object["friendEntryIDs"] = ["g1"]
        let state = try JSONDecoder().decode(CompanionState.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(state.party, [Self.lineID])
    }

    func testAnImportedOldSaveMigratesThroughTheEnvelope() throws {
        let old = Self.lineState(graduates: ["g1"])
        let data = try SaveTransfer.encode(state: old, appVersion: "2.0.0", deviceName: "test",
                                           now: Date(timeIntervalSince1970: 1_800_000_000))
        var envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var body = try XCTUnwrap(envelope["state"] as? [String: Any])
        for key in ["party", "partyVersion", "eggID", "storedEggs"] { body[key] = nil }
        body["friendEntryIDs"] = ["g1"]
        envelope["state"] = body
        let decoded = try SaveTransfer.decode(JSONSerialization.data(withJSONObject: envelope))
        XCTAssertEqual(SaveTransfer.sanitized(decoded.state).party, [Self.lineID, "g1"])
    }

    func testThePartyRoundTripsThroughTheSaveFile() throws {
        var state = Self.lineState(graduates: ["g1", "g2"])
        state.party = [Self.lineID, "g2", "egg-2", "g1"]
        state.storedEggs = ["egg-2": StoredEgg(usage: 1_234, tier: .rare, scouted: true)]
        let store = try makeStore(state)
        let again = try reloaded(store)
        XCTAssertEqual(again.state.party, [Self.lineID, "g2", "egg-2", "g1"])
        XCTAssertEqual(again.state.storedEggs, state.storedEggs)
        XCTAssertEqual(again.partySubjects.map(\.isEgg), [false, false, true, false])
    }

    // MARK: Reconcile

    func testReconcileDropsTheLastBoxMembersPastSixButNeverAPinnedOne() {
        var state = Self.lineState(graduates: ["g1", "g2", "g3", "g4", "g5", "g6"])
        state.storedEggs = ["egg-a": StoredEgg()]
        state.party = [Self.lineID, "g1", "g2", "g3", "g4", "g5", "g6", "egg-a"]
        state.reconcileParty()
        XCTAssertEqual(state.party, [Self.lineID, "g1", "g2", "g3", "g4", "egg-a"])
    }

    func testReconcileKeepsTheMainInSlotOne() {
        var state = Self.lineState(graduates: ["g1"])
        state.party = ["g1", Self.lineID]
        state.reconcileParty()
        XCTAssertEqual(state.party, [Self.lineID, "g1"])
    }

    // MARK: Slot moves

    func testAddingFillsTheNextBallUntilSix() throws {
        let store = try makeStore(Self.lineState(graduates: ["g1", "g2", "g3", "g4", "g5", "g6"]))
        for id in ["g1", "g2", "g3", "g4", "g5"] { XCTAssertTrue(store.addToParty(entryID: id)) }
        XCTAssertFalse(store.addToParty(entryID: "g6"))
        XCTAssertEqual(store.state.party, [Self.lineID, "g1", "g2", "g3", "g4", "g5"])
        XCTAssertFalse(store.addToParty(entryID: "g1"))
        XCTAssertTrue(store.sendToBox("g3"))
        XCTAssertTrue(store.addToParty(entryID: "g6"))
        XCTAssertEqual(store.state.party.last, "g6")
    }

    func testOnlyBoxMembersCanBeSentToTheBox() throws {
        var state = Self.lineState(graduates: ["g1", "g2"])
        state.raisedEntryID = "g1"
        state.storedEggs = ["egg-a": StoredEgg()]
        state.party = ["g1", Self.lineID, "egg-a", "g2"]
        let store = try makeStore(state)
        XCTAssertFalse(store.sendToBox("g1"))
        XCTAssertFalse(store.sendToBox(Self.lineID))
        XCTAssertFalse(store.sendToBox("egg-a"))
        XCTAssertTrue(store.sendToBox("g2"))
        XCTAssertEqual(store.state.party, ["g1", Self.lineID, "egg-a"])
    }

    func testMovingNeverTakesOrLeavesSlotOne() throws {
        var state = Self.lineState(graduates: ["g1", "g2"])
        state.party = [Self.lineID, "g1", "g2"]
        let store = try makeStore(state)
        XCTAssertFalse(store.movePartyMember("g1", by: -1))
        XCTAssertFalse(store.movePartyMember(Self.lineID, by: 1))
        XCTAssertFalse(store.movePartyMember("g2", by: 1))
        XCTAssertTrue(store.movePartyMember("g1", by: 1))
        XCTAssertEqual(store.state.party, [Self.lineID, "g2", "g1"])
    }

    func testMakingAGraduateMainParksTheLineBesideIt() throws {
        var state = Self.lineState(graduates: ["g1"])
        state.party = [Self.lineID, "g1"]
        let store = try makeStore(state)
        XCTAssertTrue(store.setMain("g1"))
        XCTAssertEqual(store.state.raisedEntryID, "g1")
        XCTAssertEqual(store.state.party, ["g1", Self.lineID])
        XCTAssertTrue(store.setMain(Self.lineID))
        XCTAssertNil(store.state.raisedEntryID)
        XCTAssertEqual(store.state.party.first, Self.lineID)
    }

    func testRaisingIntoAFullPartyGivesTheLineTheLastBoxMembersSlot() throws {
        var state = Self.lineState(graduates: ["g1", "g2", "g3", "g4", "g5", "g6"])
        state.party = [Self.lineID, "g1", "g2", "g3", "g4", "g5"]
        let store = try makeStore(state)
        XCTAssertTrue(store.raise(entryID: "g6"))
        XCTAssertEqual(store.state.party, ["g6", "g1", "g2", "g3", "g4", Self.lineID])
    }

    func testAStoredLineOverTheEggKeepsTheEggWaitingInItsSlot() throws {
        var state = Self.lineState()
        state.active = nil
        state.storedLines["kept"] = StoredLine(mon: Self.lineMon("kept"), spentAtStore: 0)
        state.eggUsage = 4_321
        state.eggTier = .rare
        let store = try makeStore(state)
        let egg = try XCTUnwrap(store.state.eggID)
        XCTAssertTrue(store.addToParty(entryID: "kept"))
        XCTAssertTrue(store.setMain("kept"))
        XCTAssertEqual(store.state.party, ["kept", egg])
        XCTAssertEqual(store.state.storedEggs[egg], StoredEgg(usage: 4_321, tier: .rare))
        XCTAssertEqual(store.state.eggUsage, 0)
        XCTAssertEqual(store.partySubjects.map(\.isEgg), [false, true])

        XCTAssertTrue(store.setMain(egg))
        XCTAssertEqual(store.state.eggID, egg)
        XCTAssertEqual(store.state.eggUsage, 4_321)
        XCTAssertEqual(store.state.eggTier, .rare)
        XCTAssertTrue(store.state.storedEggs.isEmpty)
        XCTAssertEqual(store.state.party, [egg, "kept"])
        XCTAssertNotNil(store.state.storedLines["kept"])
    }

    func testPartnersAreOnlyGraduatesAndStoredLinesBesideTheMain() throws {
        var state = Self.lineState(graduates: ["g1", "g2"])
        state.raisedEntryID = "g1"
        state.storedLines["kept"] = StoredLine(mon: Self.lineMon("kept"), spentAtStore: 0)
        state.storedEggs = ["egg-a": StoredEgg()]
        state.party = ["g1", Self.lineID, "egg-a", "kept", "g2"]
        XCTAssertEqual(state.partnerBoxIDs, ["kept", "g2"])
    }

    // MARK: Eggs

    func testAnEggWithAFreeSlotBecomesMainAndTheLineMovesToTheFreeBall() async throws {
        var state = Self.lineState(graduates: ["g1"])
        state.party = [Self.lineID, "g1"]
        let store = try makeStore(state)
        XCTAssertFalse(store.newEggSendsActiveToBox)
        await store.loadCurrentLine()
        let line = try XCTUnwrap(store.state.active)
        let name = store.displayName
        XCTAssertTrue(store.buyEgg(nil))
        let egg = try XCTUnwrap(store.state.eggID)
        XCTAssertEqual(store.state.party, [egg, "g1", Self.lineID])
        XCTAssertEqual(store.state.storedLines[Self.lineID],
                       StoredLine(mon: line, spentAtStore: store.state.spentTokens))
        XCTAssertEqual(store.latestEvent?.text, store.l.newEggMovedReplaced(name, toBox: false))
    }

    func testAnEggWithAFullPartySendsTheReplacedPokemonToTheBoxWithItsProgress() async throws {
        var state = Self.lineState(graduates: ["g1", "g2", "g3", "g4", "g5"])
        state.party = [Self.lineID, "g1", "g2", "g3", "g4", "g5"]
        let store = try makeStore(state)
        XCTAssertTrue(store.newEggSendsActiveToBox)
        await store.loadCurrentLine()
        let line = try XCTUnwrap(store.state.active)
        let name = store.displayName
        let wallet = store.availableTokens

        XCTAssertTrue(store.buyEgg(nil))
        let egg = try XCTUnwrap(store.state.eggID)
        XCTAssertEqual(store.state.party, [egg, "g1", "g2", "g3", "g4", "g5"])
        XCTAssertEqual(store.state.storedLines[Self.lineID],
                       StoredLine(mon: line, spentAtStore: store.state.spentTokens))
        XCTAssertEqual(store.state.partnerBoxIDs, ["g1", "g2", "g3", "g4", "g5"])
        XCTAssertEqual(store.availableTokens, wallet - store.price(of: .egg(nil)))
        XCTAssertEqual(store.latestEvent?.text, store.l.newEggMovedReplaced(name, toBox: true))
        XCTAssertNotEqual(store.l.newEggMovedReplaced(name, toBox: true),
                          store.l.newEggMovedReplaced(name, toBox: false))
    }

    func testTheBoxedLineResumesWithTheProgressItHadWhenTheEggReplacedIt() throws {
        var state = Self.lineState(graduates: ["g1", "g2", "g3", "g4", "g5"])
        state.party = [Self.lineID, "g1", "g2", "g3", "g4", "g5"]
        let store = try makeStore(state)
        let line = try XCTUnwrap(store.state.active)
        XCTAssertTrue(store.buyEgg(nil))
        let reopened = try reloaded(store)
        XCTAssertEqual(reopened.state.storedLines[Self.lineID]?.mon, line)
    }

    func testEggsGotWhileIncubatingQueueInOrderWithoutTouchingTheParty() throws {
        let prize = try XCTUnwrap(HiddenBossPrize.all.first).eggSpeciesID
        let kanto = ScoutPool.region(.kanto)
        var state = Self.lineState(graduates: ["g1", "g2"])
        state.active = nil
        state.eggID = "egg-now"
        state.party = ["egg-now", "g1", "g2"]
        state.inventory[kanto.inventoryKey] = 1
        state.scoutDraws[kanto.key] = [1]
        state.inventory[HiddenBossPrize.eggKey(prize)] = 1
        let store = try makeStore(state)
        let before = store.state

        XCTAssertTrue(store.buyEgg(nil))
        XCTAssertTrue(store.pickScout(kanto, speciesID: 1))
        XCTAssertTrue(store.hatchPrizeEgg(speciesID: prize))
        XCTAssertEqual(store.state.party, before.party)
        XCTAssertEqual(store.state.eggID, before.eggID)
        XCTAssertEqual(store.state.eggQueue.map(\.egg.pendingHatchID), [nil, 1, prize])
        XCTAssertEqual(store.state.eggQueue.map(\.shownSpeciesID), [nil, 1, prize])
    }

    func testANewEggBesideAWaitingEggGetsItsOwnBall() throws {
        var state = Self.lineState()
        state.storedEggs = ["egg-a": StoredEgg(usage: 700)]
        state.party = [Self.lineID, "egg-a"]
        let store = try makeStore(state)
        XCTAssertTrue(store.buyEgg(nil))
        let egg = try XCTUnwrap(store.state.eggID)
        XCTAssertNotEqual(egg, "egg-a")
        XCTAssertEqual(store.state.party, [egg, "egg-a", Self.lineID])
        XCTAssertEqual(store.state.storedEggs, ["egg-a": StoredEgg(usage: 700)])
    }

    func testAScoutPickSwapsInItsEggWithoutAPicker() async throws {
        for graduates in [["g1"], ["g1", "g2", "g3", "g4", "g5"]] {
            var state = Self.lineState(graduates: graduates)
            state.party = [Self.lineID] + graduates
            let kanto = ScoutPool.region(.kanto)
            state.inventory[kanto.inventoryKey] = 1
            state.scoutDraws[kanto.key] = [1]
            let store = try makeStore(state)
            await store.loadCurrentLine()
            let line = try XCTUnwrap(store.state.active)
            XCTAssertTrue(store.pickScout(kanto, speciesID: 1))
            let egg = try XCTUnwrap(store.state.eggID)
            let full = graduates.count == 5
            XCTAssertEqual(store.state.party, [egg] + graduates + (full ? [] : [Self.lineID]))
            XCTAssertEqual(store.state.storedLines[Self.lineID]?.mon, line)
            XCTAssertEqual(store.state.pendingHatchID, 1)
            XCTAssertEqual(store.scoutTicketCount(kanto), 0)
            XCTAssertEqual(store.latestEvent?.text, store.l.newEggMovedReplaced("Charizard", toBox: full))
        }
    }

    func testAPrizeEggSwapsInWithoutAPicker() async throws {
        let prize = try XCTUnwrap(HiddenBossPrize.all.first).eggSpeciesID
        for graduates in [["g1"], ["g1", "g2", "g3", "g4", "g5"]] {
            var state = Self.lineState(graduates: graduates)
            state.party = [Self.lineID] + graduates
            state.inventory[HiddenBossPrize.eggKey(prize)] = 1
            let store = try makeStore(state)
            await store.loadCurrentLine()
            let line = try XCTUnwrap(store.state.active)
            XCTAssertTrue(store.hatchPrizeEgg(speciesID: prize))
            let egg = try XCTUnwrap(store.state.eggID)
            let full = graduates.count == 5
            XCTAssertEqual(store.state.party, [egg] + graduates + (full ? [] : [Self.lineID]))
            XCTAssertEqual(store.state.storedLines[Self.lineID]?.mon, line)
            XCTAssertEqual(store.prizeEggCount(speciesID: prize), 0)
            XCTAssertEqual(store.latestEvent?.text, store.l.newEggMovedReplaced("Charizard", toBox: full))
        }
    }

    func testAnEggSwappedInWithAFullPartyHatchesInSlotOneAndKeepsTheOtherFive() async throws {
        var state = Self.lineState(graduates: ["g1", "g2", "g3", "g4", "g5"])
        state.party = [Self.lineID, "g1", "g2", "g3", "g4", "g5"]
        let store = try makeStore(state)
        XCTAssertTrue(store.buyEgg(nil))
        let egg = try XCTUnwrap(store.state.eggID)
        await store.hatch(baseID: 4)
        XCTAssertEqual(store.state.active?.profile?.instanceID, egg)
        XCTAssertEqual(store.state.party, [egg, "g1", "g2", "g3", "g4", "g5"])
        XCTAssertNotNil(store.state.storedLines[Self.lineID])
    }

    func testTheHatchedPokemonKeepsTheEggsBall() async throws {
        var state = Self.lineState(graduates: ["g1"])
        state.party = [Self.lineID, "g1"]
        let store = try makeStore(state)
        XCTAssertTrue(store.buyEgg(nil))
        let egg = try XCTUnwrap(store.state.eggID)
        await store.hatch(baseID: 4)
        XCTAssertEqual(store.state.active?.profile?.instanceID, egg)
        XCTAssertNil(store.state.eggID)
        XCTAssertEqual(store.state.party, [egg, "g1", Self.lineID])
    }

    // MARK: Floating row

    func testFriendsSplitEvenlyWithTheExtraOneOnTheLeft() {
        XCTAssertEqual(PetRowLayout(friendCount: 1, leftCount: 1).slotOrder, [1, 0])
        XCTAssertEqual(PetRowLayout(friendCount: 2, leftCount: 1).slotOrder, [1, 0, 2])
        XCTAssertEqual(PetRowLayout(friendCount: 3, leftCount: 2).slotOrder, [2, 1, 0, 3])
        XCTAssertEqual(PetRowLayout(friendCount: 5, leftCount: 3).slotOrder, [3, 2, 1, 0, 4, 5])
        XCTAssertEqual(PetRowLayout(friendCount: 5, leftCount: 0).slotOrder, [0, 1, 2, 3, 4, 5])
        for count in 0...5 {
            XCTAssertEqual(PetRowLayout.leftCount(friendCount: count, leftRoom: 10, rightRoom: 10), (count + 1) / 2)
        }
        XCTAssertEqual(PetRowLayout.leftCount(friendCount: 5, leftRoom: 0, rightRoom: 10), 0)
        XCTAssertEqual(PetRowLayout.leftCount(friendCount: 5, leftRoom: 10, rightRoom: 0), 5)
        XCTAssertEqual(PetRowLayout.leftCount(friendCount: 5, leftRoom: 1, rightRoom: 10), 1)
        XCTAssertEqual(PetRowLayout.leftCount(friendCount: 5, leftRoom: 10, rightRoom: 1), 4)
    }

    func testTheRowStaysOnANarrowScreenForEveryPartySize() {
        let petSize: CGFloat = 64
        let visible = NSRect(x: 0, y: 0, width: 420, height: 300)
        for friends in 0...5 {
            for x in stride(from: CGFloat(0), through: visible.maxX - petSize, by: 4) {
                let origin = NSPoint(x: x, y: 40)
                let left = FloatingPetController.friendsLeftCount(petOrigin: origin, petSize: petSize,
                                                                  friendCount: friends, visibleFrame: visible)
                let layout = PetRowLayout(friendCount: friends, leftCount: left)
                let panel = FloatingPetController.panelSize(petSize: petSize, showingBubble: false, layout: layout)
                let panelX = FloatingPetController.panelOrigin(petOrigin: origin, petSize: petSize, panelSize: panel,
                                                               layout: layout).x
                XCTAssertGreaterThanOrEqual(panelX, visible.minX, "friends \(friends) at x \(x)")
                XCTAssertLessThanOrEqual(panelX + panel.width, visible.maxX, "friends \(friends) at x \(x)")
            }
        }
    }

    func testEachFriendLandsOnItsOwnSlotWhenClicked() {
        let petSize: CGFloat = 64
        let slot = PetRowLayout.friendSlotWidth(petSize: petSize)
        for friends in 1...5 {
            for left in 0...friends {
                let layout = PetRowLayout(friendCount: friends, leftCount: left)
                let mainX = layout.mainXOffset(petSize: petSize, bubbleWidth: nil)
                var hits: [PetRowLayout.Hit] = []
                for index in 0..<left { hits.append(layout.hit(x: mainX - slot * (CGFloat(index) + 0.5),
                                                               petSize: petSize, bubbleWidth: nil)) }
                for index in 0..<(friends - left) {
                    hits.append(layout.hit(x: mainX + petSize + slot * (CGFloat(index) + 0.5), petSize: petSize,
                                           bubbleWidth: nil))
                }
                XCTAssertEqual(hits, (0..<friends).map { .friend($0) }, "friends \(friends) left \(left)")
                XCTAssertEqual(layout.hit(x: mainX + petSize / 2, petSize: petSize, bubbleWidth: nil), .main)
            }
        }
    }

    func testTheFloatingRowTakesExactlyThePanelWidthForEveryPartySize() throws {
        let state = Self.lineState(graduates: ["g1", "g2", "g3", "g4", "g5"])
        let store = try makeStore(state)
        let suite = TestScratch.suiteName("party-slots")
        suites.append(suite)
        let usage = UsageStore(providers: [], statusProvider: NoProviderStatus(), autoRefresh: false,
                               defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
        let petSize = CGFloat(usage.floatingPetSize)
        for friends in 0...5 {
            store.state.party = [Self.lineID] + ["g1", "g2", "g3", "g4", "g5"].prefix(friends)
            store.save()
            XCTAssertEqual(store.friendSubjects.count, friends)
            let left = (friends + 1) / 2
            let crowd = PetCrowd(settle: .seconds(120))
            crowd.friendsLeftCount = left
            let layout = PetRowLayout(friendCount: friends, leftCount: left)
            let panel = FloatingPetController.panelSize(petSize: petSize, showingBubble: false, layout: layout)
            let view = FloatingPetView(animated: false, crowd: crowd).environment(usage).environment(store).fixedSize()
            XCTAssertEqual(LayoutMeasure.size(view).width, panel.width, accuracy: 0.5, "friends \(friends)")
        }
    }

    func testTheHomeBallRowFitsThePopover() throws {
        var state = Self.lineState(graduates: ["g1", "g2", "g3", "g4", "g5"])
        state.party = [Self.lineID, "g1", "g2", "g3", "g4", "g5"]
        let store = try makeStore(state)
        let row = PartyBallRow(store: store, crowd: PetCrowd())
        XCTAssertEqual(LayoutMeasure.size(row).width, PartyBallRow.rowWidth, accuracy: 0.5)
        XCTAssertLessThanOrEqual(PartyBallRow.rowWidth, PopoverMetrics.contentWidth)
    }
}
