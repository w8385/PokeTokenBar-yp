import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

/// README images outside the popover tabs `testDrawReadmeImages` draws: Settings' provider switches, both
/// activity views, the form picker, the menu bar growth text, Home's XP badge and the growth source picker.
/// Sample data; each writes `<family>{,-ko,-ja}.png` into `PTB_README_SHOT_DIR`.
extension ReadmeScreenshotTests {
    func testDrawProviderSettingsReadmeImage() async throws {
        let dir = try readmeShotDir()
        let (defaults, cleanDefaults) = try Self.scratchDefaults("readme-providers")
        defer { cleanDefaults() }
        let scratch = try Self.scratchDirectory("readme-providers")
        defer { try? FileManager.default.removeItem(at: scratch) }
        let registry = UsageStore(statusProvider: NoProviderStatus(), autoRefresh: false, defaults: defaults)
            .registeredProviders
        defaults.set(["cursor", "opencode"], forKey: UsageStore.disabledProvidersKey)
        let usage = UsageStore.offline(providers: registry.map { NamedUsageProvider(id: $0.id, displayName: $0.displayName) },
                                       defaults: defaults, pinnedNow: Self.pinnedNow)
        let updater = UpdateChecker(currentVersion: "3.5.0", defaults: defaults, fetchLatest: { nil })
        let uploader = await BoxDexFixture.makeUploader(defaults: defaults, scratch: scratch)
        for (language, suffix) in languages {
            let (store, cleanup) = try BoxDexFixture.makeStore(language: language, defaults: defaults,
                                                               clock: { Self.pinnedNow })
            defer { cleanup() }
            let settings = SettingsView(onClose: {}, onChooseRepresentative: {}, tab: .constant(.usage))
                .environment(usage).environment(store).environment(updater).environment(uploader)
            let host = try await hosted(settings, "screenshot-provider-settings", height: 460)
            let scroll = try XCTUnwrap(Self.subviews(of: host, as: NSScrollView.self).first, "Settings has no scroll view")
            let clip = scroll.contentView
            let switches = Self.subviews(of: clip, as: NSSwitch.self)
                .map { clip.convert($0.bounds, from: $0) }.sorted { $0.minY < $1.minY }
            XCTAssertGreaterThanOrEqual(switches.count, registry.count, "a provider row has no switch")
            let firstProviderRow = switches[switches.count - registry.count]
            clip.scroll(to: NSPoint(x: 0, y: (firstProviderRow.midY - Self.providerRowHeaderOffset).rounded()))
            scroll.reflectScrolledClipView(clip)
            try await OffscreenRender.settle(host)
            try OffscreenRender.writePNG(of: host, to: dir.appendingPathComponent("screenshot-provider-settings\(suffix).png"),
                                         scale: 2)
        }
    }

    func testDrawActivityViewsReadmeImage() async throws {
        let dir = try readmeShotDir()
        let (defaults, cleanDefaults) = try Self.scratchDefaults("readme-activity")
        defer { cleanDefaults() }
        Self.seedSixteenWeeks(in: defaults)
        let usage = try await sampleUsage(defaults: defaults)
        for (language, suffix) in languages {
            let board = VStack(alignment: .leading, spacing: 24) {
                ForEach(ActivityVisualization.allCases, id: \.self) { visualization in
                    ActivityPanel(visualization: visualization,
                                  series: usage.dailyTrendTotals,
                                  heatmapSeries: usage.monthDailyTotals,
                                  providers: usage.trendProviders,
                                  providerOrder: usage.registeredProviderIDs,
                                  history: usage.dailyLedger,
                                  showsCost: usage.showsCost,
                                  window: .constant(usage.dailyTrendWindow),
                                  hasAvailableHistory: usage.hasDailyTrendHistory,
                                  today: LocalUsageReader.todayKey(usage.now()),
                                  l: L(language),
                                  onCycle: {})
                }
            }
            .padding(PopoverMetrics.padding)
            .environment(\.locale, language.displayLocale)
            try await shot(board, "screenshot-activity-views\(suffix)", in: dir, height: nil)
        }
    }

