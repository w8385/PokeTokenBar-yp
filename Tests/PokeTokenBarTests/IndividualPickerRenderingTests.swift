import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct PickerRenderProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails {
        try SpeciesFacts.details(speciesID)
    }
}
@MainActor
final class IndividualPickerRenderingTests: XCTestCase {
    func testSpeciesPageHasNoIndividualPickerForOneOrManyOwned() async throws {
        let picker = Picker("Individual", selection: .constant(0)) { Text("first").tag(0) }.pickerStyle(.menu)
        let present = try await AccessibilityTree.screen(of: picker, height: 40, until: { !$0.nodes.isEmpty })
        XCTAssertEqual(present.nodes(.popUpButton).count, 1, "the lookup finds a picker that is there: \(present.nodes)")

        for count in [1, 2] {
            let dir = TestScratch.directory("individual-picker")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: dir) }
            let file = dir.appendingPathComponent("state.json")
            var state = CompanionState()
            state.language = .en
            state.dex = (0..<count).map { i in
                DexEntry(id: "fixture-\(i)", baseID: 46, finalID: 47, chainOrder: [46,47], rarity: .common,
                    caughtAt: Date(timeIntervalSince1970: 1700000000 + Double(i)),
                    profile: PokemonProfile.generate(seed: UInt64(i + 1), instanceID: "fixture-\(i)"),
                    names: [47: ["en": "Parasect"]])
            }
            try JSONEncoder().encode(state).write(to: file)
            let store = CompanionStore(provider: PickerRenderProvider(), fileURL: file)
            await store.loadPokemonDetails(speciesID: 47)
            let species = try XCTUnwrap(store.dexSpecies.first { $0.id == 47 })
            let view = PokemonDetailView(store: store, species: species, onBack: {},
                spriteStore: SpriteStore(directory: dir))
            let screen = try await AccessibilityTree.screen(of: view, height: 520,
                                                            until: { $0.has(species.name) })
            XCTAssertTrue(screen.nodes(.popUpButton).isEmpty && screen.nodes(.menuButton).isEmpty,
                          "the species page never picks between individuals (\(count) owned): \(screen.nodes)")
        }
    }
}
