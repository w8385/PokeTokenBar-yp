import XCTest
@testable import PokeTokenBar

private let tradeMethod = [EvoMethod(trigger: "trade", item: nil)]
private let levelUpMethod = [EvoMethod(trigger: "level-up", item: nil)]

private struct ArrivalLines: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        switch baseSpeciesID {
        case 74:
            return EvoLine(baseID: 74, tree: EvoNode(speciesID: 74, children: [
                EvoNode(speciesID: 75, children: [EvoNode(speciesID: 76, children: [], methods: tradeMethod)],
                        methods: levelUpMethod),
            ]), rarity: .common, names: [74: ["en": "Geodude"], 75: ["en": "Graveler"], 76: ["en": "Golem"]])
        case 95:
            return EvoLine(baseID: 95, tree: EvoNode(speciesID: 95, children: [
                EvoNode(speciesID: 208, children: [],
                        methods: [EvoMethod(trigger: "trade", item: nil, heldItem: "metal-coat")]),
            ]), rarity: .common, names: [95: ["en": "Onix"], 208: ["en": "Steelix"]])
        default:
            throw URLError(.badServerResponse)
        }
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

@MainActor
final class TradeArrivalSpriteTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    nonisolated(unsafe) private var suites: [String] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    private func makeStore(_ configure: (inout CompanionState) -> Void) throws -> CompanionStore {
        var state = CompanionState()
        state.installBaselineSet = true
        state.language = .en
        configure(&state)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("arrival-sprite-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        paths.append(dir)
        let url = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: url)
        let suite = TestScratch.suiteName("arrival-sprite")
        suites.append(suite)
        return CompanionStore(provider: ArrivalLines(), fileURL: url, rng: SeededRNG(seed: 3),
                              dittoDisguiseRollingEnabled: false,
                              defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
    }

    private func entry(id: String, base: Int, final: Int, chain: [Int], form: PokemonForm? = nil,
                       gender: PokemonGender) -> DexEntry {
        var profile = PokemonProfile.generate(seed: 11, instanceID: id)
        profile.level = 50
        profile.gender = gender
        return DexEntry(id: id, baseID: base, finalID: final, chainOrder: chain, rarity: .common,
                        caughtAt: Date(timeIntervalSince1970: 100), isShiny: false, nature: .adamant,
                        profile: profile, names: [final: ["en": "x"]], form: form)
    }

    private func delivery(giving give: String, receiving wire: DexEntry) throws -> TradeDelivery {
        let item = TradePoolEntry(id: wire.id, pokemonID: wire.finalID, level: 50, shiny: wire.isShiny,
                                  name: "Graveler", entry: wire)
        let json: [String: Any] = [
            "trade_id": "t1", "give_id": give, "from_name": "Sam",
            "receive": try JSONSerialization.jsonObject(with: JSONEncoder().encode(item)),
        ]
        let body = try JSONSerialization.data(withJSONObject: ["ok": true, "trades": ["deliveries": [json]]])
        return try XCTUnwrap(TradeSyncReply.decode(body).deliveries.first)
    }

    func testTheBannerDrawsAnAlolanArrivalAndItsTradeEvolutionInTheAlolanForm() async throws {
        let alola = PokemonForm("alola")
        let mine = entry(id: "mine", base: 95, final: 95, chain: [95], gender: .male)
        let theirs = entry(id: "theirs", base: 74, final: 75, chain: [74, 75], form: alola, gender: .male)
        let store = try makeStore { $0.dex = [mine] }

        store.applyTrades([try delivery(giving: "mine", receiving: theirs)])
        let arrived = try XCTUnwrap(store.tradeArrival)
        XCTAssertEqual(arrived.sprite.speciesID, 75)
        XCTAssertEqual(arrived.sprite.form, alola)

        await store.resolveTradeEvolutions()
        let evolved = try XCTUnwrap(store.tradeArrival)
        XCTAssertEqual(evolved.sprite.speciesID, 76)
        XCTAssertEqual(evolved.sprite.form, alola)
        XCTAssertEqual(store.state.dex.first { $0.releasedAt == nil }?.form, evolved.sprite.form)
    }

    func testTheBannerDrawsAFemaleCordEvolutionAsFemale() async throws {
        let store = try makeStore { state in
            state.dex = [self.entry(id: "o", base: 95, final: 95, chain: [95], gender: .female)]
            state.inventory[ItemKind.linkingCord.rawValue] = 1
            state.heldItems["o"] = ItemKind.metalCoat.rawValue
        }

        let result = await store.useLinkingCord(on: "o")

        XCTAssertEqual(result, .evolved)
        let arrival = try XCTUnwrap(store.tradeArrival)
        XCTAssertNil(arrival.fromName)
        XCTAssertEqual(arrival.sprite.speciesID, 208)
        XCTAssertTrue(arrival.sprite.female)
        XCTAssertTrue(PokemonAssets.hasFemaleSprite(speciesID: 208, form: arrival.sprite.form))
    }
}
