import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct LayoutShotProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 6, tree: EvoNode(speciesID: 6, children: []), rarity: .common, names: [6: ["en": "Charizard"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

/// Opt-in captures of the floating party in each layout and of the Settings section, from a synthetic save.
///
///     PTB_FLOATING_LAYOUT_SHOT_DIR=/tmp/shots swift test --filter FloatingPetLayoutShotTests
@MainActor
final class FloatingPetLayoutShotTests: XCTestCase {
    private static let friends = [1, 25, 133, 7, 39]

    private func entry(_ species: Int) -> DexEntry {
        var entry = DexEntry(baseID: species, finalID: species, chainOrder: [species], rarity: .common,
                             caughtAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(species)),
                             isShiny: false, names: [species: ["en": "Mon \(species)"]])
        entry.id = "mon-\(species)"
        return entry
    }

    func testCaptureFloatingLayouts() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_FLOATING_LAYOUT_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_FLOATING_LAYOUT_SHOT_DIR to write the floating layout captures")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("floating-layout-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let suite = TestScratch.suiteName("floating-layout")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        var state = CompanionState()
        state.language = .en
        state.installBaselineSet = true
        var raised = PokemonProfile.generate(seed: 5, instanceID: "raised")
        raised.level = 36
        state.active = MonState(baseID: 6, pathIDs: [6], plannedPathIDs: [6], stageIndex: 0,
                                usedAtStage: 0, rarity: .common, totalForms: 1, profile: raised)
        state.dex = Self.friends.map(entry)
        let file = scratch.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let companion = CompanionStore(provider: LayoutShotProvider(), fileURL: file, rng: SeededRNG(seed: 3),
                                       defaults: defaults)
        for species in Self.friends { XCTAssertTrue(companion.addToParty(entryID: "mon-\(species)")) }
        let usage = UsageStore(providers: [], statusProvider: NoProviderStatus(), autoRefresh: false, defaults: defaults)
        let sprites = SpriteStore(directory: scratch.appendingPathComponent("sprites"))
        let layout = FloatingPetLayoutStore(defaults: defaults)
        let ids = companion.partySubjects.map(\.id)
        let size = CGFloat(usage.floatingPetSize)

        var shots: [(String, FloatingPetLayoutPrefs)] = FloatingPetPreset.allCases.map { ($0.rawValue, .init(preset: $0)) }
        var custom = FloatingPetLayoutPrefs()
        custom.members[ids[2]] = .init(hidden: true)
        custom.members[ids[1]] = .init(size: .large, position: CGPoint(x: -0.9, y: 0.7))
        custom.members[ids[5]] = .init(size: .small)
        shots.append(("custom", custom))

        layout.setPreset(.twoRows)
        layout.setHidden(ids[2], true)
        layout.setSize(ids[1], .large)
        layout.setPosition(ids[1], CGPoint(x: -0.9, y: 0.7))
        let settingsSize = CGSize(width: 440, height: 240)
        let settings = FloatingPetLayoutSection(layout: layout, companion: companion, spriteStore: sprites)
            .frame(width: settingsSize.width, height: settingsSize.height, alignment: .top)
            .background(Color.white)
            .environment(\.colorScheme, .light)
        for member in companion.partySubjects {
            _ = await sprites.data(speciesID: member.spriteSpeciesID, animated: false, shiny: member.isShiny,
                                   form: member.megaSpriteID == nil ? member.form : nil,
                                   female: member.megaSpriteID == nil && member.isFemale)
        }
        try await OffscreenRender.capture(settings, size: settingsSize, appearance: .aqua, scale: 2,
                                          to: directory.appendingPathComponent("settings-floating-layout.png"))

        for (name, prefs) in shots {
            let arrangement = FloatingPetArrangement.make(prefs: prefs, mainID: ids.first,
                                                          friendIDs: ids.dropFirst().map { $0 }, petSize: size,
                                                          leftCount: 2)
            let model = FloatingPetArrangementModel()
            model.arrangement = arrangement
            let crowd = PetCrowd(settle: .seconds(120))
            crowd.configure(order: arrangement.order, motionAllowed: true, active: false)
            let panel = arrangement.bounds(showingBubble: false).size
            let view = FloatingPetView(animated: false, spriteStore: sprites, crowd: crowd, arrangement: model)
                .environment(usage).environment(companion)
                .frame(width: panel.width, height: panel.height)
                .background(Color.white)
                .environment(\.colorScheme, .light)
            try await OffscreenRender.capture(view, size: panel, appearance: .aqua, scale: 3,
                                              to: directory.appendingPathComponent("floating-\(name).png"))
        }
    }
}
