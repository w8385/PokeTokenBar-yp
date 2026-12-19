import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

/// The README and landing images: the production popover drawn dark at 720px from the synthetic `BoxDexFixture`
/// save, in English, Korean and Japanese. Nothing reads the player's save; the bot is a stub.
///
///     PTB_README_SHOT_DIR=assets swift test --filter 'ReadmeScreenshotTests|PetInteractionsBoardTests'
@MainActor
final class ReadmeScreenshotTests: XCTestCase {
    private static let server = "http://bot-host:8790"
    private static let species = [1, 4, 5, 6, 25, 95, 133]
    let languages: [(AppLanguage, String)] = [(.en, ""), (.ko, "-ko"), (.ja, "-ja")]
    /// The app's move names by id, loaded from `StubMoveNames` the way PokéAPI answers them.
    private var moveNames: PokemonNameDisplayStore?
    /// Wednesday 11/18 at 12:14 local time, six minutes into the night. The shots read this, never the wall clock.
    nonisolated static let pinnedNow = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 18, hour: 12,
                                                                      minute: 14))!
    static let lastRefresh = pinnedNow.addingTimeInterval(-60)

    func testHomeShotIgnoresTheWallClock() async throws {
        let suite = TestScratch.suiteName("readme-home-clock")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("readme-home-clock-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        try await preloadSprites()
        let usage = try await sampleUsage(defaults: defaults)
        let updater = UpdateChecker(currentVersion: "3.5.0", defaults: defaults, fetchLatest: { nil })
        let uploader = await BoxDexFixture.makeUploader(defaults: defaults, scratch: scratch)
        let entry = BattleEntryStore(defaults: defaults)
        let clock = ReadmeClock(Self.pinnedNow)
        let (store, cleanup) = try await homeStore(language: .en, defaults: defaults, clock: { clock.now })
        defer { cleanup() }
        func render() async throws -> NSView {
            let nav = PopoverNavigation()
            nav.tab = .home
            return try await hosted(Self.popover(usage: usage, store: store, updater: updater, uploader: uploader,
                                                 entry: entry, nav: nav), "home", height: nil)
        }
        func render(_ name: String) async throws -> Data { try OffscreenRender.png(of: try await render(), scale: 2) }

        _ = try await render("warm-up")
        let held = try await render()
        let first = try OffscreenRender.png(of: held, scale: 2)
        let firstDone = Date()
        try await waitUntil("a wall-clock second to pass") { Date().timeIntervalSince(firstDone) >= 1 }
        XCTAssertEqual(first, try OffscreenRender.png(of: held, scale: 2), "a sprite kept animating on screen")
        let second = try await render("second")
        XCTAssertEqual(first, second, "Home read the wall clock between two renders")

        usage.pinnedNow = Self.pinnedNow.addingTimeInterval(60)
        let updatedLater = try await render("updated-later")
        XCTAssertNotEqual(first, updatedLater, "the Updated age ignores the usage store's clock")
        usage.pinnedNow = Self.pinnedNow
        clock.now = Self.pinnedNow.addingTimeInterval(2 * 60)
        let laterTonight = try await render("later-tonight")
        XCTAssertNotEqual(first, laterTonight, "the day/night dial ignores the companion's clock")
    }

    func testReadmeShotIgnoresTheHostsScreens() async throws {
        let suite = TestScratch.suiteName("readme-home-screens")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("readme-home-screens-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        defer { OffscreenRender.pinWindowlessBackingScale() }
        try await preloadSprites()
        let usage = try await sampleUsage(defaults: defaults)
        let updater = UpdateChecker(currentVersion: "3.5.0", defaults: defaults, fetchLatest: { nil })
        let uploader = await BoxDexFixture.makeUploader(defaults: defaults, scratch: scratch)
        let entry = BattleEntryStore(defaults: defaults)
        let (store, cleanup) = try await homeStore(language: .en, defaults: defaults, clock: { Self.pinnedNow })
        defer { cleanup() }
        func render(onScreensOfScale hostScale: CGFloat) async throws -> Data {
            OffscreenRender.setWindowlessBackingScale(hostScale)
            let nav = PopoverNavigation()
            nav.tab = .home
            let host = try await hosted(Self.popover(usage: usage, store: store, updater: updater, uploader: uploader,
                                                     entry: entry, nav: nav), "home", height: nil)
            let png = try OffscreenRender.png(of: host, scale: 2)
            XCTAssertEqual(OffscreenRender.windowlessBackingScaleInEffect, OffscreenRender.windowlessBackingScale,
                           "OffscreenRender left the backing scale of a \(hostScale)x desktop in place")
            return png
        }

        let externalDisplay = try await render(onScreensOfScale: 1)
        let retina = try await render(onScreensOfScale: 2)
        XCTAssertEqual(externalDisplay, retina, "AppKit controls drew at the host screens' scale")
    }

    func testStoredFriendsShotPreloadsEverySprite() async throws {
        let suite = TestScratch.suiteName("readme-stored-friends")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("readme-stored-friends-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let usage = try await sampleUsage(defaults: defaults)
        let (store, cleanup) = try await homeStore(language: .en, defaults: defaults, clock: { Self.pinnedNow })
        defer { cleanup() }
        _ = try await hosted(try await storedFriends(store: store, language: .en, usage: usage, defaults: defaults,
                                                     sprites: scratch), "stored-friends", height: nil)
    }

    /// The en/ko/ja store every popover shot draws, with the raised Pokémon's line loaded.
    func homeStore(language: AppLanguage, defaults: UserDefaults,
                           clock: @escaping () -> Date) async throws -> (CompanionStore, cleanup: () -> Void) {
        let (store, cleanup) = try BoxDexFixture.makeStore(language: language, mutate: Self.sample, defaults: defaults,
                                                           provider: ReadmeAbilityProvider(), clock: clock)
        for id in Self.species { await store.loadPokemonDetails(speciesID: id) }
        store.update(todayTokensByProvider: ["claude_code": 0], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                     limitWarning: false, hasUsageData: true)
        try await waitUntil("the raised Pokémon's line to load") { store.currentLine != nil }
        await Self.preloadHeaderSprites(of: store)
        return (store, cleanup)
    }

    /// Loads the still and the GIF of the raised Pokémon, each walking friend and each species in the evolution
    /// strip, so a shot never draws mid-load.
    static func preloadHeaderSprites(of store: CompanionStore, into sprites: SpriteStore = .shared) async {
        let main = store.representativeSubject
        var shown = store.friendSubjects.map {
            ($0.spriteSpeciesID, $0.isShiny, $0.spriteForm, $0.megaSpriteID == nil && $0.isFemale)
        }
        if let id = main.spriteSpeciesID { shown.append((id, main.isShiny, main.spriteForm, main.spriteIsFemale)) }
        for node in store.lineNodes {
            if case .species(let id) = node.content {
                shown.append((id, store.currentIsShiny, store.currentForm, store.currentIsFemale))
            }
        }
        for (id, shiny, form, female) in shown {
            _ = await SpriteLoader.image(speciesID: id, shiny: shiny, store: sprites, form: form, female: female)
            _ = await SpriteLoader.animationFrames(speciesID: id, shiny: shiny, store: sprites, form: form,
                                                   female: female)
        }
    }

    private static func popover(usage: UsageStore, store: CompanionStore, updater: UpdateChecker,
                                uploader: PartyUploader, entry: BattleEntryStore, nav: PopoverNavigation) -> some View {
        PopoverView(screenHeight: 5000)
            .environment(usage).environment(store).environment(updater).environment(nav)
            .environment(uploader).environment(entry)
    }

    func testDrawReadmeImages() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_README_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_README_SHOT_DIR to draw the README images")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suite = TestScratch.suiteName("readme-shots")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("readme-shots-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let originalArt = GymTrainerArt.directory
        GymTrainerArt.directory = GymRepo.trainerAssets
        GymTrainerArt.clearCache()
        let catalog = try GymCatalog.decode(Data(contentsOf: GymRepo.kantoCatalog))
        GymSession.shared.setCatalog(catalog, for: Self.server)
        defer {
            GymSession.shared.setCatalog(nil, for: Self.server)
            GymTrainerArt.directory = originalArt
            GymTrainerArt.clearCache()
        }
        try await preloadSprites()
        let moveNames = PokemonNameDisplayStore()
        await MoveName.load(ids: StubMoveNames.table.keys, store: moveNames, provider: StubMoveNames())
        self.moveNames = moveNames

        let usage = UsageStore.offline(providers: [], defaults: defaults, pinnedNow: Self.pinnedNow)
        let updater = UpdateChecker(currentVersion: "3.5.0", defaults: defaults, fetchLatest: { nil })
        let uploader = await BoxDexFixture.makeUploader(defaults: defaults, scratch: scratch,
                                                        moves: [6: Self.charizardMoves])
        let eggUploader = await BoxDexFixture.makeUploader(defaults: defaults, scratch: scratch,
                                                           moves: [6: Self.charizardMoves],
                                                           eggMoves: [6: Self.charizardEggMoves])
        let entry = BattleEntryStore(defaults: defaults)
        for id in [BoxDexFixture.pikachuID, BoxDexFixture.charizardID, BoxDexFixture.onixID, BoxDexFixture.eeveeID] {
            _ = entry.add(id)
        }
        var chosen: [Int] = []
        for (index, move) in [14, 337, 53, 225].enumerated() {
            entry.chooseMove(move, at: index, for: BoxDexFixture.charizardID, pokemonID: 6, current: chosen)
            chosen = entry.chosenMoves(for: BoxDexFixture.charizardID, pokemonID: 6)
        }
        let forgetSuite = TestScratch.suiteName("readme-forget")
        let forgetDefaults = try XCTUnwrap(UserDefaults(suiteName: forgetSuite))
        defer { forgetDefaults.removePersistentDomain(forName: forgetSuite) }
        let forgetEntry = BattleEntryStore(defaults: forgetDefaults)
        _ = forgetEntry.add(BoxDexFixture.charizardID)
        var kept: [Int] = []
        for (index, move) in [14, 337, 53, 225].enumerated() {
            forgetEntry.chooseMove(move, at: index, for: BoxDexFixture.charizardID, pokemonID: 6, current: kept)
            kept = forgetEntry.chosenMoves(for: BoxDexFixture.charizardID, pokemonID: 6)
        }
        forgetEntry.forgetMove(at: 3, for: BoxDexFixture.charizardID, pokemonID: 6, current: kept)
        let battleSuite = TestScratch.suiteName("readme-battle")
        let battleDefaults = try XCTUnwrap(UserDefaults(suiteName: battleSuite))
        defer { battleDefaults.removePersistentDomain(forName: battleSuite) }
        let battleEntry = BattleEntryStore(defaults: battleDefaults)
        for id in [BoxDexFixture.pikachuID, Self.kyogreID, BoxDexFixture.charizardID, BoxDexFixture.onixID] {
            _ = battleEntry.add(id)
        }

        let home = try await sampleUsage(defaults: defaults)
        for name in ReadmeAbilityNames.table.keys {
            _ = await PokemonNameDisplayStore.shared.load(.init(kind: .ability, name: name), provider: ReadmeAbilityNames())
        }

        for (language, suffix) in languages {
            let (store, cleanup) = try await homeStore(language: language, defaults: defaults, clock: { Self.pinnedNow })
            defer { cleanup() }

            func popover(_ usage: UsageStore = usage, store: CompanionStore = store, entry: BattleEntryStore = entry,
                         nav: PopoverNavigation = PopoverNavigation(),
                         _ configure: (PopoverNavigation) -> Void) -> some View {
                configure(nav)
                return Self.popover(usage: usage, store: store, updater: updater, uploader: uploader, entry: entry,
                                    nav: nav)
            }
            if language == .en {
                try await shot(popover(home) { $0.tab = .home }, "screenshot-home", in: dir, height: nil)
                XCTAssertTrue(store.addToParty(entryID: StoredFriendScreenshotTests.bulbasaurID))
                try await shot(await floatingFriends(usage: usage, store: store, sprites: scratch), "screenshot-floating-friends",
                               in: dir, height: nil)
                XCTAssertTrue(store.sendToBox(StoredFriendScreenshotTests.bulbasaurID))
            }
            try await shot(try await storedFriends(store: store, language: language, usage: usage, defaults: defaults,
                                                   sprites: scratch),
                           "screenshot-stored-friends\(suffix)", in: dir, height: nil)
            try await shot(try await partyHome(language: language, usage: usage, defaults: defaults, sprites: scratch),
                           "screenshot-party\(suffix)", in: dir, height: nil)
            try await shot(try await ballSkins(language: language, usage: usage, defaults: defaults, sprites: scratch),
                           "screenshot-ball-skins\(suffix)", in: dir, height: nil, width: Self.partyRowShotWidth)
            try await shot(try await defaultBalls(language: language, usage: usage, defaults: defaults, sprites: scratch),
                           "screenshot-default-ball\(suffix)", in: dir, height: nil, width: Self.partyRowShotWidth)
            try await shot(try ballShop(language: language, defaults: defaults),
                           "screenshot-ball-shop\(suffix)", in: dir, height: nil)
            try await shot(try ballConsumable(language: language, defaults: defaults),
                           "screenshot-ball-consumable\(suffix)", in: dir, height: nil)
            try await shot(try await partyGrowth(language: language, defaults: defaults),
                           "screenshot-party-growth\(suffix)", in: dir, height: nil)
            try await shot(try await lineupActions(language: language, defaults: defaults, uploader: uploader),
                           "screenshot-lineup-actions\(suffix)", in: dir, height: nil)
            try await shot(popover { $0.tab = .shop }, "screenshot-shop\(suffix)", in: dir, height: 640)
            try await shot(popover { $0.tab = .bag }, "screenshot-bag\(suffix)", in: dir, height: 420)
            try await shot(heldItems(store: store), "screenshot-held-items\(suffix)", in: dir, height: nil)
            try await shot(shopSearch(store: store, language: language), "screenshot-shop-search\(suffix)", in: dir,
                           height: nil)
            try await shot(try await eggSwap(language: language, defaults: defaults, sprites: scratch),
                           "screenshot-egg-swap\(suffix)", in: dir, height: nil)
            try await shot(try await eggQueue(language: language, usage: usage, defaults: defaults, sprites: scratch),
                           "screenshot-egg-queue\(suffix)", in: dir, height: nil)
            try await shot(setPowerTMs(store: store, language: language), "screenshot-set-power-tms\(suffix)", in: dir,
                           height: 540)
            try await shot(popover { $0.tab = .dex }, "screenshot-collection-pokedex\(suffix)", in: dir, height: 420)
            try await shot(popover { $0.tab = .box }, "screenshot-collection-box\(suffix)", in: dir, height: 420)
            try await shot(popover { $0.openBoxDetail(id: BoxDexFixture.charizardID) },
                           "screenshot-pokemon-profile\(suffix)", in: dir, height: 560)
            try await shot(try naturePicker(store: store), "screenshot-nature-picker\(suffix)", in: dir, height: 1120)
            try await shot(statusMoves(store: store, uploader: uploader, entry: entry),
                           "screenshot-status-moves\(suffix)", in: dir, height: nil)
            try await shot(moveOrder(store: store, uploader: uploader, entry: entry),
                           "screenshot-move-order\(suffix)", in: dir, height: nil)
            try await shot(moveOrder(store: store, uploader: uploader, entry: forgetEntry),
                           "screenshot-forget-moves\(suffix)", in: dir, height: nil)
            try await shot(statusMoves(store: store, uploader: eggUploader, entry: entry),
                           "screenshot-egg-moves\(suffix)", in: dir, height: nil)
            try await shot(try miracleTrade(store: store, uploader: uploader, entry: battleEntry),
                           "screenshot-miracle-trade\(suffix)", in: dir, height: nil)
            let (battleStore, battleCleanup) = try BoxDexFixture.makeStore(
                language: language, mutate: { Self.sample(&$0); Self.addKyogre(&$0) }, defaults: defaults,
                clock: { Self.pinnedNow })
            defer { battleCleanup() }
            for id in Self.species + [382] { await battleStore.loadPokemonDetails(speciesID: id) }
            battleStore.update(todayTokensByProvider: ["claude_code": 0], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                               limitWarning: false, hasUsageData: true)
            try await waitUntil("the battle store's line to load") { battleStore.currentLine != nil }
            try await shot(popover(store: battleStore, entry: battleEntry) { $0.tab = .battle; $0.battleSubTab = .entry },
                           "screenshot-battle\(suffix)", in: dir, height: 482)
            try await shot(BattleFighterPicker(store: battleStore, current: nil, allowsAuto: false, initialHasItemOnly: true,
                                               onPick: { _ in }, onBack: {})
                .environment(battleStore).padding(PopoverMetrics.padding),
                           "screenshot-battle-held-item\(suffix)", in: dir, height: 200)
            let chipsNav = PopoverNavigation(boxFilters: BoxFilterStore(defaults: battleDefaults), defaults: battleDefaults)
            try await shot(popover(store: battleStore, entry: battleEntry, nav: chipsNav) {
                $0.tab = .box
                $0.boxFilters.filter.rarity = .rare
            }, "screenshot-box-chips\(suffix)", in: dir, height: 420)
            try await shot(gyms(store: store, uploader: uploader, entry: entry, catalog: catalog),
                           "screenshot-gyms\(suffix)", in: dir, height: nil)
            try await shot(replay(language: language, catalog: catalog), "screenshot-gym-replay\(suffix)", in: dir,
                           height: nil)
            try await shot(finale(language: language, catalog: catalog), "screenshot-champion-finale\(suffix)", in: dir,
                           height: nil)
            try await shot(hiddenBoss(language: language, catalog: catalog), "screenshot-hidden-boss\(suffix)", in: dir,
                           height: nil)
            try await shot(try await nextEvolution(language: language, scratch: scratch),
                           "screenshot-dex-next-evolution\(suffix)", in: dir, height: 510)
            try await shot(try await moveOn(language: language, scratch: scratch, usage: usage),
                           "screenshot-move-on\(suffix)", in: dir, height: nil)
            try await shot(try await readyToEvolve(language: language, scratch: scratch, usage: usage),
                           "screenshot-ready-to-evolve\(suffix)", in: dir, height: nil)
            try await shot(SettingsView(onClose: {}, onChooseRepresentative: {}, tab: .constant(.general))
                               .environment(usage).environment(store).environment(updater).environment(uploader),
                           "settings\(suffix)", in: dir, height: 460)
        }
    }

    static let partyGrowthUsage = 2_000_000

    /// The Box of a full party before and after one usage increase.
    private func partyGrowth(language: AppLanguage, defaults: UserDefaults) async throws -> some View {
        let before = try await partyStore(language: language, defaults: defaults, usage: 0)
        let after = try await partyStore(language: language, defaults: defaults, usage: Self.partyGrowthUsage)
        for id in after.state.party + [BoxDexFixture.raisedID] {
            XCTAssertGreaterThan(try XCTUnwrap(Self.boxLevel(of: id, in: after)),
                                 try XCTUnwrap(Self.boxLevel(of: id, in: before)), id)
        }
        func box(_ store: CompanionStore) -> some View {
            BoxView(store: store, navigation: PopoverNavigation())
                .frame(height: 284, alignment: .top)
                .padding(12)
                .ptbCard()
                .environment(store)
        }
        return VStack(alignment: .leading, spacing: 18) {
            box(before)
            box(after)
        }
        .padding(PopoverMetrics.padding)
    }

    /// Onix's party actions offering the lineup, over a lineup whose Kyogre, outside the party, offers the party.
    private func lineupActions(language: AppLanguage, defaults: UserDefaults,
                               uploader: PartyUploader) async throws -> some View {
        let (store, cleanup) = try BoxDexFixture.makeStore(language: language, mutate: {
            Self.sample(&$0)
            Self.addKyogre(&$0)
        }, defaults: defaults, provider: ReadmeAbilityProvider(), clock: { Self.pinnedNow })
        addTeardownBlock { @MainActor in cleanup() }
        for id in [BoxDexFixture.pikachuID, BoxDexFixture.onixID, BoxDexFixture.eeveeID] {
            XCTAssertTrue(store.addToParty(entryID: id))
        }
        for id in Self.species + [382] { await store.loadPokemonDetails(speciesID: id) }
        store.update(todayTokensByProvider: ["claude_code": 0], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                     limitWarning: false, hasUsageData: true)
        try await waitUntil("the lineup store's line to load") { store.currentLine != nil }
        let suite = TestScratch.suiteName("readme-lineup-actions")
        let lineupDefaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { @MainActor in lineupDefaults.removePersistentDomain(forName: suite) }
        let lineup = BattleEntryStore(defaults: lineupDefaults)
        for id in [Self.kyogreID, BoxDexFixture.pikachuID] { XCTAssertTrue(lineup.add(id)) }
        XCTAssertNil(lineup.joinRefusal(BoxDexFixture.onixID, in: store))
        XCTAssertFalse(store.state.isInParty(Self.kyogreID))
        let index = try XCTUnwrap(store.state.party.firstIndex(of: BoxDexFixture.onixID))
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: Spacing.md) {
                PartyBallRow(store: store, crowd: PetCrowd())
                PartyMemberActions(store: store, id: BoxDexFixture.onixID, index: index, count: store.state.party.count,
                                   battleEntry: lineup, uploader: uploader) {}
                    .ptbPanel()
            }
            .padding(12)
            .ptbCard()
            VStack(alignment: .leading, spacing: 0) {
                BattleEntrySection(entry: lineup, uploader: uploader, openPicker: { _ in })
            }
            .ptbCard()
        }
        .padding(PopoverMetrics.padding)
        .environment(uploader).environment(lineup).environment(store).environment(PopoverNavigation())
        .environment(\.locale, language.displayLocale)
    }

    private func partyStore(language: AppLanguage, defaults: UserDefaults, usage: Int) async throws -> CompanionStore {
        let (store, cleanup) = try BoxDexFixture.makeStore(language: language, mutate: {
            Self.sample(&$0)
            Self.matchGrowthTokensToLevels(&$0)
        }, defaults: defaults, provider: ReadmeAbilityProvider(), clock: { Self.pinnedNow })
        addTeardownBlock { @MainActor in cleanup() }
        for id in [BoxDexFixture.pikachuID, BoxDexFixture.onixID, BoxDexFixture.eeveeID,
                   StoredFriendScreenshotTests.bulbasaurID] {
            XCTAssertTrue(store.addToParty(entryID: id))
        }
        for id in Self.species { await store.loadPokemonDetails(speciesID: id) }
        for tokens in [0, usage] {
            store.update(todayTokensByProvider: ["claude_code": tokens], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                         limitWarning: false, hasUsageData: true)
        }
        try await waitUntil("the party store's line to load") { store.currentLine != nil }
        return store
    }

    /// The fixtures set a level and no growth tokens, which no played save has.
    private static func matchGrowthTokensToLevels(_ state: inout CompanionState) {
        for index in state.dex.indices {
            guard let level = state.dex[index].profile?.level else { continue }
            let total = Double(PokemonBalance.graduationTotal(state.dex[index].rarity))
            state.dex[index].profile?.growthTokens = Int((Double(level - 5) / 95 * total).rounded(.up))
        }
        for id in state.storedLines.keys where state.storedLines[id]?.mon.usedAtStage == 0 {
            state.storedLines[id]?.mon.profile?.level = 5
        }
    }

    private static func boxLevel(of id: String, in store: CompanionStore) -> Int? {
        store.boxIndividuals.first { $0.id == id }?.level
    }

    /// Home under a raised Munchlax whose full XP waits for pets: what it needs, the countdown and Keep waiting.
    private func moveOn(language: AppLanguage, scratch: URL, usage: UsageStore) async throws -> some View {
        var state = CompanionState()
        state.language = language
        state.installBaselineSet = true
        var mon = MonState(baseID: 446, pathIDs: [446], plannedPathIDs: [446, 143], stageIndex: 0, usedAtStage: 0,
                           rarity: .rare, totalForms: 2,
                           profile: PokemonProfile.generate(seed: 8, instanceID: "readme-munchlax"))
        mon.usedAtStage = mon.phaseThreshold
        mon.evolution.pets = 12
        state.active = mon
        let file = scratch.appendingPathComponent("move-on-\(language.rawValue).json")
        try JSONEncoder().encode(state).write(to: file)
        let suite = TestScratch.suiteName("readme-move-on")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let clock = ReadmeClock()
        let store = CompanionStore(provider: MoveOnLineProvider(), clock: { clock.now }, fileURL: file,
                                   rng: SeededRNG(seed: 1), dittoDisguiseRollingEnabled: false, defaults: defaults)
        store.update(todayTokensByProvider: ["claude_code": 0], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                     limitWarning: false, hasUsageData: true)
        try await waitUntil("the raised Munchlax's line to load") { store.currentLine != nil }
        store.checkEvolutionGate()
        clock.now.addTimeInterval(10 * 60)
        XCTAssertEqual(store.moveOnStatus?.minutes, 20)
        let sprites = SpriteStore(directory: scratch.appendingPathComponent("move-on-sprites"))
        for id in [446, 143] {
            for shiny in [false, true] {
                for female in [false, true] {
                    _ = await SpriteLoader.image(speciesID: id, shiny: shiny, store: sprites, female: female)
                    _ = await SpriteLoader.animationFrames(speciesID: id, shiny: shiny, store: sprites, female: female)
                }
            }
        }
        return card(store.l.home) {
            CompanionHeader(store: store, spriteStore: sprites).padding(12)
        }
        .environment(store).environment(usage)
        .padding(PopoverMetrics.padding)
        .environment(\.locale, language.displayLocale)
    }

    /// Home and the Box card while automatic evolution is off and Charmander's step is open.
    private func readyToEvolve(language: AppLanguage, scratch: URL, usage: UsageStore) async throws -> some View {
        let id = "readme-charmander"
        var state = CompanionState()
        state.language = language
        state.installBaselineSet = true
        state.autoEvolve = false
        var mon = MonState(baseID: 4, pathIDs: [4], plannedPathIDs: [4, 5, 6], stageIndex: 0, usedAtStage: 0,
                           rarity: .common, totalForms: 3, profile: PokemonProfile.generate(seed: 8, instanceID: id))
        mon.usedAtStage = mon.phaseThreshold + 400_000
        state.active = mon
        let file = scratch.appendingPathComponent("ready-to-evolve-\(language.rawValue).json")
        try JSONEncoder().encode(state).write(to: file)
        let suite = TestScratch.suiteName("readme-ready-to-evolve")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let store = CompanionStore(provider: ReadyLineProvider(), clock: { Self.pinnedNow }, fileURL: file,
                                   rng: SeededRNG(seed: 1), dittoDisguiseRollingEnabled: false, defaults: defaults)
        store.update(todayTokensByProvider: ["claude_code": 0], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                     limitWarning: false, hasUsageData: true)
        try await waitUntil("the raised Charmander's line to load") { store.currentLine != nil }
        store.checkEvolutionGate()
        XCTAssertEqual(store.raisedWaitingToEvolveID, id)
        let sprites = SpriteStore(directory: scratch.appendingPathComponent("ready-to-evolve-sprites"))
        for species in [4, 5, 6] {
            for shiny in [false, true] {
                for female in [false, true] {
                    _ = await SpriteLoader.image(speciesID: species, shiny: shiny, store: sprites, female: female)
                    _ = await SpriteLoader.animationFrames(speciesID: species, shiny: shiny, store: sprites,
                                                           female: female)
                }
            }
        }
        return VStack(spacing: 12) {
            card(store.l.home) {
                CompanionHeader(store: store, spriteStore: sprites).padding(12)
            }
            ReadyToEvolveCard(store: store, id: id)
        }
        .environment(store).environment(usage)
        .padding(PopoverMetrics.padding)
        .environment(\.locale, language.displayLocale)
    }

    /// Uncaught Snorlax's page, the one Home's next node opens, while a raised Munchlax has 3 of its 30 pets.
    private func nextEvolution(language: AppLanguage, scratch: URL) async throws -> some View {
        var state = CompanionState()
        state.language = language
        state.installBaselineSet = true
        let file = scratch.appendingPathComponent("next-evolution-\(language.rawValue).json")
        try JSONEncoder().encode(state).write(to: file)
        let suite = TestScratch.suiteName("readme-next-evolution")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let clock = ReadmeClock()
        let store = CompanionStore(provider: MunchlaxLineProvider(), clock: { clock.now }, fileURL: file,
                                   rng: SeededRNG(seed: 1), dittoDisguiseRollingEnabled: false, defaults: defaults)
        await store.loadSpeciesIndexIfNeeded()
        await store.hatch(baseID: 446)
        for _ in 0..<3 { clock.now.addTimeInterval(1); store.recordPet() }
        await store.loadPokemonDetails(speciesID: 143)
        let snorlax = try XCTUnwrap(store.unownedDexSpecies.first { $0.id == 143 })
        return UnownedSpeciesDetailView(store: store, species: snorlax, onOpen: { _ in }, onBack: {},
                                        flavorProvider: NoReadmeFlavor())
            .padding(PopoverMetrics.padding)
            .environment(\.locale, language.displayLocale)
    }

    private static func sample(_ state: inout CompanionState) {
        state.inventory[ItemKind.rareCandy.rawValue] = 3
        state.inventory[ItemKind.mint.rawValue] = 2
        state.inventory["shiny-egg:150"] = 1
        state.inventory[ItemKind.punchingGlove.rawValue] = 1
        for kind in [ItemKind.abilityCapsule, .abilityPatch, .bottleCap, .goldBottleCap] {
            state.inventory[kind.rawValue] = 1
        }
        if let onix = state.dex.firstIndex(where: { $0.id == BoxDexFixture.onixID }) {
            state.dex[onix].nature = .lonely
        }
        state.party = [BoxDexFixture.charizardID]
        StoredFriendScreenshotTests.addBulbasaur(&state)
        for ball in Self.ownedBalls { state.inventory[ball.inventoryKey] = 1 }
        state.ballSkins = [BoxDexFixture.charizardID: BallSkin.master.rawValue,
                           BoxDexFixture.pikachuID: BallSkin.quick.rawValue,
                           BoxDexFixture.eeveeID: BallSkin.love.rawValue,
                           StoredFriendScreenshotTests.bulbasaurID: BallSkin.dusk.rawValue]
        state.gymBadges.update("kanto") { $0.gyms = [1, 2, 3] }
    }

    private static let ownedBalls: [BallSkin] = [.poke, .great, .master, .dusk, .quick, .love]

    private static let kyogreID = "kyogre"

    /// A Kyogre holding the Blue Orb, picked ahead of the Mega Charizard in the battle shot.
    private static func addKyogre(_ state: inout CompanionState) {
        var profile = PokemonProfile.generate(seed: 382, instanceID: kyogreID)
        profile.level = 55
        state.dex.append(DexEntry(id: kyogreID, baseID: 382, finalID: 382, chainOrder: [382], rarity: .legendary,
                                  caughtAt: Date(timeIntervalSince1970: 1_700_000_500), isShiny: false,
                                  profile: profile, names: [382: ["ko": "가이오가", "en": "Kyogre"]]))
        state.heldItems[kyogreID] = ItemKind.blueOrb.rawValue
    }

    /// Two weeks of Claude Code and Codex use, ending with a busy today.
    func sampleUsage(defaults: UserDefaults) async throws -> UsageStore {
        let formatter = LocalUsageReader.localDayFormatter()
        let now = Self.pinnedNow
        let calendar = Calendar.current
        func day(_ offset: Int, _ tokens: Int) -> DailyUsage {
            let date = calendar.date(byAdding: .day, value: -offset, to: now)!
            return DailyUsage(date: formatter.string(from: date), inputTokens: tokens / 3, outputTokens: tokens / 6,
                              cacheCreationTokens: tokens / 4, cacheReadTokens: tokens - tokens / 3 - tokens / 6 - tokens / 4,
                              totalTokens: tokens, totalCost: Double(tokens) / 1_000_000 * 2.4)
        }
        func provider(_ id: String, _ name: String, pattern: [Int]) -> SampleUsageProvider {
            let days = pattern.enumerated().map { day(pattern.count - 1 - $0.offset, $0.element * 100_000) }
            let week = days.suffix(7).reduce(0) { $0 + $1.totalTokens }
            let month = days.reduce(0) { $0 + $1.totalTokens }
            return SampleUsageProvider(id: id, displayName: name, today: days.last!, enrichment: ProviderEnrichment(
                weekTotal: PeriodUsage(period: formatter.string(from: LocalUsageReader.startOfWeek(now)),
                                       totalTokens: week, totalCost: Double(week) / 1_000_000 * 2.4),
                monthTotal: PeriodUsage(period: LocalUsageReader.monthKey(now), totalTokens: month,
                                        totalCost: Double(month) / 1_000_000 * 2.4),
                monthDaily: days, recentDaily: days, periodsOK: true))
        }
        let usage = UsageStore.offline(
            providers: [provider("claude_code", "Claude Code", pattern: [4, 0, 6, 9, 3, 5, 7, 0, 2, 6, 8, 5, 10, 7]),
                        provider("codex", "Codex", pattern: [2, 0, 1, 3, 2, 0, 4, 0, 1, 2, 3, 2, 3, 4])],
            defaults: defaults, pinnedNow: Self.lastRefresh)
        RefreshRequests.arm()
        await usage.refresh(scheduleEmptyRetry: false)
        XCTAssertEqual(RefreshRequests.disarm(), [], "Home's refresh reached the network; the shot would follow it")
        usage.pinnedNow = Self.pinnedNow
        return usage
    }

    /// The floating pet with both friends beside it, the second one wearing the hearts a stroke pops.
    private func floatingFriends(usage: UsageStore, store: CompanionStore, sprites: URL) async -> some View {
        let spriteStore = SpriteStore(directory: sprites.appendingPathComponent("sprites"))
        let main = store.representativeSubject
        if let id = main.spriteSpeciesID {
            _ = await spriteStore.data(speciesID: id, animated: false, shiny: main.isShiny, form: main.form,
                                       female: main.megaSpriteID == nil && main.isFemale)
        }
        for friend in store.friendSubjects {
            _ = await spriteStore.data(speciesID: friend.megaSpriteID ?? friend.speciesID, animated: false,
                                       shiny: friend.isShiny, form: friend.megaSpriteID == nil ? friend.form : nil,
                                       female: friend.megaSpriteID == nil && friend.isFemale)
        }
        let layout = PetRowLayout(friendCount: 2, leftCount: 0)
        let crowd = PetCrowd(settle: .seconds(120))
        crowd.configure(order: layout.slotOrder, motionAllowed: false, active: false)
        crowd.friendsLeftCount = 0
        crowd.touched(slot: 2)
        let panel = FloatingPetController.panelSize(petSize: CGFloat(usage.floatingPetSize), showingBubble: false,
                                                    layout: layout)
        return FloatingPetView(animated: false, spriteStore: spriteStore, crowd: crowd)
            .environment(usage).environment(store)
            .frame(width: panel.width, height: panel.height)
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.lg)
    }

    /// The friend picker offering the stored Bulbasaur, and Home's header once it walks beside the raised Pokémon.
    private func storedFriends(store: CompanionStore, language: AppLanguage, usage: UsageStore, defaults: UserDefaults,
                               sprites: URL) async throws -> some View {
        let (walking, cleanup) = try BoxDexFixture.makeStore(language: language, mutate: Self.sample, defaults: defaults,
                                                             clock: { Self.pinnedNow })
        addTeardownBlock { @MainActor in cleanup() }
        XCTAssertTrue(walking.addToParty(entryID: StoredFriendScreenshotTests.bulbasaurID))
        for id in Self.species { await walking.loadPokemonDetails(speciesID: id) }
        walking.update(todayTokensByProvider: ["claude_code": 0], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                       limitWarning: false, hasUsageData: true)
        try await waitUntil("the walking store's line to load") { walking.currentLine != nil }
        let spriteStore = SpriteStore(directory: sprites.appendingPathComponent("sprites"))
        for entry in store.state.dex {
            let friend = FriendSubject(entry)
            for animated in [false, true] {
                _ = await spriteStore.data(speciesID: friend.megaSpriteID ?? friend.speciesID, animated: animated,
                                           shiny: friend.isShiny, form: friend.megaSpriteID == nil ? friend.form : nil,
                                           female: friend.megaSpriteID == nil && friend.isFemale)
            }
        }
        await Self.preloadHeaderSprites(of: walking, into: spriteStore)
        return VStack(alignment: .leading, spacing: 18) {
            FriendPicker(store: store, spriteStore: spriteStore) {}
                .frame(height: 96, alignment: .top)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .ptbCard()
                .environment(store)
            CompanionHeader(store: walking, spriteStore: spriteStore)
                .padding(12)
                .ptbCard()
                .environment(walking).environment(usage)
        }
        .padding(PopoverMetrics.padding)
    }

    /// Home's header with a full party of Box Pokémon beside the raised one, most of them in a bought ball.
    private func partyHome(language: AppLanguage, usage: UsageStore, defaults: UserDefaults, sprites: URL) async throws -> some View {
        try await partyHeader(language: language, usage: usage, defaults: defaults, sprites: sprites)
            .padding(PopoverMetrics.padding)
    }

    private static let partyRowCardInset: CGFloat = 12
    private static let partyRowShotInset: CGFloat = 8
    private static var partyRowShotWidth: CGFloat {
        PartyBallRow.rowWidth + 2 * (partyRowCardInset + partyRowShotInset)
    }

    /// Home's party row alone and only as wide as the row, so the worn balls read at README width.
    private func ballSkins(language: AppLanguage, usage: UsageStore, defaults: UserDefaults, sprites: URL) async throws -> some View {
        let (party, spriteStore) = try await homePartyStore(language: language, defaults: defaults, sprites: sprites)
        return PartyBallRow(store: party, crowd: PetCrowd(), spriteStore: spriteStore)
            .padding(Self.partyRowCardInset)
            .ptbCard()
            .padding(Self.partyRowShotInset)
            .environment(party).environment(usage)
    }

    /// Home's party row with no ball picked: every member sits in a Poké Ball.
    private func defaultBalls(language: AppLanguage, usage: UsageStore, defaults: UserDefaults,
                              sprites: URL) async throws -> some View {
        let (party, spriteStore) = try await homePartyStore(language: language, defaults: defaults, sprites: sprites,
                                                            plainBalls: true)
        return PartyBallRow(store: party, crowd: PetCrowd(), spriteStore: spriteStore)
            .padding(Self.partyRowCardInset)
            .ptbCard()
            .padding(Self.partyRowShotInset)
            .environment(party).environment(usage)
    }

    /// The Shop's Balls tab over the balls in the Bag.
    private func ballShop(language: AppLanguage, defaults: UserDefaults) throws -> some View {
        let (store, cleanup) = try BoxDexFixture.makeStore(language: language, mutate: Self.sample, defaults: defaults,
                                                           clock: { Self.pinnedNow })
        addTeardownBlock { @MainActor in cleanup() }
        let l = store.l
        return VStack(alignment: .leading, spacing: 18) {
            cropped(l.shop, height: 520) { ShopView(store: store, nav: PopoverNavigation(), initialCategory: .ball) }
            cropped(l.bag, height: 250) { BagView(store: store, nav: PopoverNavigation(), initialCategory: .ball) }
        }
        .padding(PopoverMetrics.padding)
        .environment(store)
    }

    /// The Shop's eggs and a prize egg in the Bag with a full party: the line goes to the Box, no member to pick.
    private func eggSwap(language: AppLanguage, defaults: UserDefaults, sprites: URL) async throws -> some View {
        let (store, _) = try await homePartyStore(language: language, defaults: defaults, sprites: sprites)
        XCTAssertTrue(store.newEggSendsActiveToBox)
        let l = store.l
        return VStack(alignment: .leading, spacing: 18) {
            cropped(l.shop, height: 330) { ShopView(store: store, nav: PopoverNavigation(), initialCategory: .egg) }
            cropped(l.bag, height: 170) { BagView(store: store, nav: PopoverNavigation(), initialCategory: .egg) }
        }
        .padding(PopoverMetrics.padding)
        .environment(store)
    }

    /// The hatches since the popover was last opened over Home's incubating egg with four eggs waiting behind it
    /// (a scouted one, a shiny prize, a tier egg and a plain one), and the Shop's egg cards with the queue note.
    private func eggQueue(language: AppLanguage, usage: UsageStore, defaults: UserDefaults,
                          sprites: URL) async throws -> some View {
        let (store, spriteStore) = try await homePartyStore(language: language, defaults: defaults, sprites: sprites)
        XCTAssertTrue(store.buyEgg(nil))
        store.state.eggUsage = store.eggHatchThreshold * 3 / 5
        store.state.eggQueue = [QueuedEgg(id: "q-pikachu", egg: StoredEgg(pendingHatchID: 25, scouted: true)),
                                QueuedEgg(id: "q-eevee", egg: StoredEgg(pendingHatchID: 133, scouted: true, shiny: true)),
                                QueuedEgg(id: "q-rare", egg: StoredEgg(tier: .rare))]
        let name = { (id: Int) in store.speciesName(id) ?? "#\(id)" }
        store.hatchSummary = [
            HatchRecord(id: "h-1", chain: [4, 5, 6], names: [4, 5, 6].map(name), form: nil, isShiny: false,
                        destination: .graduated),
            HatchRecord(id: "h-2", chain: [1], names: [name(1)], form: nil, isShiny: true, destination: .party),
            HatchRecord(id: "h-3", chain: [95], names: [name(95)], form: nil, isShiny: false, destination: .box),
        ]
        for (id, shiny) in [(25, false), (133, true), (6, false), (1, true), (95, false)] {
            _ = await SpriteLoader.image(speciesID: id, shiny: shiny, store: spriteStore)
        }
        let l = store.l
        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                HatchSummaryCard(store: store, spriteStore: spriteStore)
                CompanionHeader(store: store, spriteStore: spriteStore)
            }
            .padding(12)
            .ptbCard()
            .environment(usage)
            cropped(l.shop, height: 250) { ShopView(store: store, nav: PopoverNavigation(), initialCategory: .egg) }
        }
        .padding(PopoverMetrics.padding)
        .frame(width: PopoverMetrics.contentWidth + PopoverMetrics.padding * 2, alignment: .leading)
        .environment(store)
    }

    /// A Shop ball card with a stack in the Bag over the picker's spend line.
    private func ballConsumable(language: AppLanguage, defaults: UserDefaults) throws -> some View {
        let (store, cleanup) = try BoxDexFixture.makeStore(
            language: language, mutate: { state in
                Self.sample(&state)
                state.inventory[BallSkin.great.inventoryKey] = 3
            }, defaults: defaults, clock: { Self.pinnedNow })
        addTeardownBlock { @MainActor in cleanup() }
        return VStack(alignment: .leading, spacing: 18) {
            BallShopCard(store: store, ball: .great)
            Divider()
            BallSkinChoices(store: store, id: BoxDexFixture.pikachuID)
        }
        .padding(PopoverMetrics.padding)
        .frame(width: PopoverMetrics.contentWidth, alignment: .leading)
        .environment(store)
    }

    private func partyHeader(language: AppLanguage, usage: UsageStore, defaults: UserDefaults,
                             sprites: URL) async throws -> some View {
        let (party, spriteStore) = try await homePartyStore(language: language, defaults: defaults, sprites: sprites)
        return CompanionHeader(store: party, spriteStore: spriteStore)
            .padding(12)
            .ptbCard()
            .environment(party).environment(usage)
    }

    private func homePartyStore(language: AppLanguage, defaults: UserDefaults, sprites: URL,
                                plainBalls: Bool = false) async throws -> (CompanionStore, SpriteStore) {
        let mutate: (inout CompanionState) -> Void = { state in
            Self.sample(&state)
            if plainBalls { state.ballSkins = [:] }
        }
        let (party, cleanup) = try BoxDexFixture.makeStore(language: language, mutate: mutate, defaults: defaults,
                                                           clock: { Self.pinnedNow })
        addTeardownBlock { @MainActor in cleanup() }
        for id in [BoxDexFixture.pikachuID, BoxDexFixture.onixID, BoxDexFixture.eeveeID,
                   StoredFriendScreenshotTests.bulbasaurID] {
            XCTAssertTrue(party.addToParty(entryID: id))
        }
        for id in Self.species { await party.loadPokemonDetails(speciesID: id) }
        party.update(todayTokensByProvider: ["claude_code": 0], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                     limitWarning: false, hasUsageData: true)
        try await waitUntil("the party store's line to load") { party.currentLine != nil }
        let spriteStore = SpriteStore(directory: sprites.appendingPathComponent("sprites"))
        await Self.preloadHeaderSprites(of: party, into: spriteStore)
        return (party, spriteStore)
    }

    /// The gym list and the badge case, each on the card the Battle tab draws it on.
    private func gyms(store: CompanionStore, uploader: PartyUploader, entry: BattleEntryStore,
                      catalog: GymCatalog) -> some View {
        let l = store.l
        return VStack(alignment: .leading, spacing: 18) {
            card(l.gymSectionTitle) { GymSection(store: store, uploader: uploader, entry: entry) }
            card(l.gymBadgeCaseTitle) {
                GymBadgeCase(catalog: catalog, badges: store.state.gymBadges, language: store.language, l: l)
            }
        }
        .padding(PopoverMetrics.padding)
    }

    /// What the bot answers for Charizard with `status=1`: Korean names, as the bot sends them. The app shows each
    /// in its language by id, from `moveNames`.
    private static let charizardMoves = """
    {"ok":true,"default":[52,225,53,337],"moves":[
     {"id":52,"name":"불꽃세례","type":"fire","power":40,"damage_class":"special","accuracy":100,"level":1,"pp":25,"source":"level","ailment":"burn","ailment_chance":10},
     {"id":225,"name":"용의숨결","type":"dragon","power":60,"damage_class":"special","accuracy":100,"level":12,"pp":20,"source":"level","ailment":"paralysis","ailment_chance":30},
     {"id":53,"name":"화염방사","type":"fire","power":90,"damage_class":"special","accuracy":100,"level":30,"pp":15,"source":"level","ailment":"burn","ailment_chance":10},
     {"id":337,"name":"드래곤크루","type":"dragon","power":80,"damage_class":"physical","accuracy":100,"level":36,"pp":15,"source":"level"},
     {"id":14,"name":"칼춤","type":"normal","power":0,"damage_class":"status","accuracy":null,"level":0,"pp":20,"source":"egg"},
     {"id":446,"name":"스텔스록","type":"rock","power":0,"damage_class":"status","accuracy":null,"level":0,"pp":20,"source":"egg"},
     {"id":86,"name":"전기자석파","type":"electric","power":0,"damage_class":"status","accuracy":90,"level":0,"pp":20,"source":"machine","ailment":"paralysis","ailment_chance":0}
    ]}
    """

    /// Charizard's `egg=1` reply: its two attacking egg moves stay locked until it gets a Mirror Herb.
    private static let charizardEggMoves = """
    {"ok":true,"default":[52,225,53,337],"moves":[
     {"id":52,"name":"불꽃세례","type":"fire","power":40,"damage_class":"special","accuracy":100,"level":1,"pp":25,"source":"level","ailment":"burn","ailment_chance":10},
     {"id":225,"name":"용의숨결","type":"dragon","power":60,"damage_class":"special","accuracy":100,"level":12,"pp":20,"source":"level","ailment":"paralysis","ailment_chance":30},
     {"id":53,"name":"화염방사","type":"fire","power":90,"damage_class":"special","accuracy":100,"level":30,"pp":15,"source":"level","ailment":"burn","ailment_chance":10},
     {"id":337,"name":"드래곤크루","type":"dragon","power":80,"damage_class":"physical","accuracy":100,"level":36,"pp":15,"source":"level"},
     {"id":246,"name":"원시의힘","type":"rock","power":60,"damage_class":"special","accuracy":100,"level":0,"pp":5,"source":"egg"},
     {"id":407,"name":"드래곤다이브","type":"dragon","power":100,"damage_class":"physical","accuracy":75,"level":0,"pp":10,"source":"egg"},
     {"id":14,"name":"칼춤","type":"normal","power":0,"damage_class":"status","accuracy":null,"level":0,"pp":20,"source":"egg"},
     {"id":446,"name":"스텔스록","type":"rock","power":0,"damage_class":"status","accuracy":null,"level":0,"pp":20,"source":"egg"},
     {"id":86,"name":"전기자석파","type":"electric","power":0,"damage_class":"status","accuracy":90,"level":0,"pp":20,"source":"machine","ailment":"paralysis","ailment_chance":0}
    ]}
    """

    /// Onix's Box page with the Mint's nature chart open and the training items under its ability.
    private func naturePicker(store: CompanionStore) throws -> some View {
        let onix = try XCTUnwrap(store.boxIndividual(id: BoxDexFixture.onixID))
        let nav = PopoverNavigation()
        nav.openBoxDetail(id: BoxDexFixture.onixID, naturePicker: true)
        return BoxDetailView(store: store, individual: onix, navigation: nav, onBack: {})
            .environment(store)
            .padding(PopoverMetrics.padding)
    }

    /// Eevee's Box page while it is up for Miracle Trade.
    private func miracleTrade(store: CompanionStore, uploader: PartyUploader, entry: BattleEntryStore) throws -> some View {
        let eevee = try XCTUnwrap(store.boxIndividual(id: BoxDexFixture.eeveeID))
        let offer = MiracleOffer(offerID: "readme", giveID: BoxDexFixture.eeveeID, name: "Eevee",
                                 expiresAt: "2026-11-20T09:00:00Z")
        let miracle = MiracleTradeModel(uploader: uploader, availability: .available, offer: offer)
        return BoxDetailView(store: store, individual: eevee, navigation: PopoverNavigation(), onBack: {},
                             initialMiracle: miracle)
            .environment(store).environment(uploader).environment(entry)
            .padding(PopoverMetrics.padding)
    }

    /// Charizard's moves on its Box page with the picker open on the Swords Dance slot.
    private func statusMoves(store: CompanionStore, uploader: PartyUploader, entry: BattleEntryStore) throws -> some View {
        let candidate = try XCTUnwrap(BattleEntry.candidates(in: store.state).first { $0.id == BoxDexFixture.charizardID })
        return MoveTrainingSection(store: store, battleEntry: entry, uploader: uploader, candidate: candidate,
                                   initialEditing: 0, onChange: {})
            .padding(PopoverMetrics.padding)
    }

    private func moveOrder(store: CompanionStore, uploader: PartyUploader, entry: BattleEntryStore) throws -> some View {
        let candidate = try XCTUnwrap(BattleEntry.candidates(in: store.state).first { $0.id == BoxDexFixture.charizardID })
        return MoveTrainingSection(store: store, battleEntry: entry, uploader: uploader, candidate: candidate,
                                   onChange: {})
            .padding(PopoverMetrics.padding)
    }

    /// The Shop's and the Bag's held-item tabs, cut after their first battle-item groups.
    private func heldItems(store: CompanionStore) -> some View {
        let l = store.l
        return VStack(alignment: .leading, spacing: 18) {
            cropped(l.shop, height: 430) { ShopView(store: store, nav: PopoverNavigation(), initialCategory: .heldItem) }
            cropped(l.bag, height: 305) { BagView(store: store, nav: PopoverNavigation(), initialCategory: .heldItem) }
        }
        .padding(PopoverMetrics.padding)
        .environment(store)
    }

    private func shopSearch(store: CompanionStore, language: AppLanguage) -> some View {
        let query = language == .ko ? "구슬" : "orb"
        return ShopView(store: store, nav: PopoverNavigation(), searchQuery: query)
            .padding(PopoverMetrics.padding)
            .environment(store)
    }

    /// The TM shop searched for "ball": Electro Ball and Gyro Ball show "Power —" next to the fixed-power balls.
    private func setPowerTMs(store: CompanionStore, language: AppLanguage) -> some View {
        let query = ["ko": "볼", "ja": "ボール"][language.rawValue] ?? "ball"
        return ShopView(store: store, nav: PopoverNavigation(), initialCategory: .machine, machineQuery: query)
            .padding(PopoverMetrics.padding)
            .environment(store)
    }

    private func cropped<Content: View>(_ title: String, height: CGFloat,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption).fontWeight(.semibold).foregroundStyle(.secondary)
                .textCase(.uppercase).padding(.leading, 4)
            content().frame(height: height, alignment: .top).clipped()
        }
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption).fontWeight(.semibold).foregroundStyle(.secondary)
                .textCase(.uppercase).padding(.leading, 4)
            VStack(spacing: 0) { content() }
                .ptbCard()
        }
    }

    func preloadSprites() async throws {
        for id in Self.species + [382, 143, 446] + ReplayCast.all.map(\.id) {
            _ = await SpriteLoader.image(speciesID: id)
            _ = await SpriteLoader.image(speciesID: id, back: true)
        }
        _ = await SpriteLoader.image(speciesID: 25, shiny: true)
        _ = await SpriteLoader.image(speciesID: 150, shiny: true)
        for name in ItemKind.allCases.compactMap(\.spriteName) + BallSkin.allCases.map(\.slug) {
            _ = await SpriteLoader.itemImage(name: name)
        }
    }

    /// A gym fight in progress: the leader's row and the replay stopped mid-fight.
    private func replay(language: AppLanguage, catalog: GymCatalog) throws -> some View {
        let l = L(language)
        let mine = [ReplayCast.pikachu, ReplayCast.lapras, ReplayCast.gengar]
        let theirs = [ReplayCast.wartortle, ReplayCast.seadra, ReplayCast.seaking]
        let outcome = try GymBattleOutcome.decode(GymFixtures.outcomeData(
            gymID: "kanto-1", kind: "gym", won: true, turns: 5, events: ReplayCast.events(language),
            teams: (zip(mine, [0, 100, nil]).map { GymFixtures.fighter($0.id, name: $0.name(language), hp: $1) },
                    zip(theirs, [0, 0, nil]).map { GymFixtures.fighter($0.id, name: $0.name(language), hp: $1) })))
        let opponent = try XCTUnwrap(catalog.region("kanto")?.gyms.first)
        let player = GymReplayPlayer(try XCTUnwrap(GymReplay(outcome)), shown: 12)
        return VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(spacing: 0) {
                GymOpponentCard(opponent: opponent, language: language, l: l, earned: false, fighting: true,
                                disabled: true) {}
                    .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.md)
            }
            .ptbCard()
            GymReplayView(player: player, outcome: outcome, l: l, autoplay: false)
        }
        .padding(PopoverMetrics.padding)
        .environment(\.locale, language.displayLocale)
    }

    /// The Elite Four run with the champion's hidden "+1 ?", and the replay as the hidden partner comes out.
    private func finale(language: AppLanguage, catalog: GymCatalog) throws -> some View {
        let l = L(language)
        let elite = try XCTUnwrap(catalog.region("kanto")?.elite)
        let mine = [ReplayCast.pikachu, ReplayCast.lapras, ReplayCast.gengar]
        let outcome = try GymBattleOutcome.decode(GymFixtures.outcomeData(
            gymID: "kanto-champion", kind: "champion", won: false, turns: 8, events: ReplayCast.finaleEvents(language),
            teams: (zip(mine, [0, 0, 40]).map { GymFixtures.fighter($0.id, name: $0.name(language), hp: $1) },
                    zip(ReplayCast.champion, [0, 0, 0, 0, 0, 0, 100]).map {
                        GymFixtures.fighter($0.id, name: $0.name(language), hp: $1)
                    })))
        let player = GymReplayPlayer(try XCTUnwrap(GymReplay(outcome)))
        player.skip()
        return VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(spacing: 0) {
                GymRunRow(title: l.gymEliteTitle, subtitle: nil, emblem: .hallOfFame, battles: elite.battles, l: l,
                          lockedReason: nil, nextStep: elite.battles.count, cleared: false, fighting: true,
                          disabled: true) {}
            }
            .ptbCard()
            GymReplayView(player: player, outcome: outcome, l: l, autoplay: false)
        }
        .padding(PopoverMetrics.padding)
        .environment(\.locale, language.displayLocale)
    }

    /// The hidden boss beaten, with its first-clear prize; the finale partner stays unrevealed.
    private func hiddenBoss(language: AppLanguage, catalog: GymCatalog) throws -> some View {
        let l = L(language)
        let kanto = try XCTUnwrap(catalog.region("kanto"))
        let boss = try XCTUnwrap(kanto.hidden)
        let mine = [ReplayCast.pikachu, ReplayCast.lapras, ReplayCast.gengar]
        let theirs = try boss.team.map { id in try XCTUnwrap(ReplayCast.all.first { $0.id == id }) } + [ReplayCast.mewtwo]
        let outcome = try GymBattleOutcome.decode(GymFixtures.outcomeData(
            gymID: boss.id, kind: "hidden", won: true, turns: 18,
            teams: (zip(mine, [0, 30, 100]).map { GymFixtures.fighter($0.id, name: $0.name(language), hp: $1) },
                    zip(theirs, [0, 0, 0, 0, 0, 0, nil] as [Int?]).map {
                        GymFixtures.fighter($0.id, name: $0.name(language), hp: $1)
                    })))
        let tm = try XCTUnwrap(MachineCatalog.moves.first { $0.power >= GymRewards.finaleMinPower })
        let reward = GymReward(region: "kanto", battleID: boss.id, kind: .hiddenBoss, tmMoveID: tm.id, badges: GymBadges())
        return GymResultView(record: GymFightRecord(opponent: boss, outcome: outcome, reward: reward),
                             language: language, l: l, regionName: l.gymRegionName(kanto),
                             tmName: { _ in tm.name(language) }, primaryTitle: l.gymRematch, busy: false,
                             onPrimary: {}, onClose: {})
            .padding(PopoverMetrics.padding)
            .environment(\.locale, language.displayLocale)
    }

    func testDrawTowerReadmeImage() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_README_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_README_SHOT_DIR to draw the README images")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("readme-tower-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        for id in [448, 445, 373] {
            _ = await SpriteLoader.image(speciesID: id)
            _ = await SpriteLoader.image(speciesID: id, back: true)
        }
        let moveNames = PokemonNameDisplayStore()
        await MoveName.load(ids: StubMoveNames.table.keys, store: moveNames, provider: StubMoveNames())
        self.moveNames = moveNames
        for (language, suffix) in languages {
            var state = CompanionState()
            state.language = language
            state.installBaselineSet = true
            state.dex = [TowerFixtures.entry(448, id: "a"), TowerFixtures.entry(445, id: "b"), TowerFixtures.entry(373, id: "c")]
            state.tower.bp = 37
            state.tower.entry = ["a", "b", "c"]
            state.tower.records["entry"] = TowerModeRecord(streak: 23, best: 31, trophies: ["silver"])
            let file = scratch.appendingPathComponent("state-\(UUID()).json")
            try JSONEncoder().encode(state).write(to: file)
            let store = CompanionStore(provider: ReadmeTowerProvider(), fileURL: file)
            let bot = TowerFakeBot()
            bot.replies["/v1/tower/record"] = [(TowerFixtures.record(
                entry: TowerFixtures.run(streak: 23, best: 31, trophies: ["silver"]),
                rental: TowerFixtures.run("rental", streak: 0, best: 12)), 200)]
            let defaults = TestScratch.defaults("readme-tower")
            let service = TowerService(link: { GymService.Link(server: Self.server, token: "synthetic") },
                                       exchange: bot.exchange, defaults: defaults,
                                       apply: { run, gain in store.applyTower(run, gain: gain) })
            await service.load()
            XCTAssertFalse(service.runs.isEmpty)
            let tower = VStack(alignment: .leading, spacing: 6) {
                Text(store.l.towerTitle).font(.caption).fontWeight(.semibold).foregroundStyle(.secondary)
                    .textCase(.uppercase).padding(.leading, 4)
                TowerSection(store: store, entry: BattleEntryStore(defaults: defaults), service: service,
                             onPickSlot: { _ in }).ptbCard()
            }
            .padding(PopoverMetrics.padding)
            .environment(\.locale, language.displayLocale)
            try await shot(tower, "screenshot-tower\(suffix)", in: dir, height: nil)
        }
    }

    func testDrawTowerAutoReadmeImage() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_README_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_README_SHOT_DIR to draw the README images")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("readme-tower-auto-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let originalArt = GymTrainerArt.directory
        GymTrainerArt.directory = GymRepo.trainerAssets
        GymTrainerArt.clearCache()
        defer {
            try? FileManager.default.removeItem(at: scratch)
            GymTrainerArt.directory = originalArt
            GymTrainerArt.clearCache()
        }
        for id in [25, 6, 9, 143, 130, 65] { _ = await SpriteLoader.image(speciesID: id) }
        for (language, suffix) in languages {
            var state = CompanionState()
            state.language = language
            state.installBaselineSet = true
            state.dex = [TowerFixtures.entry(448, id: "a"), TowerFixtures.entry(445, id: "b"), TowerFixtures.entry(373, id: "c")]
            state.tower.bp = 37
            state.tower.entry = ["a", "b", "c"]
            state.tower.records["entry"] = TowerModeRecord(streak: 23, best: 31, trophies: ["silver"])
            let file = scratch.appendingPathComponent("state-\(UUID()).json")
            try JSONEncoder().encode(state).write(to: file)
            let store = CompanionStore(provider: ReadmeTowerProvider(), fileURL: file)
            let bot = TowerFakeBot()
            bot.replies["/v1/tower/record"] = [(TowerFixtures.record(
                entry: TowerFixtures.run(streak: 24, best: 31, trophies: ["silver"]),
                rental: TowerFixtures.run("rental", streak: 0, best: 12)), 200)]
            bot.replies["/v1/tower/battle"] = [(TowerFixtures.battle(won: true, battle: 24, best: 31, bp: 3), 200)]
            let defaults = TestScratch.defaults("readme-tower-auto")
            let sleeper = TowerTestSleeper()
            let service = TowerService(link: { GymService.Link(server: Self.server, token: "synthetic") },
                                       exchange: bot.exchange, defaults: defaults, sleep: sleeper.sleep,
                                       apply: { run, gain in store.applyTower(run, gain: gain) })
            service.setAuto(true, for: .entry)
            service.challenge(.entry, team: {
                TowerEntry.team(state: store.state, ids: store.state.tower.entry, moveChoices: [:])
            })
            try await waitUntil("the auto loop to wait after the win") { sleeper.isHolding }
            let tower = VStack(alignment: .leading, spacing: 6) {
                Text(store.l.towerTitle).font(.caption).fontWeight(.semibold).foregroundStyle(.secondary)
                    .textCase(.uppercase).padding(.leading, 4)
                TowerSection(store: store, entry: BattleEntryStore(defaults: defaults), service: service,
                             onPickSlot: { _ in }).ptbCard()
            }
            .padding(PopoverMetrics.padding)
            .environment(\.locale, language.displayLocale)
            try await shot(tower, "screenshot-tower-auto\(suffix)", in: dir, height: nil)
            service.stopAuto()
        }
    }

    func testDrawNamedReadmeImage() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_README_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_README_SHOT_DIR to draw the README images")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("readme-named-\(UUID())")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        for id in [448, 445, 373, 6, 94, 130] { _ = await SpriteLoader.image(speciesID: id) }
        let coworkers = """
        {"ok": true, "recent_battles": [],
         "coworkers": [
           {"id": "c1", "name": "Alex", "pokemon_id": 6, "level": 55, "shiny": true},
           {"id": "c2", "name": "Sam", "pokemon_id": 94, "level": 38, "shiny": false},
           {"id": "c3", "name": "Jo", "pokemon_id": 130, "level": 33, "shiny": false}]}
        """
        let info = try XCTUnwrap(BattleInfo.decode(Data(coworkers.utf8)))
        for (language, suffix) in languages {
            var state = CompanionState()
            state.language = language
            state.installBaselineSet = true
            state.dex = [TowerFixtures.entry(448, id: "a"), TowerFixtures.entry(445, id: "b"), TowerFixtures.entry(373, id: "c")]
            state.coworkerTrophies = ["c2"]
            let file = scratch.appendingPathComponent("state-\(UUID()).json")
            try JSONEncoder().encode(state).write(to: file)
            let store = CompanionStore(provider: ReadmeTowerProvider(), fileURL: file)
            let defaults = TestScratch.defaults("readme-named")
            let entry = BattleEntryStore(defaults: defaults)
            for id in ["a", "b", "c"] { entry.add(id) }
            let service = GymService(link: { nil }, badges: { GymBadges() }, ownedTMs: { [] },
                                     applyReward: { reward, _, _ in reward }, session: GymSession())
            let named = VStack(alignment: .leading, spacing: 6) {
                Text(store.l.ghostTitle).font(.caption).fontWeight(.semibold).foregroundStyle(.secondary)
                    .textCase(.uppercase).padding(.leading, 4)
                VStack(spacing: 0) {
                    CoworkerGhostSection(store: store, info: info, entry: entry, service: service)
                }.ptbCard()
            }
            .padding(PopoverMetrics.padding)
            .environment(\.locale, language.displayLocale)
            try await shot(named, "screenshot-named\(suffix)", in: dir, height: nil)
        }
    }

    func testDrawFormItemsReadmeImage() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_README_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_README_SHOT_DIR to draw the README images")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suite = TestScratch.suiteName("readme-form-items")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        _ = await SpriteLoader.image(speciesID: 479, form: PokemonForm("wash"))
        for name in ItemKind.allCases.compactMap(\.spriteName) { _ = await SpriteLoader.itemImage(name: name) }
        for (language, suffix) in languages {
            let (store, cleanup) = try BoxDexFixture.makeStore(language: language, mutate: { state in
                state.inventory[ItemKind.rotomCatalog.rawValue] = 1
                var profile = PokemonProfile.generate(seed: 479, instanceID: "rotom")
                profile.level = 70
                state.dex.append(DexEntry(
                    id: "rotom", baseID: 479, finalID: 479, chainOrder: [479], rarity: .legendary,
                    caughtAt: Date(timeIntervalSince1970: 1_700_000_700), nature: .timid, profile: profile,
                    names: [479: ["en": "Rotom", "ko": "로토무", "ja": "ロトム"]], form: PokemonForm("wash")))
            }, defaults: defaults, provider: ReadmeAbilityProvider(), clock: { Self.pinnedNow })
            defer { cleanup() }
            await store.loadPokemonDetails(speciesID: 479)
            await store.loadFormNames(PokemonForm.nameResources(speciesID: 479))
            let rotom = try XCTUnwrap(store.boxIndividual(id: "rotom"))
            let page = BoxDetailView(store: store, individual: rotom, navigation: PopoverNavigation(), onBack: {})
                .environment(store)
                .padding(PopoverMetrics.padding)
            try await shot(page, "screenshot-form-items\(suffix)", in: dir, height: 690)
        }
    }

    func testDrawNectarFormReadmeImage() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_README_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_README_SHOT_DIR to draw the README images")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suite = TestScratch.suiteName("readme-nectar-form")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        _ = await SpriteLoader.image(speciesID: 741, form: PokemonForm("sensu"))
        for name in ItemKind.allCases.compactMap(\.spriteName) { _ = await SpriteLoader.itemImage(name: name) }
        for (language, suffix) in languages {
            let (store, cleanup) = try BoxDexFixture.makeStore(language: language, mutate: { state in
                state.inventory[ItemKind.redNectar.rawValue] = 1
                var profile = PokemonProfile.generate(seed: 741, instanceID: "oricorio")
                profile.level = 70
                state.dex.append(DexEntry(
                    id: "oricorio", baseID: 741, finalID: 741, chainOrder: [741], rarity: .rare,
                    caughtAt: Date(timeIntervalSince1970: 1_700_000_700), nature: .modest, profile: profile,
                    names: [741: ["en": "Oricorio", "ko": "춤추새", "ja": "オドリドリ"]], form: PokemonForm("sensu")))
            }, defaults: defaults, provider: ReadmeAbilityProvider(), clock: { Self.pinnedNow })
            defer { cleanup() }
            await store.loadPokemonDetails(speciesID: 741)
            await store.loadFormNames(PokemonForm.nameResources(speciesID: 741))
            let oricorio = try XCTUnwrap(store.boxIndividual(id: "oricorio"))
            let page = BoxDetailView(store: store, individual: oricorio, navigation: PopoverNavigation(), onBack: {})
                .environment(store)
                .padding(PopoverMetrics.padding)
            try await shot(page, "screenshot-nectar-forms\(suffix)", in: dir, height: 690)
        }
    }

    func testDrawRegionalFormReadmeImage() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_README_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_README_SHOT_DIR to draw the README images")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suite = TestScratch.suiteName("readme-regional-form")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        _ = await SpriteLoader.image(speciesID: 26, form: PokemonForm("alola"))
        for (language, suffix) in languages {
            let (store, cleanup) = try BoxDexFixture.makeStore(language: language, mutate: { state in
                var profile = PokemonProfile.generate(seed: 26, instanceID: "raichu")
                profile.level = 70
                state.dex.append(DexEntry(
                    id: "raichu", baseID: 172, finalID: 26, chainOrder: [172, 25, 26], rarity: .rare,
                    caughtAt: Date(timeIntervalSince1970: 1_700_000_700), nature: .modest, profile: profile,
                    names: [26: ["en": "Raichu", "ko": "라이츄", "ja": "ライチュウ"]], form: PokemonForm("alola")))
            }, defaults: defaults, provider: ReadmeAbilityProvider(), clock: { Self.pinnedNow })
            defer { cleanup() }
            await store.loadPokemonDetails(speciesID: 26)
            await store.loadFormNames(PokemonForm.nameResources(speciesID: 26))
            let raichu = try XCTUnwrap(store.boxIndividual(id: "raichu"))
            let page = BoxDetailView(store: store, individual: raichu, navigation: PopoverNavigation(), onBack: {})
                .environment(store)
                .padding(PopoverMetrics.padding)
            try await shot(page, "screenshot-regional-forms\(suffix)", in: dir, height: 690)
        }
    }

    func testDrawHeldItemFormReadmeImage() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_README_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_README_SHOT_DIR to draw the README images")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suite = TestScratch.suiteName("readme-held-item-form")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        _ = await SpriteLoader.image(speciesID: 382, form: PokemonForm("primal"))
        for name in ItemKind.allCases.compactMap(\.spriteName) { _ = await SpriteLoader.itemImage(name: name) }
        for (language, suffix) in languages {
            let (store, cleanup) = try BoxDexFixture.makeStore(language: language, mutate: { state in
                var profile = PokemonProfile.generate(seed: 382, instanceID: "kyogre")
                profile.level = 70
                state.dex.append(DexEntry(
                    id: "kyogre", baseID: 382, finalID: 382, chainOrder: [382], rarity: .legendary,
                    caughtAt: Date(timeIntervalSince1970: 1_700_000_700), nature: .timid, profile: profile,
                    names: [382: ["en": "Kyogre", "ko": "가이오가", "ja": "カイオーガ"]]))
                state.heldItems["kyogre"] = ItemKind.blueOrb.rawValue
            }, defaults: defaults, provider: ReadmeAbilityProvider(), clock: { Self.pinnedNow })
            defer { cleanup() }
            await store.loadPokemonDetails(speciesID: 382)
            let kyogre = try XCTUnwrap(store.boxIndividual(id: "kyogre"))
            let page = BoxDetailView(store: store, individual: kyogre, navigation: PopoverNavigation(), onBack: {})
                .environment(store)
                .padding(PopoverMetrics.padding)
            try await shot(page, "screenshot-held-item-forms\(suffix)", in: dir, height: 690)
        }
    }

    func testDrawCosmeticFormReadmeImage() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_README_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_README_SHOT_DIR to draw the README images")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suite = TestScratch.suiteName("readme-cosmetic-form")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let form = PokemonForm("super")
        for animated in [false, true] { _ = await SpriteLoader.image(speciesID: 711, animated: animated, form: form) }
        for (language, suffix) in languages {
            let (store, cleanup) = try BoxDexFixture.makeStore(language: language, mutate: { state in
                var profile = PokemonProfile.generate(seed: 711, instanceID: "gourgeist")
                profile.level = 60
                state.dex.append(DexEntry(
                    id: "gourgeist", baseID: 710, finalID: 711, chainOrder: [710, 711], rarity: .rare,
                    caughtAt: Date(timeIntervalSince1970: 1_700_000_700), nature: .adamant, profile: profile,
                    names: [710: (try? SpeciesFacts.names(710)) ?? [:], 711: (try? SpeciesFacts.names(711)) ?? [:]],
                    form: form))
            }, defaults: defaults, provider: ReadmeAbilityProvider(), clock: { Self.pinnedNow })
            defer { cleanup() }
            await store.loadPokemonDetails(speciesID: 711)
            let gourgeist = try XCTUnwrap(store.boxIndividual(id: "gourgeist"))
            let page = BoxDetailView(store: store, individual: gourgeist, navigation: PopoverNavigation(), onBack: {})
                .environment(store)
                .padding(PopoverMetrics.padding)
            try await shot(page, "screenshot-cosmetic-forms\(suffix)", in: dir, height: 690)
        }
    }

    func testDrawUsageRecapImages() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_README_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_README_SHOT_DIR to draw the README images")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suite = TestScratch.suiteName("readme-recap")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("readme-recap-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: file) }
        try await preloadSprites()
        moveNames = PokemonNameDisplayStore()

        let now = Self.pinnedNow
        let calendar = Calendar.current
        let formatter = LocalUsageReader.localDayFormatter()
        func key(_ daysAgo: Int) -> String {
            formatter.string(from: calendar.date(byAdding: .day, value: -daysAgo, to: now)!)
        }
        func usage(_ date: String, _ tokens: Int) -> DailyUsage {
            DailyUsage(date: date, inputTokens: 0, outputTokens: 0, cacheCreationTokens: 0, cacheReadTokens: 0,
                       totalTokens: tokens, totalCost: 0, costCoverage: .source)
        }
        let pattern = [9, 7, 0, 8, 6, 10, 5, 3, 0, 4, 7, 6, 2, 8, 9, 4, 0, 6, 5, 7, 3, 8, 9, 6, 4, 7, 5, 2, 6, 8]
        var ledger = UsageLedger()
        ledger.merge([usage(key(pattern.count), 0)]
                     + pattern.enumerated().map { usage(key(pattern.count - 1 - $0.offset), $0.element * 100_000) })
        ledger.save(to: defaults)
        let store = UsageStore.offline(providers: [], defaults: defaults, pinnedNow: now)

        let graduates: [(Int, [String: String])] = [
            (6, ["en": "Charizard", "ko": "리자몽", "ja": "リザードン"]),
            (25, ["en": "Pikachu", "ko": "피카츄", "ja": "ピカチュウ"]),
            (133, ["en": "Eevee", "ko": "이브이", "ja": "イーブイ"]),
        ]
        let dex = graduates.enumerated().map { index, graduate in
            DexEntry(baseID: graduate.0, finalID: graduate.0, chainOrder: [graduate.0], rarity: .common,
                     caughtAt: calendar.date(byAdding: .day, value: -index, to: now), names: [graduate.0: graduate.1])
        }
        let dexJSON = String(decoding: try JSONEncoder().encode(dex), as: UTF8.self)
        try Data(#"{"installBaselineSet":true,"usedSinceInstall":1000,"lastDate":"d","dex":\#(dexJSON)}"#.utf8)
            .write(to: file)

        for (language, suffix) in languages {
            let companion = CompanionStore(fileURL: file, defaults: defaults)
            companion.setLanguage(language)
            try await shot(RecapScreen(store: store, companion: companion, onBack: {}, now: now)
                .environment(\.locale, language.displayLocale),
                           "screenshot-usage-recap\(suffix)", in: dir, height: nil)
        }
    }

    /// `height: nil` draws the view at its own height.
    func testDrawTerminalControlReadmeImage() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_README_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_README_SHOT_DIR to draw the README images")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let command = TerminalControlCommand(helper: URL(fileURLWithPath: "/Applications/PokeTokenBar.app/Contents/Helpers/ptb"))
        for (language, suffix) in languages {
            let section = TerminalControlSection(l: L(language), command: command)
                .padding(PopoverMetrics.padding)
                .environment(\.locale, language.displayLocale)
            try await shot(section, "screenshot-terminal-control\(suffix)", in: dir, height: nil)
        }
    }

    func shot<V: View>(_ view: V, _ name: String, in dir: URL, height: CGFloat?,
                               width: CGFloat = PopoverMetrics.width) async throws {
        let host = try await hosted(view, name, height: height, width: width)
        try OffscreenRender.writePNG(of: host, to: dir.appendingPathComponent("\(name).png"), scale: 2)
    }

    func hosted<V: View>(_ view: V, _ name: String, height: CGFloat?,
                                 width: CGFloat = PopoverMetrics.width) async throws -> NSView {
        let styled = view
            .frame(width: width, height: height, alignment: .top)
            .fixedSize(horizontal: false, vertical: height == nil)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, .dark)
            .environment(\.controlActiveState, .active)
            .environment(\.animatesSprites, false)
            .environment(\.pokemonNameProvider, StubMoveNames()).environment(\.pokemonNameStore, moveNames)
        LateSpriteRequests.arm()
        defer { _ = LateSpriteRequests.disarm() }
        let host = OffscreenRender.host(styled, size: CGSize(width: width, height: height ?? 2_000), appearance: .darkAqua)
        try await OffscreenRender.settle(host)
        if height == nil {
            host.frame.size.height = host.fittingSize.height
            try await OffscreenRender.settle(host)
        }
        XCTAssertEqual(LateSpriteRequests.disarm(), [], "\(name) fetched sprites the test did not preload")
        return host
    }
}

