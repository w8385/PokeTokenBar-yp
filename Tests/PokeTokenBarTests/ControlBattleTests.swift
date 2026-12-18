import Foundation
import PTBControl
import XCTest
@testable import PokeTokenBar

/// The tower, gym, coworker and trade actions and reads over the control API, against stubbed bot replies.
@MainActor
final class ControlBattleTests: XCTestCase {
    private static let server = "http://bot-host:8790"

    // MARK: Tower

    func testATowerFightSendsTheEntryAndReturnsTheWinAndItsBP() async throws {
        let rig = try await rig()
        rig.tower.replies["/v1/tower/battle"] = [(TowerFixtures.battle(won: true, battle: 1, best: 1, bp: 3), 200),
                                                 (TowerFixtures.battle(won: true, battle: 2, best: 2, bp: 2), 200)]
        let result = try await expectSuccess(rig, "tower", ["action": "fight"])
        XCTAssertEqual(result["won"] as? Bool, true)
        XCTAssertEqual(result["bp_won"] as? Int, 3)
        XCTAssertEqual(result["bp"] as? Int, 3)
        XCTAssertEqual(result["seed"] as? Int, 11)
        XCTAssertEqual(result["summary"] as? String, "Won battle 1 against Climber Haram in 7 turns, +3 BP")
        XCTAssertEqual(rig.store.state.tower.bp, 3)
        XCTAssertEqual((try rig.tower.body(of: 0)["team"] as? [Any])?.count, 3)
        let next = try await expectSuccess(rig, "tower", ["action": "fight"])
        XCTAssertEqual(next["battle"] as? Int, 2)
        XCTAssertEqual(rig.store.state.tower.bp, 5)
    }

    func testARejectedTokenAndAnUnreachableBotMapToTheirReasons() async throws {
        let rig = try await rig()
        rig.tower.replies["/v1/tower/battle"] = [(Data(), 401)]
        await expectRefusal(rig, "tower", ["action": "fight"], BattleReason.tokenRejected)
        let offline = try await self.rig(towerExchange: { _ in throw URLError(.notConnectedToInternet) })
        await expectRefusal(offline, "tower", ["action": "fight"], BattleReason.unreachable)
    }

    func testATowerFightWithoutAFullEntryIsRefusedBeforeTheBot() async throws {
        let rig = try await rig { $0.tower.entry = ["pika", "onix"] }
        await expectRefusal(rig, "tower", ["action": "fight"], BattleReason.noTeam)
        XCTAssertTrue(rig.tower.requests.isEmpty)
    }

    func testARateLimitedFightCarriesRetryAfterThroughTheRouter() async throws {
        let rig = try await rig()
        let limited = try JSONSerialization.data(withJSONObject: ["ok": false, "error": "rate_limited", "retry_after": 4])
        rig.tower.replies["/v1/tower/battle"] = [(limited, 429)]
        let response = await rig.router.handle(post("tower", ["action": "fight"]))
        XCTAssertEqual(response.status, 422)
        XCTAssertEqual(response.jsonObject?["reason"] as? String, BattleReason.rateLimited)
        XCTAssertEqual(response.jsonObject?["retry_after"] as? Double, 4)
    }

    func testTheBotsTeamLockedRefusalPassesThroughAndAnUnnamedOneKeepsItsText() async throws {
        let rig = try await rig()
        let locked = try JSONSerialization.data(withJSONObject: ["ok": false, "error": "team_locked"])
        let other = try JSONSerialization.data(withJSONObject: ["ok": false, "error": "season_closed"])
        rig.tower.replies["/v1/tower/battle"] = [(locked, 409), (other, 400)]
        await expectRefusal(rig, "tower", ["action": "fight"], "team_locked")
        rig.towerService.dismissResult()
        let outcome = await rig.actions.perform(kind: "tower", payload: Self.data(["action": "fight"]), store: rig.store)
        XCTAssertEqual(outcome.reason, BattleReason.botRefused)
        XCTAssertEqual(outcome.result["detail"] as? String, "season_closed")
    }

