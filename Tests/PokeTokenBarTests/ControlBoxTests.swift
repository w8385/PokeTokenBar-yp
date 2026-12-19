import Foundation
import PTBControl
import XCTest
@testable import PokeTokenBar

private func levelUp(_ id: Int, _ children: [EvoNode] = [], item: String? = nil) -> EvoNode {
    EvoNode(speciesID: id, children: children,
            methods: [item.map { EvoMethod(trigger: "use-item", item: $0) } ?? EvoMethod(trigger: "level-up")])
}

private let kubfuTree = EvoNode(speciesID: 891, children: [EvoNode(speciesID: 892, children: [], methods: [
    EvoMethod(trigger: "tower-of-darkness"), EvoMethod(trigger: "tower-of-waters"),
])])

private struct TreeProvider: PokeProviding {
    let tree: EvoNode
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: tree.speciesID, tree: tree, rarity: .common, names: [:])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

/// The local-only box kinds (`docs/CONTROL.md`) through the router, with their refusals, and `ptb` over a real socket.
@MainActor
final class ControlBoxTests: XCTestCase {
    private struct Rig {
        let store: CompanionStore
        let battle: BattleEntryStore
        let router: ControlRouter
    }

    private struct Answer {
        let status: Int
        let reason: String?
        let result: [String: Any]
    }

    // MARK: Shop receipts

    func testUndoTakesBackAnInAppPurchaseOnceAndReceiptClosesIt() async throws {
        let rig = try await boxRig()
        let key = ItemKind.rareCandy.rawValue
        let wallet = rig.store.availableTokens
        XCTAssertTrue(rig.store.buy(.rareCandy, count: 2))

        let undo = await post(rig, "undo", ["key": key])
        XCTAssertNil(undo.reason)
        XCTAssertEqual(undo.result["wallet"] as? Int, wallet)
        XCTAssertEqual(rig.store.itemCount(.rareCandy), 0)
        let again = await post(rig, "undo", ["key": key])
        XCTAssertEqual(again.reason, ControlBox.Reason.noReceipt)
        XCTAssertEqual(again.status, 422)

        XCTAssertTrue(rig.store.buy(.rareCandy))
        let dismissed = await post(rig, "receipt", ["key": key])
        XCTAssertNil(dismissed.reason)
        XCTAssertNil(rig.store.purchaseReceipts[key])
        let undoAfter = await post(rig, "undo", ["key": key])
        XCTAssertEqual(undoAfter.reason, ControlBox.Reason.noReceipt)
        XCTAssertEqual(rig.store.itemCount(.rareCandy), 1, "a closed receipt cannot be undone")
    }

    func testUndoIsRefusedOnceTheBoughtItemIsHeld() async throws {
        let rig = try await boxRig()
        XCTAssertTrue(rig.store.buy(.leftovers))
        XCTAssertTrue(rig.store.equip(.leftovers, to: "onix"))
        let answer = await post(rig, "undo", ["key": ItemKind.leftovers.rawValue])
        XCTAssertEqual(answer.reason, ControlBox.Reason.noItem)
        XCTAssertEqual(rig.store.heldItemRef(of: "onix"), .item(.leftovers))
    }

    // MARK: Raising and the party

    func testRaiseParksTheLineAndTheParkedIDTakesItBack() async throws {
        let rig = try await boxRig()
        let raise = await post(rig, "raise", ["id": "onix"])
        XCTAssertNil(raise.reason)
        XCTAssertEqual(rig.store.state.raisedEntryID, "onix")
        XCTAssertEqual(rig.store.state.parkedPartyID, TrainingFixture.activeID)
        let twice = await post(rig, "raise", ["id": "onix"])
        XCTAssertEqual(twice.reason, ControlBox.Reason.unchanged)
        let gone = await post(rig, "raise", ["id": "nobody"])
        XCTAssertEqual(gone.reason, ControlBox.Reason.gone)

        let back = await post(rig, "raise", ["id": TrainingFixture.activeID])
        XCTAssertNil(back.reason)
        XCTAssertNil(rig.store.state.raisedEntryID)
    }

