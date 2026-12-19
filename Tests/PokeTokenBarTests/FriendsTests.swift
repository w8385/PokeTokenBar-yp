import SwiftUI
import XCTest
@testable import PokeTokenBar

@MainActor
final class FriendsTests: XCTestCase {
    private final class Clock { var now = Date(timeIntervalSince1970: 1_700_000_000) }

    private let line = EvoLine(
        baseID: 1,
        tree: EvoNode(speciesID: 1, children: [EvoNode(speciesID: 2, children: [])]),
        rarity: .common,
        names: [1: ["en": "P1"], 2: ["en": "P2"]])

    private func entry(_ id: String, final finalID: Int = 2, released: Bool = false, shiny: Bool = false) -> DexEntry {
        DexEntry(id: id, baseID: 1, finalID: finalID, chainOrder: [1, finalID], rarity: .common,
                 caughtAt: Date(timeIntervalSince1970: 1_700_000_000), isShiny: shiny,
                 releasedAt: released ? Date(timeIntervalSince1970: 1_700_000_100) : nil)
    }

    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("friends-\(UUID().uuidString).json")
    }

    private func makeStore(dex: [DexEntry], friends: [String] = [], clock: Clock = Clock(),
                           url: URL? = nil) throws -> CompanionStore {
        let url = url ?? tempURL()
        var state = CompanionState()
        state.installBaselineSet = true
        state.dex = dex
        state.party = friends
        state.pendingHatchID = 1
        try JSONEncoder().encode(state).write(to: url)
        return CompanionStore(provider: StubProvider(value: line), clock: { clock.now }, fileURL: url,
                              rng: SeededRNG(seed: 7))
    }

    // MARK: Picker rules

    func testPickerOffersOnlyGraduatedEntries() throws {
        let store = try makeStore(dex: [entry("a"), entry("b", released: true), entry("c")])
        XCTAssertEqual(Set(store.partyCandidates.map(\.id)), ["a", "c"])
        XCTAssertFalse(store.addToParty(entryID: "b"), "a released entry cannot join")
        XCTAssertFalse(store.addToParty(entryID: "nope"), "an unknown entry cannot join")
        XCTAssertTrue(store.friendSubjects.isEmpty)
    }

    func testAtMostSixInThePartyAndNoDuplicates() throws {
        let ids = ["a", "b", "c", "d", "e", "f"]
        let store = try makeStore(dex: ids.map { entry($0) })
        XCTAssertTrue(store.addToParty(entryID: "a"))
        XCTAssertFalse(store.addToParty(entryID: "a"), "the same entry cannot join twice")
        for id in ids.dropFirst().dropLast() { XCTAssertTrue(store.addToParty(entryID: id)) }
        XCTAssertEqual(store.state.party.count, CompanionState.partySize)
        XCTAssertFalse(store.addToParty(entryID: "f"), "a seventh member is refused")
        XCTAssertEqual(Array(store.state.party.dropFirst()), ["a", "b", "c", "d", "e"])
        XCTAssertEqual(store.friendSubjects.map(\.entryID), ["a", "b", "c", "d", "e"])
        XCTAssertEqual(store.partyCandidates.map(\.id), ["f"], "picked members leave the picker")
    }

    func testSendingAMemberToTheBoxFreesTheSlot() throws {
        let store = try makeStore(dex: ["a", "b", "c"].map { entry($0) }, friends: ["a", "b"])
        XCTAssertTrue(store.sendToBox("a"))
        XCTAssertEqual(store.friendSubjects.map(\.entryID), ["b"])
        XCTAssertTrue(store.addToParty(entryID: "c"))
        XCTAssertEqual(Array(store.state.party.dropFirst()), ["b", "c"])
    }

    func testTheMainCannotGoToTheBox() throws {
        let store = try makeStore(dex: [entry("a")], friends: ["a"])
        let main = try XCTUnwrap(store.state.mainPartyID)
        XCTAssertFalse(store.sendToBox(main))
        XCTAssertEqual(store.state.party.first, main)
    }

    func testFriendSubjectUsesTheFinalSpecies() throws {
        let store = try makeStore(dex: [entry("a", final: 2, shiny: true)], friends: ["a"])
        let friend = try XCTUnwrap(store.friendSubjects.first)
        XCTAssertEqual(friend.speciesID, 2)
        XCTAssertTrue(friend.isShiny)
    }

    // MARK: Save

    func testSaveWithoutTheFieldLoadsWithNoFriends() throws {
        let url = tempURL()
        let json = "{\"installBaselineSet\":true,\"usedSinceInstall\":0,\"spentTokens\":0,"
            + "\"lastDate\":\"d\",\"active\":null,\"dex\":[],\"collectedFinals\":[],\"eggUsage\":0,\"pendingHatchID\":1}"
        try Data(json.utf8).write(to: url)
        let store = CompanionStore(provider: StubProvider(value: line), clock: { Date() }, fileURL: url,
                                   rng: SeededRNG(seed: 7))
        XCTAssertEqual(store.state.party, [try XCTUnwrap(store.state.eggID)], "only the main's egg stands in the party")
        XCTAssertTrue(store.friendSubjects.isEmpty)
    }

    func testFriendsSurviveARestart() throws {
        let url = tempURL()
        _ = try makeStore(dex: [entry("a"), entry("b")], friends: ["b"], url: url)
        let reloaded = CompanionStore(provider: StubProvider(value: line), clock: { Date() }, fileURL: url,
                                      rng: SeededRNG(seed: 7))
        XCTAssertEqual(reloaded.friendSubjects.map(\.entryID), ["b"])
    }

    func testLoadDropsFriendsThatAreNotGraduatedEntries() throws {
        let store = try makeStore(dex: [entry("a"), entry("r", released: true)], friends: ["a", "r", "gone", "a"])
        XCTAssertEqual(Array(store.state.party.dropFirst()), ["a"])
    }

    func testLoadKeepsOnlyTheFirstSixMembers() throws {
        let ids = ["a", "b", "c", "d", "e", "f"]
        let store = try makeStore(dex: ids.map { entry($0) }, friends: ids)
        XCTAssertEqual(store.state.party.count, CompanionState.partySize)
        XCTAssertEqual(Array(store.state.party.dropFirst()), ["a", "b", "c", "d", "e"])
    }

    func testExportAndImportCarryTheParty() throws {
        var state = CompanionState()
        state.dex = [entry("a"), entry("b")]
        state.party = ["b", "a"]
        let data = try SaveTransfer.encode(state: state, appVersion: "2.5.0", deviceName: "Mac",
                                           now: Date(timeIntervalSince1970: 1_700_000_000))
        let envelope = try SaveTransfer.decode(data)
        XCTAssertEqual(Array(envelope.state.party.dropFirst()), ["b", "a"])
    }

    func testImportDropsAMemberWhoseEntryIsMissing() {
        var state = CompanionState()
        state.dex = [entry("a")]
        state.party = ["a", "missing"]
        XCTAssertEqual(Array(SaveTransfer.sanitized(state).party.dropFirst()), ["a"])
    }

    func testAnOldSaveMigratesItsFriendsIntoThePartyBehindTheMain() throws {
        let url = tempURL()
        let json = "{\"installBaselineSet\":true,\"usedSinceInstall\":0,\"spentTokens\":0,\"lastDate\":\"d\","
            + "\"active\":null,\"dex\":[{\"id\":\"a\",\"baseID\":1,\"finalID\":2,\"chainOrder\":[1,2],"
            + "\"rarity\":\"common\"}],\"collectedFinals\":[],\"eggUsage\":0,\"pendingHatchID\":1,"
            + "\"friendEntryIDs\":[\"a\"]}"
        try Data(json.utf8).write(to: url)
        let store = CompanionStore(provider: StubProvider(value: line), clock: { Date() }, fileURL: url,
                                   rng: SeededRNG(seed: 7))
        XCTAssertEqual(Array(store.state.party.dropFirst()), ["a"])
        XCTAssertEqual(store.state.party.first, store.state.eggID)
        XCTAssertEqual(store.state.partyVersion, CompanionState.currentPartyVersion)
    }

    // MARK: Click

    func testFriendClickGivesNoGrowthAndLeavesTheMainPetClickAlone() throws {
        let suite = TestScratch.suiteName("FriendsTests")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let clock = Clock()
        let url = tempURL()
        var state = CompanionState()
        state.installBaselineSet = true
        state.dex = [entry("a"), entry("b")]
        state.party = ["a", "b"]
        state.pendingHatchID = 1
        try JSONEncoder().encode(state).write(to: url)
        let companion = CompanionStore(provider: StubProvider(value: line), clock: { clock.now }, fileURL: url,
                                       rng: SeededRNG(seed: 7), defaults: defaults)
        let usage = UsageStore(providers: [], statusProvider: NoProviderStatus(), autoRefresh: false, defaults: defaults)
        let controller = FloatingPetController(store: usage, companion: companion, defaults: defaults,
                                               motionOverride: true)
        controller.setDisplayAwake(false)
        controller.crowd.configure(order: [1, 0, 2], motionAllowed: true, active: false)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: url)
        }

        controller.friendClicked(0)
        controller.friendClicked(1)
        XCTAssertEqual(companion.state.clickGrowth, 0)
        XCTAssertEqual(companion.state.eggUsage, 0)

        XCTAssertEqual(companion.growByClick(), ClickGrowth.tokensPerClick)
        XCTAssertEqual(companion.state.clickGrowth, ClickGrowth.tokensPerClick)
        controller.friendClicked(0)
        XCTAssertEqual(companion.state.clickGrowth, ClickGrowth.tokensPerClick)
        XCTAssertEqual(controller.crowd.bubble(1), PetCrowd.Bubble.heart)
    }

    func testFriendClickOutOfRangeIsIgnored() throws {
        let suite = TestScratch.suiteName("FriendsTests")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let url = tempURL()
        let companion = CompanionStore(provider: StubProvider(value: line), fileURL: url, defaults: defaults)
        let usage = UsageStore(providers: [], statusProvider: NoProviderStatus(), autoRefresh: false, defaults: defaults)
        let controller = FloatingPetController(store: usage, companion: companion, defaults: defaults,
                                               motionOverride: true)
        controller.setDisplayAwake(false)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: url)
        }
        controller.friendClicked(0)
        XCTAssertEqual(companion.state.clickGrowth, 0)
    }

    // MARK: Cheer signal

    func testHatchAndEvolveBumpTheCheerSequence() async throws {
        let chain = EvoLine(
            baseID: 1,
            tree: EvoNode(speciesID: 1, children: [EvoNode(speciesID: 2, children: [EvoNode(speciesID: 3, children: [])])]),
            rarity: .common,
            names: [1: ["en": "P1"], 2: ["en": "P2"], 3: ["en": "P3"]])
        let store = CompanionStore(provider: StubProvider(value: chain), clock: { Date() }, fileURL: tempURL(),
                                   rng: SeededRNG(seed: 9))
        XCTAssertEqual(store.cheerSeq, 0)
        await store.hatch(baseID: 1)
        XCTAssertEqual(store.cheerSeq, 1)
        store.applyUsage(PokemonBalance.phaseThreshold(rarity: .common, totalForms: 3, stageIndex: 0))
        XCTAssertEqual(store.cheerSeq, 2)
    }
}