    func testAnythingSentDuringABattleGetsBusy409() async throws {
        let held = TowerHeldBot(reply: TowerFixtures.battle(won: true, battle: 1, best: 1, bp: 1))
        let rig = try await rig(towerExchange: held.exchange)
        let fight = Task { await rig.actions.perform(kind: "tower", payload: Self.data(["action": "fight"]), store: rig.store).reason }
        try await waitUntil("the battle to reach the bot") { held.isHolding }
        let before = rig.battleEntry.rentalSpeciesID
        let other = try XCTUnwrap(BattleEntry.rentalSpeciesIDs.first { $0 != before })
        let busy = await rig.router.handle(post("rental", ["species": other]))
        XCTAssertEqual(busy.status, 409)
        XCTAssertEqual(busy.jsonObject?["reason"] as? String, ControlReason.busy)
        held.answer()
        let reason = await fight.value
        XCTAssertNil(reason)
        XCTAssertEqual(rig.battleEntry.rentalSpeciesID, before)
    }

    func testAutoModeStartsAndReturnsThenStopEndsIt() async throws {
        let rig = try await rig()
        rig.tower.replies["/v1/tower/battle"] = [(TowerFixtures.battle(won: true, battle: 1, best: 1, bp: 1), 200)]
        let started = try await expectSuccess(rig, "tower", ["action": "auto", "mode": "entry"])
        XCTAssertEqual(started["auto"] as? Bool, true)
        XCTAssertTrue(rig.towerService.autoModes.contains(.entry))
        try await waitUntil("the first auto battle to wait for its dwell") { rig.sleeper.isHolding }
        XCTAssertEqual(rig.towerService.autoRunning, .entry)
        await expectRefusal(rig, "tower", ["action": "fight"], ControlReason.busy)
        let stopped = try await expectSuccess(rig, "tower", ["action": "stop"])
        XCTAssertEqual(stopped["stopped"] as? String, "entry")
        try await waitUntil("auto mode to end") { rig.towerService.autoRunning == nil }
        await expectRefusal(rig, "tower", ["action": "stop"], BattleReason.unchanged)
        _ = try await expectSuccess(rig, "tower", ["action": "auto", "mode": "entry", "on": false])
        XCTAssertFalse(rig.towerService.autoModes.contains(.entry))
    }

    func testRentalAutoModeNeedsAPickedTeam() async throws {
        let rig = try await rig()
        rig.tower.replies["/v1/tower/record"] = [(TowerFixtures.record(entry: TowerFixtures.run(streak: 0, best: 0),
                                                                       rental: TowerFixtures.run("rental", streak: 0, best: 0)), 200)]
        await expectRefusal(rig, "tower", ["action": "auto", "mode": "rental"], "no_rental")
        XCTAssertFalse(rig.towerService.autoModes.contains(.rental))
    }

    func testOfferPickAndSwapReachTheBotAndBadIndexesDoNot() async throws {
        let rig = try await rig()
        let offer = TowerTests.rentals([25, 6, 9, 3, 143, 130])
        rig.tower.replies["/v1/tower/rental"] = [
            (try JSONSerialization.data(withJSONObject: TowerFixtures.run("rental", streak: 0, best: 0, extra: ["offer": offer])), 200),
            (try JSONSerialization.data(withJSONObject: TowerFixtures.run("rental", streak: 0, best: 0,
                                                                          extra: ["team": TowerTests.rentals([6, 143, 9])])), 200),
            (try JSONSerialization.data(withJSONObject: TowerFixtures.run("rental", streak: 1, best: 1,
                                                                          extra: ["team": TowerTests.rentals([65, 143, 9])])), 200),
        ]
        let offered = try await expectSuccess(rig, "tower", ["action": "offer"])
        XCTAssertEqual(((offered["run"] as? [String: Any])?["offer"] as? [[String: Any]])?.count, 6)
        await expectRefusal(rig, "tower", ["action": "pick", "indexes": [1, 1, 2]], BattleReason.invalid)
        _ = try await expectSuccess(rig, "tower", ["action": "pick", "indexes": [1, 4, 2]])
        XCTAssertEqual(try rig.tower.body(of: 1)["pick"] as? [Int], [1, 4, 2])
        await expectRefusal(rig, "tower", ["action": "swap", "give": 0], BattleReason.invalid)
        _ = try await expectSuccess(rig, "tower", ["action": "swap", "give": 0, "take": 2])
        XCTAssertEqual(rig.towerService.runs[.rental]?.team?.first?.pokemonId, 65)
        XCTAssertEqual(rig.tower.requests.count, 3)
    }

