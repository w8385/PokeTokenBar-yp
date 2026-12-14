import SwiftUI
import XCTest
@testable import PokeTokenBar

@MainActor
private final class ActionMarkRecorder {
    private(set) var marks: [LineupMarkKey: CGRect] = [:]
    func record(_ marks: [LineupMarkKey: CGRect]) { self.marks = marks }

    var kinds: Set<LineupMarkKey.Kind> { Set(marks.keys.map(\.kind)) }
    func ids(_ kind: LineupMarkKey.Kind) -> Set<String> { Set(marks.keys.filter { $0.kind == kind }.map(\.id)) }
    func frame(_ kind: LineupMarkKey.Kind, _ id: String = "") -> CGRect? { marks[LineupMarkKey(kind: kind, id: id)] }
}

private struct ActionMarkReader<Content: View>: View {
    let content: Content
    let recorder: ActionMarkRecorder

    var body: some View {
        content.overlayPreferenceValue(LineupMarks.self) { marks in
            GeometryReader { proxy in
                let _ = recorder.record(marks.mapValues { proxy[$0] })
                Color.clear
            }
        }
    }
}

@MainActor
final class EntryActionsTests: XCTestCase {
    private typealias Ids = BoxDexFixture
    private static let lineupKinds: Set<LineupMarkKey.Kind> = [
        .lineupJoin, .lineupJoinBlocked, .lineupLeave, .lineupLeaveBlocked, .lineupReason,
    ]

    private func render<V: View>(_ view: V, width: CGFloat, height: CGFloat = 1_400,
                                 until ready: @escaping (ActionMarkRecorder) -> Bool) async throws -> ActionMarkRecorder {
        let recorder = ActionMarkRecorder()
        let host = OffscreenRender.host(
            ActionMarkReader(content: view.frame(width: width, height: height, alignment: .topLeading), recorder: recorder),
            size: CGSize(width: width, height: height), appearance: .aqua)
        try await OffscreenRender.settle(host) { ready(recorder) }
        return recorder
    }

    private func actions(_ fixture: BoxDetailFixture, id: String, battle: Bool = true) -> some View {
        PartyMemberActions(store: fixture.store, id: id, index: 1, count: fixture.store.state.party.count,
                           battleEntry: battle ? fixture.battle : nil, uploader: fixture.uploader) {}
    }

    private func lineupRows(_ fixture: BoxDetailFixture) -> some View {
        BattleEntrySection(entry: fixture.battle, uploader: fixture.uploader, openPicker: { _ in })
            .environment(fixture.uploader).environment(fixture.battle).environment(fixture.store)
            .environment(PopoverNavigation())
    }

    private func lineupIDs(_ fixture: BoxDetailFixture) -> [String] {
        BattleEntry.lineup(state: fixture.store.state, slots: fixture.battle.slots).map(\.id)
    }

    /// Six distinct species and items without Charizard, who stays in the party.
    private func fillLineup(_ fixture: BoxDetailFixture) throws {
        for id in [Ids.onixID, Ids.eeveeID, "party-1", "party-2", "party-3"] {
            XCTAssertTrue(fixture.battle.add(id), id)
        }
        XCTAssertEqual(lineupIDs(fixture).count, BattleEntry.maxSlots)
        XCTAssertTrue(fixture.store.state.isInParty(Ids.charizardID))
    }

    // MARK: joining and leaving the lineup