    func testRaiseRefusesAPokemonListedInATrade() async throws {
        let rig = try await boxRig()
        rig.store.lockForTrade("onix")
        let answer = await post(rig, "raise", ["id": "onix"])
        XCTAssertEqual(answer.reason, ControlBox.Reason.tradeLocked)
        XCTAssertNil(rig.store.state.raisedEntryID)
    }

    func testRaiseWaitsWhileAnEggHatches() async throws {
        let rig = try await boxRig()
        let raised = await post(rig, "raise", ["id": "onix"])
        XCTAssertNil(raised.reason)
        rig.store.isHatching = true
        let back = await post(rig, "raise", ["id": TrainingFixture.activeID])
        XCTAssertEqual(back.reason, ControlBox.Reason.hatching)
        let other = await post(rig, "raise", ["id": "pika"])
        XCTAssertEqual(other.reason, ControlBox.Reason.hatching)
        XCTAssertEqual(rig.store.state.raisedEntryID, "onix")
    }

    func testPartyAddsMovesAndSendsBackButKeepsTheMainPinned() async throws {
        let rig = try await boxRig()
        let main = TrainingFixture.activeID
        for id in ["onix", "pika"] {
            let answer = await post(rig, "party", ["action": "add", "id": id])
            XCTAssertNil(answer.reason, id)
        }
        XCTAssertEqual(rig.store.state.party, [main, "onix", "pika"])
        let again = await post(rig, "party", ["action": "add", "id": "onix"])
        XCTAssertEqual(again.reason, ControlBox.Reason.unchanged)

        let moved = await post(rig, "party", ["action": "move", "id": "pika", "by": -1])
        XCTAssertEqual(moved.result["party"] as? [String], [main, "pika", "onix"])
        let intoMain = await post(rig, "party", ["action": "move", "id": "pika", "by": -1])
        XCTAssertEqual(intoMain.reason, ControlBox.Reason.notApplicable)
        let fromMain = await post(rig, "party", ["action": "move", "id": main, "by": 1])
        XCTAssertEqual(fromMain.reason, ControlBox.Reason.pinned)
        let farMove = await post(rig, "party", ["action": "move", "id": "pika", "by": 2])
        XCTAssertEqual(farMove.reason, ControlBox.Reason.invalid)

        let removeMain = await post(rig, "party", ["action": "remove", "id": main])
        XCTAssertEqual(removeMain.reason, ControlBox.Reason.pinned)
        let removed = await post(rig, "party", ["action": "remove", "id": "onix"])
        XCTAssertNil(removed.reason)
        XCTAssertEqual(rig.store.state.party, [main, "pika"])
    }

    func testPartyAddIsRefusedWhenTheSlotsAreFull() async throws {
        let rig = try await boxRig { $0.dex.append(TrainingFixture.graduate("extra", speciesID: 25)) }
        for id in ["pika", "onix", "thund", "pie", "hoopa"] { XCTAssertTrue(rig.store.addToParty(entryID: id)) }
        XCTAssertTrue(rig.store.state.isPartyFull)
        let answer = await post(rig, "party", ["action": "add", "id": "extra"])
        XCTAssertEqual(answer.reason, ControlBox.Reason.partyFull)
    }

    func testMainMakesABoxPokemonTheRaisedOne() async throws {
        let rig = try await boxRig()
        XCTAssertTrue(rig.store.addToParty(entryID: "onix"))
        let answer = await post(rig, "party", ["action": "main", "id": "onix"])
        XCTAssertNil(answer.reason)
        XCTAssertEqual(rig.store.state.mainPartyID, "onix")
        let again = await post(rig, "party", ["action": "main", "id": "onix"])
        XCTAssertEqual(again.reason, ControlBox.Reason.unchanged)
        let outside = await post(rig, "party", ["action": "main", "id": "pie"])
        XCTAssertEqual(outside.reason, ControlBox.Reason.notApplicable)
    }