/// Fails and lists every sprite download made while a shot is on screen: a shot that has to fetch a sprite
/// draws whatever has arrived by the time it settles.
private final class LateSpriteRequests: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var armed = false
    nonisolated(unsafe) private static var paths: Set<String> = []

    static func arm() {
        lock.withLock { armed = true; paths = [] }
        URLProtocol.registerClass(LateSpriteRequests.self)
    }

    static func disarm() -> [String] {
        URLProtocol.unregisterClass(LateSpriteRequests.self)
        return lock.withLock { armed = false; return paths.sorted() }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        lock.withLock { armed } && request.url?.host == "raw.githubusercontent.com"
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let path = request.url?.path ?? "?"
        Self.lock.withLock { _ = Self.paths.insert(path) }
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
    override func stopLoading() {}
}

/// Fails and lists every shared-session request made while Home's store refreshes, such as the status pages.
private final class RefreshRequests: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var armed = false
    nonisolated(unsafe) private static var hosts: Set<String> = []

    static func arm() {
        lock.withLock { armed = true; hosts = [] }
        URLProtocol.registerClass(RefreshRequests.self)
    }

    static func disarm() -> [String] {
        URLProtocol.unregisterClass(RefreshRequests.self)
        return lock.withLock { armed = false; return hosts.sorted() }
    }

    override class func canInit(with request: URLRequest) -> Bool { lock.withLock { armed } }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let host = request.url?.host ?? "?"
        Self.lock.withLock { _ = Self.hosts.insert(host) }
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }
    override func stopLoading() {}
}

