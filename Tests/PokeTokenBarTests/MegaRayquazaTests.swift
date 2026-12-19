import XCTest
@testable import PokeTokenBar

private struct RayquazaProvider: PokeProviding, PokemonDetailProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails {
        try SpeciesFacts.details(speciesID)
    }
}

/// Mirrors the bot's `move_mega_form_id` and its one-Mega-per-side slot (`bot/tests/test_mega.py`,
/// `bot/tests/test_champion_items.py`).
@MainActor
final class MegaRayquazaTests: XCTestCase {
    private let gengarite = MegaStone.stone(slug: "gengarite")!
    private let charizarditeX = MegaStone.stone(slug: "charizardite-x")!
    private var cleanups: [() -> Void] = []

    override func tearDown() {
        cleanups.forEach { $0() }
        cleanups = []
        super.tearDown()
    }

    private func entry(_ finalID: Int, id: String) -> DexEntry {
        var profile = PokemonProfile.generate(seed: UInt64(finalID), instanceID: id)
        profile.level = 60
        var entry = DexEntry(baseID: finalID, finalID: finalID, chainOrder: [finalID], rarity: .rare,
                             caughtAt: Date(timeIntervalSince1970: 1_700_000_000), profile: profile)
        entry.id = id
        return entry
    }

    /// Rayquaza, Gengar and Charizard graduates; `battle` is bound to `store` like the app binds them.
    private func make(held: [String: String] = [:], raised: String? = nil,
                      friends: [String] = []) throws -> (CompanionStore, BattleEntryStore) {
        var state = CompanionState()
        state.installBaselineSet = true
        state.dex = [entry(384, id: "rayquaza"), entry(94, id: "gengar"), entry(6, id: "zard"),
                     entry(382, id: "kyogre"), entry(TeraForm.terapagos, id: "terapagos"),
                     entry(TeraForm.ogerpon, id: "ogerpon")]
        state.heldItems = held
        state.raisedEntryID = raised
        state.party = friends
        let suite = TestScratch.suiteName("mega-rayquaza")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(suite).json")
        try JSONEncoder().encode(state).write(to: url)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        cleanups.append {
            try? FileManager.default.removeItem(at: url)
            defaults.removePersistentDomain(forName: suite)
        }
        let store = CompanionStore(provider: RayquazaProvider(), clock: { Date(timeIntervalSince1970: 1_700_000_000) },
                                   fileURL: url, rng: SeededRNG(seed: 1))
        let battle = BattleEntryStore(defaults: defaults)
        battle.bind(to: store)
        return (store, battle)
    }

    private func choose(_ moves: [Int], in battle: BattleEntryStore) {
        battle.resetMoves(for: "rayquaza")
        var current: [Int] = []
        for (index, move) in moves.enumerated() {
            battle.chooseMove(move, at: index, for: "rayquaza", pokemonID: 384, current: current)
            current = battle.chosenMoves(for: "rayquaza", pokemonID: 384)
        }
        XCTAssertEqual(current, moves)
    }

    private func lineup(_ ids: [String], _ store: CompanionStore, _ battle: BattleEntryStore) -> [BattleCandidate] {
        ids.forEach { _ = battle.add($0) }
        return BattleEntry.lineup(state: store.state, slots: battle.slots)
    }

    /// The forms each lineup row is drawn in, the way the Battle tab asks for them.
    private func rowForms(_ ids: [String], _ store: CompanionStore, _ battle: BattleEntryStore,
                          benched: Set<String> = []) -> [String: BattleStatPreview.Forms] {
        let fighters = lineup(ids, store, battle)
        let holder = BattleStatPreview.megaSlotHolder(in: fighters, benched: benched, store: store)
        return Dictionary(uniqueKeysWithValues: fighters.map { fighter in
            (fighter.id, BattleStatPreview.forms(for: fighter, speciesID: fighter.speciesID,
                                                 megaSlotTaken: holder != nil && holder != fighter.id, in: store))
        })
    }

    func testMegaRayquazaIsNotAStoneTheShopOrTowerCanOffer() {
        XCTAssertFalse(MegaStone.all.contains(MegaStone.rayquaza))
        XCTAssertNil(MegaStone.stone(inventoryKey: MegaStone.rayquaza.inventoryKey))
        XCTAssertEqual(MegaStone.rayquaza.megaID, 10079)
        XCTAssertEqual(MegaStone.rayquaza.types, ["dragon", "flying"])
        XCTAssertEqual(MegaStone.rayquaza.stats, [105, 180, 100, 180, 100, 115])
        XCTAssertEqual(MegaStone.rayquaza.abilityName(in: .en), "Delta Stream")
        XCTAssertEqual(MegaStone.rayquaza.abilityName(in: .ko), "델타스트림")
        XCTAssertNil(MegaStone.rayquaza.variantSuffix)
    }