    func testRepresentativeTogglesSetsAndClears() async throws {
        let rig = try await boxRig()
        let toggled = await post(rig, "representative", ["action": "toggle", "id": "onix"])
        XCTAssertNil(toggled.reason)
        XCTAssertEqual(toggled.result["species_id"] as? Int, 95)
        let set = await post(rig, "representative", ["action": "set", "species_id": 10])
        XCTAssertNil(set.reason)
        XCTAssertEqual(rig.store.state.representativeSpeciesID, 10)
        let same = await post(rig, "representative", ["action": "set", "species_id": 10])
        XCTAssertEqual(same.reason, ControlBox.Reason.unchanged)
        let unknown = await post(rig, "representative", ["action": "set", "species_id": 151])
        XCTAssertEqual(unknown.reason, ControlBox.Reason.notOwned)
        let cleared = await post(rig, "representative", ["action": "clear"])
        XCTAssertNil(cleared.reason)
        XCTAssertNil(rig.store.state.representativeSpeciesID)
        let clearAgain = await post(rig, "representative", ["action": "clear"])
        XCTAssertEqual(clearAgain.reason, ControlBox.Reason.unchanged)
    }

    // MARK: Held items

    func testItemEquipsUnequipsAndKeepsTheItemClause() async throws {
        let rig = try await boxRig(inventory: [ItemKind.leftovers.rawValue: 2])
        let key = ItemKind.leftovers.rawValue
        let equipped = await post(rig, "item", ["action": "equip", "id": "onix", "key": key])
        XCTAssertNil(equipped.reason)
        XCTAssertEqual(equipped.result["item_key"] as? String, key)
        let again = await post(rig, "item", ["action": "equip", "id": "onix", "key": key])
        XCTAssertEqual(again.reason, ControlBox.Reason.unchanged)

        XCTAssertTrue(rig.battle.add("onix"))
        XCTAssertTrue(rig.battle.add("pika"))
        let clash = await post(rig, "item", ["action": "equip", "id": "pika", "key": key])
        XCTAssertEqual(clash.reason, ControlBox.Reason.itemClause)
        XCTAssertNil(rig.store.state.heldItems["pika"])

        let missing = await post(rig, "item", ["action": "equip", "id": "pie", "key": ItemKind.everstone.rawValue])
        XCTAssertEqual(missing.reason, ControlBox.Reason.noItem)
        let gone = await post(rig, "item", ["action": "equip", "id": "nobody", "key": key])
        XCTAssertEqual(gone.reason, ControlBox.Reason.gone)

        let off = await post(rig, "item", ["action": "unequip", "id": "onix"])
        XCTAssertNil(off.reason)
        XCTAssertNil(rig.store.state.heldItems["onix"])
        let offAgain = await post(rig, "item", ["action": "unequip", "id": "onix"])
        XCTAssertEqual(offAgain.reason, ControlBox.Reason.unchanged)
    }

    func testItemEquipsAMegaStoneSoItsOwnSpeciesMegaEvolves() async throws {
        let steelixite = try XCTUnwrap(MegaStone.all.first { $0.slug == "steelixite" })
        let gyaradosite = try XCTUnwrap(MegaStone.all.first { $0.slug == "gyaradosite" })
        let rig = try await boxRig(inventory: [steelixite.inventoryKey: 1, gyaradosite.inventoryKey: 1]) {
            $0.dex.append(TrainingFixture.graduate("steelix", speciesID: 208))
        }
        let equipped = await post(rig, "item", ["action": "equip", "id": "steelix", "key": steelixite.inventoryKey])
        XCTAssertNil(equipped.reason)
        XCTAssertEqual(rig.store.megaForm(of: "steelix", speciesID: 208)?.megaID, steelixite.megaID)

        let wrongHolder = await post(rig, "item", ["action": "equip", "id": "onix", "key": gyaradosite.inventoryKey])
        XCTAssertNil(wrongHolder.reason, "the Box lets any Pokémon hold any stone")
        XCTAssertNil(rig.store.megaForm(of: "onix", speciesID: 95))
    }

    func testItemIsRefusedOnATradeListedPokemon() async throws {
        let rig = try await boxRig(inventory: [ItemKind.leftovers.rawValue: 1])
        rig.store.lockForTrade("onix")
        let answer = await post(rig, "item", ["action": "equip", "id": "onix", "key": ItemKind.leftovers.rawValue])
        XCTAssertEqual(answer.reason, ControlBox.Reason.tradeLocked)
    }

    // MARK: Bag on the line

