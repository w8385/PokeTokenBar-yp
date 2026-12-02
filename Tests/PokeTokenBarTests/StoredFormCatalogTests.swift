import XCTest
@testable import PokeTokenBar

private struct NoLineProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine { throw URLError(.notConnectedToInternet) }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

/// Formes a battle, a held item or a move gives are drawn, never hatched or stored.
@MainActor
final class StoredFormCatalogTests: XCTestCase {
    /// Showdown `data/pokedex.ts` at 5b88c476113d51a939bddbcd00b5cd182a5d8058: every non-Mega, non-Gmax forme with
    /// `battleOnly` (.battle), else `requiredItem(s)` (.heldItem), else `requiredMove` (.move). Lowercased, dashed.
    private static let showdown: [String: PokemonForm.Entry.Kind] = [
        "castform-sunny": .battle, "castform-rainy": .battle, "castform-snowy": .battle, "kyogre-primal": .heldItem,
        "groudon-primal": .heldItem, "cherrim-sunshine": .battle, "dialga-origin": .heldItem,
        "palkia-origin": .heldItem, "giratina-origin": .heldItem, "arceus-bug": .heldItem, "arceus-dark": .heldItem,
        "arceus-dragon": .heldItem, "arceus-electric": .heldItem, "arceus-fairy": .heldItem,
        "arceus-fighting": .heldItem, "arceus-fire": .heldItem, "arceus-flying": .heldItem,
        "arceus-ghost": .heldItem, "arceus-grass": .heldItem, "arceus-ground": .heldItem, "arceus-ice": .heldItem,
        "arceus-poison": .heldItem, "arceus-psychic": .heldItem, "arceus-rock": .heldItem,
        "arceus-steel": .heldItem, "arceus-water": .heldItem, "darmanitan-zen": .battle,
        "darmanitan-galar-zen": .battle, "keldeo-resolute": .move, "meloetta-pirouette": .battle,
        "genesect-douse": .heldItem, "genesect-shock": .heldItem, "genesect-burn": .heldItem,
        "genesect-chill": .heldItem, "greninja-ash": .battle, "aegislash-blade": .battle,
        "zygarde-complete": .battle, "wishiwashi-school": .battle, "silvally-bug": .heldItem,
        "silvally-dark": .heldItem, "silvally-dragon": .heldItem, "silvally-electric": .heldItem,
        "silvally-fairy": .heldItem, "silvally-fighting": .heldItem, "silvally-fire": .heldItem,
        "silvally-flying": .heldItem, "silvally-ghost": .heldItem, "silvally-grass": .heldItem,
        "silvally-ground": .heldItem, "silvally-ice": .heldItem, "silvally-poison": .heldItem,
        "silvally-psychic": .heldItem, "silvally-rock": .heldItem, "silvally-steel": .heldItem,
        "silvally-water": .heldItem, "minior-meteor": .battle, "mimikyu-busted": .battle,
        "necrozma-ultra": .battle, "cramorant-gulping": .battle, "cramorant-gorging": .battle,
        "eiscue-noice": .battle, "morpeko-hangry": .battle, "zacian-crowned": .battle,
        "zamazenta-crowned": .battle, "palafin-hero": .battle, "ogerpon-wellspring": .heldItem,
        "ogerpon-hearthflame": .heldItem, "ogerpon-cornerstone": .heldItem, "ogerpon-teal-tera": .battle,
        "ogerpon-wellspring-tera": .battle, "ogerpon-hearthflame-tera": .battle,
        "ogerpon-cornerstone-tera": .battle, "terapagos-terastal": .battle, "terapagos-stellar": .battle,
    ]

    private static let showdownSpecies: [Int: String] = [
        201: "unown", 351: "castform", 386: "deoxys", 412: "burmy", 413: "wormadam", 421: "cherrim", 422: "shellos",
        423: "gastrodon", 479: "rotom", 487: "giratina", 492: "shaymin", 493: "arceus", 550: "basculin",
        555: "darmanitan", 585: "deerling", 586: "sawsbuck", 641: "tornadus", 642: "thundurus", 645: "landorus",
        646: "kyurem", 647: "keldeo", 648: "meloetta", 649: "genesect", 666: "vivillon", 669: "flabebe", 670: "floette",
        671: "florges", 676: "furfrou", 710: "pumpkaboo", 711: "gourgeist", 718: "zygarde", 720: "hoopa",
        741: "oricorio", 744: "rockruff", 745: "lycanroc", 774: "minior", 800: "necrozma", 801: "magearna", 849: "toxtricity", 854: "sinistea", 855: "polteageist",
        869: "alcremie", 1012: "poltchageist", 1013: "sinistcha", 892: "urshifu", 893: "zarude", 898: "calyrex", 905: "enamorus",
        925: "maushold", 931: "squawkabilly", 978: "tatsugiri", 982: "dudunsparce", 999: "gimmighoul",
        19: "rattata", 20: "raticate", 26: "raichu", 27: "sandshrew", 28: "sandslash", 37: "vulpix", 38: "ninetales",
        50: "diglett", 51: "dugtrio", 52: "meowth", 53: "persian", 58: "growlithe", 59: "arcanine", 74: "geodude",
        75: "graveler", 76: "golem", 77: "ponyta", 78: "rapidash", 79: "slowpoke", 80: "slowbro", 83: "farfetchd",
        88: "grimer", 89: "muk", 100: "voltorb", 101: "electrode", 103: "exeggutor", 105: "marowak", 110: "weezing",
        122: "mrmime", 128: "tauros", 144: "articuno", 145: "zapdos", 146: "moltres", 157: "typhlosion",
        194: "wooper", 199: "slowking", 211: "qwilfish", 215: "sneasel", 222: "corsola", 263: "zigzagoon",
        264: "linoone", 503: "samurott", 549: "lilligant", 554: "darumaka", 562: "yamask", 570: "zorua",
        571: "zoroark", 618: "stunfisk", 628: "braviary", 705: "sliggoo", 706: "goodra", 713: "avalugg",
        724: "decidueye",
    ]

