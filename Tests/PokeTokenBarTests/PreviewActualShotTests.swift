import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct ShotLines: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        func line(_ tree: EvoNode, _ rarity: Rarity) throws -> EvoLine {
            func ids(_ node: EvoNode) -> [Int] { [node.speciesID] + node.children.flatMap(ids) }
            var names: [Int: [String: String]] = [:]
            for id in ids(tree) { names[id] = try SpeciesFacts.names(id) }
            return EvoLine(baseID: tree.speciesID, tree: tree, rarity: rarity, names: names)
        }
        let trade = [EvoMethod(trigger: "trade", item: nil)]
        switch baseSpeciesID {
        case 74:
            return try line(EvoNode(speciesID: 74, children: [
                EvoNode(speciesID: 75, children: [EvoNode(speciesID: 76, children: [], methods: trade)]),
            ]), .common)
        case 95:
            return try line(EvoNode(speciesID: 95, children: [
                EvoNode(speciesID: 208, children: [], methods: [EvoMethod(trigger: "trade", item: nil,
                                                                          heldItem: "metal-coat")]),
            ]), .common)
        case 848, 744:
            return try line(EvoNode(speciesID: baseSpeciesID, children: [EvoNode(speciesID: baseSpeciesID + 1,
                                                                                children: [])]), .uncommon)
        case 147:
            return try line(EvoNode(speciesID: 147, children: [EvoNode(speciesID: 148, children: [
                EvoNode(speciesID: 149, children: []),
            ])]), .legendary)
        default:
            throw URLError(.badServerResponse)
        }
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

private let shotNow = Date(timeIntervalSince1970: 1_700_000_000)

