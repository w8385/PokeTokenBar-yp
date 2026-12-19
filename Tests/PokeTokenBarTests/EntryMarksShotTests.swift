import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct EntryMarksShotProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: EvoNode(speciesID: 4, children: [
            EvoNode(speciesID: 5, children: [EvoNode(speciesID: 6, children: [])])]),
                rarity: .common, names: [4: ["ko": "파이리"], 5: ["ko": "리자드"], 6: ["ko": "리자몽"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails { try SpeciesFacts.details(speciesID) }
}

/// Opt-in captures for the PR: the Battle tab lineup rows and the Box grid, with a lineup that is half in the party.
///
///     PTB_ENTRY_MARKS_SHOT_DIR=/tmp/shots swift test --filter EntryMarksShotTests
@MainActor
final class EntryMarksShotTests: XCTestCase {
    private static let mons: [(id: String, species: Int, name: String, level: Int)] = [
        ("pikachu", 25, "Pikachu", 46), ("gengar", 94, "Gengar", 38), ("eevee", 133, "Eevee", 30),
        ("snorlax", 143, "Snorlax", 41), ("lapras", 131, "Lapras", 35),
        ("zard", 6, "Charizard", 50), ("gyarados", 130, "Gyarados", 44), ("dragonite", 149, "Dragonite", 55),
    ]

    func testCaptureLineupRowsAndBoxGrid() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_ENTRY_MARKS_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_ENTRY_MARKS_SHOT_DIR to write the PR screenshots")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("entry-marks-shot-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let sprites = SpriteStore(directory: scratch.appendingPathComponent("sprites"))
        for id in [5] + Self.mons.map(\.species) {
            _ = await SpriteLoader.image(speciesID: id, shiny: false, store: sprites)
        }

        for language in [AppLanguage.ko, .en, .ja, .de] {
            let suite = TestScratch.suiteName("entry-marks-shot")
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
            let store = CompanionStore(provider: EntryMarksShotProvider(), fileURL: file, rng: SeededRNG(seed: 3),
                                       defaults: defaults)
            await store.loadCurrentLine()
            let battle = BattleEntryStore(defaults: defaults)
            ["pikachu", "gyarados", "dragonite"].forEach { battle.add($0) }
            let uploader = PartyUploader(
                tokenStore: PartyTokenStore(fileURL: scratch.appendingPathComponent("token")), defaults: defaults,
                appVersion: "shot", send: { _ in 200 }, fetch: { _ in (Data(), 404) }, partySource: { [] })

            try await capture(VStack(spacing: 0) {
                BattleEntrySection(entry: battle, uploader: uploader, openPicker: { _ in })
                Spacer(minLength: 0)
            }.environment(uploader).environment(battle).environment(store).environment(PopoverNavigation()),
                              language: language, height: 420,
                              to: directory.appendingPathComponent("\(language.rawValue)-battle-lineup.png"))
            try await capture(BoxView(store: store, navigation: PopoverNavigation())
                .environment(battle).environment(uploader).environment(store),
                              language: language, height: 300,
                              to: directory.appendingPathComponent("\(language.rawValue)-box-grid.png"))
            let pikachu = try XCTUnwrap(store.state.dex.first { $0.id == "pikachu" })
            store.toggleRepresentative(of: pikachu)
            try await capture(BoxView(store: store, navigation: PopoverNavigation())
                .environment(battle).environment(uploader).environment(store),
                              language: language, height: 300,
                              to: directory.appendingPathComponent("\(language.rawValue)-box-representative.png"))
        }
    }

    private func capture<V: View>(_ view: V, language: AppLanguage, height: CGFloat, to file: URL) async throws {
        let size = NSSize(width: PopoverMetrics.contentWidth, height: height)
        try await OffscreenRender.capture(view.frame(width: size.width, height: size.height, alignment: .top)
            .background(Color.white)
            .environment(\.colorScheme, .light)
            .environment(\.locale, language.displayLocale),
            size: size, appearance: .aqua, scale: 2, to: file)
    }
}

private struct EntryMarksRenderProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

/// Opt-in timing of the Box tab's first and later renders on a copy of a real save and its lineup slots
/// (the `battleEntrySlots` JSON), in a release build.
///
///     PTB_AUDIT_SAVE=<copy> PTB_AUDIT_SLOTS=<slots.json> \
///         swift test -c release -Xswiftc -enable-testing --filter EntryMarksRenderCostTests
@MainActor
final class EntryMarksRenderCostTests: XCTestCase {
    func testBoxTabRenderCost() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["PTB_AUDIT_SAVE"], let slots = environment["PTB_AUDIT_SLOTS"] else {
            throw XCTSkip("Set PTB_AUDIT_SAVE and PTB_AUDIT_SLOTS to time the Box tab")
        }
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("entry-marks-render-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let file = scratch.appendingPathComponent("state.json")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: file)
        let suite = TestScratch.suiteName("entry-marks-render")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(try Data(contentsOf: URL(fileURLWithPath: slots)), forKey: BattleEntryStore.defaultsKey)
        let store = CompanionStore(provider: EntryMarksRenderProvider(), fileURL: file, defaults: defaults)
        let battle = BattleEntryStore(defaults: defaults)
        XCTAssertFalse(battle.slots.isEmpty)
        let uploader = PartyUploader(
            tokenStore: PartyTokenStore(fileURL: scratch.appendingPathComponent("token")), defaults: defaults,
            appVersion: "render", send: { _ in 200 }, fetch: { _ in (Data(), 404) }, partySource: { [] })
        let size = CGSize(width: PopoverMetrics.contentWidth, height: 600)
        for round in 1...3 {
            let start = CFAbsoluteTimeGetCurrent()
            let host = OffscreenRender.host(BoxView(store: store, navigation: PopoverNavigation())
                .environment(battle).environment(uploader).environment(store)
                .frame(width: size.width, height: size.height), size: size)
            _ = try OffscreenRender.bitmap(of: host, scale: 1)
            print(String(format: "ENTRY-MARKS box render round=%d lineup=%d %.1fms", round, battle.slots.count,
                         (CFAbsoluteTimeGetCurrent() - start) * 1000))
        }
    }
}
