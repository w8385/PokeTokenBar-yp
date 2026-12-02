import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct Batch3ShotProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { try await BoxDexProvider().line(baseSpeciesID: baseSpeciesID) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails {
        let ability = [741: "dancer", 800: "prism-armor", 718: "aura-break", 791: "full-metal-body"][speciesID] ?? "blaze"
        return try SpeciesFacts.details(speciesID, abilities: [.init(name: ability, slot: 1, isHidden: false)])
    }
}

/// PokéAPI names of the abilities and forms on these pages, so the shots do not wait on the network.
private struct Batch3ShotNames: PokemonNameProviding {
    static let table: [String: [String: String]] = [
        "718": ["ko": "50%폼", "en": "50% Forme"], "10340": ["ko": "10%폼", "en": "10% Forme"],
        "10220": ["ko": "10%폼", "en": "10% Forme"], "10221": ["ko": "50%폼", "en": "50% Forme"],
        "741": ["ko": "이글이글스타일", "en": "Baile Style"], "10225": ["ko": "파칙파칙스타일", "en": "Pom-Pom Style"],
        "10226": ["ko": "훌라훌라스타일", "en": "Pa’u Style"], "10227": ["ko": "하늘하늘스타일", "en": "Sensu Style"],
        "10314": ["ko": "황혼의 갈기", "en": "Dusk Mane"], "10315": ["ko": "새벽의 날개", "en": "Dawn Wings"],
        "power-construct": ["ko": "스웜체인지", "en": "Power Construct"], "aura-break": ["ko": "오라브레이크", "en": "Aura Break"],
        "dancer": ["ko": "무희", "en": "Dancer"], "prism-armor": ["ko": "프리즘아머", "en": "Prism Armor"],
        "full-metal-body": ["ko": "메탈프로텍트", "en": "Full Metal Body"], "blaze": ["ko": "맹화", "en": "Blaze"],
    ]
    func names(for resource: PokemonNameResource) async throws -> [String: String] {
        try XCTUnwrap(Self.table[resource.name], resource.name)
    }
}

/// The Shop cards and Box pages of Oricorio, Necrozma and Zygarde with their key items, for the PR. Writes only when
/// `PTB_PARITY_SHOT_DIR` is set.
@MainActor
final class FormKeyItemsBatch3ShotTests: XCTestCase {
    private static let species: [(String, Int, String, String)] = [
        ("oricorio", 741, "춤추새", "Oricorio"), ("necrozma", 800, "네크로즈마", "Necrozma"),
        ("zygarde", 718, "지가르데", "Zygarde"), ("solgaleo", 791, "솔가레오", "Solgaleo")]