    func testTheEntryKeepsTheSpeciesClauseAndTheRunLock() async throws {
        let rig = try await rig { $0.tower.entry = [] }
        await expectRefusal(rig, "tower", ["action": "entry", "ids": ["pika", "pika2"]], BattleReason.speciesClause)
        await expectRefusal(rig, "tower", ["action": "entry", "ids": ["pika", "nobody"]], BattleReason.gone)
        _ = try await expectSuccess(rig, "tower", ["action": "entry", "ids": ["pika", "onix", "pie"]])
        XCTAssertEqual(rig.fixture.reload().state.tower.entry, ["pika", "onix", "pie"])
        await expectRefusal(rig, "tower", ["action": "entry", "ids": ["pika", "onix", "pie"]], BattleReason.unchanged)
        rig.store.state.tower.records["entry"] = TowerModeRecord(streak: 3)
        await expectRefusal(rig, "tower", ["action": "entry", "ids": ["onix"]], BattleReason.entryLocked)
    }

    func testBoastAndDismiss() async throws {
        let rig = try await rig()
        _ = try await expectSuccess(rig, "tower", ["action": "boast", "on": false])
        XCTAssertFalse(rig.store.state.tower.boast)
        await expectRefusal(rig, "tower", ["action": "dismiss"], BattleReason.unchanged)
        rig.tower.replies["/v1/tower/battle"] = [(TowerFixtures.battle(won: false, battle: 1, best: 0, bp: 0), 200)]
        _ = try await expectSuccess(rig, "tower", ["action": "fight"])
        _ = try await expectSuccess(rig, "tower", ["action": "dismiss"])
        XCTAssertNil(rig.towerService.last)
    }

    func testQuitIsDestructiveAndEndsTheRun() async throws {
        let rig = try await rig()
        let kinds = RemoteOpAppliers.battleActions(battleEntry: rig.battleEntry, battle: rig.control)
        XCTAssertEqual(Set(kinds.filter(\.destructive).map(\.kind)),
                       [RemoteOpAppliers.towerQuitKind, RemoteOpAppliers.bpExchangeKind, RemoteOpAppliers.miracleCancelKind])
        XCTAssertFalse(kinds.contains(where: \.slack))
        rig.tower.replies["/v1/tower/quit"] = [(try JSONSerialization.data(withJSONObject: TowerFixtures.run("rental", streak: 0, best: 7)), 200)]
        let result = try await expectSuccess(rig, RemoteOpAppliers.towerQuitKind, ["mode": "rental"])
        XCTAssertEqual((result["run"] as? [String: Any])?["best"] as? Int, 7)
        XCTAssertEqual(try rig.tower.body(of: 0)["mode"] as? String, "rental")
    }

    // MARK: BP exchange

    func testBPExchangeChecksThePriceAndTheBalanceAndSpends() async throws {
        let rig = try await rig { $0.tower.bp = 0 }
        let key = ItemKind.rareCandy.rawValue
        let price = try XCTUnwrap(rig.store.towerGoods.first { $0.inventoryKey == key }.flatMap { rig.store.bpPrice(of: $0) })
        await expectRefusal(rig, RemoteOpAppliers.bpExchangeKind, ["key": "no-such-good"], BattleReason.notSold)
        await expectRefusal(rig, RemoteOpAppliers.bpExchangeKind, ["key": key, "bp": price + 1], BattleReason.priceChanged)
        await expectRefusal(rig, RemoteOpAppliers.bpExchangeKind, ["key": key, "bp": price], BattleReason.noBP)
        rig.store.state.tower.bp = price * 2 + 1
        let result = try await expectSuccess(rig, RemoteOpAppliers.bpExchangeKind, ["key": key, "count": 2, "bp": price])
        XCTAssertEqual(result["count"] as? Int, 2)
        XCTAssertEqual(result["bp"] as? Int, 1)
        XCTAssertEqual(rig.fixture.reload().state.inventory[key], 2)
    }

    func testAMegaStoneAlreadyOwnedIsSoldOut() async throws {
        let stone = try XCTUnwrap(MegaStone.all.first)
        let rig = try await rig { state in
            state.dex.append(TrainingFixture.graduate("mega", speciesID: stone.speciesID))
            state.inventory[stone.inventoryKey] = 1
            state.tower.bp = 1_000_000
        }
        let bp = rig.store.state.tower.bp
        await expectRefusal(rig, RemoteOpAppliers.bpExchangeKind, ["key": stone.inventoryKey], BattleReason.soldOut)
        XCTAssertEqual(rig.store.state.tower.bp, bp)
    }

