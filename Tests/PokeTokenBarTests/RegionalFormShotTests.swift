import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct RegionalShotProvider: PokeProviding, PokemonDetailProviding {
    var tree: EvoNode?
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        let tree = tree ?? EvoNode(speciesID: baseSpeciesID, children: [])
        return EvoLine(baseID: tree.speciesID, tree: tree, rarity: .rare, names: [:])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails { try SpeciesFacts.details(speciesID) }
}

/// Opt-in captures for the PR, from a synthetic save: four regional formes in the Box and the battle lineup, and the
/// Home line of a Kantonian and a Galarian Farfetch'd and Meowth.
///
///     PTB_REGIONAL_SCREENSHOT_DIR=/tmp/shots swift test --filter RegionalFormShotTests
@MainActor
final class RegionalFormShotTests: XCTestCase {
    private static let members: [(id: String, chain: [Int], form: String)] = [
        ("raichu", [172, 25, 26], "alola"),
        ("ninetales", [37, 38], "alola"),
        ("zoroark", [570, 571], "hisui"),
        ("tauros", [128], "paldea-blaze-breed"),
    ]

    private var output: URL {
        get throws {
            guard let path = ProcessInfo.processInfo.environment["PTB_REGIONAL_SCREENSHOT_DIR"] else {
                throw XCTSkip("Set PTB_REGIONAL_SCREENSHOT_DIR to write the PR screenshots")
            }
            let directory = URL(fileURLWithPath: path)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            return directory
        }
    }

    func testCaptureBoxAndBattleTab() async throws {
        let directory = try output
        let (scratch, defaults) = try scratchSpace()
        var state = CompanionState()
        state.language = .ko
        state.installBaselineSet = true
        state.usedSinceInstall = 9_000_000_000
        for (index, member) in Self.members.enumerated() {
            var profile = PokemonProfile.generate(seed: UInt64(member.chain.last!), instanceID: member.id)
            profile.level = 70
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
        let store = CompanionStore(provider: RegionalShotProvider(), fileURL: file, defaults: defaults)
        for member in Self.members {
            await store.loadPokemonDetails(speciesID: member.chain.last!)
            for animated in [false, true] {
                _ = await SpriteLoader.image(speciesID: member.chain.last!, animated: animated,
                                             form: PokemonForm(member.form))
            }
        }
        let battle = BattleEntryStore(defaults: defaults)
        battle.bind(to: store)
        for member in Self.members { _ = battle.add(member.id) }
        let uploader = PartyUploader(
            tokenStore: PartyTokenStore(fileURL: scratch.appendingPathComponent("token")), defaults: defaults,
            appVersion: "shot", send: { _ in 200 }, fetch: { _ in (Data("{}".utf8), 404) }, partySource: { [] })
        uploader.saveToken("synthetic-token")
        uploader.serverURL = "http://bot-host:8790"
        let nav = PopoverNavigation()

        for member in Self.members {
            let individual = try XCTUnwrap(store.boxIndividual(id: member.id))
            try await capture(BoxDetailView(store: store, individual: individual, navigation: nav, onBack: {})
                .environment(uploader).environment(battle).environment(store),
                              to: directory.appendingPathComponent("box-detail-\(member.id).png"), height: 560)
        }
        try await capture(BattleView(store: store, navigation: nav, initialPickerQuery: "")
            .environment(uploader).environment(battle).environment(store),
                          to: directory.appendingPathComponent("battle-tab.png"), height: 1_000)
    }

    func testCaptureHomeLinesOfKantonianAndGalarianFormes() async throws {
        let directory = try output
        let lines: [(label: String, tree: EvoNode, form: PokemonForm?)] = [
            ("Kantonian Farfetch'd", EvoNode(speciesID: 83, children: [EvoNode(speciesID: 865, children: [])]), nil),
            ("Galarian Farfetch'd", EvoNode(speciesID: 83, children: [EvoNode(speciesID: 865, children: [])]),
             PokemonForm("galar")),
            ("Kantonian Meowth", EvoNode(speciesID: 52, children: [EvoNode(speciesID: 53, children: []),
                                                                   EvoNode(speciesID: 863, children: [])]), nil),
            ("Galarian Meowth", EvoNode(speciesID: 52, children: [EvoNode(speciesID: 53, children: []),
                                                                  EvoNode(speciesID: 863, children: [])]),
             PokemonForm("galar")),
        ]
        var rows: [(String, [EvoLineItem], PokemonForm?)] = []
        for line in lines {
            let (scratch, defaults) = try scratchSpace()
            var state = CompanionState()
            state.installBaselineSet = true
            state.active = MonState(baseID: line.tree.speciesID, pathIDs: [line.tree.speciesID], stageIndex: 0,
                                    usedAtStage: 0, rarity: .common, totalForms: 1, form: line.form)
            let file = scratch.appendingPathComponent("state.json")
            try JSONEncoder().encode(state).write(to: file)
            let store = CompanionStore(provider: RegionalShotProvider(tree: line.tree), fileURL: file,
                                       defaults: defaults)
            await store.loadCurrentLine()
            rows.append((line.label, store.lineNodes, store.currentForm))
            for id in [line.tree.speciesID] + line.tree.children.map(\.speciesID) {
                _ = await SpriteLoader.image(speciesID: id, animated: false, form: line.form)
            }
        }
        let view = VStack(alignment: .leading, spacing: 14) {
            ForEach(rows.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 4) {
                    Text(rows[index].0).font(.caption)
                    EvoLineView(nodes: rows[index].1, mysteryLabel: "?", language: .en, thumb: 30,
                                maxWidth: PopoverMetrics.scrollContentWidth, form: rows[index].2)
                }
            }
        }.padding(16)
        try await capture(view, to: directory.appendingPathComponent("home-lines.png"), height: 300)
    }

    private func scratchSpace() throws -> (URL, UserDefaults) {
        let suite = TestScratch.suiteName("regional-shot")
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock {
            try? FileManager.default.removeItem(at: scratch)
            defaults.removePersistentDomain(forName: suite)
        }
        return (scratch, defaults)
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
