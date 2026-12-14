import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct ShotLineProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: EvoNode(speciesID: 4, children: []), rarity: .common, names: [4: ["en": "Charmander"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

/// PR screenshots of the ball picker, the Shop's ball cards and a Bag ball card, in ko/en/ja.
/// The save owns a Great, Master and Quick Ball, Eevee wears the Master Ball, then Bulbasaur is put in the Quick Ball.
/// Skipped unless asked for:
///
///     PTB_BALL_CONSUMABLE_SHOT_DIR=/tmp/shots PTB_BALL_CONSUMABLE_SHOT_PREFIX=after swift test --filter BallConsumableShotTests
@MainActor
final class BallConsumableShotTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        super.tearDown()
    }

    private static let members: [(id: String, species: Int)] = [("g1", 25), ("g2", 133), ("g3", 1)]
    private static let balls = ["poke-ball", "great-ball", "master-ball", "quick-ball"]

    private func makeStore(_ language: AppLanguage) throws -> CompanionStore {
        var state = BallSkinTests.partyState(owned: [.great, .master, .quick])
        state.language = language
        state.dex = Self.members.map { member in
            DexEntry(id: member.id, baseID: member.species, finalID: member.species, chainOrder: [member.species],
                     rarity: .common, caughtAt: Date(timeIntervalSince1970: 1_000), isShiny: false, nature: .adamant,
                     profile: PokemonProfile.generate(seed: UInt64(member.species), instanceID: member.id),
                     names: [member.species: ["en": "Mon \(member.species)"]])
        }
        state.party = ["line"] + Self.members.map(\.id) + ["egg-a"]
        state.ballSkins = ["g2": "master"]
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ball-consumable-shot-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        paths.append(dir)
        let file = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let store = CompanionStore(provider: ShotLineProvider(), fileURL: file,
                                   defaults: try XCTUnwrap(UserDefaults(suiteName: "ball-consumable-shot-\(UUID())")))
        store.setBallSkin(.quick, for: "g3")
        return store
    }

    func testWriteThePickerAndShopCardShots() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_BALL_CONSUMABLE_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_BALL_CONSUMABLE_SHOT_DIR to write the PR screenshots")
        }
        let prefix = ProcessInfo.processInfo.environment["PTB_BALL_CONSUMABLE_SHOT_PREFIX"] ?? "after"
        let directory = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for name in Self.balls { _ = await SpriteLoader.itemImage(name: name) }

        for language in [AppLanguage.ko, .en, .ja] {
            let store = try makeStore(language)
            let shot = VStack(alignment: .leading, spacing: Spacing.md) {
                BallSkinChoices(store: store, id: "g1")
                Divider()
                BallShopCard(store: store, ball: .great)
                BallShopCard(store: store, ball: .quick)
                BallBagCard(store: store, ball: .great)
            }
            .padding(Spacing.lg)
            .frame(width: PopoverMetrics.contentWidth, alignment: .leading)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, .light)
            try await OffscreenRender.capture(shot, size: CGSize(width: PopoverMetrics.contentWidth, height: 520),
                                              appearance: .aqua, scale: 2,
                                              to: directory.appendingPathComponent("\(prefix)-\(language.rawValue).png")) {
                Self.balls.allSatisfy { SpriteLoader.cachedItemImage(name: $0) != nil }
            }
        }
    }
}
