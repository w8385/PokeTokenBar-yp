import XCTest
@testable import PokeTokenBar

/// Oricorio's Nectars, Necrozma's N-Solarizer and N-Lunarizer, the Zygarde Cube, and the Zygardite and Ultranecrozium Z
/// they open.
@MainActor
final class FormKeyItemsBatch3Tests: XCTestCase {
    private static let sunsteelStrike = 713, moongeistBeam = 714, psychic = 94, earthquake = 89

    private struct Rig {
        let store: CompanionStore
        let battle: BattleEntryStore
    }

    private func rig(_ id: String, speciesID: Int, inventory: [String: Int], form: PokemonForm? = nil,
                     partners: [Int] = []) async throws -> Rig {
        let fixture = try TrainingFixture(self)
        let dex = [TrainingFixture.graduate(id, speciesID: speciesID, form: form)]
            + partners.map { TrainingFixture.graduate("partner-\($0)", speciesID: $0) }
        let store = try await fixture.store(TrainingFixture.state(dex: dex, inventory: inventory))
        let battle = BattleEntryStore(defaults: fixture.defaults)
        battle.bind(to: store)
        return Rig(store: store, battle: battle)
    }

    private func uploaded(_ rig: Rig, _ id: String) throws -> PartyMember {
        try XCTUnwrap(BattleEntry.party(state: rig.store.state, slots: [BattleEntrySlot(instanceID: id)],
                                        moveChoices: rig.battle.moveChoices, rentalSpeciesID: 25).first)
    }

    private func apply(_ rig: Rig, _ payload: [String: Any]) throws -> String? {
        RemoteTrain.apply(try JSONSerialization.data(withJSONObject: payload), store: rig.store, battleEntry: rig.battle)
    }

    private func reachable(_ rig: Rig, _ id: String, ignoringPartners: Bool = false) throws -> [String] {
        let individual = try XCTUnwrap(rig.store.trainable(id: id))
        return rig.store.reachableForms(of: individual, ignoringPartners: ignoringPartners).map(\.rawValue)
    }

    // MARK: Oricorio

    func testEachNectarTurnsOricorioIntoItsOwnStyleWithShowdownTypes() async throws {
        let styles: [(ItemKind, String, Int, [String])] = [
            (.yellowNectar, "pom-pom", 10123, ["electric", "flying"]), (.pinkNectar, "pau", 10124, ["psychic", "flying"]),
            (.purpleNectar, "sensu", 10125, ["ghost", "flying"])]
        for (nectar, style, pokemonID, types) in styles {
            let rig = try await rig("oricorio", speciesID: 741, inventory: [nectar.rawValue: 1])
            XCTAssertEqual(rig.store.changeForm(of: "oricorio", to: PokemonForm(style)), .changed, style)
            XCTAssertEqual(try uploaded(rig, "oricorio").pokemonID, pokemonID, style)
            XCTAssertEqual(FormBattleData.byPokemonID[pokemonID]?.types, types, style)
            XCTAssertEqual(rig.store.itemCount(nectar), 1, "a Nectar is not used up")
        }
        let sensu = try await rig("oricorio", speciesID: 741, inventory: ["redNectar": 1], form: PokemonForm("sensu"))
        XCTAssertEqual(sensu.store.changeForm(of: "oricorio", to: PokemonForm("baile")), .changed)
        XCTAssertEqual(try uploaded(sensu, "oricorio").pokemonID, 741)
    }

    func testOnlyThePurpleNectarReachesOnlySensuStyle() async throws {
        let rig = try await rig("oricorio", speciesID: 741, inventory: ["purpleNectar": 1])
        XCTAssertEqual(try reachable(rig, "oricorio"), ["baile", "sensu"])
        XCTAssertEqual(rig.store.changeForm(of: "oricorio", to: PokemonForm("pau")), .unavailable)
        XCTAssertEqual(rig.store.trainable(id: "oricorio")?.form, PokemonForm("baile"))
        let forms = try XCTUnwrap(try uploaded(rig, "oricorio").forms)
        XCTAssertEqual(forms.map(\.form), ["baile", "pom-pom", "pau", "sensu"])
        XCTAssertEqual(forms.map(\.tools), [["redNectar"], ["yellowNectar"], ["pinkNectar"], ["purpleNectar"]])
        XCTAssertEqual(try uploaded(rig, "oricorio").formTool, "purpleNectar")
    }

    // MARK: Necrozma

