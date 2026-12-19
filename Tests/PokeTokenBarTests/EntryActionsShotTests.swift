import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

/// Opt-in: draws Onix's party actions with room in the lineup and with a full one.
@MainActor
final class EntryActionsShotTests: XCTestCase {
    func testCapturePartyPopover() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_ENTRY_ACTIONS_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_ENTRY_ACTIONS_SHOT_DIR")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for id in [5, 6, 25, 95, 133, 130, 131, 132] { _ = await SpriteLoader.image(speciesID: id) }
        _ = await SpriteLoader.image(speciesID: 25, shiny: true)
        for language in [AppLanguage.ko, .en, .ja] {
            for full in [false, true] {
                let suite = TestScratch.suiteName("entry-actions-pr")
                let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
                defer { defaults.removePersistentDomain(forName: suite) }
                let (store, cleanup) = try BoxDexFixture.makeStore(language: language, mutate: { state in
                    for index in 1...3 {
                        let species = 129 + index
                        var profile = PokemonProfile.generate(seed: UInt64(species), instanceID: "box-\(index)")
                        profile.level = 30
                        state.dex.append(DexEntry(id: "box-\(index)", baseID: species, finalID: species,
                                                  chainOrder: [species], rarity: .common,
                                                  caughtAt: Date(timeIntervalSince1970: 1_700_000_700),
                                                  profile: profile, names: [species: ["en": "Box \(index)"]]))
                    }
                }, defaults: defaults)
                defer { cleanup() }
                for id in [BoxDexFixture.pikachuID, BoxDexFixture.onixID] { XCTAssertTrue(store.addToParty(entryID: id)) }
                let battle = BattleEntryStore(defaults: defaults)
                let picks = full ? [BoxDexFixture.pikachuID, BoxDexFixture.charizardID, BoxDexFixture.eeveeID,
                                    "box-1", "box-2", "box-3"] : [BoxDexFixture.pikachuID]
                picks.forEach { XCTAssertTrue(battle.add($0)) }
                let index = try XCTUnwrap(store.state.party.firstIndex(of: BoxDexFixture.onixID))
                let view = VStack(alignment: .leading, spacing: Spacing.md) {
                    PartyBallRow(store: store, crowd: PetCrowd())
                    PartyMemberActions(store: store, id: BoxDexFixture.onixID, index: index,
                                       count: store.state.party.count, battleEntry: battle) {}
                        .ptbPanel()
                }
                .padding(12)
                .ptbCard()
                .padding(PopoverMetrics.padding)
                .environment(store).environment(battle)
                .environment(\.locale, language.displayLocale)
                let size = NSSize(width: 320, height: 240)
                try await OffscreenRender.capture(view.frame(width: size.width, height: size.height, alignment: .top)
                    .background(Color(nsColor: .windowBackgroundColor))
                    .environment(\.colorScheme, .dark),
                    size: size, appearance: .darkAqua, scale: 2,
                    to: dir.appendingPathComponent("\(language.rawValue)-party-popover\(full ? "-lineup-full" : "").png"))
            }
        }
    }
}