    func testCandyGoesToTheLineOnlyAndNeverPastWhatItCanUse() async throws {
        let rig = try await lineRig(levelUp(4, [levelUp(5, [levelUp(6)])]), inventory: [.rareCandy: 3])
        let id = try lineID(rig)
        let graduate = await post(rig, "candy", ["id": "someone-else", "count": 1])
        XCTAssertEqual(graduate.reason, ControlBox.Reason.notApplicable)
        let zero = await post(rig, "candy", ["id": id, "count": 0])
        XCTAssertEqual(zero.reason, ControlBox.Reason.invalid)
        let most = rig.store.maxRareCandyUseCount
        XCTAssertGreaterThan(most, 0)
        let tooMany = await post(rig, "candy", ["id": id, "count": most + 1])
        XCTAssertEqual(tooMany.reason, ControlBox.Reason.tooMany)
        XCTAssertEqual(rig.store.itemCount(.rareCandy), 3)

        let used = await post(rig, "candy", ["id": id, "count": 1])
        XCTAssertNil(used.reason)
        XCTAssertEqual(used.result["left"] as? Int, 2)
    }

    func testCandyWithoutCandyIsNoItem() async throws {
        let rig = try await lineRig(levelUp(4, [levelUp(5)]))
        let answer = await post(rig, "candy", ["id": try lineID(rig), "count": 1])
        XCTAssertEqual(answer.reason, ControlBox.Reason.noItem)
    }

    func testStoneEvolvesTheLineAndAWrongStoneIsKept() async throws {
        let rig = try await lineRig(levelUp(1, [levelUp(2, item: "fire-stone")]), inventory: [.fireStone: 1, .waterStone: 1])
        let id = try lineID(rig)
        let wrong = await post(rig, "stone", ["id": id, "key": ItemKind.waterStone.rawValue])
        XCTAssertEqual(wrong.reason, ControlBox.Reason.wrongTarget)
        XCTAssertEqual(rig.store.itemCount(.waterStone), 1)
        let notStone = await post(rig, "stone", ["id": id, "key": ItemKind.leftovers.rawValue])
        XCTAssertEqual(notStone.reason, ControlBox.Reason.invalid)

        let fire = await post(rig, "stone", ["id": id, "key": ItemKind.fireStone.rawValue])
        XCTAssertNil(fire.reason)
        XCTAssertEqual(rig.store.currentSpeciesID, 2)
        XCTAssertEqual(rig.store.itemCount(.fireStone), 0)
    }

    func testStoneIsKeptWhileTheLineHoldsAnEverstone() async throws {
        let rig = try await lineRig(levelUp(1, [levelUp(2, item: "fire-stone")]), inventory: [.fireStone: 1, .everstone: 1])
        let id = try lineID(rig)
        XCTAssertTrue(rig.store.equip(.everstone, to: id))
        let answer = await post(rig, "stone", ["id": id, "key": ItemKind.fireStone.rawValue])
        XCTAssertEqual(answer.reason, ControlBox.Reason.everstone)
        XCTAssertEqual(rig.store.itemCount(.fireStone), 1)
    }

    // MARK: Evolution

    func testEvolveRunsOnlyForAPokemonThatWaits() async throws {
        let rig = try await lineRig(levelUp(4, [levelUp(5)])) { $0.autoEvolve = false }
        let id = try lineID(rig)
        let early = await post(rig, "evolve", ["id": id])
        XCTAssertEqual(early.reason, ControlBox.Reason.notReady)

        rig.store.applyUsage(rig.store.tokensToNext + 5)
        XCTAssertTrue(rig.store.isWaitingToEvolve(id))
        let evolved = await post(rig, "evolve", ["id": id])
        XCTAssertNil(evolved.reason)
        XCTAssertEqual(rig.store.currentSpeciesID, 5)
    }

    func testEvolveSaysAutoEvolveWhenTheAppEvolvesByItself() async throws {
        let rig = try await lineRig(levelUp(4, [levelUp(5, [levelUp(6)])]))
        let answer = await post(rig, "evolve", ["id": try lineID(rig)])
        XCTAssertEqual(answer.reason, ControlBox.Reason.autoEvolve)
    }