    private static let zen = PokemonForm("zen")
    private static let galarZen = PokemonForm("galar-zen")
    private static let standard = PokemonForm("standard")

    func testEveryCatalogFormIsStoredExactlyWhenShowdownFilesItWithoutATrigger() throws {
        XCTAssertEqual(Set(PokemonForm.catalog.keys), Set(Self.showdownSpecies.keys))
        var wrong: [String] = []
        for (speciesID, entries) in PokemonForm.catalog {
            let species = try XCTUnwrap(Self.showdownSpecies[speciesID])
            XCTAssertEqual(entries.first?.kind, .stored, "#\(speciesID) default")
            for entry in entries.dropFirst() {
                let name = "\(species)-\(entry.form.rawValue)"
                if entry.kind != Self.showdown[name] ?? .stored { wrong.append("\(name): \(entry.kind)") }
            }
        }
        XCTAssertEqual(wrong.sorted(), [])
    }

    func testSpeciesLeftWithOneStoredLookHaveNoFormsToHatchOrCollect() {
        for speciesID in [351, 421, 487, 493, 647, 648, 649] {
            XCTAssertFalse(PokemonForm.hasForms(speciesID: speciesID), "#\(speciesID)")
            XCTAssertEqual(PokemonForm.forms(speciesID: speciesID), [], "#\(speciesID)")
            XCTAssertGreaterThanOrEqual(PokemonForm.entries(speciesID: speciesID).count, 2, "#\(speciesID) still drawn")
        }
        for baseID in [351, 420, 487, 493, 647, 648, 649] {
            XCTAssertEqual(PokemonForm.hatchForms(baseID: baseID), [], "#\(baseID)")
            XCTAssertEqual(PokemonForm.formSpecies(baseID: baseID), [], "#\(baseID)")
        }
        XCTAssertEqual(PokemonForm.forms(speciesID: 492), [PokemonForm("land"), PokemonForm("sky")])
        XCTAssertEqual(PokemonForm.hatchForms(baseID: 422), [PokemonForm("west"), PokemonForm("east")])
    }

    func testADrawnOnlyFormStillDrawsButIsNeverKept() {
        XCTAssertEqual(PokemonForm.resolved(speciesID: 555, form: Self.zen), Self.zen)
        XCTAssertEqual(PokemonForm.resolved(speciesID: 555, form: nil), Self.standard)
        XCTAssertEqual(PokemonForm.storedForm(speciesID: 555, form: Self.zen), Self.standard)
        XCTAssertEqual(PokemonForm.storedForm(speciesID: 555, form: Self.galarZen), Self.standard)
        XCTAssertEqual(PokemonForm.resolved(baseID: 554, form: Self.zen), Self.standard)
        XCTAssertEqual(PokemonForm.assetName(speciesID: 555, form: Self.zen), "555-zen")
        XCTAssertEqual(PokemonForm.staticAssetName(speciesID: 555, form: Self.zen), "10017")
        XCTAssertEqual(PokemonForm.staticAssetName(speciesID: 555, form: Self.galarZen), "10178")
        XCTAssertEqual(PokemonForm.assetName(speciesID: 555, form: nil), "555")
        XCTAssertTrue(BattleInfo.spriteTarget(pokemonID: 10017).map { $0.speciesID == 555 && $0.form == Self.zen } == true)
        XCTAssertTrue(BattleInfo.spriteTarget(pokemonID: 10178)
            .map { $0.speciesID == 555 && $0.form == Self.galarZen } == true)
        XCTAssertEqual(PokemonForm.varietyID(speciesID: 555, form: nil, gender: nil), nil)
        XCTAssertEqual(PokemonForm.varietyID(speciesID: 555, form: PokemonForm("galar"), gender: nil), 10177)
        XCTAssertEqual(PokemonForm.storedForm(speciesID: 492, form: PokemonForm("sky")), PokemonForm("sky"))
    }