/// The Box fixture with Onix's abilities, so the Ability Capsule and Patch have something to switch.
struct ReadmeAbilityProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { try await BoxDexProvider().line(baseSpeciesID: baseSpeciesID) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails {
        try SpeciesFacts.details(speciesID, abilities: speciesID == 95 ? TrainingAbilities.byID[95] ?? [] : [])
    }
}

private struct ReadmeAbilityNames: PokemonNameProviding {
    static let table: [String: [String: String]] = [
        "rock-head": ["en": "Rock Head", "ko": "돌머리", "ja": "いしあたま"],
        "sturdy": ["en": "Sturdy", "ko": "옹골참", "ja": "がんじょう"],
        "weak-armor": ["en": "Weak Armor", "ko": "깨어진갑옷", "ja": "くだけるよろい"],
    ]
    func names(for resource: PokemonNameResource) async throws -> [String: String] {
        try XCTUnwrap(Self.table[resource.name])
    }
}

private struct MunchlaxLineProvider:PokeProviding, SpeciesIndexProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 446, tree: EvoNode(speciesID: 446, children: [EvoNode(speciesID: 143, children: [])]),
                rarity: .rare, names: [446: try SpeciesFacts.names(446), 143: try SpeciesFacts.names(143)])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func speciesIndex() async throws -> SpeciesIndex {
        SpeciesIndex(entries: [try SpeciesFacts.indexEntry(446), try SpeciesFacts.indexEntry(143)])
    }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails { try SpeciesFacts.details(speciesID) }
}