@MainActor
final class PetRowLayoutTests: XCTestCase {
    private let petSize: CGFloat = 96

    func testWithoutFriendsTheLayoutIsTheOldOne() {
        let layout = PetRowLayout.single
        XCTAssertEqual(layout.panelWidth(petSize: petSize, bubbleWidth: nil), petSize)
        XCTAssertEqual(layout.mainXOffset(petSize: petSize, bubbleWidth: nil), 0)
        XCTAssertEqual(layout.slotOrder, [0])
        XCTAssertEqual(layout.hit(x: 5, petSize: petSize, bubbleWidth: nil), .main)
    }

    func testSavedHomeIsTheMainPetWhateverTheFriendsAndBubble() {
        for count in 0...(CompanionState.partySize - 1) {
            for left in 0...count {
                for bubble in [false, true] {
                    let layout = PetRowLayout(friendCount: count, leftCount: left)
                    let size = FloatingPetController.panelSize(petSize: petSize, showingBubble: bubble, layout: layout)
                    let home = NSPoint(x: 400, y: 300)
                    let panel = FloatingPetController.panelOrigin(petOrigin: home, petSize: petSize, panelSize: size,
                                                                  layout: layout, showingBubble: bubble)
                    let back = FloatingPetController.petOrigin(panelOrigin: panel, petSize: petSize, panelSize: size,
                                                               layout: layout, showingBubble: bubble)
                    XCTAssertEqual(back, home, "count \(count) left \(left) bubble \(bubble)")
                }
            }
        }
    }

