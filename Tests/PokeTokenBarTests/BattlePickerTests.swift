import Foundation
import XCTest
@testable import PokeTokenBar

private struct OfflineProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

@MainActor
final class BattlePickerTests: XCTestCase {
    private func entry(_ species: Int, id: String, ko: String, en: String, level: Int = 30,
                       rarity: Rarity = .common, shiny: Bool = false, released: Bool = false) -> DexEntry {
        var profile = PokemonProfile.generate(seed: 7, instanceID: id)
        profile.level = level
        var entry = DexEntry(baseID: species, finalID: species, chainOrder: [species], rarity: rarity, caughtAt: nil,
                             isShiny: shiny, profile: profile,
                             names: [species: ["ko": ko, "en": en]],
                             releasedAt: released ? Date(timeIntervalSince1970: 1) : nil)
        entry.id = id
        return entry
    }

    private func store() -> CompanionStore {
        var state = CompanionState()
        state.language = .ko
        var profile = PokemonProfile.generate(seed: 7, instanceID: "raised")
        profile.level = 42
        state.active = MonState(baseID: 4, pathIDs: [4, 5], stageIndex: 1, usedAtStage: 0,
                                rarity: .common, totalForms: 3, profile: profile)
        state.dex = [
            entry(10, id: "caterpie", ko: "캐터피", en: "Caterpie"),
            entry(25, id: "pikachu", ko: "피카츄", en: "Pikachu", level: 60, rarity: .rare, shiny: true),
            entry(12, id: "gone", ko: "버터플", en: "Butterfree", released: true),
        ]
        let url = TestScratch.file("battle-picker", extension: "json")
        try? JSONEncoder().encode(state).write(to: url)
        return CompanionStore(provider: OfflineProvider(), fileURL: url, rng: SeededRNG(seed: 1))
    }

    private func entryStore() -> BattleEntryStore {
        BattleEntryStore(defaults: TestScratch.defaults("battle-picker"))
    }

    func testSearchFindsAnOwnedCandidateByKoreanName() {
        let store = store()

        XCTAssertEqual(store.filteredBattleCandidates(query: "피카").map(\.id), ["pikachu"])
        XCTAssertEqual(store.filteredBattleCandidates(query: "pikachu").map(\.id), ["pikachu"])
        XCTAssertEqual(store.filteredBattleCandidates(query: "#10").map(\.id), ["caterpie"])
        XCTAssertEqual(store.filteredBattleCandidates(query: "없는이름").map(\.id), [])
    }

    func testPickerListsTheRaisedPokemonFirstThenByLevel() {
        XCTAssertEqual(store().filteredBattleCandidates().map(\.id), ["raised", "pikachu", "caterpie"])
    }

    func testPickerExcludesReleasedIndividuals() {
        let store = store()

        XCTAssertFalse(store.filteredBattleCandidates().map(\.id).contains("gone"))
        XCTAssertEqual(store.filteredBattleCandidates(query: "버터플").map(\.id), [])
    }

    func testRarityAndShinyFiltersNarrowTheGrid() {
        let store = store()

        XCTAssertEqual(store.filteredBattleCandidates(rarity: .rare).map(\.id), ["raised", "pikachu"],
                       "the raised Charmeleon is stored common but its line is rare")
        XCTAssertEqual(store.filteredBattleCandidates(shinyOnly: true).map(\.id), ["pikachu"])
        XCTAssertEqual(store.filteredBattleCandidates(rarity: .common, shinyOnly: true).map(\.id), [])
    }

    func testHasItemOnlyKeepsHolderCandidatesAndCombinesWithShinyAndQuery() {
        let store = store()
        store.state.heldItems = ["pikachu": ItemKind.blackSludge.rawValue, "caterpie": ItemKind.blackSludge.rawValue]

        XCTAssertEqual(store.filteredBattleCandidates(hasItemOnly: true).map(\.id), ["pikachu", "caterpie"])
        XCTAssertEqual(store.filteredBattleCandidates(shinyOnly: true, hasItemOnly: true).map(\.id), ["pikachu"])
        XCTAssertEqual(store.filteredBattleCandidates(query: "캐터", hasItemOnly: true).map(\.id), ["caterpie"])
        XCTAssertEqual(store.filteredBattleCandidates(rarity: .common, shinyOnly: true, hasItemOnly: true).map(\.id), [])
    }

    func testPlacingFromTheBoxKeepsTheRaisedPokemonInSlotOneAndTouchesNothingElse() throws {
        let store = store()
        _ = store.setRepresentativeSpeciesID(10)
        let raisedBefore = store.state.active?.profile?.instanceID
        let pikachu = try XCTUnwrap(store.dexEntries.first { $0.id == "pikachu" })
        let battle = entryStore()

        XCTAssertNil(battle.slotIndex(of: pikachu, in: store))
        XCTAssertTrue(battle.place(pikachu, at: 1, in: store))

        XCTAssertEqual(battle.slots.map(\.instanceID), ["raised", "pikachu"])
        XCTAssertEqual(battle.slotIndex(of: pikachu, in: store), 1)
        XCTAssertEqual(store.representativeSpeciesID, 10)
        XCTAssertEqual(store.state.active?.profile?.instanceID, raisedBefore)
        XCTAssertEqual(store.state.active?.currentID, 5)
    }

    func testTheRaisedPokemonCanBePlacedFromItsSynthesizedCatchLogRow() throws {
        let store = store()
        let raised = try XCTUnwrap(store.dexEntries.first { store.isActiveDexEntry($0) })
        let battle = entryStore()

        XCTAssertFalse(battle.place(raised, at: 1, in: store))
        XCTAssertEqual(battle.slotIndex(of: raised, in: store), 0)
    }

    func testAReleasedIndividualCannotBePlaced() throws {
        let store = store()
        let gone = try XCTUnwrap(store.state.dex.first { $0.id == "gone" })
        let battle = entryStore()

        XCTAssertFalse(battle.place(gone, at: 0, in: store))
        XCTAssertEqual(battle.slots, [])
    }

    func testAPickDoesNotFollowTheRaisedPokemonOrTheRepresentative() throws {
        let store = store()
        _ = store.setRepresentativeSpeciesID(25)
        let battle = entryStore()
        battle.add("caterpie")
        let pikachu = try XCTUnwrap(store.dexEntries.first { $0.id == "pikachu" })

        XCTAssertNil(battle.slotIndex(of: pikachu, in: store))
        XCTAssertEqual(BattleEntry.lineup(state: store.state, slots: battle.slots).map(\.id), ["caterpie"])
    }

    func testBattleLevelCapAppliesOnlyAboveFifty() {
        XCTAssertFalse(BattleEntry.isLevelCapped(50))
        XCTAssertTrue(BattleEntry.isLevelCapped(51))
        XCTAssertFalse(BattleEntry.isLevelCapped(12))
    }
}