    func testFormMirrorsTheBotRule() {
        let ascent = [MegaStone.dragonAscentMoveID]
        XCTAssertEqual(MegaStone.form(speciesID: 384, heldKey: nil, moves: ascent), MegaStone.rayquaza)
        XCTAssertEqual(MegaStone.form(speciesID: 384, heldKey: ItemKind.lifeOrb.rawValue, moves: ascent),
                       MegaStone.rayquaza, "life-orb is no Mega Stone")
        XCTAssertNil(MegaStone.form(speciesID: 384, heldKey: gengarite.inventoryKey, moves: ascent),
                     "gengarite is a Mega Stone, even on the wrong species")
        XCTAssertNil(MegaStone.form(speciesID: 384, heldKey: ItemKind.lifeOrb.rawValue, moves: [33]))
        XCTAssertNil(MegaStone.form(speciesID: 6, heldKey: nil, moves: ascent))
        XCTAssertEqual(MegaStone.form(speciesID: 94, heldKey: gengarite.inventoryKey, moves: []), gengarite)
    }

    func testDragonAscentWithNoItemDrawsMegaSpriteAndStatLine() async throws {
        let (store, battle) = try make()
        choose([349, 620, 200, 53], in: battle)
        await store.loadPokemonDetails(speciesID: 384)

        XCTAssertEqual(store.megaSpriteID(instanceID: "rayquaza", speciesID: 384), 10079)
        let fighter = try XCTUnwrap(lineup(["rayquaza"], store, battle).first)
        let lines = BattleStatPreview.lines(for: fighter, speciesID: 384, in: store)
        XCTAssertEqual(lines.map(\.form), [.normal, .mega])
        XCTAssertEqual(lines.last?.stats.map(\.base), MegaStone.rayquaza.stats)
        XCTAssertEqual(BattleStatPreview.types(for: fighter, speciesID: 384, in: store), ["dragon", "flying"])
    }

    func testDragonAscentWithAHeldMegaStoneStaysBase() async throws {
        let (store, battle) = try make(held: ["rayquaza": gengarite.inventoryKey])
        choose([620], in: battle)
        await store.loadPokemonDetails(speciesID: 384)

        XCTAssertNil(store.megaSpriteID(instanceID: "rayquaza", speciesID: 384))
        let fighter = try XCTUnwrap(lineup(["rayquaza"], store, battle).first)
        XCTAssertEqual(BattleStatPreview.lines(for: fighter, speciesID: 384, in: store).map(\.form), [.normal])
    }

    func testWithoutDragonAscentStaysBase() async throws {
        let (store, battle) = try make()
        XCTAssertNil(store.megaSpriteID(instanceID: "rayquaza", speciesID: 384), "no choice: the bot's defaults")
        choose([349, 200], in: battle)
        await store.loadPokemonDetails(speciesID: 384)

        XCTAssertNil(store.megaSpriteID(instanceID: "rayquaza", speciesID: 384))
        let fighter = try XCTUnwrap(lineup(["rayquaza"], store, battle).first)
        XCTAssertEqual(BattleStatPreview.lines(for: fighter, speciesID: 384, in: store).map(\.form), [.normal])
    }

    func testTheUploadAndTheDisplayReadTheSameMoves() throws {
        let (store, battle) = try make()
        choose([349, 620, 200], in: battle)
        let party = BattleEntry.party(state: store.state, slots: lineup(["rayquaza"], store, battle).map {
            BattleEntrySlot(instanceID: $0.id)
        }, moveChoices: battle.moveChoices, rentalSpeciesID: 1)
        XCTAssertEqual(party.first?.moves, store.battleMoveChoices["rayquaza"]?.moves)
        XCTAssertEqual(store.battleMoveChoices, battle.moveChoices)
    }

    func testASecondMegaAfterRayquazaShowsItsBaseForm() throws {
        let (store, battle) = try make(held: ["gengar": gengarite.inventoryKey])
        choose([620], in: battle)

        let forms = rowForms(["rayquaza", "gengar"], store, battle)
        XCTAssertEqual(forms["rayquaza"]?.mega, MegaStone.rayquaza)
        XCTAssertNil(forms["gengar"]?.mega)
    }

    func testOnlyTheFirstHolderOfASideEvolves() throws {
        let (store, battle) = try make(held: ["gengar": gengarite.inventoryKey, "zard": charizarditeX.inventoryKey])
        choose([620], in: battle)

        let forms = rowForms(["gengar", "zard", "rayquaza"], store, battle)
        XCTAssertEqual(forms["gengar"]?.mega, gengarite)
        XCTAssertNil(forms["zard"]?.mega)
        XCTAssertNil(forms["rayquaza"]?.mega)
    }