    func testEvolveTowerPicksTheStepsTowerOnce() async throws {
        let rig = try await lineRig(kubfuTree)
        let id = try lineID(rig)
        XCTAssertEqual(rig.store.towerChoices, ["darkness", "waters"], "the card offers the towers before the step opens")
        let unknown = await post(rig, "evolve", ["action": "tower", "id": id, "tower": "fire"])
        XCTAssertEqual(unknown.reason, ControlBox.Reason.invalid)
        let notLine = await post(rig, "evolve", ["action": "tower", "id": "someone-else", "tower": "waters"])
        XCTAssertEqual(notLine.reason, ControlBox.Reason.gone)

        let chosen = await post(rig, "evolve", ["action": "tower", "id": id, "tower": "waters"])
        XCTAssertNil(chosen.reason)
        XCTAssertEqual(chosen.result["tower"] as? String, "waters")
        let again = await post(rig, "evolve", ["action": "tower", "id": id, "tower": "darkness"])
        XCTAssertEqual(again.reason, ControlBox.Reason.unchanged)

        rig.store.applyUsage(rig.store.tokensToNext)
        XCTAssertEqual(rig.store.currentSpeciesID, 892)
        XCTAssertEqual(rig.store.currentForm, PokemonForm("rapid-strike"))
    }

    func testGraduateSkipsTheWaitingEvolution() async throws {
        let rig = try await lineRig(kubfuTree)
        let id = try lineID(rig)
        let early = await post(rig, "graduate", ["id": id])
        XCTAssertEqual(early.reason, ControlBox.Reason.notReady)
        rig.store.applyUsage(rig.store.tokensToNext)

        let answer = await post(rig, "graduate", ["id": id])
        XCTAssertNil(answer.reason)
        XCTAssertEqual(rig.store.state.dex.first { $0.id == id }?.finalID, 891)
        XCTAssertNotEqual(ControlBox.lineID(rig.store), id)
    }

    // MARK: Moves

    func testMovesChooseSwapForgetAndReset() async throws {
        let rig = try await boxRig()
        rig.battle.setMoves(MoveChoice(pokemonID: 95, moves: [33, 88]), for: "onix")

        let chosen = await post(rig, "moves", ["action": "choose", "id": "onix", "slot": 3, "move": 106])
        XCTAssertEqual(chosen.result["moves"] as? [Int], [33, 88, 106])
        let same = await post(rig, "moves", ["action": "choose", "id": "onix", "slot": 1, "move": 33])
        XCTAssertEqual(same.reason, ControlBox.Reason.unchanged)
        let past = await post(rig, "moves", ["action": "choose", "id": "onix", "slot": 5, "move": 20])
        XCTAssertEqual(past.reason, ControlBox.Reason.invalid)
        let tm = await post(rig, "moves", ["action": "choose", "id": "onix", "slot": 1, "move": 89, "machine": true])
        XCTAssertEqual(tm.reason, ControlBox.Reason.noMachine)

        let swapped = await post(rig, "moves", ["action": "swap", "id": "onix", "slot": 1, "with": 3])
        XCTAssertEqual(swapped.result["moves"] as? [Int], [106, 88, 33])

        let forgot = await post(rig, "forget", ["id": "onix", "slot": 2])
        XCTAssertEqual(forgot.result["moves"] as? [Int], [106, 33])
        _ = await post(rig, "forget", ["id": "onix", "slot": 1])
        let last = await post(rig, "forget", ["id": "onix", "slot": 1])
        XCTAssertEqual(last.reason, ControlBox.Reason.lastMove)

        let reset = await post(rig, "forget", ["id": "onix", "all": true])
        XCTAssertNil(reset.reason)
        XCTAssertNil(rig.battle.moveChoices["onix"])
        let defaults = await post(rig, "moves", ["action": "swap", "id": "onix", "slot": 1, "with": 2])
        XCTAssertEqual(defaults.reason, ControlBox.Reason.noMoves)
        let resetAgain = await post(rig, "forget", ["id": "onix", "all": true])
        XCTAssertEqual(resetAgain.reason, ControlBox.Reason.unchanged)
    }

    // MARK: Ball skins

