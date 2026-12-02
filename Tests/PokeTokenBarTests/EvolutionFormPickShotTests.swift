import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct FormPickShotProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: baseSpeciesID, tree: EvoNode(speciesID: baseSpeciesID, children: []), rarity: .rare,
                names: [baseSpeciesID: try SpeciesFacts.names(baseSpeciesID)])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails { try SpeciesFacts.details(speciesID) }
}

/// Opt-in captures for the PR from a synthetic save: the Rockruff, Lycanroc, Toxtricity and Sinistcha dex pages.
///
///     PTB_FORM_PICK_SCREENSHOT_DIR=/tmp/shots swift test --filter EvolutionFormPickShotTests
@MainActor
final class EvolutionFormPickShotTests: XCTestCase {
    private static let members: [(id: String, chain: [Int], form: String)] = [
        ("lycanroc-1", [744, 745], "midday"),
        ("lycanroc-2", [744, 745], "midnight"),
        ("lycanroc-3", [744, 745], "dusk"),
        ("toxtricity-1", [848, 849], "amped"),
        ("toxtricity-2", [848, 849], "low-key"),
        ("sinistcha-1", [1012, 1013], "masterpiece"),
    ]

    func testCaptureFormPickPages() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_FORM_PICK_SCREENSHOT_DIR"] else {
            throw XCTSkip("Set PTB_FORM_PICK_SCREENSHOT_DIR to write the PR screenshots")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("form-pick-shot-\(UUID())")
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
        let store = CompanionStore(provider: FormPickShotProvider(), fileURL: file)
        for member in Self.members {
            for species in member.chain {
                await store.loadPokemonDetails(speciesID: species)
                for animated in [false, true] {
                    _ = await SpriteLoader.image(speciesID: species, animated: animated, form: PokemonForm(member.form))
                }
            }
        }
        for species in [744, 745, 849, 1013] {
            let dex = try XCTUnwrap(store.dexSpecies.first { $0.id == species })
            try await capture(PokemonDetailView(store: store, species: dex, onBack: {}),
                              to: directory.appendingPathComponent("dex-\(species).png"), height: 900)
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
