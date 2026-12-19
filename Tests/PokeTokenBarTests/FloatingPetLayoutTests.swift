import AppKit
import XCTest
@testable import PokeTokenBar

/// The arrangement math, the saved prefs and the on-screen guard. Pure: no controller, no window.
@MainActor
final class FloatingPetLayoutTests: XCTestCase {
    private static let petSizes: [CGFloat] = Array(stride(from: CGFloat(48), through: 384, by: 8))

    func testTheDefaultArrangementIsTheRowFromBeforePresetsForEveryPartySizeSideAndBubble() {
        for petSize in Self.petSizes {
            for count in 0...5 {
                for left in 0...count {
                    for bubble in [false, true] {
                        assertMatchesRow(petSize: petSize, count: count, left: left, bubble: bubble)
                    }
                }
            }
        }
    }

    private func assertMatchesRow(petSize: CGFloat, count: Int, left: Int, bubble: Bool) {
        let label = "size \(petSize), \(count) friends, \(left) left, bubble \(bubble)"
        let row = PetRowLayout(friendCount: count, leftCount: left)
        let arrangement = FloatingPetArrangement.row(petSize: petSize, friendCount: count, leftCount: left)
        let panel = FloatingPetController.panelSize(petSize: petSize, showingBubble: bubble, layout: row)
        XCTAssertEqual(arrangement.bounds(showingBubble: bubble).size, panel, label)
        let inset = arrangement.mainInset(showingBubble: bubble)
        let mainX = FloatingPetController.mainXInset(petSize: petSize, panelSize: panel, layout: row, showingBubble: bubble)
        XCTAssertEqual(inset, CGPoint(x: mainX, y: 0), label)
        XCTAssertEqual(arrangement.order, row.slotOrder, label)
        let friend = PetRowLayout.friendSize(petSize: petSize)
        let slot = PetRowLayout.friendSlotWidth(petSize: petSize)
        for index in 0..<count {
            let x = index < left ? mainX - CGFloat(index + 1) * slot
                : mainX + petSize + CGFloat(index - left + 1) * slot - friend
            XCTAssertEqual(arrangement.frame(slot: index + 1),
                           CGRect(x: x - inset.x, y: 0, width: friend, height: friend), "\(label), friend \(index)")
        }
        let bubbleWidth = bubble ? FloatingPetController.bubbleMinWidth : nil
        for x in stride(from: CGFloat(0.5), to: panel.width, by: 1) {
            for y in [0.5, petSize - 0.5, panel.height - 0.5] {
                XCTAssertEqual(arrangement.hit(CGPoint(x: x - inset.x, y: y - inset.y)),
                               row.hit(x: x, petSize: petSize, bubbleWidth: bubbleWidth), "\(label), click \(x),\(y)")
            }
        }
    }

    func testEveryPresetKeepsEveryPetOnASmallScreenWhereverHomeIs() {
        let screen = CGRect(x: 100, y: 50, width: 320, height: 200)
        let homes = [CGPoint(x: -500, y: -500), CGPoint(x: 260, y: 150), CGPoint(x: 5000, y: 5000), CGPoint(x: 100, y: 250)]
        for preset in FloatingPetPreset.allCases {
            for partySize in 1...6 {
                let ids = (0..<partySize).map { "p\($0)" }
                var prefs = FloatingPetLayoutPrefs(preset: preset)
                prefs.members["p0"] = .init(size: .large)
                if partySize > 2 { prefs.members["p2"] = .init(size: .large, position: CGPoint(x: -3, y: 2)) }
                for petSize in Self.petSizes {
                    for home in homes {
                        let placed = FloatingPetArrangement.placed(
                            prefs: prefs, mainID: ids[0], friendIDs: Array(ids.dropFirst()), petSize: petSize,
                            leftCount: (partySize - 1 + 1) / 2, home: home, visibleFrame: screen)
                        for pet in placed.arrangement.pets {
                            let onScreen = pet.frame.offsetBy(dx: placed.home.x, dy: placed.home.y)
                            XCTAssertTrue(screen.contains(onScreen),
                                          "\(preset) party \(partySize) size \(petSize) home \(home): slot \(pet.slot) at \(onScreen)")
                        }
                    }
                }
            }
        }
    }

