import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct SurfaceShotProvider: PokeProviding, SpeciesIndexProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func speciesIndex() async throws -> SpeciesIndex {
        SpeciesIndex(entries: try [493, 773, 382, 25].map { try SpeciesFacts.indexEntry($0) })
    }
}

/// Opt-in captures for the PR: an Arceus holding a Flame Plate on the Exp. Share picker and the tower team,
/// rentals holding a plate and a memory, and a coworker whose lead holds a Flame Plate.
///
///     PTB_HELD_SURFACE_SCREENSHOT_DIR=/tmp/shots swift test --filter HeldItemSurfaceShotTests
@MainActor
final class HeldItemSurfaceShotTests: XCTestCase {
    func testCaptureExpShareTowerAndCoworkerSprites() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_HELD_SURFACE_SCREENSHOT_DIR"] else {
            throw XCTSkip("Set PTB_HELD_SURFACE_SCREENSHOT_DIR to write the PR screenshots")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("held-surface-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }

        var state = CompanionState()
        state.language = .ko
        state.installBaselineSet = true
        state.dex = [TowerFixtures.entry(493, id: "arceus"), TowerFixtures.entry(773, id: "silvally"),
                     TowerFixtures.entry(25, id: "pikachu")]
        state.heldItems = ["arceus": ItemKind.flamePlate.rawValue, "silvally": ItemKind.fireMemory.rawValue]
        state.expShareHolders = ["arceus", "silvally"]
        state.tower.entry = ["arceus", "silvally", "pikachu"]
        let file = scratch.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let store = CompanionStore(provider: SurfaceShotProvider(), fileURL: file)
        for (species, form) in [(493, "fire"), (773, "fire"), (773, "water")] {
            for animated in [false, true] {
                _ = await SpriteLoader.image(speciesID: species, animated: animated, form: PokemonForm(form))
            }
        }
        for id in [493, 773, 25] {
            for animated in [false, true] { _ = await SpriteLoader.image(speciesID: id, animated: animated) }
        }

        try await capture(ExpShareMovePicker(store: store, targetID: "pikachu", onDone: {}).padding(12),
                          height: 140, to: directory.appendingPathComponent("expshare-picker.png"))
        try await capture(TrainingTargetPicker(store: store, nav: PopoverNavigation(), kind: .mint, initiallyOpen: true)
            .padding(12), height: 160, to: directory.appendingPathComponent("bag-target.png"))

        let suite = "held-surface-\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let entry = BattleEntryStore(defaults: defaults)
        let info = try XCTUnwrap(BattleInfo.decode(Data(#"""
        {"coworkers": [{"id": "c1", "name": "Alex", "pokemon_id": 493, "level": 70, "shiny": false,
                        "held_item": "flame-plate"},
                       {"id": "c2", "name": "Sam", "pokemon_id": 773, "level": 60, "shiny": false,
                        "held_item": "water-memory"}]}
        """#.utf8)))
        let idle = GymService(link: { nil }, badges: { GymBadges() }, ownedTMs: { [] }, applyReward: { _, _, _ in },
                              session: GymSession())
        try await capture(VStack(spacing: 0) { CoworkerGhostSection(store: store, info: info, entry: entry, service: idle) }
            .ptbCard().padding(12), height: 200, to: directory.appendingPathComponent("coworker-ghost.png"))

        let bot = TowerFakeBot()
        let rentals = TowerFixtures.run("rental", streak: 0, best: 4, extra: [
            "offer": TowerTests.rentals([493], item: "flame-plate") + TowerTests.rentals([773], item: "water-memory")])
        bot.replies["/v1/tower/record"] = [
            (TowerFixtures.record(entry: TowerFixtures.run(streak: 0, best: 4), rental: rentals), 200),
            (TowerFixtures.record(entry: TowerFixtures.run(streak: 0, best: 4), rental: rentals), 200)]
        let service = TowerService(link: { GymService.Link(server: "http://bot-host:8790", token: "synthetic") },
                                   exchange: bot.exchange, apply: { run, gain in store.applyTower(run, gain: gain) })
        try await capture(TowerSection(store: store, entry: entry, service: service, onPickSlot: { _ in }).ptbCard()
            .padding(12), height: 420, to: directory.appendingPathComponent("tower-entry.png"),
                          until: { !service.runs.isEmpty })
        service.mode = .rental
        try await capture(TowerSection(store: store, entry: entry, service: service, onPickSlot: { _ in }).ptbCard()
            .padding(12), height: 480, to: directory.appendingPathComponent("tower-rental.png"),
                          until: { !service.runs.isEmpty && store.speciesIndex != nil })
    }

    private func capture<V: View>(_ view: V, height: CGFloat, to file: URL,
                                  until ready: () -> Bool = { true }) async throws {
        let size = NSSize(width: PopoverMetrics.contentWidth, height: height)
        try await OffscreenRender.capture(view.frame(width: size.width, height: size.height, alignment: .top)
            .background(Color.white)
            .environment(\.colorScheme, .light)
            .environment(\.locale, AppLanguage.ko.displayLocale),
            size: size, appearance: .aqua, to: file, until: ready)
    }
}
