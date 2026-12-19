import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct RayquazaShotProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 384, tree: EvoNode(speciesID: 384, children: []), rarity: .legendary,
                names: [384: ["ko": "레쿠쟈", "en": "Rayquaza"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails {
        try SpeciesFacts.details(speciesID)
    }
}

private let rayquazaMovesJSON = """
{"ok":true,"default":[349,200],"moves":[
 {"id":349,"name":"용의춤","type":"dragon","power":0,"damage_class":"status","accuracy":null,"level":1,"pp":20,"source":"level"},
 {"id":620,"name":"화룡점정","type":"flying","power":120,"damage_class":"physical","accuracy":100,"level":1,"pp":5,"source":"level"},
 {"id":200,"name":"역린","type":"dragon","power":120,"damage_class":"physical","accuracy":100,"level":1,"pp":10,"source":"level"},
 {"id":53,"name":"화염방사","type":"fire","power":90,"damage_class":"special","accuracy":100,"level":0,"pp":15,"source":"machine"}
]}
"""

/// Opt-in captures for the PR: a synthetic save with a Rayquaza that knows Dragon Ascent and holds nothing, leading
/// a Gengar that holds its Gengarite.
///
///     PTB_MEGA_RAYQUAZA_SCREENSHOT_DIR=/tmp/shots swift test --filter MegaRayquazaShotTests
@MainActor
final class MegaRayquazaShotTests: XCTestCase {
    func testCaptureBattleTabHomeAndBox() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_MEGA_RAYQUAZA_SCREENSHOT_DIR"] else {
            throw XCTSkip("Set PTB_MEGA_RAYQUAZA_SCREENSHOT_DIR to write the PR screenshots")
        }
        let directory = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let suite = TestScratch.suiteName("mega-rayquaza-shot")
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: scratch)
            defaults.removePersistentDomain(forName: suite)
        }

        let gengarite = try XCTUnwrap(MegaStone.stone(slug: "gengarite"))
        var state = CompanionState()
        state.language = .ko
        state.installBaselineSet = true
        state.usedSinceInstall = 9_000_000_000
        var rayquazaProfile = PokemonProfile.generate(seed: 384, instanceID: "rayquaza")
        rayquazaProfile.level = 70
        var rayquaza = DexEntry(baseID: 384, finalID: 384, chainOrder: [384], rarity: .legendary,
                                caughtAt: Date(timeIntervalSince1970: 1_700_000_000), profile: rayquazaProfile,
                                names: [384: ["ko": "레쿠쟈", "en": "Rayquaza"]])
        rayquaza.id = "rayquaza"
        var gengarProfile = PokemonProfile.generate(seed: 94, instanceID: "gengar")
        gengarProfile.level = 55
        var gengar = DexEntry(baseID: 92, finalID: 94, chainOrder: [92, 93, 94], rarity: .rare,
                              caughtAt: Date(timeIntervalSince1970: 1_700_000_100), profile: gengarProfile,
                              names: [94: ["ko": "팬텀", "en": "Gengar"]])
        gengar.id = "gengar"
        state.dex = [rayquaza, gengar]
        state.raisedEntryID = "rayquaza"
        state.heldItems = ["gengar": gengarite.inventoryKey]
        state.inventory = [MachineMove.inventoryKey(53): 1]
        let file = scratch.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let store = CompanionStore(provider: RayquazaShotProvider(), fileURL: file)
        await store.loadPokemonDetails(speciesID: 384)
        await store.loadPokemonDetails(speciesID: 94)

        let battle = BattleEntryStore(defaults: defaults)
        battle.bind(to: store)
        _ = battle.add("rayquaza")
        _ = battle.add("gengar")
        var moves: [Int] = []
        for (index, move) in [349, 620, 200, 53].enumerated() {
            battle.chooseMove(move, at: index, for: "rayquaza", pokemonID: 384, current: moves, isMachine: move == 53)
            moves = battle.chosenMoves(for: "rayquaza", pokemonID: 384)
        }
        XCTAssertEqual(moves, [349, 620, 200, 53])
        XCTAssertEqual(store.currentMegaSpriteID, MegaStone.rayquaza.megaID)
        for id in [384, MegaStone.rayquaza.megaID, 94, gengarite.megaID] {
            for animated in [false, true] { _ = await SpriteLoader.image(speciesID: id, animated: animated) }
        }
        let uploader = PartyUploader(
            tokenStore: PartyTokenStore(fileURL: scratch.appendingPathComponent("token")), defaults: defaults,
            appVersion: "shot", send: { _ in 200 },
            fetch: { request in
                (request.url?.path ?? "").hasSuffix("/v1/moves") ? (Data(rayquazaMovesJSON.utf8), 200) : (Data("{}".utf8), 404)
            },
            partySource: { [] })
        uploader.saveToken("synthetic-token")
        uploader.serverURL = "http://bot-host:8790"
        let nav = PopoverNavigation()

        try await capture(BattleView(store: store, navigation: nav, initialPickerQuery: "")
            .environment(uploader).environment(battle).environment(store),
                          to: directory.appendingPathComponent("battle-tab.png"), height: 620)
        try await capture(CompanionHeader(store: store),
                          to: directory.appendingPathComponent("home.png"), height: 300)
        let individual = try XCTUnwrap(store.boxIndividual(id: "rayquaza"))
        try await capture(BoxDetailView(store: store, individual: individual, navigation: nav, onBack: {})
            .environment(uploader).environment(battle).environment(store),
                          to: directory.appendingPathComponent("box-detail.png"), height: 1_100)
    }

    private func capture<V: View>(_ view: V, to file: URL, height: CGFloat) async throws {
        let size = NSSize(width: PopoverMetrics.contentWidth, height: height)
        try await OffscreenRender.capture(view.frame(width: size.width, height: size.height, alignment: .top)
            .background(Color.white)
            .environment(\.colorScheme, .light)
            .environment(\.locale, AppLanguage.ko.displayLocale),
            size: size, appearance: .aqua, to: file)
    }
}