    // MARK: Gyms and coworkers

    func testAGymFightAppliesItsBadge() async throws {
        let rig = try await rig()
        rig.tower.replies["/v1/gyms"] = [(GymFixtures.catalogData(), 200)]
        rig.tower.replies["/v1/gym/battle"] = [(GymFixtures.outcomeData(gymID: "kanto-1", kind: "gym", won: true), 200)]
        let result = try await expectSuccess(rig, "gym", ["action": "fight", "gym": "kanto-1"])
        XCTAssertEqual(result["won"] as? Bool, true)
        XCTAssertEqual((result["reward"] as? [String: Any])?["kind"] as? String, "gym_badge")
        XCTAssertTrue(rig.store.state.gymBadges.region("kanto").gyms.contains(1))
    }

    func testGymGatesRefuseBeforeTheBattle() async throws {
        let rig = try await rig()
        rig.tower.replies["/v1/gyms"] = [(GymFixtures.catalogData(hidden: true), 200)]
        await expectRefusal(rig, "gym", ["action": "fight", "gym": "kanto-99"], BattleReason.unknownOpponent)
        await expectRefusal(rig, "gym", ["action": "run", "region": "kanto", "run": "elite"], BattleReason.locked)
        await expectRefusal(rig, "gym", ["action": "fight", "gym": "kanto-hidden"], BattleReason.locked)
        XCTAssertFalse(rig.tower.requests.contains { $0.url?.path == "/v1/gym/battle" })
    }

    func testAHideoutRunFightsItsFirstStep() async throws {
        let rig = try await rig()
        rig.tower.replies["/v1/gyms"] = [(GymFixtures.catalogData(), 200)]
        rig.tower.replies["/v1/gym/battle"] = [(GymFixtures.outcomeData(
            gymID: "kanto-hideout-1", kind: "grunt", won: true,
            run: ("kanto-hideout", 1, 4, "kanto-hideout-1", "kanto-hideout-2")), 200)]
        let result = try await expectSuccess(rig, "gym", ["action": "run", "region": "kanto", "run": "hideout"])
        XCTAssertEqual(result["step"] as? Int, 1)
        XCTAssertEqual(result["steps"] as? Int, 4)
        XCTAssertEqual(result["next_step"] as? Int, 2)
    }

    func testAFirstCoworkerWinKeepsTheTrophyAndAnUnknownOneIsRefused() async throws {
        let rig = try await rig()
        await expectRefusal(rig, "coworker", ["coworker": "U9"], BattleReason.unknownCoworker)
        rig.tower.replies["/v1/gym/battle"] = [(GymFixtures.outcomeData(gymID: "ghost", kind: "ghost", won: true), 200)]
        let result = try await expectSuccess(rig, "coworker", ["coworker": "U1"])
        XCTAssertEqual(result["trophy"] as? Bool, true)
        XCTAssertEqual(result["opponent"] as? String, "Sam")
        XCTAssertTrue(rig.store.state.coworkerTrophies.contains("U1"))
    }

    // MARK: Trades

    func testAProposalReachesTheBotAndItsRefusalKeepsItsText() async throws {
        let rig = try await rig()
        rig.bot.replies["/v1/coworkers"] = [(Self.json(["coworkers": [["id": "U1", "name": "Sam"]]]), 200)]
        rig.bot.replies["/v1/trades"] = [(Self.json(["ok": true]), 200), (Self.json(["message": "already offered"]), 400)]
        let sent = try await expectSuccess(rig, "trade", ["action": "propose", "to": "U1", "give": "pika"])
        XCTAssertEqual(sent["name"] as? String, "Sam")
        let post = try XCTUnwrap(rig.bot.requests.last { $0.url?.path == "/v1/trades" })
        XCTAssertEqual(try JSONSerialization.jsonObject(with: XCTUnwrap(post.httpBody)) as? [String: String],
                       ["to": "U1", "give": "pika"])
        let outcome = await rig.actions.perform(kind: "trade", payload: Self.data(["action": "propose", "to": "U1", "give": "pika"]),
                                                store: rig.store)
        XCTAssertEqual(outcome.reason, BattleReason.botRefused)
        XCTAssertEqual(outcome.result["detail"] as? String, "already offered")
        await expectRefusal(rig, "trade", ["action": "propose", "to": "U7", "give": "pika"], BattleReason.unknownCoworker)
    }