    func testAHomeAlreadyOnScreenStaysPutAndThePetsKeepTheirSize() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let home = CGPoint(x: 600, y: 300)
        let placed = FloatingPetArrangement.placed(
            prefs: FloatingPetLayoutPrefs(), mainID: "a", friendIDs: ["b", "c"], petSize: 96, leftCount: 1,
            home: home, visibleFrame: screen)
        XCTAssertEqual(placed.home, home)
        XCTAssertEqual(placed.arrangement, FloatingPetArrangement.row(petSize: 96, friendCount: 2, leftCount: 1))
    }

    func testADragFarOffTheNewScreenFallsBackToThePresetRowSoNoPetIsLost() {
        var prefs = FloatingPetLayoutPrefs()
        prefs.members["b"] = .init(position: CGPoint(x: 400, y: 0))
        let screen = CGRect(x: 0, y: 0, width: 1280, height: 800)
        let placed = FloatingPetArrangement.placed(prefs: prefs, mainID: "a", friendIDs: ["b"], petSize: 128,
                                                   leftCount: 0, home: CGPoint(x: 100, y: 100), visibleFrame: screen)
        XCTAssertEqual(placed.arrangement, FloatingPetArrangement.row(petSize: 128, friendCount: 1, leftCount: 0))
        XCTAssertEqual(prefs.members["b"]?.position, CGPoint(x: 400, y: 0), "placing never rewrites the saved position")
    }

    func testAScreenChangePlacesThePetsOnTheScreenThatIsLeft() {
        let wide = CGRect(x: 0, y: 0, width: 2560, height: 1440)
        let laptop = CGRect(x: 0, y: 0, width: 1280, height: 800)
        let home = CGPoint(x: 2300, y: 1200)
        let ids = ["b", "c", "d", "e", "f"]
        let before = FloatingPetArrangement.placed(prefs: FloatingPetLayoutPrefs(preset: .rowEqual), mainID: "a",
                                                   friendIDs: ids, petSize: 384, leftCount: 3, home: home, visibleFrame: wide)
        let after = FloatingPetArrangement.placed(prefs: FloatingPetLayoutPrefs(preset: .rowEqual), mainID: "a",
                                                  friendIDs: ids, petSize: 384, leftCount: 3, home: home, visibleFrame: laptop)
        XCTAssertEqual(before.arrangement.petSize, 384)
        XCTAssertLessThan(after.arrangement.petSize, 384, "five equal friends at 384pt are 1764pt wide")
        for pet in after.arrangement.pets {
            XCTAssertTrue(laptop.contains(pet.frame.offsetBy(dx: after.home.x, dy: after.home.y)))
        }
    }

    func testRowEqualDrawsFriendsAtThePetSizeAndMainOnlyDrawsOnlyTheMain() {
        let ids: [String?] = ["b", "c"]
        let equal = FloatingPetArrangement.make(prefs: .init(preset: .rowEqual), mainID: "a", friendIDs: ids,
                                                petSize: 100, leftCount: 1)
        XCTAssertEqual(equal.pets.map(\.frame.width), [100, 100, 100])
        let mainOnly = FloatingPetArrangement.make(prefs: .init(preset: .mainOnly), mainID: "a", friendIDs: ids,
                                                   petSize: 100, leftCount: 1)
        XCTAssertEqual(mainOnly.pets.map(\.slot), [0])
    }

    func testTwoRowsPutsTheLaterHalfBehindTheMainPetAndNothingOverlapsTheFrontRowOrder() {
        let ids: [String?] = ["b", "c", "d", "e", "f"]
        let two = FloatingPetArrangement.make(prefs: .init(preset: .twoRows), mainID: "a", friendIDs: ids,
                                              petSize: 100, leftCount: 0)
        let back = two.pets.filter { $0.frame.minY > 0 }.map(\.slot).sorted()
        XCTAssertEqual(back, [4, 5])
        XCTAssertEqual(Array(two.pets.prefix(2).map(\.slot)).sorted(), [4, 5], "the back row is drawn first")
        let front = two.pets.filter { $0.frame.minY == 0 }
        XCTAssertEqual(front.count, 4)
        XCTAssertEqual(two.order.count, 6)
    }

    func testAHiddenFriendLeavesItsRoomAndTheOthersKeepTheirOwnSlots() throws {
        var prefs = FloatingPetLayoutPrefs()
        prefs.members["b"] = .init(hidden: true)
        let arrangement = FloatingPetArrangement.make(prefs: prefs, mainID: "a", friendIDs: ["b", "c"],
                                                      petSize: 100, leftCount: 1)
        XCTAssertNil(arrangement.frame(slot: 1))
        let c = try XCTUnwrap(arrangement.frame(slot: 2))
        XCTAssertEqual(arrangement.hit(CGPoint(x: c.midX, y: c.midY)), .friend(1))
        XCTAssertEqual(arrangement.hit(CGPoint(x: 50, y: 50)), .main)
    }

    func testAMemberSizeAndAMovedFriendTakeEffectOnlyForThatPartyID() {
        var prefs = FloatingPetLayoutPrefs()
        prefs.members["c"] = .init(size: .large, position: CGPoint(x: 1, y: 1))
        let arrangement = FloatingPetArrangement.make(prefs: prefs, mainID: "a", friendIDs: ["b", "c"],
                                                      petSize: 100, leftCount: 2)
        XCTAssertEqual(arrangement.frame(slot: 1)?.width, 55)
        XCTAssertEqual(arrangement.frame(slot: 2), CGRect(x: 100, y: 100, width: 72, height: 72))
        XCTAssertEqual(arrangement.pets.last?.slot, 2, "a moved friend stands in front")
        let untouched = FloatingPetArrangement.make(prefs: FloatingPetLayoutPrefs(), mainID: "a", friendIDs: ["b", "c"],
                                                    petSize: 100, leftCount: 2)
        XCTAssertEqual(untouched.frame(slot: 2)?.width, 55)
    }

    func testEmptySpaceUnderAFriendDraggedUpIsNotThatFriend() throws {
        var prefs = FloatingPetLayoutPrefs()
        prefs.members["b"] = .init(position: CGPoint(x: -4, y: 2))
        let arrangement = FloatingPetArrangement.make(prefs: prefs, mainID: "a", friendIDs: ["b", "c"],
                                                      petSize: 100, leftCount: 0)
        let moved = try XCTUnwrap(arrangement.frame(slot: 1))
        XCTAssertEqual(arrangement.hit(CGPoint(x: moved.midX, y: 20)), .main)
        XCTAssertEqual(arrangement.hit(CGPoint(x: moved.midX, y: moved.midY)), .friend(0))
    }

    func testThePanelFrameAndTheMainOriginRoundTripForEveryPresetAndClampedHome() {
        let screen = CGRect(x: 0, y: 0, width: 800, height: 500)
        var custom = FloatingPetLayoutPrefs(preset: .twoRows)
        custom.members["c"] = .init(position: CGPoint(x: -2, y: 1.5))
        let all = FloatingPetPreset.allCases.map { FloatingPetLayoutPrefs(preset: $0) } + [custom]
        for prefs in all {
            for bubble in [false, true] {
                let placed = FloatingPetArrangement.placed(
                    prefs: prefs, mainID: "a", friendIDs: ["b", "c", "d", "e", "f"], petSize: 160, leftCount: 2,
                    home: CGPoint(x: -300, y: 9000), visibleFrame: screen)
                XCTAssertNotEqual(placed.home, CGPoint(x: -300, y: 9000))
                let frame = FloatingPetController.panelFrame(arrangement: placed.arrangement, home: placed.home,
                                                             showingBubble: bubble)
                let inset = placed.arrangement.mainInset(showingBubble: bubble)
                XCTAssertEqual(CGPoint(x: frame.minX + inset.x, y: frame.minY + inset.y), placed.home,
                               "\(prefs.preset) bubble \(bubble): a move to this frame saves the placed home")
            }
        }
    }

    // MARK: - Saved prefs

    private func scratchDefaults() throws -> (UserDefaults, () -> Void) {
        let suite = TestScratch.suiteName("FloatingPetLayoutTests")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return (defaults, { defaults.removePersistentDomain(forName: suite) })
    }

    func testAnOldSaveWithNoLayoutKeyOpensWithTheDefaultAndWritesNothing() throws {
        let (defaults, cleanUp) = try scratchDefaults()
        defer { cleanUp() }
        let store = FloatingPetLayoutStore(defaults: defaults)
        XCTAssertEqual(store.prefs, FloatingPetLayoutPrefs())
        store.setPreset(.rowMainLarge)
        store.forget { _ in false }
        XCTAssertNil(defaults.object(forKey: FloatingPetLayoutStore.defaultsKey))
    }

    func testPrefsRoundTripThroughDefaults() throws {
        let (defaults, cleanUp) = try scratchDefaults()
        defer { cleanUp() }
        let store = FloatingPetLayoutStore(defaults: defaults)
        store.setPreset(.twoRows)
        store.setHidden("b", true)
        store.setSize("c", .small)
        store.setPosition("d", CGPoint(x: -1.5, y: 0.25))
        let reopened = FloatingPetLayoutStore(defaults: defaults)
        XCTAssertEqual(reopened.prefs, store.prefs)
        XCTAssertEqual(reopened.prefs.preset, .twoRows)
        XCTAssertEqual(reopened.prefs.member("d").position, CGPoint(x: -1.5, y: 0.25))
    }

    func testBackToTheDefaultRemovesTheKey() throws {
        let (defaults, cleanUp) = try scratchDefaults()
        defer { cleanUp() }
        let store = FloatingPetLayoutStore(defaults: defaults)
        store.setHidden("b", true)
        XCTAssertNotNil(defaults.object(forKey: FloatingPetLayoutStore.defaultsKey))
        store.setHidden("b", false)
        XCTAssertNil(defaults.object(forKey: FloatingPetLayoutStore.defaultsKey))
    }

    func testUnreadablePrefsFallBackToTheDefaultAndAnUnknownPresetKeepsTheMembers() throws {
        let (defaults, cleanUp) = try scratchDefaults()
        defer { cleanUp() }
        defaults.set(Data("not json".utf8), forKey: FloatingPetLayoutStore.defaultsKey)
        XCTAssertEqual(FloatingPetLayoutStore(defaults: defaults).prefs, FloatingPetLayoutPrefs())
        let future = #"{"preset":"spiral","members":{"b":{"hidden":true,"size":"huge"},"c":{}}}"#
        defaults.set(Data(future.utf8), forKey: FloatingPetLayoutStore.defaultsKey)
        let prefs = FloatingPetLayoutStore(defaults: defaults).prefs
        XCTAssertEqual(prefs.preset, .rowMainLarge)
        XCTAssertEqual(prefs.members, ["b": FloatingPetMemberPrefs(hidden: true)])
    }

    func testAPresetClearsDraggedPositionsButKeepsHiddenAndSize() throws {
        let (defaults, cleanUp) = try scratchDefaults()
        defer { cleanUp() }
        let store = FloatingPetLayoutStore(defaults: defaults)
        store.setPosition("b", CGPoint(x: 1, y: 1))
        store.setSize("b", .large)
        store.setHidden("c", true)
        store.setPreset(.rowEqual)
        XCTAssertEqual(store.prefs.members, ["b": .init(size: .large), "c": .init(hidden: true)])
    }

    func testForgetDropsOnlyIDsThatExistNowhere() throws {
        let (defaults, cleanUp) = try scratchDefaults()
        defer { cleanUp() }
        let store = FloatingPetLayoutStore(defaults: defaults)
        store.setHidden("kept", true)
        store.setHidden("gone", true)
        let before = defaults.data(forKey: FloatingPetLayoutStore.defaultsKey)
        store.forget { $0 == "kept" || $0 == "gone" }
        XCTAssertEqual(defaults.data(forKey: FloatingPetLayoutStore.defaultsKey), before, "nothing to drop writes nothing")
        store.forget { $0 == "kept" }
        XCTAssertEqual(FloatingPetLayoutStore(defaults: defaults).prefs.members, ["kept": .init(hidden: true)])
    }
}
