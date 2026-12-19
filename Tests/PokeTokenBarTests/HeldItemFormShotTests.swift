import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct HeldFormShotProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: baseSpeciesID, tree: EvoNode(speciesID: baseSpeciesID, children: []), rarity: .legendary,
                names: [baseSpeciesID: try SpeciesFacts.names(baseSpeciesID)])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails {
        try SpeciesFacts.details(speciesID)
    }
}

/// Opt-in captures for the PR: a synthetic save whose lineup holds a Blue Orb, the Rusted Sword, a Flame Plate,
/// a Douse Drive, a Fire Memory and Ultranecrozium Z, plus a Zygarde holding Zygardite.
///
///     PTB_HELD_FORM_SCREENSHOT_DIR=/tmp/shots swift test --filter HeldItemFormShotTests
@MainActor
final class HeldItemFormShotTests: XCTestCase {
    private static let lineup: [(id: String, species: Int, item: String)] = [
        ("kyogre", 382, ItemKind.blueOrb.rawValue),
        ("necrozma", 800, ItemKind.ultranecroziumZ.rawValue),
        ("zacian", 888, ItemKind.rustedSword.rawValue),
        ("arceus", 493, ItemKind.flamePlate.rawValue),
        ("genesect", 649, ItemKind.douseDrive.rawValue),
        ("silvally", 773, ItemKind.fireMemory.rawValue),
    ]

    func testCaptureBattleTabHomeAndBox() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_HELD_FORM_SCREENSHOT_DIR"] else {
            throw XCTSkip("Set PTB_HELD_FORM_SCREENSHOT_DIR to write the PR screenshots")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suite = TestScratch.suiteName("held-form-shot")
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: scratch)
            defaults.removePersistentDomain(forName: suite)
        }

        let zygardite = try XCTUnwrap(MegaStone.stone(slug: "zygardite"))
        var state = CompanionState()
        state.language = .ko
        state.installBaselineSet = true
        state.usedSinceInstall = 9_000_000_000
        let members = Self.lineup + [("zygarde", 718, zygardite.inventoryKey)]
        for (index, member) in members.enumerated() {
            var profile = PokemonProfile.generate(seed: UInt64(member.species), instanceID: member.id)
            profile.level = 70
            var entry = DexEntry(baseID: member.species, finalID: member.species, chainOrder: [member.species],
                                 rarity: .legendary, caughtAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)),
                                 profile: profile, names: [member.species: try SpeciesFacts.names(member.species)])
            entry.id = member.id
            state.dex.append(entry)
            state.heldItems[member.id] = member.item
        }
        state.raisedEntryID = "kyogre"
        let file = scratch.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let store = CompanionStore(provider: HeldFormShotProvider(), fileURL: file)
        for member in members { await store.loadPokemonDetails(speciesID: member.species) }

        let battle = BattleEntryStore(defaults: defaults)
        battle.bind(to: store)
        for member in Self.lineup { _ = battle.add(member.id) }
        for id in [382, 10077, 888, 10188, 493, 649, 773, 800, 10157, 718, 10301] {
            for animated in [false, true] { _ = await SpriteLoader.image(speciesID: id, animated: animated) }
        }
        for (species, form) in [(493, "fire"), (649, "douse"), (773, "fire")] {
            for animated in [false, true] {
                _ = await SpriteLoader.image(speciesID: species, animated: animated, form: PokemonForm(form))
            }
        }
        let uploader = PartyUploader(
            tokenStore: PartyTokenStore(fileURL: scratch.appendingPathComponent("token")), defaults: defaults,
            appVersion: "shot", send: { _ in 200 }, fetch: { _ in (Data("{}".utf8), 404) }, partySource: { [] })
        uploader.saveToken("synthetic-token")
        uploader.serverURL = "http://bot-host:8790"
        let nav = PopoverNavigation()

        try await capture(BattleView(store: store, navigation: nav, initialPickerQuery: "")
            .environment(uploader).environment(battle).environment(store),
                          to: directory.appendingPathComponent("battle-tab.png"), height: 1_250)
        try await capture(CompanionHeader(store: store),
                          to: directory.appendingPathComponent("home.png"), height: 300)
        for id in ["kyogre", "arceus", "genesect", "silvally", "zygarde"] {
            let individual = try XCTUnwrap(store.boxIndividual(id: id))
            try await capture(BoxDetailView(store: store, individual: individual, navigation: nav, onBack: {})
                .environment(uploader).environment(battle).environment(store),
                              to: directory.appendingPathComponent("box-detail-\(id).png"), height: 260)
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