    func testFriendsFillTheMarginSoABubbleDoesNotMoveThem() {
        let layout = PetRowLayout(friendCount: 2)
        let friends = layout.friendsWidth(petSize: petSize)
        let calm = layout.margins(petSize: petSize, bubbleWidth: nil)
        let bubble = layout.margins(petSize: petSize, bubbleWidth: FloatingPetController.bubbleMinWidth)
        XCTAssertEqual(calm.left, friends)
        XCTAssertGreaterThanOrEqual(bubble.left, friends)
        XCTAssertEqual(layout.slotOrder, [2, 1, 0])
        XCTAssertEqual(PetRowLayout(friendCount: 2, leftCount: 0).slotOrder, [0, 1, 2])
    }

    func testFriendBoxesOverlapTheirNeighbours() {
        let friend = PetRowLayout.friendSize(petSize: petSize)
        let slot = PetRowLayout.friendSlotWidth(petSize: petSize)
        XCTAssertLessThan(slot, friend)
        XCTAssertGreaterThanOrEqual(friend - slot, friend * 0.15)
        XCTAssertLessThanOrEqual(friend - slot, friend * 0.35)
        let layout = PetRowLayout(friendCount: 2)
        XCTAssertEqual(layout.friendsWidth(petSize: petSize), 2 * slot)
        XCTAssertLessThan(layout.friendsWidth(petSize: petSize), 2 * friend)
    }

