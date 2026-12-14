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

/// PR screenshots of Home's party row and the ball picker for a party without skins, in ko/en/ja.
/// Skipped unless asked for:
///
///     PTB_DEFAULT_BALL_SHOT_DIR=/tmp/shots PTB_DEFAULT_BALL_SHOT_PREFIX=after swift test --filter DefaultBallShotTests
@MainActor
final class DefaultBallShotTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        super.tearDown()
    }

    private static let members: [(id: String, species: Int)] = [("g1", 25), ("g2", 133), ("g3", 1), ("g4", 7)]
    private static let balls = ["poke-ball", "master-ball", "quick-ball"]

    private func makeStore(_ language: AppLanguage) throws -> CompanionStore {
        var state = BallSkinTests.partyState(owned: [.master, .quick])
        state.language = language
        state.dex = Self.members.map { member in
            DexEntry(id: member.id, baseID: member.species, finalID: member.species, chainOrder: [member.species],
                     rarity: .common, caughtAt: Date(timeIntervalSince1970: 1_000), isShiny: false, nature: .adamant,
                     profile: PokemonProfile.generate(seed: UInt64(member.species), instanceID: member.id),
                     names: [member.species: ["en": "Mon \(member.species)"]])
        }
        state.party = ["line"] + Self.members.map(\.id) + ["egg-a"]
        state.ballSkins = ["g2": "master"]
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("default-ball-shot-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        paths.append(dir)
        let file = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        return CompanionStore(provider: ShotLineProvider(), fileURL: file, defaults: try XCTUnwrap(UserDefaults(suiteName: "default-ball-shot-\(UUID())")))
    }

    func testWriteThePartyRowAndPickerShots() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_DEFAULT_BALL_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_DEFAULT_BALL_SHOT_DIR to write the PR screenshots")
        }
        let prefix = ProcessInfo.processInfo.environment["PTB_DEFAULT_BALL_SHOT_PREFIX"] ?? "after"
        let directory = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for name in Self.balls { _ = await SpriteLoader.itemImage(name: name) }
        for id in [4] + Self.members.map(\.species) { _ = await SpriteLoader.image(speciesID: id) }

        for language in [AppLanguage.ko, .en, .ja] {
            let store = try makeStore(language)
            let shot = VStack(alignment: .leading, spacing: Spacing.md) {
                PartyBallRow(store: store, crowd: PetCrowd())
                Divider()
                BallSkinChoices(store: store, id: "g1")
            }
            .padding(Spacing.lg)
            .frame(width: PopoverMetrics.contentWidth, alignment: .leading)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, .light)
            try await OffscreenRender.capture(shot, size: CGSize(width: PopoverMetrics.contentWidth, height: 190),
                                              appearance: .aqua, scale: 2,
                                              to: directory.appendingPathComponent("\(prefix)-\(language.rawValue).png")) {
                Self.balls.allSatisfy { SpriteLoader.cachedItemImage(name: $0) != nil }
            }
        }
    }
}
