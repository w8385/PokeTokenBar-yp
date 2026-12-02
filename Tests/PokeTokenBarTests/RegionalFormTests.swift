import XCTest
@testable import PokeTokenBar

private struct OfflineProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

private let alola = PokemonForm("alola"), galar = PokemonForm("galar"), hisui = PokemonForm("hisui")
private let normal = PokemonForm("normal"), standard = PokemonForm("standard")
private let combat = PokemonForm("paldea-combat-breed"), blaze = PokemonForm("paldea-blaze-breed")
private let aqua = PokemonForm("paldea-aqua-breed")

/// Regional formes as PokéAPI files them: species, forme, `pokemon-form` id, variety (`pokemon`) id.
private let pokeAPIFormes: [(speciesID: Int, form: String, formID: Int, pokemonID: Int)] = [
    (19, "alola", 10193, 10091), (20, "alola", 10194, 10092), (26, "alola", 10202, 10100),
    (27, "alola", 10203, 10101), (28, "alola", 10204, 10102), (37, "alola", 10205, 10103),
    (38, "alola", 10206, 10104), (50, "alola", 10207, 10105), (51, "alola", 10208, 10106),
    (52, "alola", 10209, 10107), (52, "galar", 10320, 10161), (53, "alola", 10210, 10108),
    (58, "hisui", 10398, 10229), (59, "hisui", 10399, 10230), (74, "alola", 10211, 10109),
    (75, "alola", 10212, 10110), (76, "alola", 10213, 10111), (77, "galar", 10321, 10162),
    (78, "galar", 10322, 10163), (79, "galar", 10323, 10164), (80, "galar", 10324, 10165),
    (83, "galar", 10325, 10166), (88, "alola", 10214, 10112), (89, "alola", 10215, 10113),
    (100, "hisui", 10400, 10231), (101, "hisui", 10401, 10232), (103, "alola", 10216, 10114),
    (105, "alola", 10217, 10115), (110, "galar", 10326, 10167), (122, "galar", 10327, 10168),
    (128, "paldea-combat-breed", 10419, 10250), (128, "paldea-blaze-breed", 10420, 10251),
    (128, "paldea-aqua-breed", 10421, 10252), (144, "galar", 10328, 10169), (145, "galar", 10329, 10170),
    (146, "galar", 10330, 10171), (157, "hisui", 10402, 10233), (194, "paldea", 10422, 10253),
    (199, "galar", 10331, 10172), (211, "hisui", 10403, 10234), (215, "hisui", 10404, 10235),
    (222, "galar", 10332, 10173), (263, "galar", 10333, 10174), (264, "galar", 10334, 10175),
    (503, "hisui", 10405, 10236), (549, "hisui", 10406, 10237), (554, "galar", 10335, 10176),
    (555, "galar", 10336, 10177), (562, "galar", 10338, 10179), (570, "hisui", 10407, 10238),
    (571, "hisui", 10408, 10239), (618, "galar", 10339, 10180), (628, "hisui", 10409, 10240),
    (705, "hisui", 10410, 10241), (706, "hisui", 10411, 10242), (713, "hisui", 10412, 10243),
    (724, "hisui", 10413, 10244),
]

/// The PokéAPI evolution-chain root of each species above that does not start its own line.
private let chainRoots: [Int: Int] = [
    20: 19, 26: 172, 28: 27, 38: 37, 51: 50, 53: 52, 59: 58, 75: 74, 76: 74, 78: 77, 80: 79, 89: 88, 101: 100,
    103: 102, 105: 104, 110: 109, 122: 439, 157: 155, 199: 79, 264: 263, 503: 501, 549: 548, 555: 554, 571: 570,
    628: 627, 705: 704, 706: 704, 713: 712, 724: 722,
]

@MainActor
final class RegionalFormTests: XCTestCase {
    func testEveryRegionalFormeIsCataloguedWithItsPokeAPIIdsAndNoOther() {
        let regional = ["alola", "galar", "hisui", "paldea"]
        var catalogued: [String] = []
        for (speciesID, entries) in PokemonForm.catalog {
            for entry in entries where entry.kind == .stored && regional.contains(where: entry.form.rawValue.hasPrefix) {
                catalogued.append("\(speciesID) \(entry.form.rawValue) \(entry.formID) \(entry.pokemonID ?? 0)")
            }
        }
        XCTAssertEqual(catalogued.sorted(),
                       pokeAPIFormes.map { "\($0.speciesID) \($0.form) \($0.formID) \($0.pokemonID)" }.sorted())
    }