    func testHitTestFindsTheFriendUnderTheCursor() {
        let layout = PetRowLayout(friendCount: 2)
        let mainX = layout.mainXOffset(petSize: petSize, bubbleWidth: nil)
        let slot = PetRowLayout.friendSlotWidth(petSize: petSize)
        XCTAssertEqual(layout.hit(x: mainX + 10, petSize: petSize, bubbleWidth: nil), .main)
        XCTAssertEqual(layout.hit(x: mainX - 2, petSize: petSize, bubbleWidth: nil), .friend(0))
        XCTAssertEqual(layout.hit(x: mainX - slot - 2, petSize: petSize, bubbleWidth: nil), .friend(1))

        let right = PetRowLayout(friendCount: 2, leftCount: 0)
        XCTAssertEqual(right.hit(x: petSize + 2, petSize: petSize, bubbleWidth: nil), .friend(0))
        XCTAssertEqual(right.hit(x: petSize + slot + 2, petSize: petSize, bubbleWidth: nil), .friend(1))
    }

    func testTheSpriteDrawnInFrontGetsTheClickInTheOverlap() {
        let overlap = PetRowLayout.friendOverlap(petSize: petSize)
        let slot = PetRowLayout.friendSlotWidth(petSize: petSize)
        XCTAssertGreaterThan(overlap, 2)
        for left in [true, false] {
            let layout = PetRowLayout(friendCount: 2, leftCount: left ? 2 : 0)
            let mainX = layout.mainXOffset(petSize: petSize, bubbleWidth: nil)
            func x(fromMainEdge distance: CGFloat) -> CGFloat { left ? mainX - distance : mainX + petSize + distance }
            let insideMain = left ? mainX + 1 : mainX + petSize - 1
            XCTAssertEqual(layout.hit(x: insideMain, petSize: petSize, bubbleWidth: nil), .main, "main over friend 0")
            XCTAssertEqual(layout.hit(x: x(fromMainEdge: 1), petSize: petSize, bubbleWidth: nil), .friend(0))
            XCTAssertEqual(layout.hit(x: x(fromMainEdge: slot - 1), petSize: petSize, bubbleWidth: nil), .friend(0),
                           "friend 0 over friend 1 up to where its slot ends")
            XCTAssertEqual(layout.hit(x: x(fromMainEdge: slot + 1), petSize: petSize, bubbleWidth: nil), .friend(1))
        }
    }

    func testOneFriendOnEachSideFlanksTheMainPet() {
        let layout = PetRowLayout(friendCount: 2, leftCount: 1)
        let slot = PetRowLayout.friendSlotWidth(petSize: petSize)
        XCTAssertEqual(layout.slotOrder, [1, 0, 2])
        XCTAssertEqual(layout.margins(petSize: petSize, bubbleWidth: nil).left, slot)
        XCTAssertEqual(layout.margins(petSize: petSize, bubbleWidth: nil).right, slot)
        XCTAssertEqual(layout.panelWidth(petSize: petSize, bubbleWidth: nil), petSize + 2 * slot)
        XCTAssertGreaterThanOrEqual(layout.margins(petSize: petSize, bubbleWidth: FloatingPetController.bubbleMinWidth).left, slot)
    }