    func testCaptureFormKeyItemsBatch3() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_PARITY_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_PARITY_SHOT_DIR")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let sprites = ProcessInfo.processInfo.environment["PTB_PARITY_SPRITE_DIR"] {
            for file in try FileManager.default.contentsOfDirectory(atPath: sprites) where file.hasSuffix(".png") {
                let image = try XCTUnwrap(NSImage(contentsOfFile: sprites + "/" + file))
                pinSprite(image, at: SpriteLoader.cacheDir.appendingPathComponent(file).path as NSString)
            }
        }
        for name in Batch3ShotNames.table.keys {
            let kind: PokemonNameResource.Kind = Int(name) == nil ? .ability : .pokemonForm
            _ = await PokemonNameDisplayStore.shared.load(.init(kind: kind, name: name), provider: Batch3ShotNames())
        }
        let zygardite = try XCTUnwrap(MegaStone.stone(slug: "zygardite"))
        for language in [AppLanguage.ko, .en] {
            let suffix = language == .ko ? "-ko" : "-en"
            let store = try await makeStore(language: language, zygardite: zygardite)
            let cards = VStack(spacing: 10) {
                ForEach([ItemKind.redNectar, .yellowNectar, .pinkNectar, .purpleNectar, .nSolarizer, .nLunarizer,
                         .zygardeCube], id: \.self) { ShopItemCard(store: store, kind: $0) }
            }
            try await capture(cards.environment(store), height: 1000, to: dir.appendingPathComponent("shop-cards\(suffix).png"))

            for after in [false, true] {
                for nectar in [ItemKind.redNectar, .yellowNectar, .pinkNectar, .purpleNectar] {
                    store.state.inventory[nectar.rawValue] = after ? 1 : nil
                }
                setForm(store, "oricorio", after ? "sensu" : nil)
                try await captureBox(store, "oricorio", to: dir.appendingPathComponent(
                    "box-oricorio-\(after ? "after" : "before")\(suffix).png"))
            }
            for after in [false, true] {
                setOwned(store, "solgaleo", after)
                setForm(store, "necrozma", after ? "dusk" : nil)
                try await captureBox(store, "necrozma", to: dir.appendingPathComponent(
                    "box-necrozma-\(after ? "after" : "before")\(suffix).png"))
            }
            setOwned(store, "solgaleo", false)
            setForm(store, "necrozma", nil)
            let controls = BoxTrainingControls(store: store, individualID: "necrozma", speciesID: 800,
                                               message: .constant(L(language).trainingNeedsPartner(791)), onChange: {})
            try await capture(controls.environment(store), height: 420,
                              to: dir.appendingPathComponent("box-necrozma-no-partner\(suffix).png"))
            for after in [false, true] {
                setForm(store, "zygarde", after ? "fifty-power-construct" : nil)
                try await captureBox(store, "zygarde", to: dir.appendingPathComponent(
                    "box-zygarde-\(after ? "after" : "before")\(suffix).png"))
            }
        }
    }

    private func setForm(_ store: CompanionStore, _ id: String, _ form: String?) {
        guard let index = store.state.dex.firstIndex(where: { $0.id == id }) else { return }
        store.state.dex[index].form = form.map { PokemonForm($0) }
    }

    private func setOwned(_ store: CompanionStore, _ id: String, _ owned: Bool) {
        guard let index = store.state.dex.firstIndex(where: { $0.id == id }) else { return }
        store.state.dex[index].releasedAt = owned ? nil : Date(timeIntervalSince1970: 1_700_001_000)
    }

    private func captureBox(_ store: CompanionStore, _ id: String, to file: URL) async throws {
        let individual = try XCTUnwrap(store.boxIndividual(id: id))
        try await capture(BoxDetailView(store: store, individual: individual, navigation: PopoverNavigation(), onBack: {})
            .environment(store), height: 1150, to: file)
    }

    private func makeStore(language: AppLanguage, zygardite: MegaStone) async throws -> CompanionStore {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("form-tools3-\(UUID()).json")
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        var state = BoxDexFixture.state(language: language)
        for kind in [ItemKind.nSolarizer, .zygardeCube, .ultranecroziumZ] { state.inventory[kind.rawValue] = 1 }
        state.inventory[zygardite.inventoryKey] = 1
        for (offset, (id, speciesID, ko, en)) in Self.species.enumerated() {
            var profile = PokemonProfile.generate(seed: UInt64(speciesID), instanceID: id)
            profile.level = 70
            state.dex.append(DexEntry(id: id, baseID: speciesID, finalID: speciesID, chainOrder: [speciesID],
                                      rarity: .legendary, caughtAt: Date(timeIntervalSince1970: 1_700_000_700 + Double(offset)),
                                      nature: .timid, profile: profile, names: [speciesID: ["ko": ko, "en": en]]))
        }
        try JSONEncoder().encode(state).write(to: file)
        let store = CompanionStore(provider: Batch3ShotProvider(), fileURL: file)
        for id in [741, 800, 718, 791] { await store.loadPokemonDetails(speciesID: id) }
        await store.loadFormNames([741, 800, 718].flatMap { PokemonForm.nameResources(speciesID: $0) })
        XCTAssertTrue(store.equip(.ultranecroziumZ, to: "necrozma"))
        XCTAssertTrue(store.equip(zygardite, to: "zygarde"))
        store.update(todayTokensByProvider: ["test": 0], todayDate: "d1", monthTotal: 0, burnTier: .idle,
                     limitWarning: false, hasUsageData: true)
        try await waitUntil("the raised line to load") { store.currentLine != nil }
        return store
    }

    private func capture<V: View>(_ view: V, height: CGFloat, to file: URL) async throws {
        let size = NSSize(width: PopoverMetrics.contentWidth, height: height)
        try await OffscreenRender.capture(view.frame(width: size.width, height: size.height, alignment: .top)
            .background(Color.white)
            .environment(\.colorScheme, .light),
            size: size, appearance: .aqua, scale: 2, to: file)
    }
}