    func testARegionalFormeUploadsAsItsVarietyWithItsOwnBattleDataAndTheUsualLookAsTheSpecies() {
        for row in pokeAPIFormes {
            let form = PokemonForm(row.form), label = "#\(row.speciesID) \(row.form)"
            XCTAssertEqual(PokemonForm.formID(speciesID: row.speciesID, form: form), row.formID, label)
            XCTAssertEqual(PartyBuilder.member(speciesID: row.speciesID, form: form, shiny: false, profile: nil).pokemonID,
                           row.pokemonID, label)
            XCTAssertNotNil(FormBattleData.of(speciesID: row.speciesID, form: form, gender: nil), label)
            XCTAssertTrue(BattleInfo.spriteTarget(pokemonID: row.pokemonID)
                .map { $0.speciesID == row.speciesID && $0.form == form } == true, label)
            let usual = PokemonForm.forms(speciesID: row.speciesID).first
            XCTAssertEqual(PartyBuilder.member(speciesID: row.speciesID, form: usual, shiny: false, profile: nil).pokemonID,
                           row.speciesID, label)
            XCTAssertNil(FormBattleData.of(speciesID: row.speciesID, form: usual, gender: nil), label)
        }
    }

    func testTheVarietysAbilityIsUploadedNotTheSpecies() {
        func ability(_ speciesID: Int, _ form: PokemonForm?, slot: Int, hidden: Bool = false, own: String? = nil)
            -> String? {
            let profile = TrainingFixture.profile("p", slot: slot, hidden: hidden, ability: own)
            return PartyBuilder.member(speciesID: speciesID, form: form, shiny: false, profile: profile).ability
        }
        XCTAssertEqual(ability(26, alola, slot: 1, own: "static"), "surge-surfer")
        XCTAssertEqual(ability(26, normal, slot: 1, own: "static"), "static")
        XCTAssertEqual(ability(80, galar, slot: 1, own: "oblivious"), "quick-draw")
        XCTAssertEqual(ability(555, galar, slot: 3, hidden: true, own: "sheer-force"), "zen-mode")
        XCTAssertEqual(ability(128, blaze, slot: 3, hidden: true, own: "sheer-force"), "cud-chew")
        XCTAssertEqual(ability(83, galar, slot: 3, hidden: true, own: "defiant"), "scrappy")
    }

    func testAnEggHatchesARegionalFormeOneTimeInFourUntilItsFormesAreCollected() {
        XCTAssertEqual(share(19, alola), 0.25, accuracy: 1e-9)
        XCTAssertEqual(share(19, alola, collected: [normal]), 0.4, accuracy: 1e-9)
        XCTAssertEqual(share(19, alola, collected: [normal, alola]), 0.25, accuracy: 1e-9)
        XCTAssertEqual(share(52, alola), 0.125, accuracy: 1e-9)
        XCTAssertEqual(share(52, galar), 0.125, accuracy: 1e-9)
        XCTAssertEqual(share(128, combat) + share(128, blaze) + share(128, aqua), 0.25, accuracy: 1e-9)
        XCTAssertEqual(share(554, galar), 0.25, accuracy: 1e-9)
        XCTAssertEqual(PokemonForm.hatchForms(baseID: 554), [standard, galar])
        XCTAssertEqual(PokemonForm.hatchForms(baseID: 52), [normal, alola, galar])
    }

    func testTheEggOfEveryRegionalLineCanHatchItsFormes() {
        for row in pokeAPIFormes {
            let baseID = chainRoots[row.speciesID] ?? row.speciesID
            XCTAssertTrue(PokemonForm.hatchForms(baseID: baseID).contains(PokemonForm(row.form)),
                          "#\(row.speciesID) \(row.form) from #\(baseID)")
        }
    }