    func testHitTestInASplitLayoutFindsEachFriend() {
        let layout = PetRowLayout(friendCount: 2, leftCount: 1)
        let mainX = layout.mainXOffset(petSize: petSize, bubbleWidth: nil)
        let slot = PetRowLayout.friendSlotWidth(petSize: petSize)
        XCTAssertEqual(layout.hit(x: mainX - 2, petSize: petSize, bubbleWidth: nil), .friend(0))
        XCTAssertEqual(layout.hit(x: mainX + 10, petSize: petSize, bubbleWidth: nil), .main)
        XCTAssertEqual(layout.hit(x: mainX + petSize + 2, petSize: petSize, bubbleWidth: nil), .friend(1))
        XCTAssertEqual(layout.hit(x: mainX + petSize + slot + 2, petSize: petSize, bubbleWidth: nil), .main)
        XCTAssertEqual(layout.hit(x: mainX - slot - 2, petSize: petSize, bubbleWidth: nil), .main)
    }

    func testSavedHomeSurvivesASplitLayout() {
        let layout = PetRowLayout(friendCount: 2, leftCount: 1)
        for bubble in [false, true] {
            let size = FloatingPetController.panelSize(petSize: petSize, showingBubble: bubble, layout: layout)
            let home = NSPoint(x: 400, y: 300)
            let panel = FloatingPetController.panelOrigin(petOrigin: home, petSize: petSize, panelSize: size,
                                                          layout: layout, showingBubble: bubble)
            XCTAssertEqual(FloatingPetController.petOrigin(panelOrigin: panel, petSize: petSize, panelSize: size,
                                                           layout: layout, showingBubble: bubble), home)
        }
    }

    func testFriendsSplitAroundThePetAsTheScreenAllows() {
        let screen = NSRect(x: 0, y: 0, width: 1000, height: 800)
        func leftCount(x: CGFloat, friends: Int = 2) -> Int {
            FloatingPetController.friendsLeftCount(petOrigin: NSPoint(x: x, y: 0), petSize: petSize,
                                                   friendCount: friends, visibleFrame: screen)
        }
        XCTAssertEqual(leftCount(x: 400), 1, "room on both sides: an even split")
        XCTAssertEqual(leftCount(x: 400, friends: 5), 3, "the extra one stands left")
        XCTAssertEqual(leftCount(x: 10), 0, "no room on the left: all on the right")
        XCTAssertEqual(leftCount(x: 900), 2, "no room on the right: all on the left")
    }

    func testLeftCountIsClampedToTheFriends() {
        XCTAssertEqual(PetRowLayout(friendCount: 1, leftCount: 3).leftCount, 1)
        XCTAssertEqual(PetRowLayout(friendCount: 1, leftCount: -1).leftCount, 0)
        XCTAssertEqual(PetRowLayout(friendCount: 0, leftCount: 1).slotOrder, [0])
        XCTAssertEqual(PetRowLayout(friendCount: 1).slotOrder, [1, 0])
        XCTAssertEqual(PetRowLayout(friendCount: 1, leftCount: 0).slotOrder, [0, 1])
        XCTAssertEqual(PetRowLayout(friendCount: 5, leftCount: 3).slotOrder, [3, 2, 1, 0, 4, 5])
    }

    func testThePartyRowFitsTheContentWidthAndTheTextColumnKeepsItsWidth() {
        XCTAssertLessThanOrEqual(PartyBallRow.rowWidth, PopoverMetrics.contentWidth)
        XCTAssertGreaterThanOrEqual(PopoverMetrics.contentWidth - HomePetRow<EmptyView>.tileWidth
            - HomePetRow<EmptyView>.headerGap, 196)
    }

    func testCrowdBubbleEmojiStaysSmallInsideTheSpriteBox() {
        for size in stride(from: CGFloat(28), through: 384, by: 4) {
            let emoji = CrowdBubble.emojiSize(for: size)
            XCTAssertLessThanOrEqual(emoji + 2 + BubbleMetrics.mini.tailHeight, size, "size \(size)")
            XCTAssertLessThanOrEqual(emoji, 24, "size \(size)")
        }
    }

}

@MainActor
final class PetCrowdTests: XCTestCase {
    private func crowd(order: [Int] = [1, 0, 2], motion: Bool = true) -> PetCrowd {
        let c = PetCrowd(settle: .milliseconds(20), delayProvider: { 3600 })
        c.configure(order: order, motionAllowed: motion, active: false)
        return c
    }