    func testTheBoxTradeChecksRefuseBeforeTheBot() async throws {
        let rig = try await rig()
        await expectRefusal(rig, "trade", ["action": "propose", "to": "U1", "give": "nobody"], BattleReason.gone)
        rig.store.tradeLocks["onix"] = TrainingFixture.now.addingTimeInterval(600)
        await expectRefusal(rig, "trade", ["action": "propose", "to": "U1", "give": "onix"], BattleReason.tradeLocked)
        let pie = try XCTUnwrap(rig.store.state.dex.first { $0.id == "pie" })
        XCTAssertTrue(rig.battleEntry.place(pie, at: 0, in: rig.store))
        await expectRefusal(rig, "miracle", ["give": "pie"], "fighting")
        XCTAssertTrue(rig.bot.requests.isEmpty)
    }

    func testTradeDismissClosesTheArrival() async throws {
        let rig = try await rig()
        await expectRefusal(rig, "trade", ["action": "dismiss"], BattleReason.unchanged)
        let pikachu = DexEntry(id: "pika", baseID: 25, finalID: 25, chainOrder: [25], rarity: .common,
                               caughtAt: Date(timeIntervalSince1970: 0), isShiny: false)
        rig.store.tradeArrival = CompanionStore.TradeArrival(id: 1, entry: pikachu, fromName: "Sam", receivedID: 25,
                                                             receivedName: "Pikachu")
        _ = try await expectSuccess(rig, "trade", ["action": "dismiss"])
        XCTAssertNil(rig.store.tradeArrival)
    }

    func testAMiracleTradePostsAndCancelsAndKnowsABotWithoutIt() async throws {
        let rig = try await rig()
        let offer: [String: Any] = ["offer_id": "m1", "give_id": "pika", "name": "Pikachu", "expires_at": "2026-12-19T00:00:00Z"]
        rig.bot.replies["/v1/miracle"] = [(Self.json(["offer": offer]), 200), (Self.json(["offer": offer]), 200),
                                          (Data(), 404)]
        rig.bot.replies["/v1/miracle/cancel"] = [(Self.json(["ok": true]), 200)]
        let posted = try await expectSuccess(rig, "miracle", ["give": "pika"])
        XCTAssertEqual((posted["offer"] as? [String: Any])?["offer_id"] as? String, "m1")
        let cancelled = try await expectSuccess(rig, RemoteOpAppliers.miracleCancelKind, [:])
        XCTAssertEqual((cancelled["cancelled"] as? [String: Any])?["give"] as? String, "pika")
        await expectRefusal(rig, "miracle", ["give": "onix"], BattleReason.miracleUnavailable)
    }

    func testCancellingWithNothingListedIsUnchanged() async throws {
        let rig = try await rig()
        rig.bot.replies["/v1/miracle"] = [(Self.json(["offer": NSNull()]), 200)]
        await expectRefusal(rig, RemoteOpAppliers.miracleCancelKind, [:], BattleReason.unchanged)
        XCTAssertFalse(rig.bot.requests.contains { $0.url?.path == "/v1/miracle/cancel" })
    }

    // MARK: Lineup rental, links

    func testTheLineupRentalTakesOneOfTheThreeStarters() async throws {
        let rig = try await rig()
        await expectRefusal(rig, "rental", ["species": 5], BattleReason.invalid)
        _ = try await expectSuccess(rig, "rental", ["species": 4])
        XCTAssertEqual(rig.battleEntry.rentalSpeciesID, 4)
        await expectRefusal(rig, "rental", ["species": 4], BattleReason.unchanged)
    }

