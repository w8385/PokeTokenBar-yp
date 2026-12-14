import SwiftUI
import XCTest
@testable import PokeTokenBar

@MainActor
private final class LineupMarkRecorder {
    private(set) var marks: [LineupMarkKey: CGRect] = [:]
    func record(_ marks: [LineupMarkKey: CGRect]) { self.marks = marks }

    func ids(_ kind: LineupMarkKey.Kind) -> Set<String> { Set(marks.keys.filter { $0.kind == kind }.map(\.id)) }
    func frame(_ kind: LineupMarkKey.Kind, _ id: String = "") -> CGRect? { marks[LineupMarkKey(kind: kind, id: id)] }
}

private struct LineupMarkReader<Content: View>: View {
    let content: Content
    let recorder: LineupMarkRecorder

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
final class EntryMarksTests: XCTestCase {
    private func render<V: View>(_ view: V, width: CGFloat = PopoverMetrics.scrollContentWidth, height: CGFloat = 1_400,
                                 until ready: @escaping (LineupMarkRecorder) -> Bool) async throws -> LineupMarkRecorder {
        let recorder = LineupMarkRecorder()
        let size = CGSize(width: width, height: height)
        let host = OffscreenRender.host(
            LineupMarkReader(content: view.frame(width: width, height: height, alignment: .top), recorder: recorder),
            size: size, appearance: .aqua)
        try await OffscreenRender.settle(host) { ready(recorder) }
        return recorder
    }

    private func lineupRows(_ fixture: BoxDetailFixture) -> some View {
        BattleEntrySection(entry: fixture.battle, uploader: fixture.uploader, openPicker: { _ in })
            .environment(fixture.uploader).environment(fixture.battle).environment(fixture.store)
            .environment(PopoverNavigation())
    }

    // MARK: who grows

    func testOnlyTheLineupMembersMarkedAsGrowingGainLevelsFromUsage() throws {
        let fixture = try BoxDetailFixture(raisingGraduate: BoxDexFixture.onixID)
        defer { fixture.finish() }
        let store = fixture.store
        XCTAssertTrue(fixture.battle.add(BoxDexFixture.charizardID))
        XCTAssertTrue(fixture.battle.add(BoxDexFixture.eeveeID))
        XCTAssertTrue(fixture.battle.add(BoxDexFixture.onixID))
        let lineup = BattleEntry.lineup(state: store.state, slots: fixture.battle.slots)
        XCTAssertEqual(Set(lineup.map(\.id)), [BoxDexFixture.pikachuID, BoxDexFixture.charizardID,
                                               BoxDexFixture.eeveeID, BoxDexFixture.onixID])
        let grows = Dictionary(uniqueKeysWithValues: lineup.map { ($0.id, BattleEntry.grows($0, in: store.state)) })
        XCTAssertEqual(grows, [BoxDexFixture.pikachuID: false, BoxDexFixture.charizardID: true,
                               BoxDexFixture.eeveeID: false, BoxDexFixture.onixID: true])

        let before = Dictionary(uniqueKeysWithValues: lineup.map { ($0.id, $0.member.level) })
        store.creditUsage(2_000_000_000)
        let after = Dictionary(uniqueKeysWithValues: BattleEntry.lineup(state: store.state, slots: fixture.battle.slots)
            .map { ($0.id, $0.member.level) })
        for (id, grew) in grows {
            let gained = try XCTUnwrap(after[id]) > XCTUnwrap(before[id])
            XCTAssertEqual(gained, grew, "\(id) badge says grows=\(grew) but it gained=\(gained)")
        }
    }

    func testTheLinePokemonBeingRaisedGrowsAndLeavingThePartyStopsAGraduateGrowing() throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        let store = fixture.store
        let line = try XCTUnwrap(BattleEntry.candidates(in: store.state).first { $0.dexEntry == nil })
        XCTAssertTrue(BattleEntry.grows(line, in: store.state))
        let charizard = try XCTUnwrap(BattleEntry.candidates(in: store.state).first { $0.id == BoxDexFixture.charizardID })
        XCTAssertTrue(BattleEntry.grows(charizard, in: store.state))
        XCTAssertTrue(store.sendToBox(BoxDexFixture.charizardID))
        XCTAssertFalse(BattleEntry.grows(charizard, in: store.state))
    }

    // MARK: Battle tab rows

