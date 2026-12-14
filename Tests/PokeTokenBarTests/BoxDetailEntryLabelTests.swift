import XCTest
@testable import PokeTokenBar

@MainActor
final class BoxDetailEntryLabelTests: XCTestCase {
    private func marks(_ id: String, in fixture: BoxDetailFixture) async throws -> BoxDetailMarkRecorder {
        try await fixture.marks(try fixture.page(id), of: id) { $0.marks[.heldItem] != nil }
    }

    func testAFullPartyShowsWhyAddToPartyIsOffForAGraduateAndAStoredLine() async throws {
        let fixture = try BoxDetailFixture(fullParty: true)
        defer { fixture.finish() }
        XCTAssertTrue(fixture.store.state.isPartyFull)
        for id in [BoxDexFixture.eeveeID, BoxDetailFixture.storedID] {
            let recorder = try await marks(id, in: fixture)
            XCTAssertEqual(recorder.marks[.friendAdd]?.enabled, false, id)
            XCTAssertNotNil(recorder.marks[.partyFullNote], "\(id): Add to party is off with no reason")
        }
    }

    func testThePartyFullNoteStaysAwayWithRoomInTheParty() async throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertFalse(fixture.store.state.isPartyFull)
        for id in [BoxDexFixture.eeveeID, BoxDetailFixture.storedID] {
            let recorder = try await marks(id, in: fixture)
            XCTAssertEqual(recorder.marks[.friendAdd]?.enabled, true, id)
            XCTAssertNil(recorder.marks[.partyFullNote], id)
        }
    }

    func testThePartyFullNoteStaysAwayFromPokemonThatCannotJoinTheParty() async throws {
        let fixture = try BoxDetailFixture(fullParty: true)
        defer { fixture.finish() }
        for id in [BoxDexFixture.charizardID, BoxDexFixture.raisedID] {
            let recorder = try await marks(id, in: fixture)
            XCTAssertNil(recorder.marks[.friendAdd], id)
            XCTAssertNil(recorder.marks[.partyFullNote], "\(id) has no Add to party button")
        }
    }

    func testTheCaptionSitsAboveTheLineupSlotsAndEverythingFitsTheColumnInEveryLanguage() async throws {
        for language in AppLanguage.allCases {
            let fixture = try BoxDetailFixture(language: language, fullParty: true)
            defer { fixture.finish() }
            let recorder = try await marks(BoxDexFixture.eeveeID, in: fixture)
            let caption = try XCTUnwrap(recorder.marks[.battleCaption]?.frame, "\(language)")
            let slots = try XCTUnwrap(recorder.marks[.battleSlots]?.frame, "\(language)")
            let note = try XCTUnwrap(recorder.marks[.partyFullNote]?.frame, "\(language)")
            let row = try XCTUnwrap(recorder.marks[.friendAdd]?.frame, "\(language)")
            let quickActions = try XCTUnwrap(recorder.marks[.quickActions]?.frame, "\(language)")
            let heldItem = try XCTUnwrap(recorder.marks[.heldItem]?.frame, "\(language)")
            XCTAssertTrue(slots.contains(caption), "\(language): caption \(caption) outside the lineup panel \(slots)")
            XCTAssertLessThanOrEqual(row.maxY, note.minY + 0.5, "\(language): note above the buttons")
            XCTAssertLessThanOrEqual(note.maxY, slots.minY + 0.5, "\(language): note overlaps the lineup")
            for frame in [caption, slots, note] {
                XCTAssertLessThanOrEqual(frame.maxX, PopoverMetrics.scrollContentWidth + 0.5, "\(language) \(frame)")
            }
            XCTAssertLessThan(quickActions.maxY, heldItem.minY + 0.5, "\(language)")
        }
    }

    func testTheCaptionNamesTheLineupAndCountsItsMembers() throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertTrue(fixture.battle.add(BoxDexFixture.eeveeID))
        for language in AppLanguage.allCases {
            let l = L(language)
            XCTAssertEqual(BattleSlotControl.caption(l, state: fixture.store.state, slots: fixture.battle.slots),
                           "\(l.battleEntryLabel) · 2/6")
        }
    }

    func testTheCaptionCountsOnlyPokemonThatStillExist() throws {
        let fixture = try BoxDetailFixture()
        defer { fixture.finish() }
        XCTAssertTrue(fixture.battle.add("released-long-ago"))
        XCTAssertEqual(fixture.battle.slots.count, 2)
        XCTAssertEqual(BattleSlotControl.caption(L(.en), state: fixture.store.state, slots: fixture.battle.slots),
                       "Battle lineup · 1/6")
    }
}
