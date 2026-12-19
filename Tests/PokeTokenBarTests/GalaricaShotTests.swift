import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct GalaricaShotProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 79, tree: EvoNode(speciesID: 79, children: [EvoNode(speciesID: 80, children: []),
                                                                   EvoNode(speciesID: 199, children: [])]),
                rarity: .common, names: [:])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails { try SpeciesFacts.details(speciesID) }
}

/// Opt-in captures for the PR, from a synthetic save: the Box page of a Kantonian and a Galarian Slowpoke that each
/// hold a King's Rock, and of a Galarian Slowbro and Slowking.
///
///     PTB_GALARICA_SCREENSHOT_DIR=/tmp/shots swift test --filter GalaricaShotTests
@MainActor
final class GalaricaShotTests: XCTestCase {
    private static let members: [(id: String, chain: [Int], form: String)] = [
        ("slowpoke-kanto", [79], "normal"),
        ("slowpoke-galar", [79], "galar"),
        ("slowbro-galar", [79, 80], "galar"),
        ("slowking-galar", [79, 199], "galar"),
    ]

    func testCaptureBoxPages() async throws {
        guard let path = ProcessInfo.processInfo.environment["PTB_GALARICA_SCREENSHOT_DIR"] else {
            throw XCTSkip("Set PTB_GALARICA_SCREENSHOT_DIR to write the PR screenshots")
        }
        let directory = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suite = TestScratch.suiteName("galarica-shot")
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock {
            try? FileManager.default.removeItem(at: scratch)
            defaults.removePersistentDomain(forName: suite)
        }

        var state = CompanionState()
        state.language = .ko
        state.installBaselineSet = true
        for (index, member) in Self.members.enumerated() {
            var profile = PokemonProfile.generate(seed: UInt64(index + 1), instanceID: member.id)
            profile.level = 40
            var names: [Int: [String: String]] = [:]
            for id in [79, 80, 199] { names[id] = try SpeciesFacts.names(id) }
            var entry = DexEntry(baseID: 79, finalID: member.chain.last!, chainOrder: member.chain, rarity: .common,
                                 caughtAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)),
                                 profile: profile, names: names, form: PokemonForm(member.form))
            entry.id = member.id
            state.dex.append(entry)
        }
        state.heldItems["slowpoke-kanto"] = ItemKind.kingsRock.rawValue
        state.heldItems["slowpoke-galar"] = ItemKind.kingsRock.rawValue
        let file = scratch.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let store = CompanionStore(provider: GalaricaShotProvider(), fileURL: file, defaults: defaults)
        for member in Self.members {
            await store.loadPokemonDetails(speciesID: member.chain.last!)
            _ = await SpriteLoader.image(speciesID: member.chain.last!, animated: false,
                                         form: PokemonForm(member.form))
        }
        let battle = BattleEntryStore(defaults: defaults)
        battle.bind(to: store)
        let uploader = PartyUploader(
            tokenStore: PartyTokenStore(fileURL: scratch.appendingPathComponent("token")), defaults: defaults,
            appVersion: "shot", send: { _ in 200 }, fetch: { _ in (Data("{}".utf8), 404) }, partySource: { [] })
        let nav = PopoverNavigation()
        for member in Self.members {
            let individual = try XCTUnwrap(store.boxIndividual(id: member.id))
            await store.loadEvolutionCardNames(for: member.chain.last!, individual: individual.entry)
            let view = BoxDetailView(store: store, individual: individual, navigation: nav, onBack: {})
                .environment(uploader).environment(battle).environment(store)
            let size = NSSize(width: PopoverMetrics.contentWidth, height: 1_060)
            try await OffscreenRender.capture(view.frame(width: size.width, height: size.height, alignment: .top)
                .background(Color.white)
                .environment(\.colorScheme, .light)
                .environment(\.locale, AppLanguage.ko.displayLocale),
                size: size, appearance: .aqua, to: directory.appendingPathComponent("box-\(member.id).png"))
        }
    }
}