    func testWithoutABotLinkBattlesAreNotLinkedAndWithoutTheAppTheyAreUnsupported() async throws {
        let rig = try await rig(linked: false)
        await expectRefusal(rig, "tower", ["action": "fight"], BattleReason.notLinked)
        await expectRefusal(rig, "trade", ["action": "propose", "to": "U1", "give": "pika"], BattleReason.notLinked)
        let bare = ControlActions(registry: Dictionary(uniqueKeysWithValues: RemoteOpAppliers
            .battleActions(battleEntry: rig.battleEntry, battle: BattleControl()).map { ($0.kind, $0) }))
        let outcome = await bare.perform(kind: "gym", payload: Self.data(["action": "fight", "gym": "kanto-1"]), store: rig.store)
        XCTAssertEqual(outcome.reason, RemoteOpReason.unsupported)
    }

    // MARK: Reads

    func testTheTowerReadLoadsTheRecordAndListsTheGoods() async throws {
        let rig = try await rig { $0.tower.bp = 12 }
        rig.tower.replies["/v1/tower/record"] = [(TowerFixtures.record(entry: TowerFixtures.run(streak: 4, best: 9),
                                                                       rental: TowerFixtures.run("rental", streak: 0, best: 2)), 200)]
        let tower = try await read(rig, "/v1/tower")
        XCTAssertEqual(tower["bp"] as? Int, 12)
        XCTAssertEqual(((tower["modes"] as? [String: Any])?["entry"] as? [String: Any])?["best"] as? Int, 9)
        XCTAssertEqual((tower["entry"] as? [[String: Any]])?.compactMap { $0["id"] as? String }, ["pika", "onix", "pie"])
        XCTAssertTrue((tower["goods"] as? [[String: Any]])?.contains { $0["key"] as? String == ItemKind.rareCandy.rawValue } == true)
        XCTAssertTrue(tower["auto_running"] is NSNull)
        let wrong = await ControlRouter.battleRead(ControlRequest(method: "POST", path: "/v1/tower"), store: rig.store,
                                                   battleEntry: rig.battleEntry, battle: rig.control)
        XCTAssertEqual(wrong?.status, 405)
    }

    func testTheGymsReadShowsRegionsAndCoworkers() async throws {
        let rig = try await rig()
        rig.tower.replies["/v1/gyms"] = [(GymFixtures.catalogData(), 200)]
        let gyms = try await read(rig, "/v1/gyms")
        let regions = try XCTUnwrap(gyms["regions"] as? [[String: Any]])
        XCTAssertEqual(regions.compactMap { $0["id"] as? String }, ["kanto", "johto"])
        XCTAssertEqual((regions[0]["elite"] as? [String: Any])?["open"] as? Bool, false)
        XCTAssertEqual((gyms["coworkers"] as? [[String: Any]])?.first?["id"] as? String, "U1")
    }

    func testTheTradesReadShowsPartnersAndTheMiracleOfferAndRefusesWithoutALink() async throws {
        let rig = try await rig()
        rig.bot.replies["/v1/coworkers"] = [(Self.json(["coworkers": [["id": "U1", "name": "Sam"]]]), 200)]
        rig.bot.replies["/v1/miracle"] = [(Self.json(["offer": NSNull()]), 200)]
        let trades = try await read(rig, "/v1/trades")
        XCTAssertEqual((trades["partners"] as? [[String: Any]])?.first?["name"] as? String, "Sam")
        XCTAssertEqual((trades["miracle"] as? [String: Any])?["available"] as? Bool, true)
        XCTAssertTrue(trades["arrival"] is NSNull)
        let unlinked = try await self.rig(linked: false)
        let refused = await ControlRouter.battleRead(ControlRequest(method: "GET", path: "/v1/trades"), store: unlinked.store,
                                                     battleEntry: unlinked.battleEntry, battle: unlinked.control)
        XCTAssertEqual(refused?.status, 422)
        XCTAssertEqual(refused?.jsonObject?["reason"] as? String, BattleReason.notLinked)
    }

    // MARK: Helpers

    private struct Rig {
        let fixture: TrainingFixture
        let store: CompanionStore
        let battleEntry: BattleEntryStore
        let control: BattleControl
        let towerService: TowerService
        let sleeper: TowerTestSleeper
        let tower: TowerFakeBot
        let bot: TowerFakeBot
        let actions: ControlActions
        let router: ControlRouter
    }