private struct MoveOnLineProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 446, tree: EvoNode(speciesID: 446, children: [EvoNode(speciesID: 143, children: [])]),
                rarity: .rare, names: [446: try SpeciesFacts.names(446).merging(["ja": "ゴンベ"]) { a, _ in a },
                                       143: try SpeciesFacts.names(143).merging(["ja": "カビゴン"]) { a, _ in a }])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

private struct ReadyLineProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: EvoNode(speciesID: 4, children: [EvoNode(speciesID: 5, children: [EvoNode(speciesID: 6, children: [])])]),
                rarity: .common, names: [4: try SpeciesFacts.names(4).merging(["ja": "ヒトカゲ"]) { a, _ in a },
                                         5: try SpeciesFacts.names(5).merging(["ja": "リザード"]) { a, _ in a },
                                         6: try SpeciesFacts.names(6).merging(["ja": "リザードン"]) { a, _ in a }])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

struct NoReadmeFlavor: SpeciesFlavorProviding {
    func flavor(speciesID: Int) async -> SpeciesFlavor? { nil }
}

private final class ReadmeClock: @unchecked Sendable {
    var now: Date
    init(_ now: Date = Calendar.current.date(bySettingHour: 12, minute: 1, second: 0, of: ReadmeScreenshotTests.pinnedNow)!) {
        self.now = now
    }
}

