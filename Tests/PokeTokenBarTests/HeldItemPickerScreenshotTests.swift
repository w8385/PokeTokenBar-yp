import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct HeldItemShotProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails {
        try SpeciesFacts.details(speciesID)
    }
}

/// Opt-in captures for the PR: a synthetic save, the real picker with the held-item filter off and on.
///
///     PTB_HELD_ITEM_PICKER_SHOT_DIR=/tmp/shots swift test --filter HeldItemPickerScreenshotTests
@MainActor
final class HeldItemPickerScreenshotTests: XCTestCase {
    private func entry(_ species: Int, id: String, names: [String: String], level: Int) -> DexEntry {
        var profile = PokemonProfile.generate(seed: UInt64(species), instanceID: id)
        profile.level = level
        var entry = DexEntry(baseID: species, finalID: species, chainOrder: [species], rarity: .common,
                             caughtAt: Date(timeIntervalSince1970: 1_700_000_000), isShiny: false, profile: profile,
                             names: [species: names])
        entry.id = id
        return entry
    }

    func testCapturePickerWithTheHeldItemFilterOffAndOn() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_HELD_ITEM_PICKER_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_HELD_ITEM_PICKER_SHOT_DIR to write the PR screenshots")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("held-item-shot-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }

        let roster: [(Int, String, [String: String])] = [
            (25, "pikachu", ["ko": "피카츄", "en": "Pikachu", "ja": "ピカチュウ"]),
            (6, "charizard", ["ko": "리자몽", "en": "Charizard", "ja": "リザードン"]),
            (133, "eevee", ["ko": "이브이", "en": "Eevee", "ja": "イーブイ"]),
            (143, "snorlax", ["ko": "잠만보", "en": "Snorlax", "ja": "カビゴン"]),
            (94, "gengar", ["ko": "팬텀", "en": "Gengar", "ja": "ゲンガー"]),
            (131, "lapras", ["ko": "라프라스", "en": "Lapras", "ja": "ラプラス"]),
            (448, "lucario", ["ko": "루카리오", "en": "Lucario", "ja": "ルカリオ"]),
            (149, "dragonite", ["ko": "망나뇽", "en": "Dragonite", "ja": "カイリュー"])]
        for language in [AppLanguage.ko, .en, .ja] {
            var state = CompanionState()
            state.language = language
            state.installBaselineSet = true
            state.dex = roster.enumerated().map { entry($0.element.0, id: $0.element.1, names: $0.element.2,
                                                        level: 70 - $0.offset * 4) }
            state.heldItems = ["pikachu": ItemKind.blackSludge.rawValue, "snorlax": ItemKind.blackSludge.rawValue,
                               "lucario": ItemKind.blackSludge.rawValue]
            let file = scratch.appendingPathComponent("state-\(language.rawValue).json")
            try JSONEncoder().encode(state).write(to: file)
            let store = CompanionStore(provider: HeldItemShotProvider(), fileURL: file)
            for filtered in [false, true] {
                try await capture(BattleFighterPicker(store: store, current: nil, allowsAuto: false,
                                                      initialHasItemOnly: filtered,
                                                      onPick: { _ in }, onBack: {}).environment(store),
                                  language: language,
                                  to: directory.appendingPathComponent("picker-\(language.rawValue)-\(filtered ? "on" : "off").png"))
            }
        }
    }

    private func capture<V: View>(_ view: V, language: AppLanguage, to file: URL) async throws {
        let size = NSSize(width: PopoverMetrics.contentWidth, height: 360)
        try await OffscreenRender.capture(view.frame(width: size.width, height: size.height)
            .background(Color.white)
            .environment(\.colorScheme, .light)
            .environment(\.locale, language.displayLocale),
            size: size, appearance: .aqua, to: file)
    }
}
