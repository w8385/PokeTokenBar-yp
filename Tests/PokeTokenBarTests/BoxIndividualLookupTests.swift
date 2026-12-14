import XCTest
@testable import PokeTokenBar

/// `boxIndividual(id:)` answers exactly what a scan of the whole Box (`boxIndividuals`) answers, for every id a save
/// can name: owned, released, stored, in the party or not, and ids nobody owns.
final class BoxIndividualLookupTests: StoredLineHarness {
    static let partyGradID = "party-grad"
    static let rotomID = "rotom-wash"
    static let meowsticID = "meowstic-f"
    static let megaID = "mega-zard"
    static let releasedID = "released"
    static let boxedLineID = "boxed-line"

    private func mixedState() -> CompanionState {
        var state = keptState(inParty: true)
        var rotom = graduate(Self.rotomID, species: 479, seed: 31, caught: 4_000)
        rotom.form = PokemonForm("wash")
        var meowstic = graduate(Self.meowsticID, species: 678, seed: 32, caught: 5_000)
        meowstic.profile?.gender = .female
        var released = graduate(Self.releasedID, species: 133, seed: 34, caught: 7_000)
        released.releasedAt = Date(timeIntervalSince1970: 8_000)
        state.dex += [graduate(Self.partyGradID, species: 25, seed: 30, caught: 3_500), rotom, meowstic,
                      graduate(Self.megaID, species: 6, seed: 33, caught: 6_000), released]
        state.heldItems[Self.megaID] = "mega-stone:charizardite-x"
        state.party += [Self.partyGradID, Self.megaID]
        store(storedMon(Self.boxedLineID, path: [4, 5, 6], stage: 1, seed: 35), in: &state, inParty: false)
        return state
    }

    private func probeIDs(_ store: CompanionStore) -> [String] {
        let state = store.state
        let ids = state.dex.map(\.id) + state.storedLines.keys + state.party
            + [state.active?.profile?.instanceID, state.eggID, "nobody"].compactMap { $0 }
        return Array(Set(ids)).sorted()
    }

    /// The Box scan written out independently of the source's shared builders.
    private func referenceBox(_ store: CompanionStore) -> [BoxIndividual] {
        let state = store.state
        var result: [BoxIndividual] = []
        if let entry = store.raisedDexEntry, let id = entry.profile?.instanceID {
            result.append(BoxIndividual(id: id, entry: entry, role: store.isLineParked ? .parked : .raising))
        }
        for entry in state.dex where entry.releasedAt == nil {
            let role: BoxIndividual.Role = entry.id == state.raisedEntryID ? .raising
                : state.isInParty(entry.id) ? .friend : .graduated
            result.append(BoxIndividual(id: entry.id, entry: entry, role: role, isFriend: role == .friend))
        }
        for (id, stored) in state.storedLines.sorted(by: { $0.key < $1.key }) {
            result.append(BoxIndividual(id: id, entry: store.storedBoxEntry(id: id, stored.mon), role: .stored,
                                        isFriend: state.isInParty(id)))
        }
        return result
    }

    private func assertSame(_ actual: BoxIndividual?, _ expected: BoxIndividual?, _ context: String,
                            file: StaticString, line: UInt) throws {
        XCTAssertEqual(actual == nil, expected == nil, context, file: file, line: line)
        guard let actual, let expected else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        XCTAssertEqual(actual.id, expected.id, context, file: file, line: line)
        XCTAssertEqual(actual.role, expected.role, context, file: file, line: line)
        XCTAssertEqual(actual.isFriend, expected.isFriend, context, file: file, line: line)
        XCTAssertEqual(try encoder.encode(actual.entry), try encoder.encode(expected.entry), context,
                       file: file, line: line)
    }

    private func assertLookupMatchesFullScan(_ store: CompanionStore, _ label: String,
                                             file: StaticString = #filePath, line: UInt = #line) throws {
        let reference = referenceBox(store)
        let box = store.boxIndividuals
        XCTAssertEqual(box.map(\.id), reference.map(\.id), label, file: file, line: line)
        for (built, expected) in zip(box, reference) {
            try assertSame(built, expected, "\(label) scan \(expected.id)", file: file, line: line)
        }
        for id in probeIDs(store) {
            try assertSame(store.boxIndividual(id: id), reference.first { $0.id == id }, "\(label) lookup \(id)",
                           file: file, line: line)
        }
    }

    func testLookupMatchesTheFullBoxWhileALineIsRaised() throws {
        let store = try makeStore(mixedState())
        XCTAssertEqual(store.boxIndividual(id: Self.lineID)?.role, .raising)
        XCTAssertEqual(store.boxIndividual(id: Self.partyGradID)?.role, .friend)
        XCTAssertEqual(store.boxIndividual(id: Self.partyGradID)?.isFriend, true)
        XCTAssertEqual(store.boxIndividual(id: Self.gradID)?.role, .graduated)
        XCTAssertEqual(store.boxIndividual(id: Self.keptID)?.isFriend, true)
        XCTAssertEqual(store.boxIndividual(id: Self.boxedLineID)?.role, .stored)
        XCTAssertEqual(store.boxIndividual(id: Self.boxedLineID)?.isFriend, false)
        XCTAssertNil(store.boxIndividual(id: Self.releasedID))
        XCTAssertNil(store.boxIndividual(id: "nobody"))
        try assertLookupMatchesFullScan(store, "line raised")
    }

    func testLookupMatchesTheFullBoxWhileAGraduateInThePartyIsRaised() throws {
        var state = mixedState()
        state.raisedEntryID = Self.partyGradID
        let store = try makeStore(state)
        XCTAssertEqual(store.boxIndividual(id: Self.lineID)?.role, .parked)
        XCTAssertEqual(store.boxIndividual(id: Self.partyGradID)?.role, .raising)
        XCTAssertEqual(store.boxIndividual(id: Self.partyGradID)?.isFriend, false)
        try assertLookupMatchesFullScan(store, "graduate raised")
    }

    func testLookupMatchesTheFullBoxWhileAnEggIsRaised() throws {
        var state = mixedState()
        state.active = nil
        state.eggID = "egg"
        let store = try makeStore(state)
        XCTAssertNil(store.boxIndividual(id: Self.lineID))
        XCTAssertNil(store.boxIndividual(id: "egg"))
        try assertLookupMatchesFullScan(store, "egg")
    }

    func testFormGenderAndMegaReadsGoThroughTheLookup() throws {
        let store = try makeStore(mixedState())
        XCTAssertEqual(store.boxIndividual(id: Self.rotomID)?.entry.form, PokemonForm("wash"))
        XCTAssertEqual(store.varietyID(of: Self.meowsticID, speciesID: 678), 10025)
        XCTAssertNil(store.varietyID(of: Self.releasedID, speciesID: 133))
        XCTAssertNotNil(store.megaForm(of: Self.megaID, speciesID: 6))
        try assertLookupMatchesFullScan(store, "forms")
    }
}