    func testEachLineupRowCarriesTheBadgeThatMatchesWhetherItGrows() async throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertTrue(fixture.battle.add(BoxDexFixture.charizardID))
        let recorder = try await render(lineupRows(fixture)) { $0.ids(.growing).count + $0.ids(.notGrowing).count == 2 }
        XCTAssertEqual(recorder.ids(.growing), [BoxDexFixture.charizardID])
        XCTAssertEqual(recorder.ids(.notGrowing), [BoxDexFixture.pikachuID])
        XCTAssertNotNil(recorder.frame(.growthHint))
    }

    func testAllOutsideThePartyShowsNoGrowingBadge() async throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertTrue(fixture.battle.add(BoxDexFixture.eeveeID))
        let recorder = try await render(lineupRows(fixture)) { $0.ids(.notGrowing).count == 2 }
        XCTAssertEqual(recorder.ids(.growing), [])
        XCTAssertEqual(recorder.ids(.notGrowing), [BoxDexFixture.pikachuID, BoxDexFixture.eeveeID])
    }

    func testTheBadgeStaysOneUncutLineInsideTheRowInEveryLanguage() async throws {
        let width = PopoverMetrics.scrollContentWidth
        for language in AppLanguage.allCases {
            let fixture = try BoxDetailFixture(language: language)
            defer { fixture.finish() }
            XCTAssertTrue(fixture.battle.add(BoxDexFixture.charizardID))
            let recorder = try await render(lineupRows(fixture), width: width) {
                $0.ids(.growing).count == 1 && $0.ids(.notGrowing).count == 1 && $0.frame(.growthHint) != nil
            }
            let l = L(language)
            for (kind, id, grows) in [(LineupMarkKey.Kind.growing, BoxDexFixture.charizardID, true),
                                      (.notGrowing, BoxDexFixture.pikachuID, false)] {
                let badge = try XCTUnwrap(recorder.frame(kind, id), "\(language) \(kind)")
                let oneLine = LayoutMeasure.size(LineupGrowthBadge(l: l, grows: grows))
                XCTAssertEqual(badge.height, oneLine.height, accuracy: 0.5, "\(language) \(kind) wraps")
                XCTAssertEqual(badge.width, oneLine.width, accuracy: 0.5, "\(language) \(kind) is cut")
                XCTAssertLessThanOrEqual(badge.maxX, width - 12 + 0.5, "\(language) \(kind) leaves the row")
            }
            let hint = try XCTUnwrap(recorder.frame(.growthHint), "\(language)")
            XCTAssertLessThanOrEqual(hint.maxX, width + 0.5, "\(language) hint")
        }
    }

    // MARK: Box grid

    func testTheBoxFlamesExactlyTheLineupAndKeepsThePartyHeartApart() async throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertTrue(fixture.battle.add(BoxDexFixture.charizardID))
        let view = BoxView(store: fixture.store, navigation: PopoverNavigation())
            .environment(fixture.battle).environment(fixture.uploader).environment(fixture.store)
        let recorder = try await render(view, width: PopoverMetrics.contentWidth, height: BoxView.contentHeight) {
            !$0.ids(.boxLineup).isEmpty
        }
        let inLineup = Set(fixture.store.filteredBoxIndividuals(
            inLineupOnly: true,
            fightingIDs: TradePool.fightingIDs(state: fixture.store.state, slots: fixture.battle.slots)).map(\.id))
        XCTAssertEqual(inLineup, [BoxDexFixture.pikachuID, BoxDexFixture.charizardID])
        XCTAssertEqual(recorder.ids(.boxLineup), inLineup)
        XCTAssertEqual(recorder.ids(.boxParty).intersection([BoxDexFixture.pikachuID]), [])
        XCTAssertTrue(recorder.ids(.boxParty).contains(BoxDexFixture.charizardID))
        let flame = try XCTUnwrap(recorder.frame(.boxLineup, BoxDexFixture.charizardID))
        let heart = try XCTUnwrap(recorder.frame(.boxParty, BoxDexFixture.charizardID))
        XCTAssertFalse(flame.intersects(heart), "flame \(flame) covers the party heart \(heart)")
    }

    func testAnEmptyLineupFlamesOnlyTheAutoFighter() async throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        fixture.battle.remove(BoxDexFixture.pikachuID)
        XCTAssertTrue(fixture.battle.slots.isEmpty)
        let view = BoxView(store: fixture.store, navigation: PopoverNavigation())
            .environment(fixture.battle).environment(fixture.uploader).environment(fixture.store)
        let recorder = try await render(view, width: PopoverMetrics.contentWidth, height: BoxView.contentHeight) {
            !$0.ids(.boxLineup).isEmpty
        }
        let auto = try XCTUnwrap(BattleEntry.autoFighter(state: fixture.store.state))
        XCTAssertEqual(recorder.ids(.boxLineup), [auto.id])
    }

    func testTheBoxCellTooltipNamesTheLineupOnlyForLineupMembers() throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        let l = fixture.store.l
        let pikachu = try fixture.individual(BoxDexFixture.pikachuID)
        XCTAssertTrue(BoxCell(store: fixture.store, individual: pikachu, inLineup: true, onTap: {}).tooltip
            .contains(l.battleEntryLabel))
        XCTAssertFalse(BoxCell(store: fixture.store, individual: pikachu, inLineup: false, onTap: {}).tooltip
            .contains(l.battleEntryLabel))
    }
}