struct SampleUsageProvider: UsageProvider {
    let id: String
    let displayName: String
    var reportsCost = true
    let today: DailyUsage
    let enrichment: ProviderEnrichment
    func fetchDaily() async throws -> DailyUsage? { today }
    func fetchEnrichment() async -> ProviderEnrichment { enrichment }
}

/// The replay's fighters and moves, named per language the way the bot sends them.
private struct ReplayCast {
    let id: Int
    let names: [AppLanguage: String]

    func name(_ language: AppLanguage) -> String { names[language] ?? names[.en] ?? "" }

    static let pikachu = ReplayCast(id: 25, names: [.en: "Pikachu", .ko: "피카츄", .ja: "ピカチュウ"])
    static let lapras = ReplayCast(id: 131, names: [.en: "Lapras", .ko: "라프라스", .ja: "ラプラス"])
    static let gengar = ReplayCast(id: 94, names: [.en: "Gengar", .ko: "팬텀", .ja: "ゲンガー"])
    static let wartortle = ReplayCast(id: 8, names: [.en: "Wartortle", .ko: "어니부기", .ja: "カメール"])
    static let seadra = ReplayCast(id: 117, names: [.en: "Seadra", .ko: "시드라", .ja: "シードラ"])
    static let seaking = ReplayCast(id: 119, names: [.en: "Seaking", .ko: "왕콘치", .ja: "アズマオウ"])
    /// The bot's Kanto champion table: six on show, then the hidden finale.
    static let champion = [
        ReplayCast(id: 145, names: [.en: "Zapdos", .ko: "썬더", .ja: "サンダー"]),
        ReplayCast(id: 146, names: [.en: "Moltres", .ko: "파이어", .ja: "ファイヤー"]),
        ReplayCast(id: 149, names: [.en: "Dragonite", .ko: "망나뇽", .ja: "カイリュー"]),
        ReplayCast(id: 6, names: [.en: "Charizard", .ko: "리자몽", .ja: "リザードン"]),
        ReplayCast(id: 94, names: [.en: "Gengar", .ko: "팬텀", .ja: "ゲンガー"]),
        ReplayCast(id: 130, names: [.en: "Gyarados", .ko: "갸라도스", .ja: "ギャラドス"]),
        mewtwo,
    ]
    static let mewtwo = ReplayCast(id: 150, names: [.en: "Mewtwo", .ko: "뮤츠", .ja: "ミュウツー"])
    static let venusaur = ReplayCast(id: 3, names: [.en: "Venusaur", .ko: "이상해꽃", .ja: "フシギバナ"])
    static let articuno = ReplayCast(id: 144, names: [.en: "Articuno", .ko: "프리져", .ja: "フリーザー"])
    static let all = [pikachu, lapras, gengar, wartortle, seadra, seaking, venusaur, articuno] + champion