    func testAHolderFurtherBackEvolvesWhenTheLeadHasNoMega() throws {
        let (store, battle) = try make(held: ["gengar": gengarite.inventoryKey])
        choose([620], in: battle)

        let forms = rowForms(["zard", "rayquaza", "gengar"], store, battle)
        XCTAssertNil(forms["zard"]?.mega)
        XCTAssertEqual(forms["rayquaza"]?.mega, MegaStone.rayquaza)
        XCTAssertNil(forms["gengar"]?.mega)
    }

    func testABenchedHolderLeavesTheSlotToTheNextHolder() throws {
        let (store, battle) = try make(held: ["gengar": gengarite.inventoryKey])
        choose([620], in: battle)

        let forms = rowForms(["gengar", "rayquaza"], store, battle, benched: ["gengar"])
        XCTAssertEqual(forms["rayquaza"]?.mega, MegaStone.rayquaza)
    }

    func testAPrimalOrbAheadOfRayquazaTakesTheSlot() throws {
        let (store, battle) = try make(held: ["kyogre": ItemKind.blueOrb.rawValue])
        choose([620], in: battle)

        XCTAssertNil(rowForms(["kyogre", "rayquaza"], store, battle)["rayquaza"]?.mega)
    }

    func testAStellarTerapagosAheadOfRayquazaTakesTheSlot() throws {
        let (store, battle) = try make(held: ["terapagos": ItemKind.stellarCrystal.rawValue])
        choose([620], in: battle)

        let forms = rowForms(["terapagos", "rayquaza"], store, battle)
        XCTAssertNotNil(forms["terapagos"]?.tera)
        XCTAssertNil(forms["rayquaza"]?.mega)
    }

    func testAStellarTerapagosBehindRayquazaLosesItsStellarForm() throws {
        let (store, battle) = try make(held: ["terapagos": ItemKind.stellarCrystal.rawValue])
        choose([620], in: battle)

        let forms = rowForms(["rayquaza", "terapagos"], store, battle)
        XCTAssertEqual(forms["rayquaza"]?.mega, MegaStone.rayquaza)
        XCTAssertNil(forms["terapagos"]?.tera)
    }

    func testAMaskBehindRayquazaKeepsItsForm() throws {
        let (store, battle) = try make(held: ["ogerpon": ItemKind.hearthflameMask.rawValue])
        choose([620], in: battle)

        let forms = rowForms(["rayquaza", "ogerpon"], store, battle)
        XCTAssertEqual(forms["rayquaza"]?.mega, MegaStone.rayquaza)
        XCTAssertNotNil(forms["ogerpon"]?.tera)
    }

    func testTheRaisedSubjectFollowsTheMoveChoiceBothWays() throws {
        let (store, battle) = try make(raised: "rayquaza")
        XCTAssertNil(store.representativeSubject.megaSpriteID)

        choose([620], in: battle)
        XCTAssertEqual(store.currentMegaSpriteID, 10079)
        XCTAssertEqual(store.representativeSubject.megaSpriteID, 10079)

        battle.resetMoves(for: "rayquaza")
        XCTAssertNil(store.currentMegaSpriteID)
        XCTAssertNil(store.representativeSubject.megaSpriteID)
    }

    func testAFriendSubjectFollowsTheMoveChoiceBothWays() throws {
        let (store, battle) = try make(friends: ["rayquaza"])
        XCTAssertEqual(store.friendSubjects.map(\.megaSpriteID), [nil])

        choose([620], in: battle)
        XCTAssertEqual(store.friendSubjects.map(\.megaSpriteID), [10079])

        battle.resetMoves(for: "rayquaza")
        XCTAssertEqual(store.friendSubjects.map(\.megaSpriteID), [nil])
    }

    func testHintCopyNamesTheMoveAndTheStoneInEveryLanguage() {
        for language in AppLanguage.allCases {
            let hint = L(language).megaRayquazaHint
            XCTAssertFalse(hint.isEmpty, "\(language)")
        }
        XCTAssertTrue(L(.ko).megaRayquazaHint.contains("화룡점정"))
        XCTAssertTrue(L(.ko).megaRayquazaHint.contains("메가스톤"))
        XCTAssertTrue(L(.en).megaRayquazaHint.contains("Dragon Ascent"))
        XCTAssertTrue(L(.en).megaRayquazaHint.contains("Mega Stone"))
        XCTAssertTrue(L(.ja).megaRayquazaHint.contains("ガリョウテンセイ"))
        XCTAssertNotEqual(L(.ko).megaRayquazaHint, L(.en).megaRayquazaHint)
    }
}
