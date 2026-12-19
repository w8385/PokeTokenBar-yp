import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct GraduationShotProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: EvoNode(speciesID: 4, children: [
            EvoNode(speciesID: 5, children: [EvoNode(speciesID: 6, children: [])])]),
                rarity: .common,
                names: [4: ["en": "Charmander"], 5: ["en": "Charmeleon"], 6: ["en": "Charizard"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

/// Opt-in captures of Home's party row around a graduation, from a synthetic save. Downloads sprites.
///
///     PTB_PARTY_GRAD_SHOT_DIR=/tmp/shots swift test --filter PartyGraduationShotTests
@MainActor
final class PartyGraduationShotTests: XCTestCase {
    private static let friends: [(id: String, species: Int)] = [
        ("pikachu", 25), ("gengar", 94), ("eevee", 133), ("snorlax", 143), ("lapras", 131),
    ]

    func testCaptureHomePartyAroundAGraduation() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_PARTY_GRAD_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_PARTY_GRAD_SHOT_DIR to write the graduation captures")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("party-grad-shot-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let suite = TestScratch.suiteName("party-grad-shot")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        var state = CompanionState()
        state.language = .en
        state.installBaselineSet = true
        var raised = PokemonProfile.generate(seed: 5, instanceID: "raised")
        raised.level = 36
        state.active = MonState(baseID: 4, pathIDs: [4, 5, 6], plannedPathIDs: [4, 5, 6], stageIndex: 2,
                                usedAtStage: 0, rarity: .common, totalForms: 3, profile: raised)
        state.dex = Self.friends.map { friend in
            var entry = DexEntry(baseID: friend.species, finalID: friend.species, chainOrder: [friend.species],
                                 rarity: .common, caughtAt: Date(timeIntervalSince1970: 1_700_000_000),
                                 isShiny: false, names: [friend.species: ["en": "Mon \(friend.species)"]])
            entry.id = friend.id
            return entry
        }
        state.party = ["raised"] + Self.friends.map(\.id)
        let file = scratch.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let store = CompanionStore(provider: GraduationShotProvider(), fileURL: file, rng: SeededRNG(seed: 3),
                                   dittoDisguiseRollingEnabled: false, defaults: defaults)
        await store.loadCurrentLine()
        let sprites = SpriteStore(directory: scratch.appendingPathComponent("sprites"))
        for id in [6] + Self.friends.map(\.species) {
            _ = await SpriteLoader.image(speciesID: id, shiny: false, store: sprites)
            _ = await SpriteLoader.animationFrames(speciesID: id, shiny: false, store: sprites)
        }

        func capture(_ name: String) async throws {
            let home = CompanionHeader(store: store, spriteStore: sprites).padding(12)
                .frame(width: PopoverMetrics.contentWidth).background(Color.white).environment(\.colorScheme, .light)
            try await OffscreenRender.capture(home, size: NSSize(width: PopoverMetrics.contentWidth, height: 190),
                                              appearance: .aqua, scale: 2,
                                              to: directory.appendingPathComponent("\(name).png"))
        }

        try await capture("graduation-0-before")
        store.applyUsage(store.tokensToNext)
        let egg = try XCTUnwrap(store.state.eggID)
        XCTAssertEqual(store.state.party, [egg] + Self.friends.map(\.id))
        store.justGraduated = nil
        store.eventUntil = nil
        try await capture("graduation-2-after")

        store.state.party = [egg, "raised"] + Self.friends.prefix(4).map(\.id)
        store.refreshPartySubjects()
        try await capture("graduation-1-after-previous-rule")
    }
}