    func testAPartyMemberOutsideTheLineupJoinsAtTheEnd() throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertNil(fixture.battle.joinRefusal(Ids.charizardID, in: fixture.store))
        XCTAssertTrue(fixture.battle.join(Ids.charizardID, in: fixture.store))
        XCTAssertEqual(lineupIDs(fixture), [Ids.pikachuID, Ids.charizardID])
        XCTAssertTrue(fixture.battle.isInLineup(Ids.charizardID, in: fixture.store))
    }

    func testJoiningAnEmptyLineupKeepsTheAutoFighterInSlotOne() throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        fixture.battle.remove(Ids.pikachuID)
        let auto = try XCTUnwrap(BattleEntry.autoFighter(state: fixture.store.state))
        XCTAssertTrue(fixture.battle.join(Ids.charizardID, in: fixture.store))
        XCTAssertEqual(lineupIDs(fixture), [auto.id, Ids.charizardID])
    }

    func testAFullLineupRefusesWithItsCountAndTakesNoOne() throws {
        let fixture = try BoxDetailFixture(fullParty: true)
        defer { fixture.finish() }
        for index in 1...4 { XCTAssertTrue(fixture.battle.add("party-\(index)")) }
        XCTAssertNil(fixture.battle.joinRefusal("party-5", in: fixture.store), "five in the lineup still take one")
        XCTAssertTrue(fixture.battle.join("party-5", in: fixture.store))
        XCTAssertEqual(fixture.battle.joinRefusal(Ids.charizardID, in: fixture.store), .full)
        XCTAssertFalse(fixture.battle.join(Ids.charizardID, in: fixture.store))
        XCTAssertEqual(lineupIDs(fixture).count, BattleEntry.maxSlots)
        XCTAssertTrue(fixture.store.l.lineupRefusal(.full).contains("\(BattleEntry.maxSlots)/\(BattleEntry.maxSlots)"))
    }

    func testASecondOfTheSameSpeciesIsRefusedByTheSpeciesClause() throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertNil(fixture.battle.joinRefusal(Ids.eeveeID, in: fixture.store))
        let twin = DexEntry(id: "pikachu-2", baseID: 25, finalID: 25, chainOrder: [25], rarity: .common,
                            caughtAt: Date(timeIntervalSince1970: 1_700_000_900),
                            profile: PokemonProfile.generate(seed: 26, instanceID: "pikachu-2"),
                            names: [25: ["en": "Pikachu"]])
        fixture.store.state.dex.append(twin)
        XCTAssertEqual(fixture.battle.joinRefusal(twin.id, in: fixture.store), .sameSpecies)
        XCTAssertFalse(fixture.battle.join(twin.id, in: fixture.store))
        XCTAssertEqual(lineupIDs(fixture), [Ids.pikachuID])
    }

    func testTheSameHeldItemIsRefusedByTheItemClause() throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertNil(fixture.battle.joinRefusal(Ids.eeveeID, in: fixture.store))
        fixture.store.state.heldItems[Ids.eeveeID] = fixture.store.state.heldItems[Ids.pikachuID]
        XCTAssertEqual(fixture.battle.joinRefusal(Ids.eeveeID, in: fixture.store), .sameItem)
        XCTAssertFalse(fixture.battle.join(Ids.eeveeID, in: fixture.store))
    }

    func testAPokemonInATradeCanNeitherJoinNorLeave() throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertTrue(fixture.battle.add(Ids.charizardID))
        XCTAssertNil(fixture.battle.leaveRefusal(Ids.charizardID, in: fixture.store))
        fixture.store.lockForTrade(Ids.eeveeID)
        fixture.store.lockForTrade(Ids.charizardID)
        XCTAssertEqual(fixture.battle.joinRefusal(Ids.eeveeID, in: fixture.store), .tradeLocked)
        XCTAssertFalse(fixture.battle.join(Ids.eeveeID, in: fixture.store))
        XCTAssertEqual(fixture.battle.leaveRefusal(Ids.charizardID, in: fixture.store), .tradeLocked)
        XCTAssertFalse(fixture.battle.leave(Ids.charizardID, in: fixture.store))
        XCTAssertEqual(lineupIDs(fixture), [Ids.pikachuID, Ids.charizardID])
    }

    func testTheLastLineupMemberStays() throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertEqual(fixture.battle.leaveRefusal(Ids.pikachuID, in: fixture.store), .last)
        XCTAssertFalse(fixture.battle.leave(Ids.pikachuID, in: fixture.store))
        XCTAssertTrue(fixture.battle.add(Ids.charizardID))
        XCTAssertNil(fixture.battle.leaveRefusal(Ids.pikachuID, in: fixture.store))
        XCTAssertTrue(fixture.battle.leave(Ids.pikachuID, in: fixture.store))
        XCTAssertEqual(lineupIDs(fixture), [Ids.charizardID])
    }

    func testEveryRefusalMatchesWhatJoiningDoes() throws {
        let ids = [Ids.charizardID, Ids.onixID, Ids.eeveeID, Ids.raisedID, "party-1", "party-2", "party-3"]
        for picked in [[], [Ids.pikachuID], [Ids.pikachuID, "party-1", "party-2", "party-3", "party-4", "party-5"]] {
            for id in ids {
                let fixture = try BoxDetailFixture(fullParty: true)
                defer { fixture.finish() }
                fixture.battle.remove(Ids.pikachuID)
                picked.forEach { fixture.battle.add($0) }
                fixture.store.state.heldItems[Ids.eeveeID] = fixture.store.state.heldItems[Ids.pikachuID]
                fixture.store.lockForTrade(Ids.onixID)
                guard fixture.battle.canJoin(id, in: fixture.store),
                      !fixture.battle.isInLineup(id, in: fixture.store) else { continue }
                let refusal = fixture.battle.joinRefusal(id, in: fixture.store)
                let before = fixture.battle.slots
                XCTAssertEqual(fixture.battle.join(id, in: fixture.store), refusal == nil,
                               "\(id) with \(picked): refusal \(String(describing: refusal))")
                if refusal != nil { XCTAssertEqual(fixture.battle.slots, before) }
            }
        }
    }

    func testEggsStoredLinesAndUnknownIDsCannotJoin() throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertTrue(fixture.battle.canJoin(Ids.charizardID, in: fixture.store))
        XCTAssertFalse(fixture.battle.canJoin(BoxDetailFixture.storedID, in: fixture.store))
        XCTAssertFalse(fixture.battle.canJoin("waiting-egg", in: fixture.store))
        XCTAssertFalse(fixture.battle.join(BoxDetailFixture.storedID, in: fixture.store))
    }

    // MARK: home party popover

    func testThePopoverOffersJoinForAMemberOutsideTheLineup() async throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        let recorder = try await render(actions(fixture, id: Ids.charizardID), width: PartyMemberActions.width) {
            !$0.ids(.lineupJoin).isEmpty
        }
        XCTAssertEqual(recorder.kinds.intersection(Self.lineupKinds), [.lineupJoin])
    }

    func testThePopoverOffersLeaveForALineupMember() async throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertTrue(fixture.battle.add(Ids.charizardID))
        let recorder = try await render(actions(fixture, id: Ids.charizardID), width: PartyMemberActions.width) {
            !$0.ids(.lineupLeave).isEmpty
        }
        XCTAssertEqual(recorder.kinds.intersection(Self.lineupKinds), [.lineupLeave])
    }

    func testAFullLineupDisablesJoinAndSaysWhy() async throws {
        let fixture = try BoxDetailFixture(fullParty: true)
        defer { fixture.finish() }
        try fillLineup(fixture)
        let recorder = try await render(actions(fixture, id: Ids.charizardID), width: PartyMemberActions.width) {
            $0.frame(.lineupReason, Ids.charizardID) != nil
        }
        XCTAssertEqual(recorder.kinds.intersection(Self.lineupKinds), [.lineupJoinBlocked, .lineupReason])
    }

    func testTheLastLineupMemberCannotLeaveFromThePopover() async throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        fixture.battle.remove(Ids.pikachuID)
        XCTAssertTrue(fixture.battle.add(Ids.charizardID))
        let recorder = try await render(actions(fixture, id: Ids.charizardID), width: PartyMemberActions.width) {
            $0.frame(.lineupReason, Ids.charizardID) != nil
        }
        XCTAssertEqual(recorder.kinds.intersection(Self.lineupKinds), [.lineupLeaveBlocked, .lineupReason])
    }

    func testNoLineupActionWithoutTheLineupStoreOrForAStoredLine() async throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertTrue(fixture.store.addToParty(entryID: BoxDetailFixture.storedID))
        for (id, battle) in [(Ids.charizardID, false), (BoxDetailFixture.storedID, true)] {
            let recorder = ActionMarkRecorder()
            let host = OffscreenRender.host(
                ActionMarkReader(content: actions(fixture, id: id, battle: battle), recorder: recorder),
                size: CGSize(width: PartyMemberActions.width, height: 400), appearance: .aqua)
            try await OffscreenRender.settle(host) { true }
            XCTAssertEqual(recorder.kinds.intersection(Self.lineupKinds), [], "\(id) battle=\(battle)")
        }
    }

    func testThePopoverActionsAndReasonFitOnOneLineOrWrapInsideInEveryLanguage() async throws {
        let inner = PartyMemberActions.width - 2 * Spacing.md
        for language in AppLanguage.allCases {
            let l = L(language)
            for (title, symbol) in [(l.lineupJoin, "flame"), (l.lineupLeave, "flame.fill"), (l.friendRemove, "tray.and.arrow.down"),
                                    (l.partyMakeMain, "star"), (l.partyMoveRight, "arrow.right")] {
                let ideal = LayoutMeasure.size(Label(title, systemImage: symbol))
                XCTAssertLessThanOrEqual(ideal.width, inner, "\(language) \(title) needs \(ideal.width)")
            }
            let fixture = try BoxDetailFixture(language: language, fullParty: true)
            defer { fixture.finish() }
            try fillLineup(fixture)
            let recorder = try await render(actions(fixture, id: Ids.charizardID), width: PartyMemberActions.width) {
                $0.frame(.lineupReason, Ids.charizardID) != nil
            }
            let button = try XCTUnwrap(recorder.frame(.lineupJoinBlocked, Ids.charizardID), "\(language)")
            let oneLine = LayoutMeasure.size(Label(l.lineupJoin, systemImage: "flame"))
            XCTAssertEqual(button.height, oneLine.height, accuracy: 0.5, "\(language) join wraps")
            let reason = try XCTUnwrap(recorder.frame(.lineupReason, Ids.charizardID), "\(language)")
            XCTAssertLessThanOrEqual(reason.maxX, PartyMemberActions.width - Spacing.md + 0.5, "\(language) reason")
            let full = LayoutMeasure.size(Text(l.lineupRefusal(.full)).font(.caption2)
                .fixedSize(horizontal: false, vertical: true), width: inner)
            XCTAssertEqual(reason.height, full.height, accuracy: 0.5, "\(language) reason is cut")
        }
    }

    // MARK: Battle tab rows

    func testALineupMemberOutsideThePartyOffersToJoinIt() async throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertTrue(fixture.battle.add(Ids.charizardID))
        let recorder = try await render(lineupRows(fixture), width: PopoverMetrics.scrollContentWidth) {
            $0.ids(.growing).count + $0.ids(.notGrowing).count == 2
        }
        XCTAssertEqual(recorder.ids(.partyJoin), [Ids.pikachuID])
        XCTAssertEqual(recorder.ids(.partyJoinBlocked), [])
        XCTAssertNil(recorder.frame(.partyFullReason))
    }

    func testThePokemonBeingRaisedOffersNoPartyJoin() async throws {
        let fixture = try BoxDetailFixture(raisingGraduate: Ids.onixID)
        defer { fixture.finish() }
        fixture.battle.remove(Ids.pikachuID)
        XCTAssertTrue(fixture.battle.add(Ids.onixID))
        let recorder = try await render(lineupRows(fixture), width: PopoverMetrics.scrollContentWidth) {
            !$0.ids(.growing).isEmpty
        }
        XCTAssertEqual(recorder.ids(.partyJoin).union(recorder.ids(.partyJoinBlocked)), [])
    }

    func testAFullPartyDisablesJoinAndShowsTheBoxPageReasonOnce() async throws {
        let fixture = try BoxDetailFixture(fullParty: true)
        defer { fixture.finish() }
        XCTAssertTrue(fixture.battle.add(Ids.eeveeID))
        let recorder = try await render(lineupRows(fixture), width: PopoverMetrics.scrollContentWidth) {
            $0.frame(.partyFullReason) != nil
        }
        XCTAssertEqual(recorder.ids(.partyJoinBlocked), [Ids.pikachuID, Ids.eeveeID])
        XCTAssertEqual(recorder.ids(.partyJoin), [])
    }

    func testJoiningThePartyFromTheRowMakesItGrow() async throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertTrue(fixture.store.addToParty(entryID: Ids.pikachuID))
        let recorder = try await render(lineupRows(fixture), width: PopoverMetrics.scrollContentWidth) {
            !$0.ids(.growing).isEmpty
        }
        XCTAssertEqual(recorder.ids(.growing), [Ids.pikachuID])
        XCTAssertEqual(recorder.ids(.partyJoin), [])
    }

    func testThePartyJoinButtonAndReasonStayInsideTheRowInEveryLanguage() async throws {
        let width = PopoverMetrics.scrollContentWidth
        for language in AppLanguage.allCases {
            let fixture = try BoxDetailFixture(language: language, fullParty: true)
            defer { fixture.finish() }
            let recorder = try await render(lineupRows(fixture), width: width) {
                $0.frame(.partyFullReason) != nil && !$0.ids(.partyJoinBlocked).isEmpty
            }
            let button = try XCTUnwrap(recorder.frame(.partyJoinBlocked, Ids.pikachuID), "\(language)")
            XCTAssertLessThanOrEqual(button.maxX, width - 12 + 0.5, "\(language) button leaves the row")
            let badge = try XCTUnwrap(recorder.frame(.notGrowing, Ids.pikachuID), "\(language)")
            XCTAssertFalse(badge.intersects(button), "\(language) badge covers the button")
            let reason = try XCTUnwrap(recorder.frame(.partyFullReason), "\(language)")
            XCTAssertLessThanOrEqual(reason.maxX, width - 12 + 0.5, "\(language) reason")
        }
    }
}
