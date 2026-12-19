import AppKit
import XCTest
@testable import PokeTokenBar

private struct LayoutStubProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: EvoNode(speciesID: 4, children: []), rarity: .common, names: [4: ["en": "Charmander"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

/// The floating pet's layout wired to a real party: settings follow the Pokémon, drags, clicks and the menu.
/// The display stays asleep, so no panel is ever shown.
@MainActor
final class FloatingPetLayoutControllerTests: XCTestCase {
    @MainActor private struct Fixture {
        let controller: FloatingPetController
        let companion: CompanionStore
        let defaults: UserDefaults
        let cleanUp: () -> Void
        var layout: FloatingPetLayoutStore { controller.layoutStore }
        var petSize: CGFloat { controller.arrangement.petSize }
        var savedHome: [Double?] {
            [defaults.object(forKey: "floatingPetOriginX") as? Double, defaults.object(forKey: "floatingPetOriginY") as? Double]
        }
    }

    private static let friendSpecies = [25, 6, 13]

    private func makeFixture() throws -> Fixture {
        let suite = TestScratch.suiteName("FloatingPetLayoutControllerTests")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(suite).json")
        var state = CompanionState()
        state.language = .en
        state.installBaselineSet = true
        state.active = MonState(baseID: 4, pathIDs: [4], plannedPathIDs: [4], stageIndex: 0, usedAtStage: 0,
                                rarity: .common, totalForms: 1,
                                profile: PokemonProfile.generate(seed: 5, instanceID: "raised"))
        state.dex = Self.friendSpecies.map { species in
            var entry = DexEntry(baseID: species, finalID: species, chainOrder: [species], rarity: .common,
                                 caughtAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(species)),
                                 isShiny: false, names: [species: ["en": "Mon \(species)"]])
            entry.id = "mon-\(species)"
            return entry
        }
        try JSONEncoder().encode(state).write(to: file)
        let companion = CompanionStore(provider: LayoutStubProvider(), fileURL: file, defaults: defaults)
        for species in Self.friendSpecies { XCTAssertTrue(companion.addToParty(entryID: "mon-\(species)")) }
        let store = UsageStore(providers: [], statusProvider: NoProviderStatus(), autoRefresh: false, defaults: defaults)
        let controller = FloatingPetController(store: store, companion: companion, defaults: defaults,
                                               motionOverride: true)
        controller.setDisplayAwake(false)
        return Fixture(controller: controller, companion: companion, defaults: defaults, cleanUp: {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: file)
        })
    }

    private func savedBytes(of companion: CompanionStore) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(companion.state)
    }

    private func slot(of id: String, in fixture: Fixture) -> Int? {
        fixture.companion.friendSubjects.firstIndex { $0.id == id }.map { $0 + 1 }
    }

    func testTheControllerUsesItsOwnDefaultsNotTheAppWideLayout() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        XCTAssertFalse(fixture.layout === FloatingPetLayoutStore.shared)
        XCTAssertEqual(fixture.companion.partySubjects.count, 4)
    }

    func testASizeFollowsThePokemonWhenThePartyIsReordered() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        let normal = (fixture.petSize * PetRowLayout.friendScale).rounded()
        XCTAssertEqual(fixture.controller.arrangement.frame(slot: 3)?.width, normal, "no setting, normal size")
        fixture.layout.setSize("mon-13", .large)
        XCTAssertEqual(slot(of: "mon-13", in: fixture), 3)
        XCTAssertTrue(fixture.companion.movePartyMember("mon-13", by: -2))
        let moved = try XCTUnwrap(slot(of: "mon-13", in: fixture))
        XCTAssertEqual(moved, 1)
        XCTAssertEqual(fixture.controller.arrangement.frame(slot: moved)?.width,
                       (fixture.petSize * PetRowLayout.friendScale * 1.3).rounded())
        XCTAssertEqual(fixture.controller.arrangement.frame(slot: 3)?.width, normal, "the new slot 3 is someone else")
    }

    func testAHiddenPokemonSentToTheBoxIsNotDrawnKeepsItsSettingAndIsHiddenAgainOnReturn() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        fixture.layout.setHidden("mon-6", true)
        XCTAssertNil(fixture.controller.arrangement.frame(slot: 2))
        XCTAssertTrue(fixture.companion.sendToBox("mon-6"))
        fixture.controller.setDisplayAwake(false)
        XCTAssertEqual(fixture.controller.arrangement.pets.count, 3, "main and the two left in the party")
        XCTAssertEqual(fixture.layout.prefs.members["mon-6"], FloatingPetMemberPrefs(hidden: true))
        XCTAssertTrue(fixture.companion.addToParty(entryID: "mon-6"))
        let back = try XCTUnwrap(slot(of: "mon-6", in: fixture))
        XCTAssertNil(fixture.controller.arrangement.frame(slot: back))
    }

    func testAnOutOfPartySettingDoesNotTouchWhoeverTakesTheSlot() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        fixture.layout.setSize("mon-25", .small)
        XCTAssertTrue(fixture.companion.sendToBox("mon-25"))
        let sizes = Set(fixture.controller.arrangement.pets.filter { $0.slot > 0 }.map(\.frame.width))
        XCTAssertEqual(sizes, [(fixture.petSize * PetRowLayout.friendScale).rounded()])
    }

    func testSettingsOfAPokemonThatExistsNowhereArePrunedAndTheSaveIsUntouched() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        fixture.layout.setHidden("mon-6", true)
        fixture.layout.setSize("released-long-ago", .large)
        let save = try savedBytes(of: fixture.companion)
        fixture.controller.setDisplayAwake(false)
        XCTAssertEqual(Set(fixture.layout.prefs.members.keys), ["mon-6"])
        let stored = try XCTUnwrap(fixture.defaults.data(forKey: FloatingPetLayoutStore.defaultsKey))
        let decoded = try JSONDecoder().decode(FloatingPetLayoutPrefs.self, from: stored)
        XCTAssertEqual(Set(decoded.members.keys), ["mon-6"], "the stored prefs change too")
        XCTAssertEqual(try savedBytes(of: fixture.companion), save)
    }

    func testBoxMembersEggsAndTheRaisedLineAreNeverPruned() throws {
        var state = CompanionState()
        state.party = ["raised", "egg-1"]
        state.storedEggs = [:]
        state.eggID = "egg-2"
        var boxed = DexEntry(baseID: 1, finalID: 1, chainOrder: [1], rarity: .common, caughtAt: Date(), isShiny: false,
                             names: [:])
        boxed.id = "boxed"
        var released = boxed
        released.id = "released"
        released.releasedAt = Date()
        state.dex = [boxed, released]
        let exists = FloatingPetController.layoutIDs(state)
        XCTAssertTrue(exists("raised"))
        XCTAssertTrue(exists("egg-1"))
        XCTAssertTrue(exists("egg-2"))
        XCTAssertTrue(exists("boxed"))
        XCTAssertFalse(exists("released"))
        XCTAssertFalse(exists("never-seen"))
    }

    func testAClickOnTheSecondFriendStillPetsItWhenTheFirstIsHidden() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        for hidden in [false, true] {
            fixture.layout.setHidden("mon-25", hidden)
            let arrangement = fixture.controller.arrangement
            let frame = try XCTUnwrap(arrangement.frame(slot: 2))
            let inset = arrangement.mainInset(showingBubble: false)
            let point = NSPoint(x: frame.midX + inset.x, y: frame.minY + 1 + inset.y)
            XCTAssertEqual(fixture.controller.hit(at: point), .friend(1), "first friend hidden: \(hidden)")
        }
    }

    func testAFriendDragSavesItsPositionOnlyWhenItEndsAndNeverMovesHome() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        let home = fixture.savedHome
        let start = try XCTUnwrap(fixture.controller.arrangement.frame(slot: 1))
        XCTAssertTrue(fixture.controller.friendDragged(0, by: CGSize(width: 30, height: 40), ended: false))
        XCTAssertEqual(fixture.layout.prefs, FloatingPetLayoutPrefs(), "nothing saved mid-drag")
        XCTAssertEqual(fixture.controller.arrangement.frame(slot: 1)?.origin,
                       CGPoint(x: start.minX + 30, y: start.minY + 40), "the friend follows the pointer")
        XCTAssertTrue(fixture.controller.friendDragged(0, by: CGSize(width: 60, height: 80), ended: true))
        let position = try XCTUnwrap(fixture.layout.prefs.member("mon-25").position)
        XCTAssertEqual(position.x * fixture.petSize, start.minX + 60, accuracy: 0.001)
        XCTAssertEqual(position.y * fixture.petSize, start.minY + 80, accuracy: 0.001)
        XCTAssertEqual(fixture.savedHome, home)
    }

    func testAFriendDragWhileThePetRunsMovesTheWholePetInstead() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        _ = fixture.controller.beginRun(cursor: NSPoint(x: 400, y: 400),
                                        visibleFrame: NSRect(x: 0, y: 0, width: 1440, height: 900))
        XCTAssertFalse(fixture.controller.friendDragged(0, by: CGSize(width: 30, height: 0), ended: true))
        XCTAssertEqual(fixture.layout.prefs, FloatingPetLayoutPrefs())
    }

    func testAFriendDragStopsAtTheScreenEdge() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 600)
        let home = CGPoint(x: 100, y: 50)
        let size = CGSize(width: 40, height: 40)
        XCTAssertEqual(FloatingPetController.clampedFriendOrigin(CGPoint(x: -500, y: 900), size: size, home: home,
                                                                visibleFrame: screen),
                       CGPoint(x: -100, y: 510))
        XCTAssertEqual(FloatingPetController.clampedFriendOrigin(CGPoint(x: 20, y: 30), size: size, home: home,
                                                                visibleFrame: screen),
                       CGPoint(x: 20, y: 30), "inside the screen it is left alone")
    }

    func testDraggingTheMainPetSavesTheMainOriginEvenWithAFriendMovedToItsLeft() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        fixture.controller.panelDidMove(panelOrigin: NSPoint(x: 500, y: 300), userDragging: true)
        let plainInset = fixture.controller.arrangement.mainInset(showingBubble: false)
        XCTAssertEqual(fixture.savedHome, [500 + plainInset.x, 300 + plainInset.y].map(Double.init))
        fixture.layout.setPosition("mon-25", CGPoint(x: -4, y: 0))
        let inset = fixture.controller.arrangement.mainInset(showingBubble: false)
        XCTAssertEqual(inset.x, 4 * fixture.petSize)
        fixture.controller.panelDidMove(panelOrigin: NSPoint(x: 500, y: 300), userDragging: true)
        XCTAssertEqual(fixture.savedHome, [500 + inset.x, 300 + inset.y].map(Double.init))
    }

    // MARK: - Right-click menu

    private func titles(_ items: [NSMenuItem]) -> [String] { items.map(\.title) }

    private func submenu(_ title: String, in items: [NSMenuItem]) throws -> [NSMenuItem] {
        try XCTUnwrap(items.first { $0.title == title }?.submenu).items
    }

    func testTheMenuOnAFriendOffersHideSizeAndLayoutWithTheCurrentChoicesTicked() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        let l = L(.en)
        let items = fixture.controller.layoutMenuItems(for: .friend(0))
        XCTAssertEqual(titles(items), [l.floatingLayoutHidePet, l.floatingLayoutResetPosition, l.floatingPetSizeLabel,
                                       l.floatingLayoutLabel])
        XCTAssertFalse(items[1].isEnabled, "nothing to reset")
        let sizes = try submenu(l.floatingPetSizeLabel, in: items)
        XCTAssertEqual(sizes.filter { $0.state == .on }.map(\.title), [l.floatingLayoutSizeNormal])
        let layout = try submenu(l.floatingLayoutLabel, in: items)
        XCTAssertEqual(layout.filter { $0.state == .on }.map(\.title), [l.floatingLayoutRowMainLarge])
        XCTAssertFalse(try XCTUnwrap(layout.first { $0.title == l.floatingLayoutShowAll }).isEnabled)
        XCTAssertFalse(try XCTUnwrap(layout.first { $0.title == l.floatingLayoutResetPositions }).isEnabled)
    }

    func testTheMenuItemsChangeTheLayout() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        let l = L(.en)
        func run(_ title: String, in items: [NSMenuItem]) throws {
            try XCTUnwrap(items.first { $0.title == title } as? ClosureMenuItem).run()
        }
        try run(l.floatingLayoutHidePet, in: fixture.controller.layoutMenuItems(for: .friend(1)))
        XCTAssertTrue(fixture.layout.prefs.member("mon-6").hidden)
        try run(l.floatingLayoutSizeLarge, in: try submenu(l.floatingPetSizeLabel,
                                                             in: fixture.controller.layoutMenuItems(for: .main)))
        XCTAssertEqual(fixture.layout.prefs.member("raised").size, .large)
        let layout = try submenu(l.floatingLayoutLabel, in: fixture.controller.layoutMenuItems(for: .main))
        XCTAssertTrue(try XCTUnwrap(layout.first { $0.title == l.floatingLayoutShowAll }).isEnabled)
        try run(l.floatingLayoutShowAll, in: layout)
        XCTAssertFalse(fixture.layout.prefs.member("mon-6").hidden)
        try run(l.floatingLayoutTwoRows, in: layout)
        XCTAssertEqual(fixture.layout.prefs.preset, .twoRows)
    }

    func testTheMainPetCannotBeHiddenFromTheMenu() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        let titles = titles(fixture.controller.layoutMenuItems(for: .main))
        XCTAssertFalse(titles.contains(L(.en).floatingLayoutHidePet))
    }
}
