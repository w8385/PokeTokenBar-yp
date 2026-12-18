import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct ScoutShotProvider: PokeProviding, SpeciesIndexProviding {
    static let picks: [SpeciesFact] = [4, 7, 23, 37, 43, 74, 92, 129, 147, 150].map { try! SpeciesFacts.fact($0) }
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { Self.picks.map { BaseSpecies(id: $0.id, captureRate: $0.captureRate) } }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func speciesIndex() async throws -> SpeciesIndex {
        SpeciesIndex(entries: try Self.picks.map { try SpeciesFacts.indexEntry($0.id) })
    }
}

/// Opt-in captures for the PR: a synthetic save, the real views.
///
///     PTB_SCOUT_SCREENSHOT_DIR=/tmp/shots swift test --filter ScoutScreenshotTests
@MainActor
final class ScoutScreenshotTests: XCTestCase {
    private func owned(_ species: Int, ko: String, en: String, rarity: Rarity) -> DexEntry {
        var entry = DexEntry(baseID: species, finalID: species, chainOrder: [species], rarity: rarity,
                             caughtAt: Date(timeIntervalSince1970: 1_700_000_000), isShiny: false,
                             profile: PokemonProfile.generate(seed: UInt64(species), instanceID: "s\(species)"),
                             names: [species: ["ko": ko, "en": en]])
        entry.id = "s\(species)"
        return entry
    }

    func testCaptureShopSectionAndScoutSheet() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_SCOUT_SCREENSHOT_DIR"] else {
            throw XCTSkip("Set PTB_SCOUT_SCREENSHOT_DIR to write the PR screenshots")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("scout-shot-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }

        var state = CompanionState()
        state.language = .ko
        state.installBaselineSet = true
        state.usedSinceInstall = 80_000_000_000
        state.inventory = ["scout.kanto": 1, "scout.national": 2]
        state.scoutDraws = ["kanto": ScoutShotProvider.picks.map(\.id)]
        state.active = MonState(baseID: 10, pathIDs: [10], stageIndex: 0, usedAtStage: 0,
                                rarity: .common, totalForms: 3)
        // Everything but Dratini is already in the dex, so exactly one pick carries the "not owned" badge.
        state.dex = ScoutShotProvider.picks.filter { $0.id != 147 }.map {
            owned($0.id, ko: $0.ko, en: $0.en, rarity: Rarity.from(captureRate: $0.captureRate, isLegendary: $0.isLegendary, isMythical: $0.isMythical))
        }
        let file = scratch.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let defaults = UserDefaults(suiteName: "scout-shot-\(UUID())")!
        let store = CompanionStore(provider: ScoutShotProvider(), fileURL: file, defaults: defaults)
        await store.loadSpeciesIndexIfNeeded()
        let nav = PopoverNavigation()

        try await capture(ScrollView { ShopScoutSection(store: store).reservesScrollerLane() }
            .frame(height: 560), height: 560, to: directory.appendingPathComponent("shop-scout-section.png"))
        try await capture(BagView(store: store, nav: nav), height: 520,
                          to: directory.appendingPathComponent("bag-scout-tickets.png"))
        try await capture(ScoutPickerView(store: store, pool: .region(.kanto), onPicked: {}, onBack: {}),
                          height: 520, to: directory.appendingPathComponent("scout-sheet.png"))
    }

    /// Three Kanto tickets on one screen, and the Shop's egg cards with the stepper past one egg.
    func testCaptureBatchScoutAndEggStepper() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_SCOUT_SCREENSHOT_DIR"] else {
            throw XCTSkip("Set PTB_SCOUT_SCREENSHOT_DIR to write the PR screenshots")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("scout-batch-shot-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let ids = ScoutShotProvider.picks.map(\.id)
        for language in [AppLanguage.ko, .en, .ja] {
            var state = CompanionState()
            state.language = language
            state.installBaselineSet = true
            state.usedSinceInstall = 80_000_000_000
            state.inventory = ["scout.kanto": 3]
            state.scoutDraws = ["kanto": ids]
            state.scoutMoreDraws = ["kanto": [ScoutDraw(ids: ids.reversed()),
                                              ScoutDraw(ids: Array(ids[5...] + ids[..<5]))]]
            state.eggID = "egg-main"
            state.eggUsage = 1
            state.party = ["egg-main"]
            state.dex = ScoutShotProvider.picks.filter { ![147, 150, 92].contains($0.id) }.map {
                owned($0.id, ko: $0.ko, en: $0.en, rarity: Rarity.from(captureRate: $0.captureRate,
                                                                      isLegendary: $0.isLegendary,
                                                                      isMythical: $0.isMythical))
            }
            let file = scratch.appendingPathComponent("state-\(language.rawValue).json")
            try JSONEncoder().encode(state).write(to: file)
            let defaults = try XCTUnwrap(UserDefaults(suiteName: "scout-batch-shot-\(UUID())"))
            let store = CompanionStore(provider: ScoutShotProvider(), fileURL: file, defaults: defaults)
            await store.loadSpeciesIndexIfNeeded()
            try await capture(ScoutBatchView(store: store, pool: .region(.kanto), count: 3, onPicked: {}, onBack: {}),
                              height: 560, language: language,
                              to: directory.appendingPathComponent("scout-batch-\(language.rawValue).png"))
            try await capture(VStack(spacing: 8) {
                EggCard(store: store, nav: PopoverNavigation(), tier: nil, initialCount: 3)
                EggCard(store: store, nav: PopoverNavigation(), tier: .uncommon, initialCount: 2)
                Spacer(minLength: 0)
            }.padding(8), height: 300, language: language,
                              to: directory.appendingPathComponent("shop-egg-stepper-\(language.rawValue).png"))
        }
    }

    private func capture<V: View>(_ view: V, height: CGFloat, language: AppLanguage = .ko,
                                  to file: URL) async throws {
        let size = NSSize(width: PopoverMetrics.contentWidth, height: height)
        try await OffscreenRender.capture(view.frame(width: size.width, height: size.height)
            .background(Color.white)
            .environment(\.colorScheme, .light)
            .environment(\.locale, language.displayLocale),
            size: size, appearance: .aqua, to: file)
    }
}