    func testBallBuysASkinAndPutsAPokemonInIt() async throws {
        let rig = try await boxRig()
        let ball = BallSkin.great
        let wallet = rig.store.availableTokens
        let stale = await post(rig, "ball", ["action": "buy", "ball": "great", "price": ball.price + 1])
        XCTAssertEqual(stale.reason, ControlBox.Reason.priceChanged)
        let standard = await post(rig, "ball", ["action": "buy", "ball": "standard"])
        XCTAssertEqual(standard.reason, ControlBox.Reason.invalid)

        let bought = await post(rig, "ball", ["action": "buy", "ball": "great", "price": ball.price])
        XCTAssertNil(bought.reason)
        XCTAssertEqual(bought.result["wallet"] as? Int, wallet - ball.price)
        XCTAssertNil(rig.store.purchaseReceipts[ball.inventoryKey], "like `ptb buy`, it cannot be undone")

        let unowned = await post(rig, "ball", ["action": "set", "id": "onix", "ball": "ultra"])
        XCTAssertEqual(unowned.reason, ControlBox.Reason.noItem)
        let set = await post(rig, "ball", ["action": "set", "id": "onix", "ball": ball.inventoryKey])
        XCTAssertNil(set.reason)
        XCTAssertEqual(rig.store.ballSkin(of: "onix"), ball)
        let again = await post(rig, "ball", ["action": "set", "id": "onix", "ball": "great"])
        XCTAssertEqual(again.reason, ControlBox.Reason.unchanged)
        let gone = await post(rig, "ball", ["action": "set", "id": "nobody", "ball": "great"])
        XCTAssertEqual(gone.reason, ControlBox.Reason.gone)
    }

    // MARK: Contract

    func testBoxKindsAreLocalOnlySoSlackSkipsThem() async throws {
        let rig = try await boxRig()
        let actions = ControlActions(registry: RemoteOpAppliers.registry(battleEntry: rig.battle))
        XCTAssertEqual(actions.slackKinds, ["buy", "lineup", "train"])
        let sync = RemoteOpsSync(store: rig.store, actions: actions)
        let op = RemoteOp(id: 1, kind: "party", payload: Self.data(["action": "add", "id": "onix"]))
        await sync.prepare([op])
        await sync.apply([op])
        XCTAssertFalse(rig.store.state.party.contains("onix"), "a Slack op of a local kind changes nothing")
    }

    func testOnlyUndoGraduateAndForgetAreDestructive() async throws {
        let rig = try await boxRig()
        let registry = RemoteOpAppliers.registry(battleEntry: rig.battle)
        for kind in ControlBox.kinds.map(\.kind) {
            let action = try XCTUnwrap(registry[kind], kind)
            XCTAssertEqual(action.destructive, ["undo", "graduate", "forget"].contains(kind), kind)
            XCTAssertFalse(action.slack, kind)
        }
    }

    func testAChangedSpeciesIsEvolvedNotApplied() async throws {
        let rig = try await boxRig(inventory: [ItemKind.leftovers.rawValue: 1])
        let answer = await post(rig, "item", ["action": "equip", "id": "onix", "pokemon_id": 208,
                                              "key": ItemKind.leftovers.rawValue])
        XCTAssertEqual(answer.reason, ControlBox.Reason.evolved)
        XCTAssertNil(rig.store.state.heldItems["onix"])
    }

    // MARK: The pokemon read