/// Opt-in captures for the PR from synthetic saves: each preview the sweep fixed, as the app draws it.
///
///     PTB_PREVIEW_ACTUAL_SHOT_DIR=/tmp/shots PTB_PREVIEW_ACTUAL_SHOT_TAG=after swift test --filter PreviewActualShotTests
@MainActor
final class PreviewActualShotTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    nonisolated(unsafe) private var suites: [String] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    func testCapturePreviews() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let output = env["PTB_PREVIEW_ACTUAL_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_PREVIEW_ACTUAL_SHOT_DIR to write the PR screenshots")
        }
        let tag = env["PTB_PREVIEW_ACTUAL_SHOT_TAG"] ?? "after"
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try await captureTheTradeBanners(to: directory, tag: tag)
        try await captureThePrizeSheet(to: directory, tag: tag)
        try await captureTheCandyPreview(to: directory, tag: tag)
        try await captureTheHomeLines(to: directory, tag: tag)
    }

    private func store(_ configure: (inout CompanionState) throws -> Void) throws -> CompanionStore {
        var state = CompanionState()
        state.installBaselineSet = true
        state.language = .en
        try configure(&state)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("preview-shot-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        paths.append(dir)
        let file = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let suite = TestScratch.suiteName("preview-shot")
        suites.append(suite)
        return CompanionStore(provider: ShotLines(), clock: { shotNow }, fileURL: file, rng: SeededRNG(seed: 3),
                              dittoDisguiseRollingEnabled: false,
                              defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
    }

    private func entry(id: String, chain: [Int], form: PokemonForm? = nil, gender: PokemonGender) throws -> DexEntry {
        var profile = PokemonProfile.generate(seed: 11, instanceID: id)
        profile.level = 50
        profile.gender = gender
        var names: [Int: [String: String]] = [:]
        for species in chain { names[species] = try SpeciesFacts.names(species) }
        return DexEntry(id: id, baseID: chain[0], finalID: chain.last!, chainOrder: chain, rarity: .common,
                        caughtAt: Date(timeIntervalSince1970: 100), isShiny: false, nature: .adamant,
                        profile: profile, names: names, form: form)
    }

    private func captureTheTradeBanners(to directory: URL, tag: String) async throws {
        let alola = PokemonForm("alola")
        for (species, form, female) in [(76, alola as PokemonForm?, false), (76, nil, false), (208, nil, true)] {
            _ = await SpriteLoader.image(speciesID: species, animated: true, form: form, female: female)
            _ = await SpriteLoader.image(speciesID: species, form: form, female: female)
        }
        let traded = try store { $0.dex = [try entry(id: "mine", chain: [95], gender: .male)] }
        let theirs = try entry(id: "theirs", chain: [74, 75], form: alola, gender: .male)
        let item = TradePoolEntry(id: theirs.id, pokemonID: 75, level: 50, shiny: false, name: "Graveler", entry: theirs)
        let body = try JSONSerialization.data(withJSONObject: ["ok": true, "trades": ["deliveries": [[
            "trade_id": "t1", "give_id": "mine", "from_name": "Sam",
            "receive": try JSONSerialization.jsonObject(with: JSONEncoder().encode(item)),
        ]]]])
        traded.applyTrades(try TradeSyncReply.decode(body).deliveries)
        await traded.resolveTradeEvolutions()
        try await capture(TradeArrivalBanner(store: traded), height: 80,
                          to: directory.appendingPathComponent("trade-banner-alolan-golem-\(tag).png"))

        let corded = try store { state in
            state.dex = [try self.entry(id: "o", chain: [95], gender: .female)]
            state.inventory[ItemKind.linkingCord.rawValue] = 1
            state.heldItems["o"] = ItemKind.metalCoat.rawValue
        }
        _ = await corded.useLinkingCord(on: "o")
        try await capture(TradeArrivalBanner(store: corded), height: 80,
                          to: directory.appendingPathComponent("trade-banner-female-steelix-\(tag).png"))
    }

    private func captureThePrizeSheet(to directory: URL, tag: String) async throws {
        let kanto = try XCTUnwrap(GymFixtures.catalog(hidden: true).region("kanto"))
        let boss = try XCTUnwrap(kanto.hidden)
        _ = await SpriteLoader.image(speciesID: 1024)
        let won = try GymBattleOutcome.decode(GymFixtures.outcomeData(
            gymID: boss.id, kind: "hidden", won: true, turns: 18,
            teams: (fighters([(25, "Pikachu")], hp: [40]),
                    fighters(boss.team.map { ($0, "") }, hp: boss.team.map { _ in 0 }))))
        let owner = try store { $0.inventory[ItemKind.stellarCrystal.rawValue] = 1 }
        let reward = GymReward(region: "paldea", battleID: boss.id, kind: .hiddenBoss, tmMoveID: nil,
                               badges: GymBadges())
        let shown = owner.applyGymReward(reward, trainer: "Hidden", region: "Paldea")
        let l = L(.en)
        try await capture(GymResultView(record: GymFightRecord(opponent: boss, outcome: won, reward: shown),
                                        language: .en, l: l, regionName: "Paldea",
                                        tmName: { _ in nil }, primaryTitle: nil, busy: false,
                                        onPrimary: {}, onClose: {}),
                          height: 460, to: directory.appendingPathComponent("prize-sheet-owned-crystal-\(tag).png"))
    }

    private func fighters(_ team: [(Int, String)], hp: [Int?]) -> [[String: Any]] {
        zip(team, hp).map { GymFixtures.fighter($0.0, name: $0.1, hp: $1) }
    }

    private func raising(_ baseID: Int, plan: [Int], form: PokemonForm?, nature: PokemonNature,
                         configure: (inout CompanionState) -> Void = { _ in }) async throws -> CompanionStore {
        let s = try store { state in
            state.active = MonState(baseID: baseID, pathIDs: [baseID], plannedPathIDs: plan, stageIndex: 0,
                                    usedAtStage: 0, rarity: .uncommon, totalForms: plan.count, nature: nature,
                                    profile: PokemonProfile.generate(seed: 3, instanceID: "a"), form: form)
            configure(&state)
        }
        try await waitUntil("the line to load") {
            if s.currentLine != nil { return true }
            s.update(todayTokensByProvider: [:], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                     limitWarning: false, hasUsageData: false)
            return false
        }
        return s
    }

    private func captureTheCandyPreview(to directory: URL, tag: String) async throws {
        let s = try await raising(147, plan: [147, 148, 149], form: nil, nature: .hardy) { state in
            state.active?.rarity = .legendary
            state.active?.usedAtStage = 12_000_000
            state.inventory[ItemKind.rareCandy.rawValue] = 3
            state.inventory[ItemKind.everstone.rawValue] = 0
            state.heldItems["a"] = ItemKind.everstone.rawValue
        }
        try await capture(BagView(store: s, nav: PopoverNavigation(), initialCategory: .growth).environment(s),
                          height: 360, to: directory.appendingPathComponent("bag-candy-everstone-\(tag).png"))
    }

    private func captureTheHomeLines(to directory: URL, tag: String) async throws {
        let lowKey = PokemonForm("low-key"), dusk = PokemonForm("dusk")
        for (species, form) in [(848, nil), (849, lowKey), (849, nil), (744, PokemonForm("own-tempo")),
                                (745, dusk), (745, nil)] as [(Int, PokemonForm?)] {
            _ = await SpriteLoader.image(speciesID: species, form: form)
        }
        for (name, base, form, nature) in [("toxel-modest", 848, nil, PokemonNature.modest),
                                           ("rockruff-own-tempo", 744, PokemonForm("own-tempo"), .hardy)] {
            let s = try await raising(base, plan: [base, base + 1], form: form, nature: nature)
            let names = Dictionary(uniqueKeysWithValues: try [base, base + 1].map { ($0, try SpeciesFacts.names($0)["en"] ?? "") })
            let line = EvoLineView(nodes: s.lineNodes, mysteryLabel: s.l.unknownNextEvolution, language: .en,
                                   thumb: 64, names: names, maxWidth: 320, form: s.currentForm)
            try await capture(line.padding(16), height: 130,
                              to: directory.appendingPathComponent("home-line-\(name)-\(tag).png"))
        }
    }

    private func capture<V: View>(_ view: V, height: CGFloat, to file: URL) async throws {
        let size = NSSize(width: PopoverMetrics.contentWidth, height: height)
        try await OffscreenRender.capture(view.frame(width: size.width, height: size.height, alignment: .top)
            .background(Color.white)
            .environment(\.colorScheme, .light)
            .environment(\.locale, AppLanguage.en.displayLocale),
            size: size, appearance: .aqua, to: file)
    }
}