    func testClickTurnsTheOthersTowardItAndHopsThem() {
        let c = crowd()   // screen order: friend1, main, friend2
        c.clicked(slot: 0)
        XCTAssertTrue(c.isFacingRight(1), "the left friend turns right toward the main pet")
        XCTAssertFalse(c.isFacingRight(2), "the right friend already looks left, toward the main pet")
        XCTAssertEqual(c.hopTick(1), 1)
        XCTAssertEqual(c.hopTick(2), 1)
        XCTAssertEqual(c.hopTick(0), 0, "the clicked main pet reacts through the pet-click path, not here")
        XCTAssertNil(c.bubble(0))
    }

    func testFriendClickHopsItAndShowsAHeart() {
        let c = crowd()
        c.clicked(slot: 2)
        XCTAssertEqual(c.hopTick(2), 1)
        XCTAssertEqual(c.bubble(2), PetCrowd.Bubble.heart)
        XCTAssertEqual(c.hopTick(0), 1)
    }

    func testCheerHopsTheFriendsOnly() {
        let c = crowd()
        c.cheer()
        XCTAssertEqual(c.bubble(1), PetCrowd.Bubble.cheer)
        XCTAssertEqual(c.bubble(2), PetCrowd.Bubble.cheer)
        XCTAssertNil(c.bubble(0))
        XCTAssertEqual(c.hopTick(1), 1)
        XCTAssertEqual(c.hopTick(0), 0)
    }

    func testReactionsSettleBackWithoutATimerLoop() async throws {
        let c = crowd()
        c.cheer()
        XCTAssertNotNil(c.bubble(1))
        try await waitUntil("the cheer to settle back") { c.bubble(1) == nil && !c.isFacingRight(1) }
    }

    func testIdlePairsTwoDifferentPokemon() {
        var rng = SeededRNG(seed: 3)
        for _ in 0..<50 {
            let pick = PetCrowd.pickIdle(slots: [1, 0, 2], using: &rng)
            XCTAssertNotNil(pick)
            XCTAssertNotEqual(pick?.pair.0, pick?.pair.1)
        }
        XCTAssertNil(PetCrowd.pickIdle(slots: [0], using: &rng), "a lone pet has nobody to interact with")
    }

    func testIdleDelayIsTwentyToFortySeconds() {
        XCTAssertEqual(PetCrowd.idleDelayRange, 20...40)
    }

    func testReduceMotionKeepsTheCrowdStill() {
        let c = crowd(motion: false)
        c.clicked(slot: 1)
        c.cheer()
        c.fireIdle()
        for slot in 0...2 {
            XCTAssertEqual(c.hopTick(slot), 0)
            XCTAssertFalse(c.isFacingRight(slot))
        }
    }

    func testStopClearsEveryReaction() {
        let c = crowd()
        c.cheer()
        c.stop()
        XCTAssertNil(c.bubble(1))
        XCTAssertFalse(c.isFacingRight(1))
    }

    func testConfigureArmsTheIdleTimerOnlyWhenShownWithFriendsAndMotion() {
        let c = PetCrowd(settle: .milliseconds(20), delayProvider: { 3600 })
        c.configure(order: [0], motionAllowed: true, active: true)
        XCTAssertFalse(c.isIdleLoopRunning, "no friends, no timer")
        c.configure(order: [1, 0], motionAllowed: false, active: true)
        XCTAssertFalse(c.isIdleLoopRunning, "Reduce Motion, no timer")
        c.configure(order: [1, 0], motionAllowed: true, active: false)
        XCTAssertFalse(c.isIdleLoopRunning, "hidden, no timer")
        c.configure(order: [1, 0], motionAllowed: true, active: true)
        XCTAssertTrue(c.isIdleLoopRunning)
        c.configure(order: [1, 0], motionAllowed: true, active: false)
        XCTAssertFalse(c.isIdleLoopRunning, "hiding stops it")
    }

    func testRemovingTheLastFriendStopsTheTimer() {
        let c = PetCrowd(settle: .milliseconds(20), delayProvider: { 3600 })
        c.configure(order: [1, 0], motionAllowed: true, active: true)
        c.configure(order: [0], motionAllowed: true, active: true)
        XCTAssertFalse(c.isIdleLoopRunning)
    }
}