    func testPokemonShowsOneEntryAndWhatEachActionWouldAnswer() async throws {
        let rig = try await boxRig(inventory: [ItemKind.leftovers.rawValue: 1])
        rig.battle.setMoves(MoveChoice(pokemonID: 95, moves: [33, 88]), for: "onix")
        let object = try await read(rig, ["id": "onix"])
        let onix = try XCTUnwrap(object["pokemon"] as? [String: Any])
        XCTAssertEqual(onix["pokemon_id"] as? Int, 95)
        XCTAssertEqual(onix["role"] as? String, "graduate")
        XCTAssertEqual((onix["moves"] as? [String: Any])?["chosen"] as? [Int], [33, 88])
        let actions = try XCTUnwrap(onix["actions"] as? [String: String])
        XCTAssertEqual(actions["party add"], "ok")
        XCTAssertEqual(actions["party remove"], ControlBox.Reason.unchanged)
        XCTAssertEqual(actions["graduate"], ControlBox.Reason.notApplicable)
        XCTAssertEqual(actions["forget all"], "ok")
        XCTAssertEqual((onix["equip"] as? [String: String])?[ItemKind.leftovers.rawValue], "ok")
        XCTAssertEqual(onix["balls"] as? [String: String], [BallSkin.standard.rawValue: ControlBox.Reason.unchanged],
                       "only the balls it could be put in")

        let partyAdd = await post(rig, "party", ["action": "add", "id": "onix"])
        XCTAssertNil(partyAdd.reason, "the read's ok is what the write does")
        let after = try await read(rig, ["id": "onix"])
        XCTAssertEqual(((after["pokemon"] as? [String: Any])?["actions"] as? [String: String])?["party add"],
                       ControlBox.Reason.unchanged)

        let nobody = try await read(rig, ["id": "nobody"])
        XCTAssertTrue(nobody["pokemon"] is NSNull)
    }

    func testPokemonShowsTheLinesCandyStonesAndTowers() async throws {
        let rig = try await lineRig(kubfuTree, inventory: [.rareCandy: 2, .fireStone: 1])
        let id = try lineID(rig)
        let object = try await read(rig, ["id": id])
        let line = try XCTUnwrap(object["pokemon"] as? [String: Any])
        XCTAssertEqual(line["role"] as? String, "line")
        XCTAssertEqual(line["candy_max"] as? Int, rig.store.maxRareCandyUseCount)
        let evolution = try XCTUnwrap(line["evolution"] as? [String: Any])
        XCTAssertEqual(evolution["towers"] as? [String], ["darkness", "waters"])
        let stones = try XCTUnwrap(evolution["stones"] as? [[String: Any]])
        XCTAssertEqual(stones.first?["key"] as? String, ItemKind.fireStone.rawValue)
        XCTAssertEqual(stones.first?["answer"] as? String, ControlBox.Reason.wrongTarget)
        let actions = try XCTUnwrap(line["actions"] as? [String: String])
        XCTAssertEqual(actions["candy"], "ok")
        XCTAssertEqual(actions["graduate"], ControlBox.Reason.notReady)

        let candy = await post(rig, "candy", ["id": id, "count": 1])
        XCTAssertNil(candy.reason, "the read's ok is what the write does")
    }

    // MARK: ptb over a real socket

    func testPtbRunsBoxCommandsAndDestructiveOnesNeedYes() async throws {
        let rig = try await boxRig()
        rig.battle.setMoves(MoveChoice(pokemonID: 95, moves: [33, 88]), for: "onix")
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ptb-box-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent(ControlProtocol.socketName).path
        let router = rig.router
        let server = ControlServer(path: path) { await router.handle($0) }
        try server.start()
        defer { server.stop() }
        func ptb(_ arguments: [String]) async -> (code: Int32, out: String, err: String) {
            await Task.detached { PTBCommandLine.main(arguments: arguments, environment: ["PTB_SOCKET": path]) }.value
        }

        let add = await ptb(["party", "add", "onix"])
        XCTAssertEqual(add.code, PTBCommandLine.Exit.ok, add.err)
        XCTAssertEqual(rig.store.state.party, [TrainingFixture.activeID, "onix"])
        let party = await ptb(["party"])
        XCTAssertEqual(party.code, PTBCommandLine.Exit.ok, party.err)

        let unconfirmed = await ptb(["forget", "onix", "1"])
        XCTAssertNotEqual(unconfirmed.code, PTBCommandLine.Exit.ok)
        XCTAssertTrue(unconfirmed.err.contains("--yes"), unconfirmed.err)
        XCTAssertEqual(rig.battle.moveChoices["onix"]?.moves, [33, 88])
        let confirmed = await ptb(["forget", "onix", "1", "--yes"])
        XCTAssertEqual(confirmed.code, PTBCommandLine.Exit.ok, confirmed.err)
        XCTAssertEqual(rig.battle.moveChoices["onix"]?.moves, [88])

        let set = await ptb(["moves", "set", "onix", "33", "88", "106"])
        XCTAssertEqual(set.code, PTBCommandLine.Exit.ok, set.err)
        XCTAssertEqual(rig.battle.moveChoices["onix"]?.moves, [33, 88, 106])
        let swap = await ptb(["moves", "swap", "onix", "1", "3"])
        XCTAssertEqual(swap.code, PTBCommandLine.Exit.ok, swap.err)
        let shown = await ptb(["moves", "onix"])
        XCTAssertEqual(shown.out, "106 88 33\n")

        let refused = await ptb(["party", "move", "onix", "left"])
        XCTAssertEqual(refused.code, PTBCommandLine.Exit.refused)
        let pokemon = await ptb(["pokemon", "onix", "--json"])
        XCTAssertEqual(pokemon.code, PTBCommandLine.Exit.ok, pokemon.err)
        XCTAssertTrue(pokemon.out.contains("\"actions\""), pokemon.out)
        let usage = await ptb(["candy"])
        XCTAssertEqual(usage.code, PTBCommandLine.Exit.usage)
    }