    private static let moves: [String: [AppLanguage: String]] = [
        "thunderbolt": [.en: "Thunderbolt", .ko: "10만볼트", .ja: "10まんボルト"],
        "bubble-beam": [.en: "Bubble Beam", .ko: "거품광선", .ja: "バブルこうせん"],
        "hydro-pump": [.en: "Hydro Pump", .ko: "하이드로펌프", .ja: "ハイドロポンプ"],
        "body-slam": [.en: "Body Slam", .ko: "누르기", .ja: "のしかかり"],
        "ice-beam": [.en: "Ice Beam", .ko: "냉동빔", .ja: "れいとうビーム"],
        "flamethrower": [.en: "Flamethrower", .ko: "화염방사", .ja: "かえんほうしゃ"],
        "surf": [.en: "Surf", .ko: "파도타기", .ja: "なみのり"],
        "shadow-ball": [.en: "Shadow Ball", .ko: "섀도볼", .ja: "シャドーボール"],
        "waterfall": [.en: "Waterfall", .ko: "폭포오르기", .ja: "たきのぼり"],
    ]

    private static func move(_ turn: Int, side: Int, member: Int, _ id: String, _ language: AppLanguage) -> [String: Any] {
        GymFixtures.event(turn, "move", side: side, member: member, move: moves[id]?[language] ?? id)
    }

