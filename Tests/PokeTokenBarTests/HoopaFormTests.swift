import XCTest
@testable import PokeTokenBar

@MainActor
final class HoopaFormTests: XCTestCase {
    private let confined = PokemonForm("confined")
    private let unbound = PokemonForm("unbound")
    private static let hyperspaceHole = 593
    private static let hyperspaceFury = 621
    private static let psychic = 94
    private static let thunderbolt = 85

    private func rig(inventory: [String: Int], form: PokemonForm? = nil) async throws -> (CompanionStore, BattleEntryStore) {
        let fixture = try TrainingFixture(self)
        let hoopa = TrainingFixture.graduate("hoopa", speciesID: 720, form: form,
                                            profile: TrainingFixture.profile("p-hoopa", ability: "magician"))
        let store = try await fixture.store(TrainingFixture.state(dex: [hoopa], inventory: inventory),
                                            loadDetailsFor: [720])
        return (store, BattleEntryStore(defaults: fixture.defaults))
    }

    private func uploaded(_ store: CompanionStore, _ battle: BattleEntryStore) throws -> PartyMember {
        let party = BattleEntry.party(state: store.state, slots: [BattleEntrySlot(instanceID: "hoopa")],
                                      moveChoices: battle.moveChoices, rentalSpeciesID: 25)
        return try XCTUnwrap(party.first)
    }

    func testTheCatalogListsConfinedFirstAndUnboundAsItsOwnVariety() {
        let entries = PokemonForm.entries(speciesID: 720)
        XCTAssertEqual(entries.map(\.form), [confined, unbound])
        XCTAssertEqual(entries.map(\.formID), [720, 10188])
        XCTAssertEqual(entries.map(\.pokemonID), [nil, 10086])
        XCTAssertEqual(FormTool.tool(forSpecies: 720), .prisonBottle)
        XCTAssertEqual(PokemonForm.resolved(speciesID: 720, form: nil), confined)
    }

    func testUnboundDrawsTheVarietySpritesStillAnimatedAndShiny() {
        let base = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon"
        func url(animated: Bool, shiny: Bool, form: PokemonForm?) -> String {
            SpriteStore.spriteURL(speciesID: 720, animated: animated, shiny: shiny, form: form).absoluteString
        }
        XCTAssertEqual(url(animated: false, shiny: false, form: unbound), "\(base)/10086.png")
        XCTAssertEqual(url(animated: false, shiny: true, form: unbound), "\(base)/shiny/10086.png")
        XCTAssertEqual(url(animated: true, shiny: false, form: unbound), "\(base)/other/showdown/10086.gif")
        XCTAssertEqual(url(animated: true, shiny: true, form: unbound), "\(base)/other/showdown/shiny/10086.gif")
        XCTAssertEqual(url(animated: true, shiny: true, form: confined), "\(base)/other/showdown/shiny/720.gif")
    }

    func testTheFormChangeNeedsThePrisonBottleAndKeepsIt() async throws {
        let (none, _) = try await rig(inventory: [:])
        XCTAssertEqual(none.changeForm(of: "hoopa", to: unbound), .unavailable)
        let (wrongTool, _) = try await rig(inventory: ["revealGlass": 1])
        XCTAssertEqual(wrongTool.changeForm(of: "hoopa", to: unbound), .unavailable)
        XCTAssertEqual(wrongTool.trainable(id: "hoopa")?.form, confined)

        let (store, _) = try await rig(inventory: ["prisonBottle": 1])
        XCTAssertEqual(store.changeForm(of: "hoopa", to: unbound), .changed)
        XCTAssertEqual(store.trainable(id: "hoopa")?.form, unbound)
        XCTAssertEqual(store.changeForm(of: "hoopa", to: confined), .changed)
        XCTAssertEqual(store.changeForm(of: "hoopa", to: confined), .unchanged)
        XCTAssertEqual(store.itemCount(.prisonBottle), 1)
    }

