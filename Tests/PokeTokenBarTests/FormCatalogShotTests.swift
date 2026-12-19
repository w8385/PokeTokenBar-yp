import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct FormCatalogShotProvider: PokeProviding, PokemonDetailProviding {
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

private struct PrimalAbilityNames: PokemonNameProviding {
    func names(for resource: PokemonNameResource) async throws -> [String: String] {
        try XCTUnwrap(["primordial-sea": ["en": "Primordial Sea", "ko": "시작의바다"]][resource.name])
    }
}

/// Opt-in captures for the PR: a synthetic save with a Zen Darmanitan and a Sunshine Cherrim stored in those
/// formes, a Kyogre holding the Blue Orb and an Arceus holding the Flame Plate, all four in the battle lineup.
///
///     PTB_FORM_CATALOG_SCREENSHOT_DIR=/tmp/shots swift test --filter FormCatalogShotTests
@MainActor
final class FormCatalogShotTests: XCTestCase {
    private static let members: [(id: String, species: Int, form: String?, item: String?)] = [
        ("darmanitan", 555, "zen", nil),
        ("cherrim", 421, "sunshine", nil),
        ("kyogre", 382, nil, ItemKind.blueOrb.rawValue),
        ("arceus", 493, nil, ItemKind.flamePlate.rawValue),
    ]

    func testCaptureBoxDexAndBattleTab() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_FORM_CATALOG_SCREENSHOT_DIR"] else {
            throw XCTSkip("Set PTB_FORM_CATALOG_SCREENSHOT_DIR to write the PR screenshots")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suite = TestScratch.suiteName("form-catalog-shot")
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
        let preEvolutions = [555: (554, ["en": "Darumaka", "ko": "달막화"]), 421: (420, ["en": "Cherubi", "ko": "체리버"])]
        for (index, member) in Self.members.enumerated() {
            var profile = PokemonProfile.generate(seed: UInt64(member.species), instanceID: member.id)
            profile.level = 70
            var names = [member.species: try SpeciesFacts.names(member.species)]
            var chain = [member.species]
            if let (baseID, baseNames) = preEvolutions[member.species] {
                names[baseID] = baseNames
                chain.insert(baseID, at: 0)
            }
            var entry = DexEntry(baseID: chain[0], finalID: member.species, chainOrder: chain, rarity: .rare,
                                 caughtAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)),
                                 profile: profile, names: names, form: member.form.map { PokemonForm($0) })
            entry.id = member.id
            state.dex.append(entry)
            state.heldItems[member.id] = member.item
        }
        state.raisedEntryID = "darmanitan"
        let file = scratch.appendingPathComponent("state.json")
        // The stored formes go into the file as an older build wrote them, so loading it runs the migration.
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any]
        var object = try XCTUnwrap(encoded)
        var dex = try XCTUnwrap(object["dex"] as? [[String: Any]])
        for index in dex.indices {
            let id = dex[index]["id"] as? String
            if let form = Self.members.first(where: { $0.id == id })?.form { dex[index]["form"] = form }
        }
        object["dex"] = dex
        try JSONSerialization.data(withJSONObject: object).write(to: file)
        let store = CompanionStore(provider: FormCatalogShotProvider(), fileURL: file)
        for member in Self.members { await store.loadPokemonDetails(speciesID: member.species) }
        _ = await PokemonNameDisplayStore.shared.load(.init(kind: .ability, name: "primordial-sea"),
                                                      provider: PrimalAbilityNames())

        let battle = BattleEntryStore(defaults: defaults)
        battle.bind(to: store)
        for member in Self.members { _ = battle.add(member.id) }
        for id in [555, 10017, 421, 382, 10077, 493] {
            for animated in [false, true] { _ = await SpriteLoader.image(speciesID: id, animated: animated) }
        }
        for (species, form) in [(555, "zen"), (421, "sunshine"), (493, "fire")] {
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

        for id in ["darmanitan", "cherrim"] {
            let individual = try XCTUnwrap(store.boxIndividual(id: id))
            try await capture(BoxDetailView(store: store, individual: individual, navigation: nav, onBack: {})
                .environment(uploader).environment(battle).environment(store),
                              to: directory.appendingPathComponent("box-detail-\(id).png"), height: 560)
        }
        let darmanitan = try XCTUnwrap(store.dexSpecies.first { $0.id == 555 })
        try await capture(PokemonDetailView(store: store, species: darmanitan, onBack: {}),
                          to: directory.appendingPathComponent("dex-darmanitan.png"), height: 420)
        try await capture(BattleView(store: store, navigation: nav, initialPickerQuery: "")
            .environment(uploader).environment(battle).environment(store),
                          to: directory.appendingPathComponent("battle-tab.png"), height: 1_000)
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