    /// Each of the champion's six falls in turn; the hidden seventh comes out after the last.
    static func finaleEvents(_ language: AppLanguage) -> [[String: Any]] {
        func hit(_ turn: Int, by side: Int, _ attacker: Int, on defender: Int, _ id: String, hp: Int) -> [[String: Any]] {
            [move(turn, side: side, member: attacker, id, language),
             GymFixtures.event(turn, "damage", side: 1 - side, member: defender, hp: hp)]
        }
        func ko(_ turn: Int, side: Int, _ member: Int, next: Int) -> [[String: Any]] {
            [GymFixtures.event(turn, "faint", side: side, member: member),
             GymFixtures.event(turn, "switch", side: side, member: next, hp: 100)]
        }
        let opening = [GymFixtures.event(0, "switch", side: 0, member: 0, hp: 100),
                       GymFixtures.event(0, "switch", side: 1, member: 0, hp: 100)]
        let fight = [
            hit(1, by: 0, 0, on: 0, "thunderbolt", hp: 0), ko(1, side: 1, 0, next: 1),
            hit(2, by: 1, 1, on: 0, "flamethrower", hp: 0), ko(2, side: 0, 0, next: 1),
            hit(3, by: 0, 1, on: 1, "surf", hp: 0), ko(3, side: 1, 1, next: 2),
            hit(4, by: 0, 1, on: 2, "ice-beam", hp: 0), ko(4, side: 1, 2, next: 3),
            hit(5, by: 0, 1, on: 3, "surf", hp: 0), ko(5, side: 1, 3, next: 4),
            hit(6, by: 1, 4, on: 1, "shadow-ball", hp: 0), ko(6, side: 0, 1, next: 2),
            hit(7, by: 0, 2, on: 4, "shadow-ball", hp: 0), ko(7, side: 1, 4, next: 5),
            hit(8, by: 1, 5, on: 2, "waterfall", hp: 40), hit(8, by: 0, 2, on: 5, "thunderbolt", hp: 0),
            [GymFixtures.event(8, "faint", side: 1, member: 5),
             GymFixtures.event(8, GymBattleEvent.finale, side: 1, member: 6),
             GymFixtures.event(8, "switch", side: 1, member: 6, hp: 100)],
        ]
        return opening + fight.flatMap { $0 }
    }

