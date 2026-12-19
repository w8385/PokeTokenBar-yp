import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct EntryLabelShotProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: EvoNode(speciesID: 4, children: [
            EvoNode(speciesID: 5, children: [EvoNode(speciesID: 6, children: [])])]),
                rarity: .common, names: [4: ["ko": "파이리"], 5: ["ko": "리자드"], 6: ["ko": "리자몽"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails { try SpeciesFacts.details(speciesID) }
}

/// Opt-in captures for the PR: Box pages of a lineup-only Pokémon (party full) and of one in both teams.
///
///     PTB_ENTRY_LABEL_SHOT_DIR=/tmp/shots swift test --filter EntryLabelShotTests
@MainActor
final class EntryLabelShotTests: XCTestCase {
    private static let mons: [(id: String, species: Int, name: String, level: Int)] = [
        ("pikachu", 25, "Pikachu", 62), ("gengar", 94, "Gengar", 38), ("eevee", 133, "Eevee", 30),
        ("snorlax", 143, "Snorlax", 41), ("lapras", 131, "Lapras", 35),
        ("zard", 6, "Charizard", 50), ("gyarados", 130, "Gyarados", 44), ("dragonite", 149, "Dragonite", 55),
    ]

    func testCaptureBoxDetailTeams() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_ENTRY_LABEL_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_ENTRY_LABEL_SHOT_DIR to write the PR screenshots")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("entry-label-shot-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }

        for language in [AppLanguage.ko, .en, .ja, .de] {
            let suite = TestScratch.suiteName("entry-label-shot")
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            var state = CompanionState()
            state.language = language
            state.installBaselineSet = true
            var raised = PokemonProfile.generate(seed: 5, instanceID: "raised")
            raised.level = 24
            state.active = MonState(baseID: 4, pathIDs: [4, 5], plannedPathIDs: [4, 5, 6], stageIndex: 1,
                                    usedAtStage: 0, rarity: .common, totalForms: 3, profile: raised)
            state.dex = Self.mons.map { mon in
                var profile = PokemonProfile.generate(seed: UInt64(mon.species), instanceID: mon.id)
                profile.level = mon.level
                var entry = DexEntry(baseID: mon.species, finalID: mon.species, chainOrder: [mon.species],
                                     rarity: .common, caughtAt: Date(timeIntervalSince1970: 1_700_000_000),
                                     isShiny: false, profile: profile, names: [mon.species: ["en": mon.name]])
                entry.id = mon.id
                return entry
            }
            state.party = ["raised", "pikachu", "gengar", "eevee", "snorlax", "lapras"]
            let file = scratch.appendingPathComponent("state-\(language.rawValue).json")
            try JSONEncoder().encode(state).write(to: file)
            let store = CompanionStore(provider: EntryLabelShotProvider(), fileURL: file, rng: SeededRNG(seed: 3),
                                       defaults: defaults)
            await store.loadCurrentLine()
            let battle = BattleEntryStore(defaults: defaults)
            ["zard", "gyarados", "dragonite", "pikachu"].forEach { battle.add($0) }
            let uploader = PartyUploader(
                tokenStore: PartyTokenStore(fileURL: scratch.appendingPathComponent("token")), defaults: defaults,
                appVersion: "shot", send: { _ in 200 }, fetch: { _ in (Data(), 404) }, partySource: { [] })
            let sprites = SpriteStore(directory: scratch.appendingPathComponent("sprites"))
            for id in [5] + Self.mons.map(\.species) {
                _ = await SpriteLoader.image(speciesID: id, shiny: false, store: sprites)
            }
            for (name, id) in [("lineup-only-party-full", "zard"), ("both-teams", "pikachu")] {
                let dex = try XCTUnwrap(store.state.dex.first { $0.id == id })
                let individual = store.boxIndividuals.first { $0.id == id }
                    ?? BoxIndividual(id: id, entry: dex, role: .graduated)
                let page = BoxDetailView(store: store, individual: individual, navigation: PopoverNavigation(),
                                         onBack: {})
                    .environment(uploader).environment(battle).environment(store)
                try await capture(page, language: language,
                                  to: directory.appendingPathComponent("\(language.rawValue)-\(name).png"))
            }
        }
    }

    private func capture<V: View>(_ view: V, language: AppLanguage, to file: URL) async throws {
        let size = NSSize(width: PopoverMetrics.contentWidth, height: 420)
        try await OffscreenRender.capture(view.frame(width: size.width, height: size.height, alignment: .top)
            .background(Color.white)
            .environment(\.colorScheme, .light)
            .environment(\.locale, language.displayLocale),
            size: size, appearance: .aqua, scale: 2, to: file)
    }
}

private struct EntryLabelRenderProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

/// Opt-in timing of the Box page's first and second render on a copy of a real save, in a release build.
///
///     PTB_AUDIT_SAVE=<copy> swift test -c release -Xswiftc -enable-testing --filter EntryLabelRenderCostTests
@MainActor
final class EntryLabelRenderCostTests: XCTestCase {
    func testBoxDetailRenderCost() throws {
        guard let path = ProcessInfo.processInfo.environment["PTB_AUDIT_SAVE"] else {
            throw XCTSkip("Set PTB_AUDIT_SAVE to a copy of a save to time the Box page")
        }
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("entry-label-render-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let file = scratch.appendingPathComponent("state.json")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: file)
        let suite = TestScratch.suiteName("entry-label-render")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CompanionStore(provider: EntryLabelRenderProvider(), fileURL: file, defaults: defaults)
        let battle = BattleEntryStore(defaults: defaults)
        let uploader = PartyUploader(
            tokenStore: PartyTokenStore(fileURL: scratch.appendingPathComponent("token")), defaults: defaults,
            appVersion: "render", send: { _ in 200 }, fetch: { _ in (Data(), 404) }, partySource: { [] })
        let all = store.boxIndividuals
        let partyMember = try XCTUnwrap(all.first { $0.id == store.state.party.last })
        let outsider = try XCTUnwrap(all.first { !$0.isFriend && $0.role == .graduated })

        for round in 1...3 {
            let times = try [partyMember, outsider].map { individual in
                try renderTime(BoxDetailView(store: store, individual: individual, navigation: PopoverNavigation(),
                                             onBack: {})
                    .environment(battle).environment(uploader).environment(store))
            }
            print(String(format: "ENTRY-LABEL render round=%d partyMember=%.1fms outsider=%.1fms",
                         round, times[0] * 1000, times[1] * 1000))
        }
    }

    private func renderTime<V: View>(_ view: V) throws -> Double {
        let size = CGSize(width: PopoverMetrics.contentWidth, height: 600)
        let start = CFAbsoluteTimeGetCurrent()
        let host = OffscreenRender.host(view.frame(width: size.width, height: size.height), size: size)
        _ = try OffscreenRender.bitmap(of: host, scale: 1)
        return CFAbsoluteTimeGetCurrent() - start
    }
}