    func testAnEvolutionKeepsTheRegionalForme() {
        XCTAssertEqual(PokemonForm.resolved(baseID: 19, form: alola), alola)
        XCTAssertEqual(PartyBuilder.member(speciesID: 20, form: alola, shiny: false, profile: nil).pokemonID, 10092)
        XCTAssertNil(PokemonForm.resolved(speciesID: 172, form: alola), "Pichu has no Alolan forme")
        XCTAssertNil(PokemonForm.resolved(speciesID: 25, form: alola), "neither does Pikachu")
        XCTAssertEqual(PartyBuilder.member(speciesID: 26, form: alola, shiny: false, profile: nil).pokemonID, 10100)
        XCTAssertEqual(PartyBuilder.member(speciesID: 26, form: nil, shiny: false, profile: nil).pokemonID, 26)
        XCTAssertEqual(PartyBuilder.member(speciesID: 706, form: hisui, shiny: false, profile: nil).pokemonID, 10242)
    }

    func testARegionalVarietyCannotUseItsSpeciesMegaStone() throws {
        let slowbronite = try XCTUnwrap(MegaStone.stone(slug: "slowbronite"))
        let fixture = try TrainingFixture(self)
        var state = TrainingFixture.state(dex: [slowbro("galarian", galar), slowbro("kantonian", nil)])
        state.heldItems = ["galarian": slowbronite.inventoryKey, "kantonian": slowbronite.inventoryKey]
        try JSONEncoder().encode(state).write(to: fixture.url)
        let store = CompanionStore(provider: OfflineProvider(), fileURL: fixture.url, defaults: fixture.defaults)
        XCTAssertNil(store.megaForm(of: "galarian", speciesID: 80))
        XCTAssertEqual(store.megaForm(of: "kantonian", speciesID: 80), slowbronite)
        let raichuniteX = try XCTUnwrap(MegaStone.stone(slug: "raichunite-x"))
        XCTAssertNil(MegaStone.form(speciesID: 26, heldKey: raichuniteX.inventoryKey, moves: [], pokemonID: 10100))
        let foeGalarianSlowbro = BattleInfo.spriteTarget(pokemonID: 10165, heldItem: "slowbronite")
        XCTAssertEqual(foeGalarianSlowbro?.speciesID, 80)
        XCTAssertEqual(foeGalarianSlowbro?.form, galar)
    }

    func testFormeNamesPokeAPILacksComeFromTheOfficialLocalNames() {
        func label(_ speciesID: Int, _ form: PokemonForm, _ language: AppLanguage) -> String? {
            PokemonForm.label(speciesID: speciesID, form: form, language: language, names: PokemonNameDisplayStore())
        }
        XCTAssertEqual(label(215, hisui, .ko), "히스이의 모습")
        XCTAssertEqual(label(194, PokemonForm("paldea"), .de), "Paldea-Form")
        XCTAssertEqual(label(128, blaze, .es), "Forma de Paldea (Variedad Ardiente)")
        XCTAssertEqual(Set([combat, blaze, aqua].map { label(128, $0, .ja) }).count, 3)
        XCTAssertEqual(label(19, normal, .ko), L(.ko).normalForm)
        XCTAssertEqual(label(555, standard, .en), "Standard", "Standard Mode keeps its PokéAPI name")
    }

    func testOnlyHisuianSneaselHasFemaleArtAmongTheFormes() {
        func file(_ speciesID: Int, _ form: PokemonForm?) -> String {
            SpriteStore.spriteURL(speciesID: speciesID, animated: true, shiny: false, form: form, female: true)
                .pathComponents.suffix(3).joined(separator: "/")
        }
        XCTAssertEqual(file(215, hisui), "showdown/female/10235.gif")
        XCTAssertEqual(file(215, normal), "animated/female/215.gif")
        XCTAssertEqual(file(19, alola), "other/showdown/10091.gif")
        XCTAssertEqual(file(19, nil), "animated/female/19.gif")
    }

