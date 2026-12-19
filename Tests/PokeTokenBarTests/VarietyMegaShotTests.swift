import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct VarietyMegaShotProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: baseSpeciesID, tree: EvoNode(speciesID: baseSpeciesID, children: []), rarity: .rare,
                names: [baseSpeciesID: try SpeciesFacts.names(baseSpeciesID)])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails {
        try SpeciesFacts.details(speciesID)
    }
}

/// Opt-in captures for the PR: a synthetic save with a female and a male Meowstic holding Meowsticite, a base
/// Zygarde holding Zygardite and a base Necrozma holding Ultranecrozium Z, plus the shop's Zygardite row.
///
///     PTB_VARIETY_MEGA_SCREENSHOT_DIR=/tmp/shots swift test --filter VarietyMegaShotTests
@MainActor
final class VarietyMegaShotTests: XCTestCase {
    private static let members: [(id: String, species: Int, gender: PokemonGender, item: String)] = [
        ("meowstic-female", 678, .female, "mega-stone:meowsticite"),
        ("meowstic-male", 678, .male, "mega-stone:meowsticite"),
        ("zygarde", 718, .genderless, "mega-stone:zygardite"),
        ("necrozma", 800, .genderless, ItemKind.ultranecroziumZ.rawValue),
    ]

    func testCaptureBoxAndShop() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_VARIETY_MEGA_SCREENSHOT_DIR"] else {
            throw XCTSkip("Set PTB_VARIETY_MEGA_SCREENSHOT_DIR to write the PR screenshots")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suite = TestScratch.suiteName("variety-mega-shot")
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: scratch)
            defaults.removePersistentDomain(forName: suite)
        }

        var state = CompanionState()
        state.language = .ko
        state.installBaselineSet = true
        state.usedSinceInstall = 9_000_000_000
        for (index, member) in Self.members.enumerated() {
            var profile = PokemonProfile.generate(seed: UInt64(member.species), instanceID: member.id)
            profile.level = 70
            profile.gender = member.gender
            var entry = DexEntry(baseID: member.species, finalID: member.species, chainOrder: [member.species],
                                 rarity: .rare, caughtAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)),
                                 profile: profile, names: [member.species: try SpeciesFacts.names(member.species)])
            entry.id = member.id
            state.dex.append(entry)
            state.heldItems[member.id] = member.item
        }
        let file = scratch.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let store = CompanionStore(provider: VarietyMegaShotProvider(), fileURL: file)
        for member in Self.members { await store.loadPokemonDetails(speciesID: member.species) }
        for id in [678, 10025, 10314, 10326, 718, 10301, 800, 10157] {
            for animated in [false, true] { _ = await SpriteLoader.image(speciesID: id, animated: animated) }
        }

        let battle = BattleEntryStore(defaults: defaults)
        battle.bind(to: store)
        let uploader = PartyUploader(
            tokenStore: PartyTokenStore(fileURL: scratch.appendingPathComponent("token")), defaults: defaults,
            appVersion: "shot", send: { _ in 200 }, fetch: { _ in (Data("{}".utf8), 404) }, partySource: { [] })
        let nav = PopoverNavigation()
        for member in Self.members {
            let individual = try XCTUnwrap(store.boxIndividual(id: member.id))
            try await capture(BoxDetailView(store: store, individual: individual, navigation: nav, onBack: {})
                .environment(uploader).environment(battle).environment(store),
                              to: directory.appendingPathComponent("box-\(member.id).png"), height: 640)
        }
        let zygardite = try XCTUnwrap(MegaStone.stone(slug: "zygardite"))
        try await capture(ShopView(store: store, nav: nav, initialCategory: .megaStone,
                                   searchQuery: store.l.megaStoneName(zygardite)).environment(store),
                          to: directory.appendingPathComponent("shop-zygardite.png"), height: 420)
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
