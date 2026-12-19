import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct PartyShotProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: EvoNode(speciesID: 4, children: [
            EvoNode(speciesID: 5, children: [EvoNode(speciesID: 6, children: [])])]),
                rarity: .common,
                names: [4: ["en": "Charmander"], 5: ["en": "Charmeleon"], 6: ["en": "Charizard"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

/// Opt-in captures of the party on Home and on the floating pet, from a synthetic save. Downloads sprites.
///
///     PTB_PARTY_SHOT_DIR=/tmp/shots swift test --filter PartySlotsScreenshotTests
@MainActor
final class PartySlotsScreenshotTests: XCTestCase {
    private static let friends: [(id: String, species: Int)] = [
        ("pikachu", 25), ("gengar", 94), ("eevee", 133), ("snorlax", 143),
    ]

    func testCaptureParty() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_PARTY_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_PARTY_SHOT_DIR to write the party captures")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("party-shot-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let suite = TestScratch.suiteName("party-shot")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        var state = CompanionState()
        state.language = .en
        state.installBaselineSet = true
        var raised = PokemonProfile.generate(seed: 5, instanceID: "raised")
        raised.level = 24
        state.active = MonState(baseID: 4, pathIDs: [4, 5], plannedPathIDs: [4, 5, 6], stageIndex: 1,
                                usedAtStage: 0, rarity: .common, totalForms: 3, profile: raised)
        state.dex = Self.friends.map { friend in
            var entry = DexEntry(baseID: friend.species, finalID: friend.species, chainOrder: [friend.species],
                                 rarity: .common, caughtAt: Date(timeIntervalSince1970: 1_700_000_000),
                                 isShiny: false, names: [friend.species: ["en": "Mon \(friend.species)"]])
            entry.id = friend.id
            return entry
        }
        state.party = ["raised", "pikachu", "gengar"]
        let file = scratch.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let store = CompanionStore(provider: PartyShotProvider(), fileURL: file, rng: SeededRNG(seed: 3),
                                   defaults: defaults)
        await store.loadCurrentLine()
        let usage = UsageStore(providers: [], statusProvider: NoProviderStatus(), autoRefresh: false, defaults: defaults)
        let sprites = SpriteStore(directory: scratch.appendingPathComponent("sprites"))
        for id in [5] + Self.friends.map(\.species) {
            _ = await SpriteLoader.image(speciesID: id, shiny: false, store: sprites)
            _ = await SpriteLoader.animationFrames(speciesID: id, shiny: false, store: sprites)
        }

        let home = CompanionHeader(store: store, spriteStore: sprites).padding(12)
            .frame(width: PopoverMetrics.contentWidth).background(Color.white).environment(\.colorScheme, .light)
        try await OffscreenRender.capture(home, size: NSSize(width: PopoverMetrics.contentWidth, height: 190),
                                          appearance: .aqua, scale: 2,
                                          to: directory.appendingPathComponent("home-after.png"))

        let petSize = CGFloat(usage.floatingPetSize)
        let parties: [(name: String, party: [String])] = [
            ("floating-3", ["raised", "pikachu", "gengar"]),
            ("floating-6", ["raised", "pikachu", "gengar", "waiting-egg", "eevee", "snorlax"]),
        ]
        for shot in parties {
            store.state.storedEggs = shot.party.contains("waiting-egg") ? ["waiting-egg": StoredEgg(usage: 2_000)] : [:]
            store.state.party = shot.party
            store.save()
            let friends = store.friendSubjects.count
            let left = PetRowLayout.leftCount(friendCount: friends, leftRoom: friends, rightRoom: friends)
            let crowd = PetCrowd(settle: .seconds(120))
            crowd.friendsLeftCount = left
            crowd.configure(order: PetRowLayout(friendCount: friends, leftCount: left).slotOrder,
                            motionAllowed: true, active: false)
            let layout = PetRowLayout(friendCount: friends, leftCount: left)
            let panel = FloatingPetController.panelSize(petSize: petSize, showingBubble: false, layout: layout)
            let view = FloatingPetView(animated: false, spriteStore: sprites, crowd: crowd)
                .environment(usage).environment(store)
                .frame(width: panel.width, height: panel.height)
                .background(Color.white)
                .environment(\.colorScheme, .light)
            try await OffscreenRender.capture(view, size: panel, appearance: .aqua, scale: 3,
                                              to: directory.appendingPathComponent("\(shot.name).png"))
        }
    }
}