    func testASaveFromBeforeRegionalFormesKeepsItsPokemonAsTheUsualLook() throws {
        let fixture = try TrainingFixture(self)
        var state = TrainingFixture.state()
        state.dex = [entry("old-raticate", baseID: 19, chain: [19, 20], form: nil),
                     entry("alolan-raticate", baseID: 19, chain: [19, 20], form: alola),
                     entry("old-raichu", baseID: 172, chain: [172, 25, 26], form: nil)]
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        var dex = try XCTUnwrap(object["dex"] as? [[String: Any]])
        for index in dex.indices where dex[index]["id"] as? String != "alolan-raticate" { dex[index]["form"] = nil }
        object["dex"] = dex
        try JSONSerialization.data(withJSONObject: object).write(to: fixture.url)

        let loaded = CompanionStore(provider: OfflineProvider(), fileURL: fixture.url, defaults: fixture.defaults).state
        XCTAssertEqual(loaded.dex.map(\.form), [normal, alola, normal])
        XCTAssertEqual(loaded.collectedForms(speciesID: 20), [normal, alola])
        XCTAssertEqual(PartyBuilder.member(speciesID: 26, form: loaded.dex[2].form, shiny: false, profile: nil).pokemonID, 26)

        try JSONEncoder().encode(loaded).write(to: fixture.url)
        let again = CompanionStore(provider: OfflineProvider(), fileURL: fixture.url, defaults: fixture.defaults).state
        XCTAssertEqual(again.dex.map(\.form), loaded.dex.map(\.form))
    }

    func testTheRaisedPokemonAndThePreparedEggKeepTheirRegionalFormeThroughASave() throws {
        var state = CompanionState()
        state.active = MonState(baseID: 52, pathIDs: [52], stageIndex: 0, usedAtStage: 0, rarity: .common,
                                totalForms: 1, form: galar)
        state.pendingHatchID = 128
        state.pendingForm = blaze
        state.dex = [entry("hisuian-zoroark", baseID: 570, chain: [570, 571], form: hisui)]

        let loaded = try JSONDecoder().decode(CompanionState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(loaded.active?.form, galar)
        XCTAssertEqual(loaded.pendingForm, blaze)
        XCTAssertEqual(loaded.dex.map(\.form), [hisui])
    }

    func testATradedRegionalFormeIsListedAsItsVarietyAndArrivesInItsForme() throws {
        var state = CompanionState()
        state.dex = [entry("alolan-raticate", baseID: 19, chain: [19, 20], form: alola)]
        let listed = try XCTUnwrap(TradePool.build(state: state, fightingIDs: [], name: { _ in "x" }).first)
        XCTAssertEqual(listed.pokemonID, 10092)
        let wire = try JSONDecoder().decode(DexEntry.self, from: JSONEncoder().encode(listed.entry))
        let received = try XCTUnwrap(CompanionStore.receivedEntry(wire, from: "A", now: TrainingFixture.now))
        XCTAssertEqual(received.form, alola)
        XCTAssertEqual(PartyBuilder.member(speciesID: received.finalID, form: received.form, shiny: false,
                                           profile: received.profile).pokemonID, 10092)
    }

    private func share(_ baseID: Int, _ form: PokemonForm, collected: Set<PokemonForm> = []) -> Double {
        let forms = PokemonForm.hatchForms(baseID: baseID)
        let total = forms.map {
            CollectionWeight.adjusted(2 * PokemonForm.lineWeight(baseID: baseID, form: $0), isCollected: collected.contains($0))
        }.reduce(0, +)
        let hits = (0..<UInt64(total)).filter {
            PokemonForm.roll($0, among: forms, collected: collected,
                             baseWeight: { PokemonForm.lineWeight(baseID: baseID, form: $0) }) == form
        }
        return Double(hits.count) / Double(total)
    }

    private func slowbro(_ id: String, _ form: PokemonForm?) -> DexEntry {
        entry(id, baseID: 79, chain: [79, 80], form: form)
    }

    private func entry(_ id: String, baseID: Int, chain: [Int], form: PokemonForm?) -> DexEntry {
        DexEntry(id: id, baseID: baseID, finalID: chain.last!, chainOrder: chain, rarity: .common,
                 caughtAt: TrainingFixture.now, isShiny: false, nature: .lonely,
                 profile: TrainingFixture.profile("iv-\(id)"), names: [:], form: form)
    }
}