    private func rig(_ edit: (inout CompanionState) -> Void = { _ in }, linked: Bool = true,
                     towerExchange: GymService.Exchange? = nil) async throws -> Rig {
        let fixture = try TrainingFixture(self)
        var state = TrainingFixture.state(dex: [
            TrainingFixture.graduate("pika", speciesID: 25),
            TrainingFixture.graduate("pika2", speciesID: 25),
            TrainingFixture.graduate("onix", speciesID: 95),
            TrainingFixture.graduate("pie", speciesID: 10),
        ])
        state.tower.entry = ["pika", "onix", "pie"]
        edit(&state)
        let store = try await fixture.store(state)
        fixture.defaults.set(1, forKey: BattleEntryStore.rentalDefaultsKey)
        let battleEntry = BattleEntryStore(defaults: fixture.defaults)
        let tower = TowerFakeBot(), bot = TowerFakeBot(), sleeper = TowerTestSleeper()
        let link: @MainActor () -> GymService.Link? = { linked ? GymService.Link(server: Self.server, token: "synthetic") : nil }
        let towerService = TowerService(link: link, exchange: towerExchange ?? tower.exchange,
                                        boast: { store.state.tower.boast }, defaults: fixture.defaults, sleep: sleeper.sleep,
                                        apply: { run, gain in store.applyTower(run, gain: gain) })
        let gyms = GymService(link: link, exchange: tower.exchange, badges: { store.state.gymBadges }, ownedTMs: { [] },
                              applyReward: { reward, opponent, region in
                                  store.applyGymReward(reward, trainer: opponent.trainer.displayName(store.language),
                                                       region: store.l.gymRegionName(region))
                              },
                              claimCoworkerTrophy: { store.claimCoworkerTrophy($0) }, session: GymSession())
        let uploader = PartyUploader(
            tokenStore: PartyTokenStore(fileURL: fixture.url.deletingLastPathComponent().appendingPathComponent("token")),
            defaults: fixture.defaults, appVersion: "t", exchange: { _ in (Data(), 200) }, fetch: bot.exchange,
            partySource: { [] })
        XCTAssertTrue(uploader.saveToken("synthetic-token"))
        uploader.serverURL = linked ? Self.server : ""
        let control = BattleControl(link: link, tower: towerService, gyms: gyms, uploader: uploader,
                                    coworkers: { [BattleInfo.Coworker(name: "Sam", pokemonId: 25, level: 50, id: "U1")] })
        let registry = Dictionary(uniqueKeysWithValues: RemoteOpAppliers.battleActions(battleEntry: battleEntry, battle: control)
            .map { ($0.kind, $0) })
        let actions = ControlActions(registry: registry)
        return Rig(fixture: fixture, store: store, battleEntry: battleEntry, control: control, towerService: towerService,
                   sleeper: sleeper, tower: tower, bot: bot, actions: actions,
                   router: ControlRouter(store: store, battleEntry: battleEntry, actions: actions, appVersion: "9.9.9"))
    }

    private func expectSuccess(_ rig: Rig, _ kind: String, _ payload: [String: Any],
                               file: StaticString = #filePath, line: UInt = #line) async throws -> [String: Any] {
        let response = await rig.router.handle(post(kind, payload))
        let object = try XCTUnwrap(response.jsonObject, file: file, line: line)
        XCTAssertEqual(response.status, 200, "\(object)", file: file, line: line)
        return object["result"] as? [String: Any] ?? [:]
    }

    private func expectRefusal(_ rig: Rig, _ kind: String, _ payload: [String: Any], _ reason: String,
                               file: StaticString = #filePath, line: UInt = #line) async {
        let outcome = await rig.actions.perform(kind: kind, payload: Self.data(payload), store: rig.store)
        XCTAssertEqual(outcome.reason, reason, file: file, line: line)
    }

    private func read(_ rig: Rig, _ path: String) async throws -> [String: Any] {
        let response = await ControlRouter.battleRead(ControlRequest(method: "GET", path: path), store: rig.store,
                                                      battleEntry: rig.battleEntry, battle: rig.control)
        XCTAssertEqual(response?.status, 200, "\(response?.jsonObject ?? [:])")
        return try XCTUnwrap(response?.jsonObject)
    }

    private func post(_ kind: String, _ payload: [String: Any]) -> ControlRequest {
        ControlRequest(method: "POST", path: "/v1/actions/\(kind)", body: Self.data(payload))
    }

    private static func data(_ payload: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
    }

    private static func json(_ object: [String: Any]) -> Data { data(object) }
}