    func testTheNSolarizerFusesNecrozmaOnlyWithAnOwnedSolgaleo() async throws {
        let alone = try await rig("necrozma", speciesID: 800, inventory: ["nSolarizer": 1])
        XCTAssertEqual(alone.store.changeForm(of: "necrozma", to: PokemonForm("dusk")), .noPartner)
        XCTAssertEqual(try uploaded(alone, "necrozma").pokemonID, 800)
        XCTAssertEqual(try reachable(alone, "necrozma"), ["normal"])
        XCTAssertEqual(try reachable(alone, "necrozma", ignoringPartners: true), ["normal", "dusk"])

        let paired = try await rig("necrozma", speciesID: 800, inventory: ["nSolarizer": 1], partners: [791])
        XCTAssertEqual(paired.store.changeForm(of: "necrozma", to: PokemonForm("dusk")), .changed)
        XCTAssertEqual(try uploaded(paired, "necrozma").pokemonID, 10155)
        XCTAssertEqual(paired.store.changeForm(of: "necrozma", to: PokemonForm("dawn")), .unavailable)
    }

    func testTheNLunarizerFusesNecrozmaOnlyWithAnOwnedLunala() async throws {
        let alone = try await rig("necrozma", speciesID: 800, inventory: ["nLunarizer": 1], partners: [791])
        XCTAssertEqual(alone.store.changeForm(of: "necrozma", to: PokemonForm("dawn")), .noPartner)
        XCTAssertEqual(try uploaded(alone, "necrozma").pokemonID, 800)

        let paired = try await rig("necrozma", speciesID: 800, inventory: ["nLunarizer": 1], partners: [792])
        XCTAssertEqual(paired.store.changeForm(of: "necrozma", to: PokemonForm("dawn")), .changed)
        XCTAssertEqual(try uploaded(paired, "necrozma").pokemonID, 10156)
        XCTAssertEqual(paired.store.changeForm(of: "necrozma", to: PokemonForm("normal")), .changed)
        XCTAssertEqual(try uploaded(paired, "necrozma").pokemonID, 800)
    }

    func testDuskManeToDawnWingsTakesBothFusionItemsAndLunala() async throws {
        let dusk = PokemonForm("dusk")
        let lunarizerOnly = try await rig("necrozma", speciesID: 800, inventory: ["nLunarizer": 1], form: dusk,
                                          partners: [792])
        XCTAssertEqual(lunarizerOnly.store.changeForm(of: "necrozma", to: PokemonForm("dawn")), .unavailable)
        XCTAssertEqual(lunarizerOnly.store.changeForm(of: "necrozma", to: PokemonForm("normal")), .unavailable)

        let noLunala = try await rig("necrozma", speciesID: 800, inventory: ["nSolarizer": 1, "nLunarizer": 1], form: dusk)
        XCTAssertEqual(noLunala.store.changeForm(of: "necrozma", to: PokemonForm("dawn")), .noPartner)
        XCTAssertEqual(noLunala.store.changeForm(of: "necrozma", to: PokemonForm("normal")), .changed,
                       "splitting needs no partner")

        let both = try await rig("necrozma", speciesID: 800, inventory: ["nSolarizer": 1, "nLunarizer": 1], form: dusk,
                                 partners: [792])
        XCTAssertEqual(both.store.changeForm(of: "necrozma", to: PokemonForm("dawn")), .changed)
        XCTAssertEqual(try uploaded(both, "necrozma").pokemonID, 10156)
    }

    func testAFusionAskedFromSlackWithoutItsPartnerIsNotReadyAndLeftOutOfTheHints() async throws {
        let rig = try await rig("necrozma", speciesID: 800, inventory: ["nSolarizer": 1, "nLunarizer": 1],
                                partners: [791])
        let member = try uploaded(rig, "necrozma")
        XCTAssertEqual(member.forms?.map(\.form), ["normal", "dusk"])
        XCTAssertEqual(member.forms?.map(\.tools), [nil, ["nSolarizer"]])
        let dawn: [String: Any] = ["action": "form", "id": "necrozma", "pokemon_id": 800, "form": "dawn",
                                   "to_pokemon_id": 10156]
        XCTAssertEqual(try apply(rig, dawn), RemoteTrain.Reason.notReady)
        XCTAssertNil(try apply(rig, ["action": "form", "id": "necrozma", "pokemon_id": 800, "form": "dusk",
                                     "to_pokemon_id": 10155]))
        XCTAssertEqual(rig.store.trainable(id: "necrozma")?.form, PokemonForm("dusk"))
    }