    func testAnOldSaveDropsDrawnOnlyFormsAndKeepsEverythingElse() throws {
        let rows: [(id: String, chain: [Int], form: String, kept: String?)] = [
            ("zen-1", [554, 555], "zen", "standard"), ("zen-2", [554, 555], "zen", "standard"),
            ("cherrim", [420, 421], "sunshine", nil), ("castform", [351], "rainy", nil),
            ("giratina", [487], "origin", nil), ("arceus", [493], "fire", nil), ("genesect", [649], "douse", nil),
            ("keldeo", [647], "resolute", nil), ("meloetta", [648], "pirouette", nil),
            ("shaymin", [492], "sky", "sky"), ("rotom", [479], "heat", "heat"), ("unown", [201], "b", "b"),
        ]
        var state = TrainingFixture.state()
        for row in rows {
            var entry = TrainingFixture.graduate(row.id, speciesID: row.chain.last!)
            entry.baseID = row.chain[0]
            entry.chainOrder = row.chain
            entry.isShiny = row.id == "zen-2"
            state.dex.append(entry)
        }
        state.representativeSpeciesID = 555
        state.pendingHatchID = 554
        state.active = MonState(baseID: 554, pathIDs: [554, 555], stageIndex: 1, usedAtStage: 0,
                                rarity: .rare, totalForms: 1, form: nil)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        var active = try XCTUnwrap(object["active"] as? [String: Any])
        active["form"] = "zen"
        object["active"] = active
        var dex = try XCTUnwrap(object["dex"] as? [[String: Any]])
        for index in dex.indices {
            dex[index]["form"] = rows.first { $0.id == dex[index]["id"] as? String }?.form
        }
        object["dex"] = dex
        object["representativeForm"] = "zen"
        object["pendingForm"] = "zen"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("stored-forms-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try JSONSerialization.data(withJSONObject: object).write(to: url)

        let loaded = CompanionStore(provider: NoLineProvider(), fileURL: url).state
        for row in rows {
            let entry = try XCTUnwrap(loaded.dex.first { $0.id == row.id }, row.id)
            let before = try XCTUnwrap(state.dex.first { $0.id == row.id })
            XCTAssertEqual(entry.form, row.kept.map { PokemonForm($0) }, row.id)
            XCTAssertEqual(entry.profile, before.profile, row.id)
            XCTAssertEqual([entry.baseID, entry.finalID], [before.baseID, before.finalID], row.id)
            XCTAssertEqual(entry.isShiny, before.isShiny, row.id)
        }
        XCTAssertEqual(loaded.representativeSpeciesID, 555, "a pinned Zen Darmanitan stays pinned as Darmanitan")
        XCTAssertEqual(loaded.representativeForm, Self.standard)
        XCTAssertNil(loaded.pendingForm)
        XCTAssertEqual(loaded.active?.form, Self.standard)
        XCTAssertEqual(loaded.active?.pathIDs, [554, 555])

        try JSONEncoder().encode(loaded).write(to: url)
        let again = CompanionStore(provider: NoLineProvider(), fileURL: url).state
        XCTAssertEqual(again.dex.map { $0.form }, loaded.dex.map { $0.form })
        XCTAssertEqual(again.representativeSpeciesID, 555)
    }

    func testAMigratedResoluteKeldeoUploadsAsOrdinaryUntilItKnowsSecretSword() throws {
        var state = TrainingFixture.state(dex: [TrainingFixture.graduate("keldeo", speciesID: 647)])
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        var dex = try XCTUnwrap(object["dex"] as? [[String: Any]])
        dex[0]["form"] = "resolute"
        object["dex"] = dex
        state = try JSONDecoder().decode(CompanionState.self, from: JSONSerialization.data(withJSONObject: object))
        let entry = try XCTUnwrap(state.dex.first)
        XCTAssertNil(entry.form)
        XCTAssertNil(PokemonForm.varietyID(speciesID: 647, form: entry.form, gender: nil))
        XCTAssertNil(ResoluteKeldeo.pokemonID(speciesID: 647, moves: [57]))
        XCTAssertEqual(ResoluteKeldeo.pokemonID(speciesID: 647, moves: [57, ResoluteKeldeo.secretSword]), 10024)
    }

    func testACollectedZenDarmanitanFillsTheStandardSlot() {
        var state = TrainingFixture.state()
        state.dex = [DexEntry(baseID: 554, finalID: 555, chainOrder: [554, 555], rarity: .rare, caughtAt: Date(),
                              form: Self.zen)]
        XCTAssertEqual(state.dex[0].form, Self.standard)
        XCTAssertEqual(state.collectedForms(speciesID: 555), [Self.standard])
        XCTAssertEqual(state.collectedLineForms(baseID: 554), [Self.standard])
        XCTAssertTrue(state.ownsSpecies(555))
    }
}