    /// Pikachu beats Wartortle and falls to Seadra; Lapras comes in and finishes Seadra.
    static func events(_ language: AppLanguage) -> [[String: Any]] {
        func move(_ turn: Int, side: Int, member: Int, _ id: String) -> [String: Any] {
            Self.move(turn, side: side, member: member, id, language)
        }
        func damage(_ turn: Int, side: Int, member: Int, hp: Int) -> [String: Any] {
            GymFixtures.event(turn, "damage", side: side, member: member, hp: hp)
        }
        return [
            GymFixtures.event(0, "switch", side: 0, member: 0, hp: 100),
            GymFixtures.event(0, "switch", side: 1, member: 0, hp: 100),
            move(1, side: 0, member: 0, "thunderbolt"), damage(1, side: 1, member: 0, hp: 40),
            move(1, side: 1, member: 0, "bubble-beam"), damage(1, side: 0, member: 0, hp: 62),
            move(2, side: 0, member: 0, "thunderbolt"), damage(2, side: 1, member: 0, hp: 0),
            GymFixtures.event(2, "faint", side: 1, member: 0),
            GymFixtures.event(2, "switch", side: 1, member: 1, hp: 100),
            move(3, side: 1, member: 1, "hydro-pump"), damage(3, side: 0, member: 0, hp: 15),
            move(3, side: 0, member: 0, "thunderbolt"), damage(3, side: 1, member: 1, hp: 30),
            move(4, side: 1, member: 1, "hydro-pump"), damage(4, side: 0, member: 0, hp: 0),
            GymFixtures.event(4, "faint", side: 0, member: 0),
            GymFixtures.event(4, "switch", side: 0, member: 1, hp: 100),
            move(5, side: 0, member: 1, "body-slam"), damage(5, side: 1, member: 1, hp: 0),
            GymFixtures.event(5, "faint", side: 1, member: 1),
        ]
    }
}

private struct ReadmeTowerProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}