    func testAFusionAskedFromSlackWithoutItsItemIsNoItem() async throws {
        let rig = try await rig("necrozma", speciesID: 800, inventory: ["nLunarizer": 1], form: PokemonForm("dusk"),
                                partners: [791, 792])
        XCTAssertEqual(try apply(rig, ["action": "form", "id": "necrozma", "pokemon_id": 10155, "form": "dawn",
                                       "to_pokemon_id": 10156]), RemoteTrain.Reason.noItem)
    }

    func testDuskManeAndDawnWingsLearnTheirSignatureMoveAndTheUsualFormDropsIt() {
        let necrozma = MoveChoice(pokemonID: 800, moves: [Self.psychic, Self.earthquake])
        XCTAssertEqual(necrozma.carried(to: 10155)?.moves, [Self.psychic, Self.earthquake, Self.sunsteelStrike])
        XCTAssertEqual(necrozma.carried(to: 10156)?.moves, [Self.psychic, Self.earthquake, Self.moongeistBeam])
        let dusk = MoveChoice(pokemonID: 10155, moves: [Self.sunsteelStrike, Self.psychic])
        XCTAssertEqual(dusk.carried(to: 10156)?.moves, [Self.moongeistBeam, Self.psychic])
        XCTAssertEqual(dusk.carried(to: 800)?.moves, [Self.psychic])
    }

    func testUltranecroziumZBurstsOnlyAFusedNecrozma() async throws {
        let rig = try await rig("necrozma", speciesID: 800, inventory: ["nSolarizer": 1, "ultranecroziumZ": 1],
                                partners: [791])
        XCTAssertTrue(rig.store.equip(.ultranecroziumZ, to: "necrozma"))
        XCTAssertNil(rig.store.heldItemForm(of: "necrozma", speciesID: 800))
        XCTAssertEqual(rig.store.changeForm(of: "necrozma", to: PokemonForm("dusk")), .changed)
        XCTAssertNotNil(rig.store.heldItemForm(of: "necrozma", speciesID: 800))
    }

    // MARK: Zygarde

    func testTheZygardeCubeSwitchesAmongTheFourStoredFormesWithShowdownStatsAndAbilities() async throws {
        let rig = try await rig("zygarde", speciesID: 718, inventory: ["zygardeCube": 1])
        let formes: [(String, Int, [Int?], String)] = [
            ("ten", 10181, [54, 100, 71, 61, 85, 115], "aura-break"),
            ("ten-power-construct", 10118, [54, 100, 71, 61, 85, 115], "power-construct"),
            ("fifty-power-construct", 10119, [108, 100, 121, 81, 95, 95], "power-construct")]
        for (raw, pokemonID, stats, ability) in formes {
            XCTAssertEqual(rig.store.changeForm(of: "zygarde", to: PokemonForm(raw)), .changed, raw)
            XCTAssertEqual(try uploaded(rig, "zygarde").pokemonID, pokemonID, raw)
            let data = try XCTUnwrap(FormBattleData.byPokemonID[pokemonID], raw)
            XCTAssertEqual(PokemonStatCalculator.order.map { data.baseStats[$0] }, stats, raw)
            XCTAssertEqual(data.abilities.first?.name, ability, raw)
        }
        XCTAssertEqual(rig.store.changeForm(of: "zygarde", to: PokemonForm("fifty")), .changed)
        XCTAssertEqual(try uploaded(rig, "zygarde").pokemonID, 718)
        XCTAssertEqual(rig.store.changeForm(of: "zygarde", to: PokemonForm("complete")), .unavailable,
                       "Complete is reached only in battle")
    }

    func testZygarditeFitsOnlyAFormeWhosePowerConstructReachesComplete() async throws {
        let zygardite = try XCTUnwrap(MegaStone.stone(slug: "zygardite"))
        for (raw, fits) in [("fifty-power-construct", true), ("ten-power-construct", true), ("fifty", false),
                            ("ten", false)] {
            let rig = try await rig("zygarde", speciesID: 718, inventory: [zygardite.inventoryKey: 1],
                                    form: PokemonForm(raw))
            XCTAssertTrue(rig.store.equip(zygardite, to: "zygarde"))
            XCTAssertEqual(rig.store.megaForm(of: "zygarde", speciesID: 718)?.megaID, fits ? 10301 : nil, raw)
        }
    }