    func testDrawPokemonFormsReadmeImage() async throws {
        let dir = try readmeShotDir()
        let (defaults, cleanDefaults) = try Self.scratchDefaults("readme-forms")
        defer { cleanDefaults() }
        let heat = PokemonForm("heat"), wash = PokemonForm("wash")
        for form in [nil] + PokemonForm.forms(speciesID: 479) {
            _ = await SpriteLoader.image(speciesID: 479, form: form)
            _ = await SpriteLoader.image(speciesID: 479, animated: true, form: form)
        }
        let names = [479: ["en": "Rotom", "ko": "로토무", "ja": "ロトム"]]
        for (language, suffix) in languages {
            let (store, cleanup) = try BoxDexFixture.makeStore(language: language, mutate: { state in
                for (index, form) in [heat, wash].enumerated() {
                    let id = "rotom-\(form.rawValue)"
                    var profile = PokemonProfile.generate(seed: 479 + UInt64(index), instanceID: id)
                    profile.level = 5
                    state.dex.append(DexEntry(
                        id: id, baseID: 479, finalID: 479, chainOrder: [479], rarity: .rare,
                        caughtAt: Self.pinnedNow.addingTimeInterval(-86_400 * Double(index + 1)), profile: profile,
                        names: names, form: form))
                }
                state.representativeSpeciesID = 479
                state.representativeForm = heat
            }, defaults: defaults, provider: ReadmeAbilityProvider(), clock: { Self.pinnedNow })
            defer { cleanup() }
            await store.loadPokemonDetails(speciesID: 479)
            await store.loadFormNames(PokemonForm.nameResources(speciesID: 479))
            let rotom = try XCTUnwrap(store.dexSpecies.first { $0.id == 479 })
            let page = PokemonDetailView(store: store, species: rotom, onBack: {}, flavorProvider: RotomGenus())
                .environment(PopoverNavigation())
                .padding(PopoverMetrics.padding)
            try await shot(page, "screenshot-pokemon-forms\(suffix)", in: dir, height: 548)
        }
    }

    func testDrawMenuGrowthReadmeImage() async throws {
        let dir = try readmeShotDir()
        let (defaults, cleanDefaults) = try Self.scratchDefaults("readme-menu-growth")
        defer { cleanDefaults() }
        let usage = try await sampleUsage(defaults: defaults)
        usage.showTokensInMenu = true
        usage.showGrowthInMenu = true
        for (language, suffix) in languages {
            let (store, cleanup) = try await homeStore(language: language, defaults: defaults, clock: { Self.pinnedNow })
            defer { cleanup() }
            store.applyUsage(store.threshold * 42 / 100)
            let main = store.representativeSubject
            let sprite = await SpriteLoader.image(speciesID: try XCTUnwrap(main.spriteSpeciesID), shiny: main.isShiny,
                                                  form: main.spriteForm, female: main.spriteIsFemale)
            let button = NSStatusBarButton(frame: NSRect(x: 0, y: 0, width: 200, height: NSStatusBar.system.thickness))
            button.image = AppDelegate.menuBarImage(from: try XCTUnwrap(sprite), up: false)
            button.imagePosition = .imageLeft
            let lines = MenuBarContent.lines(store: usage, companion: store)
            let colors = usage.menuLimitColorRuns(now: Self.pinnedNow)
            AppDelegate.applyMenuText(lines, to: button, colors: colors)
            button.frame.size.width = (try XCTUnwrap(button.cell).cellSize.width + 8).rounded(.up)
            AppDelegate.applyMenuText(lines, to: button, colors: colors)
            let bar = NSView(frame: button.frame)
            bar.appearance = NSAppearance(named: .darkAqua)
            bar.wantsLayer = true
            bar.layer?.backgroundColor = NSColor(white: 0.16, alpha: 1).cgColor
            bar.addSubview(button)
            try OffscreenRender.writePNG(of: bar, to: dir.appendingPathComponent("screenshot-menu-growth\(suffix).png"),
                                         scale: 2)
        }
    }

    /// Home after five fast clicks, the "+XP" badge showing their sum. Drawn light, header only.
    func testDrawPetXPReadmeImage() async throws {
        let dir = try readmeShotDir()
        let (defaults, cleanDefaults) = try Self.scratchDefaults("readme-pet-xp")
        defer { cleanDefaults() }
        let usage = UsageStore.offline(providers: [], defaults: defaults, pinnedNow: Self.pinnedNow)
        let scratch = try Self.scratchDirectory("readme-pet-xp")
        defer { try? FileManager.default.removeItem(at: scratch) }
        let sprites = SpriteStore(directory: scratch.appendingPathComponent("sprites"))
        for (language, suffix) in languages {
            let (store, cleanup) = try BoxDexFixture.makeStore(language: language, defaults: defaults,
                                                               clock: { Self.pinnedNow })
            defer { cleanup() }
            store.update(todayTokensByProvider: ["claude_code": 0], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                         limitWarning: false, hasUsageData: true)
            try await waitUntil("Charmeleon's line to load") { store.currentLine != nil }
            await Self.preloadHeaderSprites(of: store, into: sprites)
            var flash = XPFlash()
            for _ in 0..<5 { _ = flash.show(store.growByClick()) }
            XCTAssertEqual(flash.amount, 5 * ClickGrowth.tokensPerClick)
            let header = CompanionHeader(store: store, spriteStore: sprites, xpFlash: flash).padding(12)
                .environment(store).environment(usage)
                .environment(\.locale, language.displayLocale)
            let size = CGSize(width: PopoverMetrics.contentWidth, height: 150)
            let host = OffscreenRender.host(
                header.frame(width: size.width, height: size.height, alignment: .top)
                    .background(Color(nsColor: .windowBackgroundColor)),
                size: size, appearance: .aqua)
            try await OffscreenRender.settle(host)
            try OffscreenRender.writePNG(of: host, to: dir.appendingPathComponent("screenshot-pet-xp\(suffix).png"),
                                         scale: 2)
        }
    }

