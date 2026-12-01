import XCTest
@testable import PokeTokenBar

/// Gracidea, Rotom Catalog and Meteorite, and Keldeo's Resolute Form from Secret Sword.
@MainActor
final class FormKeyItemsTests: XCTestCase {
    private static let overheat = 315, hydroPump = 56, blizzard = 59, airSlash = 403, leafStorm = 437
    private static let thunderbolt = 85, shadowBall = 247, discharge = 435, voltSwitch = 521
    private static let secretSword = 548, surf = 57

    private struct Rig {
        let store: CompanionStore
        let battle: BattleEntryStore
    }

    private func rig(_ id: String, speciesID: Int, inventory: [String: Int] = [:], form: PokemonForm? = nil,
                     clock: @escaping () -> Date = { TrainingFixture.day }) async throws -> Rig {
        let fixture = try TrainingFixture(self)
        let entry = TrainingFixture.graduate(id, speciesID: speciesID, form: form)
        let store = try await fixture.store(TrainingFixture.state(dex: [entry], inventory: inventory), clock: clock)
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

    // MARK: Gracidea

    func testTheFixtureClocksReadDayAndNight() {
        XCTAssertEqual(DayPeriod.at(TrainingFixture.day), .day)
        XCTAssertEqual(DayPeriod.at(TrainingFixture.night), .night)
    }

    func testGracideaTurnsShayminToSkyOnlyByDayAndBackToLandAnyTime() async throws {
        let night = try await rig("shaymin", speciesID: 492, inventory: ["gracidea": 1], clock: { TrainingFixture.night })
        XCTAssertEqual(night.store.changeForm(of: "shaymin", to: PokemonForm("sky")), .night)
        XCTAssertEqual(night.store.trainable(id: "shaymin")?.form, PokemonForm("land"))
        XCTAssertEqual(try uploaded(night, "shaymin").pokemonID, 492)

        let day = try await rig("shaymin", speciesID: 492, inventory: ["gracidea": 1])
        XCTAssertEqual(day.store.changeForm(of: "shaymin", to: PokemonForm("sky")), .changed)
        XCTAssertEqual(try uploaded(day, "shaymin").pokemonID, 10006)
        XCTAssertEqual(day.store.itemCount(.gracidea), 1)

        let sky = try await rig("shaymin", speciesID: 492, inventory: ["gracidea": 1], form: PokemonForm("sky"),
                                clock: { TrainingFixture.night })
        XCTAssertEqual(sky.store.changeForm(of: "shaymin", to: PokemonForm("land")), .changed)
        XCTAssertEqual(try uploaded(sky, "shaymin").pokemonID, 492)
    }

    func testOnlySkyShayminWaitsForDay() {
        XCTAssertTrue(FormTool.needsDay(speciesID: 492, form: PokemonForm("sky")))
        XCTAssertFalse(FormTool.needsDay(speciesID: 492, form: PokemonForm("land")))
        XCTAssertFalse(FormTool.needsDay(speciesID: 479, form: PokemonForm("fan")))
    }

    func testASkyFormeAskedFromSlackAtNightIsRefusedAsNight() async throws {
        let night = try await rig("shaymin", speciesID: 492, inventory: ["gracidea": 1], clock: { TrainingFixture.night })
        let sky: [String: Any] = ["action": "form", "id": "shaymin", "pokemon_id": 492, "form": "sky", "to_pokemon_id": 10006]
        XCTAssertEqual(try apply(night, sky), RemoteTrain.Reason.night)
        let day = try await rig("shaymin", speciesID: 492, inventory: ["gracidea": 1])
        XCTAssertNil(try apply(day, sky))
        XCTAssertEqual(day.store.trainable(id: "shaymin")?.form, PokemonForm("sky"))
    }

    // MARK: Rotom Catalog

    func testAnApplianceFormLearnsItsMoveInAFreeSlotOrTheLastOne() {
        let three = MoveChoice(pokemonID: 479, moves: [Self.thunderbolt, Self.shadowBall, Self.discharge])
        XCTAssertEqual(three.carried(to: 10008)?.moves, [Self.thunderbolt, Self.shadowBall, Self.discharge, Self.overheat])
        let four = MoveChoice(pokemonID: 479, moves: [Self.thunderbolt, Self.shadowBall, Self.discharge, Self.voltSwitch],
                              machine: [Self.voltSwitch])
        XCTAssertEqual(four.carried(to: 10012),
                       MoveChoice(pokemonID: 10012, moves: [Self.thunderbolt, Self.shadowBall, Self.discharge, Self.leafStorm]))
    }

    func testSwitchingAppliancesSwapsTheirMovesAndTheUsualFormDropsIt() {
        let heat = MoveChoice(pokemonID: 10008, moves: [Self.overheat, Self.thunderbolt])
        XCTAssertEqual(heat.carried(to: 10009)?.moves, [Self.hydroPump, Self.thunderbolt])
        XCTAssertEqual(heat.carried(to: 10010)?.moves, [Self.blizzard, Self.thunderbolt])
        XCTAssertEqual(heat.carried(to: 10011)?.moves, [Self.airSlash, Self.thunderbolt])
        XCTAssertEqual(heat.carried(to: 479)?.moves, [Self.thunderbolt])
        XCTAssertNil(MoveChoice(pokemonID: 10008, moves: [Self.overheat]).carried(to: 479))
        XCTAssertNil(heat.carried(to: 25))
    }

    func testARotomFormChangeCarriesTheChosenMovesIntoTheUpload() async throws {
        let rig = try await rig("rotom", speciesID: 479, inventory: ["rotomCatalog": 1])
        rig.battle.setMoves(MoveChoice(pokemonID: 479, moves: [Self.thunderbolt, Self.shadowBall]), for: "rotom")
        XCTAssertEqual(rig.store.changeForm(of: "rotom", to: PokemonForm("wash")), .changed)
        let wash = try uploaded(rig, "rotom")
        XCTAssertEqual(wash.pokemonID, 10009)
        XCTAssertEqual(wash.moves, [Self.thunderbolt, Self.shadowBall, Self.hydroPump])
        XCTAssertEqual(rig.store.changeForm(of: "rotom", to: PokemonForm("normal")), .changed)
        XCTAssertEqual(try uploaded(rig, "rotom").moves, [Self.thunderbolt, Self.shadowBall])
    }

    // MARK: Meteorite

    func testDeoxysFormsUploadTheirVarietyWithShowdownStats() async throws {
        let rig = try await rig("deoxys", speciesID: 386, inventory: ["meteorite": 1])
        let forms: [(String, Int, [Int?])] = [("attack", 10001, [50, 180, 20, 180, 20, 150]),
                                              ("defense", 10002, [50, 70, 160, 70, 160, 90]),
                                              ("speed", 10003, [50, 95, 90, 95, 90, 180])]
        for (raw, pokemonID, stats) in forms {
            XCTAssertEqual(rig.store.changeForm(of: "deoxys", to: PokemonForm(raw)), .changed)
            XCTAssertEqual(try uploaded(rig, "deoxys").pokemonID, pokemonID)
            let data = try XCTUnwrap(FormBattleData.byPokemonID[pokemonID])
            XCTAssertEqual(PokemonStatCalculator.order.map { data.baseStats[$0] }, stats)
        }
    }

    // MARK: Keldeo

    func testKeldeoIsResoluteExactlyWhileItsChosenMovesHoldSecretSword() async throws {
        let rig = try await rig("keldeo", speciesID: 647)
        XCTAssertEqual(try uploaded(rig, "keldeo").pokemonID, 647)
        XCTAssertNil(rig.store.megaSpriteID(ofInstance: "keldeo"))
        let saved = rig.store.state.dex.first?.form

        rig.battle.setMoves(MoveChoice(pokemonID: 647, moves: [Self.surf, Self.secretSword]), for: "keldeo")
        XCTAssertEqual(try uploaded(rig, "keldeo").pokemonID, 10024)
        XCTAssertEqual(rig.store.megaSpriteID(ofInstance: "keldeo"), 10024)
        XCTAssertEqual(rig.store.state.dex.first?.form, saved, "the save keeps Keldeo's own form")

        rig.battle.forgetMove(at: 1, for: "keldeo", pokemonID: 647, current: [Self.surf, Self.secretSword])
        XCTAssertEqual(try uploaded(rig, "keldeo").pokemonID, 647)
        XCTAssertNil(rig.store.megaSpriteID(ofInstance: "keldeo"))
    }

    func testMovesSetFromSlackOnResoluteKeldeoStillBelongToIt() async throws {
        let rig = try await rig("keldeo", speciesID: 647)
        XCTAssertNil(try apply(rig, ["action": "moves", "id": "keldeo", "pokemon_id": 10024,
                                     "moves": [Self.secretSword, Self.surf]]))
        XCTAssertEqual(rig.battle.chosenMoves(for: "keldeo", pokemonID: 647), [Self.secretSword, Self.surf])
        XCTAssertEqual(try uploaded(rig, "keldeo").pokemonID, 10024)
        XCTAssertNil(try apply(rig, ["action": "moves", "id": "keldeo", "pokemon_id": 10024, "moves": [Self.surf]]))
        XCTAssertEqual(try uploaded(rig, "keldeo").pokemonID, 647)
    }

    func testOnlyKeldeoTurnsResoluteFromSecretSword() {
        XCTAssertEqual(ResoluteKeldeo.pokemonID(speciesID: 647, moves: [Self.secretSword]), 10024)
        XCTAssertNil(ResoluteKeldeo.pokemonID(speciesID: 647, moves: [Self.surf]))
        XCTAssertNil(ResoluteKeldeo.pokemonID(speciesID: 25, moves: [Self.secretSword]))
    }

    func testASlackOpNamingAnotherSpeciesIsStillRefusedAsEvolved() async throws {
        let rig = try await rig("keldeo", speciesID: 647)
        XCTAssertEqual(try apply(rig, ["action": "moves", "id": "keldeo", "pokemon_id": 10006, "moves": [Self.surf]]),
                       RemoteTrain.Reason.evolved)
    }

    // MARK: Box

    func testEveryFormToolPickerFitsTheBoxPageInEveryLanguage() async throws {
        for tool in ItemKind.formTools {
            for speciesID in try XCTUnwrap(FormTool.species(of: tool)) {
                let fixture = try TrainingFixture(self)
                for language in AppLanguage.allCases {
                    var state = TrainingFixture.state(dex: [TrainingFixture.graduate("mon", speciesID: speciesID)],
                                                      inventory: [tool.rawValue: 1])
                    state.language = language
                    let store = try await fixture.store(state, loadDetailsFor: [speciesID])
                    let controls = BoxTrainingControls(store: store, individualID: "mon", speciesID: speciesID,
                                                       message: .constant(nil), onChange: {})
                    let width = LayoutMeasure.size(controls, width: PopoverMetrics.contentWidth).width
                    XCTAssertLessThanOrEqual(width, PopoverMetrics.contentWidth + 0.5, "\(tool) \(speciesID) \(language)")
                }
            }
        }
    }

    // MARK: Shop and save

    func testTheNewToolsSitWithTheOtherFormToolsAndAreNamedInEveryLanguage() {
        for kind in [ItemKind.gracidea, .rotomCatalog, .meteorite] {
            XCTAssertTrue(ItemKind.formTools.contains(kind))
            XCTAssertEqual(kind.shopPrice, FormTool.price)
            for language in AppLanguage.allCases {
                let l = L(language)
                XCTAssertNotNil(l.trainingItemName(kind), "\(kind) \(language)")
                XCTAssertNotNil(l.trainingEffect(kind), "\(kind) \(language)")
            }
        }
    }

    func testTheNewToolsAndFormsSurviveASaveRoundTrip() throws {
        var state = TrainingFixture.state(
            dex: [TrainingFixture.graduate("s", speciesID: 492, form: PokemonForm("sky")),
                  TrainingFixture.graduate("r", speciesID: 479, form: PokemonForm("mow")),
                  TrainingFixture.graduate("d", speciesID: 386, form: PokemonForm("speed"))],
            inventory: ["gracidea": 1, "rotomCatalog": 1, "meteorite": 1])
        state.raisedEntryID = nil
        let again = try JSONDecoder().decode(CompanionState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(again.dex.map(\.form), [PokemonForm("sky"), PokemonForm("mow"), PokemonForm("speed")])
        XCTAssertEqual(again.inventory, ["gracidea": 1, "rotomCatalog": 1, "meteorite": 1])
    }
}