    func testUnboundUploadsVariety10086WithItsTypesStatsAndAbility() async throws {
        let (store, battle) = try await rig(inventory: ["prisonBottle": 1])
        XCTAssertEqual(try uploaded(store, battle).pokemonID, 720)
        XCTAssertEqual(store.changeForm(of: "hoopa", to: unbound), .changed)
        let member = try uploaded(store, battle)
        XCTAssertEqual(member.pokemonID, 10086)
        XCTAssertEqual(member.ability, "magician")
        XCTAssertEqual(member.formTool, "prisonBottle")
        XCTAssertEqual(member.forms?.map(\.pokemonID), [720, 10086])
        let profile = try XCTUnwrap(store.trainable(id: "hoopa")?.profile)
        let details = try XCTUnwrap(store.pokemonDetails(speciesID: 720, form: unbound, gender: profile.gender))
        XCTAssertEqual(details.types, ["psychic", "dark"])
        XCTAssertEqual(PokemonStatCalculator.order.map { details.baseStats[$0] }, [80, 160, 60, 170, 130, 80])
        XCTAssertEqual(store.pokemonDetails(speciesID: 720, form: confined, gender: profile.gender)?.types,
                       ["psychic", "ghost"])
    }

    func testAnOldSaveHoopaIsConfinedAndUnboundSurvivesASaveRoundTrip() throws {
        let json = #"{"economyVersion":2,"inventory":{"prisonBottle":1},"#
            + #""dex":[{"id":"h","baseID":720,"finalID":720,"chainOrder":[720],"rarity":"legendary","isShiny":true}],"#
            + #""collectedFinals":[]}"#
        var state = try JSONDecoder().decode(CompanionState.self, from: Data(json.utf8))
        XCTAssertEqual(PokemonForm.resolved(speciesID: 720, form: state.dex.first?.form), confined)
        XCTAssertEqual(state.inventory["prisonBottle"], 1)
        state.dex[0].form = unbound
        let again = try JSONDecoder().decode(CompanionState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(again.dex.first?.form, unbound)
        XCTAssertEqual(again.dex.first?.isShiny, true)
    }

    func testAFormChangeSwapsHyperspaceHoleAndFuryInTheChosenMoves() async throws {
        let (store, battle) = try await rig(inventory: ["prisonBottle": 1])
        let chosen = [Self.psychic, Self.hyperspaceHole, Self.thunderbolt]
        battle.setMoves(MoveChoice(pokemonID: 720, moves: chosen), for: "hoopa")

        XCTAssertEqual(store.changeForm(of: "hoopa", to: unbound), .changed)
        let fury = [Self.psychic, Self.hyperspaceFury, Self.thunderbolt]
        XCTAssertEqual(try uploaded(store, battle).moves, fury)
        XCTAssertEqual(battle.chosenMoves(for: "hoopa", pokemonID: 10086), fury)

        battle.chooseMove(Self.hyperspaceFury, at: 0, for: "hoopa", pokemonID: 10086, current: fury)
        XCTAssertEqual(store.changeForm(of: "hoopa", to: confined), .changed)
        XCTAssertEqual(try uploaded(store, battle).moves, [Self.hyperspaceHole, Self.psychic, Self.thunderbolt])
    }

    func testOnlyHoopasVarietiesCarryAChoiceAcrossAFormChange() {
        let landorus = MoveChoice(pokemonID: 645, moves: [89])
        XCTAssertNil(landorus.carried(to: 10021))
        XCTAssertNil(MoveChoice(pokemonID: 720, moves: [Self.hyperspaceHole]).carried(to: 645))
        XCTAssertEqual(landorus.carried(to: 645), landorus)
        let machine = MoveChoice(pokemonID: 10086, moves: [Self.hyperspaceFury, 87], machine: [87])
        XCTAssertEqual(machine.carried(to: 720), MoveChoice(pokemonID: 720, moves: [Self.hyperspaceHole, 87], machine: [87]))
    }
}