    /// The growth source picker set to time mode. Drawn light.
    func testDrawGrowthModeReadmeImage() async throws {
        let dir = try readmeShotDir()
        let scratch = try Self.scratchDirectory("readme-growth-mode")
        defer { try? FileManager.default.removeItem(at: scratch) }
        for (language, suffix) in languages {
            var state = CompanionState()
            state.language = language
            state.installBaselineSet = true
            state.growthMode = .time
            let file = scratch.appendingPathComponent("\(language.rawValue).json")
            try JSONEncoder().encode(state).write(to: file)
            let (defaults, cleanDefaults) = try Self.scratchDefaults("readme-growth-mode")
            defer { cleanDefaults() }
            let store = CompanionStore(fileURL: file, defaults: defaults)
            let view = GrowthModeSection(companion: store)
                .padding(PopoverMetrics.padding)
                .frame(width: PopoverMetrics.width, alignment: .topLeading)
                .background(Color(nsColor: .windowBackgroundColor))
                .environment(\.colorScheme, .light)
                .environment(\.locale, language.displayLocale)
            let height = OffscreenRender.controller(view)
                .sizeThatFits(in: CGSize(width: PopoverMetrics.width, height: 1000)).height.rounded(.up)
            try await OffscreenRender.capture(view.frame(height: height, alignment: .top),
                                              size: CGSize(width: PopoverMetrics.width, height: height),
                                              appearance: .aqua, scale: 2,
                                              to: dir.appendingPathComponent("screenshot-growth-mode\(suffix).png"))
        }
    }

    private func readmeShotDir() throws -> URL {
        guard let output = ProcessInfo.processInfo.environment["PTB_README_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_README_SHOT_DIR to draw the README images")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func scratchDefaults(_ prefix: String) throws -> (UserDefaults, cleanup: () -> Void) {
        let suite = TestScratch.suiteName(prefix)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return (defaults, { defaults.removePersistentDomain(forName: suite) })
    }

    private static func scratchDirectory(_ prefix: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(prefix)-\(UUID())")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Sixteen weeks of daily totals before the two weeks `sampleUsage` reports, so the grid has no empty rows.
    private static func seedSixteenWeeks(in defaults: UserDefaults) {
        let formatter = LocalUsageReader.localDayFormatter()
        let pattern = [9, 4, 7, 10, 2, 6, 8, 3, 5]
        let days = (14..<(16 * 7)).map { offset in
            let date = Calendar.current.date(byAdding: .day, value: -offset, to: pinnedNow)!
            let tokens = Calendar.current.isDateInWeekend(date) ? 0 : pattern[offset % pattern.count] * 200_000
            return DailyUsage(date: formatter.string(from: date), inputTokens: 0, outputTokens: 0, cacheCreationTokens: 0,
                              cacheReadTokens: 0, totalTokens: tokens, totalCost: 0, costCoverage: .source)
        }
        var ledger = UsageLedger()
        ledger.merge(days)
        ledger.save(to: defaults)
    }

    /// From a provider switch's centre up past its row and the section title, so the title sits at the top.
    private static let providerRowHeaderOffset: CGFloat = 52

    private static func subviews<T: NSView>(of view: NSView, as type: T.Type) -> [T] {
        view.subviews.flatMap { ($0 as? T).map { [$0] } ?? [] + subviews(of: $0, as: type) }
    }
}

/// A registered provider with no usage: Settings lists it by name.
private struct NamedUsageProvider: UsageProvider {
    let id: String
    let displayName: String
    var reportsCost: Bool { false }
    func fetchDaily() async throws -> DailyUsage? { nil }
    func fetchEnrichment() async -> ProviderEnrichment { ProviderEnrichment() }
}

/// Rotom's category in the three README languages; no Pokédex text, so nothing is quoted from the games.
private struct RotomGenus: SpeciesFlavorProviding {
    func flavor(speciesID: Int) async -> SpeciesFlavor? {
        let genera = [("en", "Plasma Pokémon"), ("ko", "플라스마포켓몬"), ("ja", "プラズマポケモン")]
        return SpeciesFlavor(genera: genera.map { GenusDTO(genus: $0.1, language: NamedRef(name: $0.0, url: nil)) },
                             flavorEntries: [])
    }
}
