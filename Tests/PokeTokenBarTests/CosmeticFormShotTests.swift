import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct CosmeticShotProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: baseSpeciesID, tree: EvoNode(speciesID: baseSpeciesID, children: []), rarity: .rare,
                names: [baseSpeciesID: try SpeciesFacts.names(baseSpeciesID)])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails { try SpeciesFacts.details(speciesID) }
}

/// Opt-in captures for the PR from a synthetic save: Alcremie, Vivillon and Maushold dex pages with some forms
/// collected, and the Box pages of a Super Size Gourgeist and a green-core Minior.
///
///     PTB_COSMETIC_FORM_SCREENSHOT_DIR=/tmp/shots swift test --filter CosmeticFormShotTests
@MainActor
final class CosmeticFormShotTests: XCTestCase {
    private static let members: [(id: String, chain: [Int], form: String)] = [
        ("alcremie-1", [868, 869], "vanilla-cream-strawberry-sweet"),
        ("alcremie-2", [868, 869], "ruby-swirl-love-sweet"),
        ("alcremie-3", [868, 869], "matcha-cream-star-sweet"),
        ("alcremie-4", [868, 869], "rainbow-swirl-ribbon-sweet"),
        ("vivillon-1", [664, 665, 666], "meadow"),
        ("vivillon-2", [664, 665, 666], "icy-snow"),
        ("vivillon-3", [664, 665, 666], "high-plains"),
        ("vivillon-4", [664, 665, 666], "poke-ball"),
        ("maushold-1", [924, 925], "family-of-four"),
        ("maushold-2", [924, 925], "family-of-three"),
        ("gourgeist", [710, 711], "super"),
        ("minior", [774], "green"),
        ("polteageist", [854, 855], "antique"),
    ]

    func testCaptureCosmeticFormPages() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_COSMETIC_FORM_SCREENSHOT_DIR"] else {
            throw XCTSkip("Set PTB_COSMETIC_FORM_SCREENSHOT_DIR to write the PR screenshots")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("cosmetic-shot-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }

        var state = CompanionState()
        state.language = .ko
        state.installBaselineSet = true
        state.usedSinceInstall = 9_000_000_000
        for (index, member) in Self.members.enumerated() {
            var profile = PokemonProfile.generate(seed: UInt64(index + 1), instanceID: member.id)
            profile.level = 60
            var names: [Int: [String: String]] = [:]
            for id in member.chain { names[id] = try SpeciesFacts.names(id) }
            var entry = DexEntry(baseID: member.chain[0], finalID: member.chain.last!, chainOrder: member.chain,
                                 rarity: .rare, caughtAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)),
                                 profile: profile, names: names, form: PokemonForm(member.form))
            entry.id = member.id
            state.dex.append(entry)
        }
        let file = scratch.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let store = CompanionStore(provider: CosmeticShotProvider(), fileURL: file)
        for member in Self.members {
            let species = member.chain.last!
            await store.loadPokemonDetails(speciesID: species)
            for animated in [false, true] {
                _ = await SpriteLoader.image(speciesID: species, animated: animated, form: PokemonForm(member.form))
            }
        }
        let nav = PopoverNavigation()
        for species in [869, 666, 925, 855] {
            let dex = try XCTUnwrap(store.dexSpecies.first { $0.id == species })
            try await capture(PokemonDetailView(store: store, species: dex, onBack: {}),
                              to: directory.appendingPathComponent("dex-\(species).png"), height: 640)
        }
        for id in ["gourgeist", "minior"] {
            let individual = try XCTUnwrap(store.boxIndividual(id: id))
            try await capture(BoxDetailView(store: store, individual: individual, navigation: nav, onBack: {})
                .environment(store), to: directory.appendingPathComponent("box-\(id).png"), height: 560)
        }
    }

    private func capture<V: View>(_ view: V, to file: URL, height: CGFloat) async throws {
        let size = NSSize(width: PopoverMetrics.contentWidth, height: height)
        try await OffscreenRender.capture(view.frame(width: size.width, height: size.height, alignment: .top)
            .background(Color.white)
            .environment(\.colorScheme, .light)
            .environment(\.locale, AppLanguage.ko.displayLocale),
            size: size, appearance: .aqua, to: file)
    }
}