    // MARK: Helpers

    /// An active Pikachu (no line data) and five graduates in the Box.
    private func boxRig(inventory: [String: Int] = [:], _ edit: (inout CompanionState) -> Void = { _ in }) async throws -> Rig {
        let fixture = try TrainingFixture(self)
        var state = TrainingFixture.state(dex: [
            TrainingFixture.graduate("pika", speciesID: 25),
            TrainingFixture.graduate("onix", speciesID: 95),
            TrainingFixture.graduate("thund", speciesID: 642, form: PokemonForm("incarnate")),
            TrainingFixture.graduate("pie", speciesID: 10),
            TrainingFixture.graduate("hoopa", speciesID: 720),
        ], inventory: inventory)
        state.party = [TrainingFixture.activeID]
        edit(&state)
        let store = try await fixture.store(state)
        return rig(store, BattleEntryStore(defaults: fixture.defaults))
    }

    /// A line hatched from `tree`, loaded, so candy, stones and evolution work on it.
    private func lineRig(_ tree: EvoNode, inventory: [ItemKind: Int] = [:],
                         _ edit: (inout CompanionState) -> Void = { _ in }) async throws -> Rig {
        var state = CompanionState()
        state.installBaselineSet = true
        for (kind, count) in inventory { state.inventory[kind.rawValue] = count }
        edit(&state)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("control-box-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let suite = TestScratch.suiteName("control-box")
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let store = CompanionStore(provider: TreeProvider(tree: tree), clock: { TrainingFixture.now }, fileURL: file,
                                   rng: SeededRNG(seed: 1), dittoDisguiseRollingEnabled: false, defaults: defaults)
        await store.hatch(baseID: tree.speciesID)
        XCTAssertNotNil(store.currentLine)
        return rig(store, BattleEntryStore(defaults: defaults))
    }

    private func rig(_ store: CompanionStore, _ battle: BattleEntryStore) -> Rig {
        let actions = ControlActions(registry: RemoteOpAppliers.registry(battleEntry: battle))
        return Rig(store: store, battle: battle,
                   router: ControlRouter(store: store, battleEntry: battle, actions: actions, appVersion: "9.9.9"))
    }

    private func lineID(_ rig: Rig) throws -> String {
        try XCTUnwrap(ControlBox.lineID(rig.store))
    }

    private func post(_ rig: Rig, _ kind: String, _ payload: [String: Any]) async -> Answer {
        let response = await rig.router.handle(
            ControlRequest(method: "POST", path: "/v1/actions/\(kind)", body: Self.data(payload)))
        let object = response.jsonObject ?? [:]
        return Answer(status: response.status, reason: object["reason"] as? String,
                      result: object["result"] as? [String: Any] ?? [:])
    }

    private func read(_ rig: Rig, _ query: [String: String]) async throws -> [String: Any] {
        let response = await rig.router.handle(ControlRequest(method: "GET", path: "/v1/pokemon", query: query))
        XCTAssertEqual(response.status, 200)
        return try XCTUnwrap(response.jsonObject)
    }

    private static func data(_ payload: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
    }
}