    func testAPowerConstructFormeIsLabelledWithTheAbilityName() async {
        let names = PokemonNameDisplayStore()
        _ = await names.load(PokemonForm.powerConstruct, provider: Names(["en": "Power Construct"]))
        _ = await names.load(PokemonNameResource(kind: .pokemonForm, name: "10220"), provider: Names(["en": "10% Forme"]))
        XCTAssertEqual(PokemonForm.label(speciesID: 718, form: PokemonForm("ten-power-construct"), language: .en,
                                         names: names), "10% Forme · Power Construct")
        let formOnly = PokemonNameDisplayStore()
        _ = await formOnly.load(PokemonNameResource(kind: .pokemonForm, name: "10220"), provider: Names(["en": "10% Forme"]))
        let identifier = PokemonNameLocalization.identifier("ten-power-construct")
        XCTAssertEqual(PokemonForm.label(speciesID: 718, form: PokemonForm("ten-power-construct"), language: .en,
                                         names: formOnly), identifier)
        XCTAssertEqual(PokemonForm.label(speciesID: 718, form: PokemonForm("ten-power-construct"), language: .en,
                                         names: PokemonNameDisplayStore()), identifier)
        XCTAssertTrue(PokemonForm.nameResources(speciesID: 718).contains(PokemonForm.powerConstruct))
        XCTAssertFalse(PokemonForm.nameResources(speciesID: 741).contains(PokemonForm.powerConstruct))
    }

    // MARK: Shop and save

    func testTheNewToolsSitWithTheOtherFormToolsAndAreNamedInEveryLanguage() {
        let kinds: [ItemKind] = [.redNectar, .yellowNectar, .pinkNectar, .purpleNectar, .nSolarizer, .nLunarizer,
                                 .zygardeCube]
        for kind in kinds {
            XCTAssertTrue(ItemKind.formTools.contains(kind))
            XCTAssertEqual(kind.shopPrice, FormTool.price)
            XCTAssertNotNil(ItemLoreTable.entries[kind.trainingSlug ?? ""], "\(kind)")
            for language in AppLanguage.allCases {
                let l = L(language)
                XCTAssertNotNil(l.trainingItemName(kind), "\(kind) \(language)")
                XCTAssertNotNil(l.trainingEffect(kind), "\(kind) \(language)")
            }
        }
        for language in AppLanguage.allCases {
            XCTAssertNotEqual(L(language).trainingNeedsPartner(791), L(language).trainingNeedsPartner(792), "\(language)")
        }
    }

    func testFusedFormesNeverHatchButStayStoredForms() {
        for baseID in [646, 800, 898] {
            XCTAssertEqual(PokemonForm.hatchForms(baseID: baseID), [], "#\(baseID)")
            XCTAssertEqual(PokemonForm.forms(speciesID: baseID).count, 3, "#\(baseID)")
        }
        XCTAssertEqual(PokemonForm.hatchForms(baseID: 741).map(\.rawValue), ["baile", "pom-pom", "pau", "sensu"])
        XCTAssertEqual(PokemonForm.hatchForms(baseID: 718).map(\.rawValue),
                       ["fifty", "ten", "ten-power-construct", "fifty-power-construct"])
    }

    func testTheNewToolsAndFormsSurviveASaveRoundTrip() throws {
        var state = TrainingFixture.state(
            dex: [TrainingFixture.graduate("o", speciesID: 741, form: PokemonForm("sensu")),
                  TrainingFixture.graduate("n", speciesID: 800, form: PokemonForm("dawn")),
                  TrainingFixture.graduate("z", speciesID: 718, form: PokemonForm("ten-power-construct")),
                  TrainingFixture.graduate("k", speciesID: 646, form: PokemonForm("black")),
                  TrainingFixture.graduate("c", speciesID: 898, form: PokemonForm("shadow"))],
            inventory: ["purpleNectar": 1, "nLunarizer": 1, "zygardeCube": 1])
        state.raisedEntryID = nil
        let again = try JSONDecoder().decode(CompanionState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(again.dex.map(\.form?.rawValue), ["sensu", "dawn", "ten-power-construct", "black", "shadow"])
        XCTAssertEqual(again.inventory, ["purpleNectar": 1, "nLunarizer": 1, "zygardeCube": 1])
    }
}

private struct Names: PokemonNameProviding {
    let names: [String: String]
    init(_ names: [String: String]) { self.names = names }
    func names(for resource: PokemonNameResource) async throws -> [String: String] { names }
}
