import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct FriendRowShotProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: EvoNode(speciesID: 4, children: []), rarity: .common, names: [4: ["en": "Charmander"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

/// Opt-in captures of the floating pet's friend row, one image per layout.
///
///     PTB_FRIEND_ROW_SHOT_DIR=/tmp/shots swift test --filter FloatingFriendsLayoutShotTests
@MainActor
final class FloatingFriendsLayoutShotTests: XCTestCase {
    private struct Row {
        let name: String
        let count: Int
        let leftCount: Int
        var order: [Int] { PetRowLayout(friendCount: count, leftCount: leftCount).slotOrder }
    }

    private enum Mode { case calm, bubble, friendHearts
        var suffix: String { self == .calm ? "" : (self == .bubble ? "-bubble" : "-friend-hearts") }
    }
    private static let modes: [Mode] = [.calm, .bubble, .friendHearts]

    private static let rows = [
        Row(name: "one-left", count: 1, leftCount: 1),
        Row(name: "one-right", count: 1, leftCount: 0),
        Row(name: "two-left", count: 2, leftCount: 2),
        Row(name: "two-right", count: 2, leftCount: 0),
        Row(name: "two-flank", count: 2, leftCount: 1),
    ]

    /// Friend pairs picked for their silhouettes: tall, wide, tiny, long.
    private static let pairs: [(name: String, ids: [Int])] = [
        ("mixed", [25, 6]), ("wide", [143, 94]), ("small", [13, 16]), ("long", [130, 149]),
    ]

    private func entry(_ species: Int) -> DexEntry {
        var entry = DexEntry(baseID: species, finalID: species, chainOrder: [species], rarity: .common,
                             caughtAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(species)),
                             isShiny: false, names: [species: ["en": "Mon \(species)"]])
        entry.id = "mon-\(species)"
        return entry
    }

    func testCaptureFriendRows() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_FRIEND_ROW_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_FRIEND_ROW_SHOT_DIR to write the friend row captures")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("friend-row-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let suite = TestScratch.suiteName("friend-row")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        var state = CompanionState()
        state.language = .en
        state.installBaselineSet = true
        var raised = PokemonProfile.generate(seed: 5, instanceID: "raised")
        raised.level = 24
        state.active = MonState(baseID: 4, pathIDs: [4], plannedPathIDs: [4], stageIndex: 0,
                                usedAtStage: 0, rarity: .common, totalForms: 1, profile: raised)
        state.dex = Self.pairs.flatMap(\.ids).map(entry)
        let file = scratch.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let store = CompanionStore(provider: FriendRowShotProvider(), fileURL: file, rng: SeededRNG(seed: 3), defaults: defaults)
        let usage = UsageStore(providers: [], statusProvider: NoProviderStatus(), autoRefresh: false, defaults: defaults)
        let sprites = SpriteStore(directory: scratch.appendingPathComponent("sprites"))
        let size = CGFloat(usage.floatingPetSize)

        for pair in Self.pairs {
            for row in Self.rows {
                for mode in Self.modes where mode == .calm || pair.name == "mixed" {
                    store.friendSubjects.forEach { _ = store.sendToBox($0.entryID) }
                    for id in pair.ids.prefix(row.count) { XCTAssertTrue(store.addToParty(entryID: "mon-\(id)")) }
                    let crowd = PetCrowd(settle: .seconds(120))
                    crowd.configure(order: row.order, motionAllowed: true, active: false)
                    crowd.friendsLeftCount = row.leftCount
                    if mode == .bubble { crowd.touched(slot: 0) }
                    if mode == .friendHearts { crowd.touched(slot: row.count) }
                    let layout = PetRowLayout(friendCount: row.count, leftCount: row.leftCount)
                    let panel = FloatingPetController.panelSize(petSize: size, showingBubble: false, layout: layout)
                    let view = FloatingPetView(animated: false, spriteStore: sprites, crowd: crowd)
                        .environment(usage).environment(store)
                        .frame(width: panel.width, height: panel.height)
                        .background(Color.white)
                        .environment(\.colorScheme, .light)
                    try await OffscreenRender.capture(
                        view, size: panel, appearance: .aqua, scale: 3,
                        to: directory.appendingPathComponent("\(pair.name)-\(row.name)\(mode.suffix).png"))
                }
            }
        }
    }
}
