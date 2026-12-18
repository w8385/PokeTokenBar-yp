import Foundation
import PTBControl

/// The app objects the battle and trade actions talk through. Launch fills `shared`; until then those actions
/// answer `unsupported`.
@MainActor
final class BattleControl {
    static let shared = BattleControl()

    private(set) var link: @MainActor () -> GymService.Link?
    private(set) var tower: TowerService?
    private(set) var gyms: GymService?
    private(set) var uploader: PartyUploader?
    private(set) var coworkers: @MainActor () -> [BattleInfo.Coworker]
    /// What the running action hands back, with a success or a refusal. Battle actions wait and run alone, so one
    /// slot is enough.
    var reply: [String: Any] = [:]

    init(link: @escaping @MainActor () -> GymService.Link? = { nil }, tower: TowerService? = nil,
         gyms: GymService? = nil, uploader: PartyUploader? = nil,
         coworkers: @escaping @MainActor () -> [BattleInfo.Coworker] = { [] }) {
        self.link = link
        self.tower = tower
        self.gyms = gyms
        self.uploader = uploader
        self.coworkers = coworkers
    }

    /// Wires the app's own tower service and bot link; gyms and coworkers share `GymSession.shared` with the screens.
    func attach(store: CompanionStore, uploader: PartyUploader, tower: TowerService) {
        link = { [weak uploader] in uploader?.gymLink }
        self.tower = tower
        self.uploader = uploader
        coworkers = { [weak uploader] in uploader?.battleInfo?.coworkers ?? [] }
        gyms = GymService(
            link: { [weak uploader] in uploader?.gymLink },
            badges: { [weak store] in store?.state.gymBadges ?? GymBadges() },
            ownedTMs: { [weak store] in store.map { MachineMove.ownedIDs(in: $0.state.inventory) } ?? [] },
            applyReward: { [weak store] reward, opponent, region in
                guard let store else { return reward }
                return store.applyGymReward(reward, trainer: opponent.trainer.displayName(store.language),
                                            region: store.l.gymRegionName(region))
            },
            claimCoworkerTrophy: { [weak store] id in store?.claimCoworkerTrophy(id) ?? false })
    }
}

/// Reason codes of the battle and trade actions (`docs/CONTROL.md` "Reason codes").
enum BattleReason {
    static let notLinked = "not_linked"
    static let tokenRejected = "token_rejected"
    static let unreachable = "unreachable"
    static let botTooOld = "bot_too_old"
    static let failed = "failed"
    static let rateLimited = "rate_limited"
    static let botRefused = "bot_refused"
    static let noTeam = "no_team"
    static let entryLocked = "entry_locked"
    static let unknownOpponent = "unknown_opponent"
    static let unknownCoworker = "unknown_coworker"
    static let locked = "locked"
    static let noBP = "no_bp"
    static let soldOut = "sold_out"
    static let miracleUnavailable = "miracle_unavailable"
    static let invalid = "invalid"
    static let unchanged = "unchanged"
    static let gone = "gone"
    static let speciesClause = "species_clause"
    static let tradeLocked = "trade_locked"
    static let notSold = "not_sold"
    static let priceChanged = "price_changed"
    /// Tower refusals the bot names in `error`, passed on as they are.
    static let towerCodes: Set<String> = ["team_locked", "no_rental", "no_offer", "nothing_to_swap"]

    static func of(_ unavailable: GymService.Unavailable) -> String {
        switch unavailable {
        case .notLinked: notLinked
        case .rejected: tokenRejected
        case .unreachable: unreachable
        case .botTooOld: botTooOld
        }
    }

    static func of(_ failure: GymService.Failure?) -> String {
        switch failure {
        case .rateLimited: rateLimited
        case .refused(let message): towerCodes.contains(message) ? message : botRefused
        case .unknownCoworker: unknownCoworker
        case .unreachable: unreachable
        case .botTooOld: botTooOld
        case .failed, nil: failed
        }
    }

    /// `retry_after` for a 429, the bot's own text for a refusal it did not name.
    static func details(of failure: GymService.Failure?) -> [String: Any] {
        switch failure {
        case .rateLimited(let seconds): ["retry_after": seconds]
        case .refused(let message) where !towerCodes.contains(message): ["detail": message]
        default: [:]
        }
    }

    static func of(_ refusal: TradeRefusal) -> String {
        switch refusal {
        case .raising: "raising"
        case .parked: "parked"
        case .fighting: "fighting"
        case .arriving: "arriving"
        case .unavailable: gone
        case .poolFull: "pool_full"
        }
    }
}

extension RemoteOpAppliers {
    static let towerQuitKind = "tower_quit"
    static let bpExchangeKind = "bp_exchange"
    static let miracleCancelKind = "miracle_cancel"

    /// Tower, gyms, coworkers, trades and the lineup rental. None of them is a Slack op.
    static func battleActions(battleEntry: BattleEntryStore, battle: BattleControl = .shared) -> [ControlAction] {
        let context = BattleStepContext(battle: battle, battleEntry: battleEntry)
        let always: BattleWaits = { _ in true }
        let towerWaits: BattleWaits = { fields in
            let action = text(fields["action"])
            return ["fight", "offer", "pick", "swap"].contains(action) || (action == "auto" && fields["on"] as? Bool != false)
        }
        let tradeWaits: BattleWaits = { fields in text(fields["action"]) == "propose" }
        let towerNow: BattleNow = { battle, store, _, fields in battle.towerNow(fields, store: store) }
        let towerLater: BattleLater = { battle, store, entry, fields in
            await battle.towerLater(fields, store: store, battleEntry: entry)
        }
        let towerQuit: BattleLater = { battle, _, _, fields in await battle.towerQuit(fields) }
        let exchange: BattleNow = { battle, store, _, fields in battle.exchange(fields, store: store) }
        let gym: BattleLater = { battle, store, entry, fields in await battle.gym(fields, store: store, battleEntry: entry) }
        let coworker: BattleLater = { battle, store, entry, fields in
            await battle.coworker(fields, store: store, battleEntry: entry)
        }
        let dismiss: BattleNow = { battle, store, _, fields in battle.dismissArrival(fields, store: store) }
        let propose: BattleLater = { battle, store, entry, fields in
            await battle.propose(fields, store: store, battleEntry: entry)
        }
        let miracle: BattleLater = { battle, store, entry, fields in
            await battle.postMiracle(fields, store: store, battleEntry: entry)
        }
        let cancel: BattleLater = { battle, _, _, _ in await battle.cancelMiracle() }
        let rental: BattleNow = { battle, _, entry, fields in battle.chooseRental(fields, battleEntry: entry) }
        return [
            context.action("tower", "Battle tower: entry, fight, auto, stop, offer, pick, swap, dismiss, boast.",
                           now: towerNow, waits: towerWaits, later: towerLater),
            context.action(towerQuitKind, "End a tower run: the streak goes back to 0.", destructive: true,
                           waits: always, later: towerQuit),
            context.action(bpExchangeKind, "Spend Battle Points on an item, a Mega Stone or the legendary scout ticket.",
                           destructive: true, now: exchange),
            context.action("gym", "Fight a gym or the next battle of a run (elite, hideout).", waits: always, later: gym),
            context.action("coworker", "Fight a coworker's party; the first win keeps their trophy.",
                           waits: always, later: coworker),
            context.action("trade", "Propose a trade to a coworker, or dismiss the trade arrival.",
                           now: dismiss, waits: tradeWaits, later: propose),
            context.action("miracle", "Post one Pokémon as a miracle trade.", waits: always, later: miracle),
            context.action(miracleCancelKind, "Take the open miracle trade down.", destructive: true,
                           waits: always, later: cancel),
            context.action("rental", "The rental the lineup fights with when nothing is picked: 1, 4 or 7.", now: rental),
        ]
    }

    fileprivate static func fields(_ payload: Data) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any] ?? [:]
    }

    fileprivate static func text(_ value: Any?) -> String { value as? String ?? "" }
}

private typealias BattleWaits = @MainActor @Sendable ([String: Any]) -> Bool
private typealias BattleNow = @MainActor @Sendable (BattleControl, CompanionStore, BattleEntryStore, [String: Any]) -> String?
private typealias BattleLater = @MainActor @Sendable (BattleControl, CompanionStore, BattleEntryStore, [String: Any]) async -> String?

/// Turns a battle step into a `ControlAction` that clears `reply` first and returns it with a success or a refusal.
@MainActor
private struct BattleStepContext {
    let battle: BattleControl
    weak var battleEntry: BattleEntryStore?

    func action(_ kind: String, _ summary: String, destructive: Bool = false,
                now: @escaping BattleNow = { _, _, _, _ in BattleReason.invalid },
                waits: @escaping BattleWaits = { _ in false }, later: BattleLater? = nil) -> ControlAction {
        let battle = battle
        let entry = battleEntry
        let reply: @MainActor @Sendable (CompanionStore, Data) -> [String: Any] = { _, _ in battle.reply }
        let apply: RemoteOpApplier = { [weak entry] store, payload in
            battle.reply = [:]
            guard let entry else { return RemoteOpReason.unsupported }
            return now(battle, store, entry, RemoteOpAppliers.fields(payload))
        }
        var applyWaiting: (@MainActor @Sendable (CompanionStore, Data) async -> String?)?
        if let later {
            applyWaiting = { [weak entry] store, payload in
                battle.reply = [:]
                guard let entry else { return RemoteOpReason.unsupported }
                return await later(battle, store, entry, RemoteOpAppliers.fields(payload))
            }
        }
        return ControlAction(kind: kind, summary: summary, destructive: destructive, apply: apply,
                             waits: { payload in waits(RemoteOpAppliers.fields(payload)) },
                             applyWaiting: applyWaiting, result: reply, detail: reply)
    }
}

// MARK: Tower

extension BattleControl {
    fileprivate func towerNow(_ fields: [String: Any], store: CompanionStore) -> String? {
        guard let tower else { return RemoteOpReason.unsupported }
        switch fields["action"] as? String {
        case "entry":
            return setEntry(fields["ids"], store: store)
        case "auto":
            guard let mode = Self.mode(fields) else { return BattleReason.invalid }
            guard tower.autoModes.contains(mode) else { return BattleReason.unchanged }
            tower.setAuto(false, for: mode)
            reply = ["mode": mode.rawValue, "auto": false]
            return nil
        case "stop":
            guard let running = tower.autoRunning else { return BattleReason.unchanged }
            tower.stopAuto()
            reply = ["stopped": running.rawValue]
            return nil
        case "dismiss":
            guard tower.last != nil || tower.failure != nil else { return BattleReason.unchanged }
            tower.dismissResult()
            return nil
        case "boast":
            guard let on = fields["on"] as? Bool else { return BattleReason.invalid }
            guard store.state.tower.boast != on else { return BattleReason.unchanged }
            store.setTowerBoast(on)
            reply = ["boast": on]
            return nil
        default:
            return BattleReason.invalid
        }
    }

    private func setEntry(_ value: Any?, store: CompanionStore) -> String? {
        guard let ids = value as? [String], ids.count <= TowerProgress.teamSize, Set(ids).count == ids.count else {
            return BattleReason.invalid
        }
        guard !store.state.tower.entryLocked else { return BattleReason.entryLocked }
        let owned = Dictionary(BattleEntry.candidates(in: store.state).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        if let missing = ids.first(where: { owned[$0] == nil }) {
            reply = ["id": missing]
            return BattleReason.gone
        }
        guard Set(ids.compactMap { owned[$0]?.speciesID }).count == ids.count else { return BattleReason.speciesClause }
        guard ids != store.state.tower.entry else { return BattleReason.unchanged }
        store.state.tower.entry = ids
        reply = ["entry": ids]
        return nil
    }

    fileprivate func towerLater(_ fields: [String: Any], store: CompanionStore, battleEntry: BattleEntryStore) async -> String? {
        guard let tower else { return RemoteOpReason.unsupported }
        guard link() != nil else { return BattleReason.notLinked }
        guard !tower.busy else { return ControlReason.busy }
        switch fields["action"] as? String {
        case "fight":
            guard let mode = Self.mode(fields) else { return BattleReason.invalid }
            guard tower.autoRunning == nil else { return ControlReason.busy }
            var team: [PartyMember]?
            if mode == .entry {
                team = Self.entryTeam(store: store, battleEntry: battleEntry)
                guard team != nil else { return BattleReason.noTeam }
            }
            guard let outcome = await tower.fight(mode, team: team) else { return towerFailure(tower) }
            reply = Self.towerFight(outcome, bp: store.state.tower.bp, language: store.language)
            return nil
        case "auto":
            guard let mode = Self.mode(fields) else { return BattleReason.invalid }
            if let running = tower.autoRunning { return running == mode ? BattleReason.unchanged : ControlReason.busy }
            if mode == .entry {
                guard Self.entryTeam(store: store, battleEntry: battleEntry) != nil else { return BattleReason.noTeam }
            } else {
                if tower.runs[.rental] == nil { await tower.load() }
                if let unavailable = tower.unavailable { return BattleReason.of(unavailable) }
                guard tower.runs[.rental]?.team?.count == TowerProgress.teamSize else { return "no_rental" }
            }
            tower.setAuto(true, for: mode)
            tower.challenge(mode, team: { [weak store, weak battleEntry] in
                guard let store, let battleEntry else { return nil }
                return Self.entryTeam(store: store, battleEntry: battleEntry)
            })
            reply = ["mode": mode.rawValue, "auto": true, "running": tower.autoRunning == mode]
            return nil
        case "offer":
            await tower.rental()
        case "pick":
            guard let indexes = fields["indexes"] as? [Int], indexes.count == TowerProgress.teamSize,
                  Set(indexes).count == indexes.count, indexes.allSatisfy({ $0 >= 0 }) else { return BattleReason.invalid }
            await tower.rental(.pick(indexes))
        case "swap":
            guard let give = fields["give"] as? Int, let take = fields["take"] as? Int, give >= 0, take >= 0 else {
                return BattleReason.invalid
            }
            await tower.rental(.swap(give: give, take: take))
        default:
            return BattleReason.invalid
        }
        guard tower.failure == nil else { return towerFailure(tower) }
        reply = ["run": tower.runs[.rental].map(Self.run) ?? NSNull()]
        return nil
    }

    fileprivate func towerQuit(_ fields: [String: Any]) async -> String? {
        guard let tower else { return RemoteOpReason.unsupported }
        guard let mode = Self.mode(fields) else { return BattleReason.invalid }
        guard link() != nil else { return BattleReason.notLinked }
        guard !tower.busy else { return ControlReason.busy }
        await tower.quit(mode)
        guard tower.failure == nil else { return towerFailure(tower) }
        reply = ["mode": mode.rawValue, "run": tower.runs[mode].map(Self.run) ?? NSNull()]
        return nil
    }

    fileprivate func exchange(_ fields: [String: Any], store: CompanionStore) -> String? {
        let count = fields["count"] as? Int ?? 1
        guard let key = fields["key"] as? String, (1...99).contains(count) else { return BattleReason.invalid }
        guard let good = store.towerGoods.first(where: { $0.inventoryKey == key }), let price = store.bpPrice(of: good) else {
            return BattleReason.notSold
        }
        if let seen = fields["bp"] as? Int, seen != price {
            reply = ["bp_price": price]
            return BattleReason.priceChanged
        }
        guard store.state.tower.bp >= price * count else { return BattleReason.noBP }
        var done = 0
        while done < count, store.exchange(good) { done += 1 }
        guard done > 0 else { return BattleReason.soldOut }
        reply = ["key": key, "count": done, "bp_spent": done * price, "bp": store.state.tower.bp]
        return nil
    }

    private func towerFailure(_ tower: TowerService) -> String {
        if let unavailable = tower.unavailable, tower.failure == nil || tower.failure == .failed {
            return BattleReason.of(unavailable)
        }
        return failure(tower.failure)
    }

    private static func mode(_ fields: [String: Any]) -> TowerMode? {
        guard let raw = fields["mode"] else { return .entry }
        return (raw as? String).flatMap(TowerMode.init(rawValue:))
    }

    private static func entryTeam(store: CompanionStore, battleEntry: BattleEntryStore) -> [PartyMember]? {
        TowerEntry.team(state: store.state, ids: store.state.tower.entry, moveChoices: battleEntry.moveChoices)
    }
}

// MARK: Gyms and coworkers

extension BattleControl {
    fileprivate func gym(_ fields: [String: Any], store: CompanionStore, battleEntry: BattleEntryStore) async -> String? {
        guard let gyms else { return RemoteOpReason.unsupported }
        guard link() != nil else { return BattleReason.notLinked }
        guard gyms.inFlight == nil else { return ControlReason.busy }
        await gyms.loadCatalog()
        if let unavailable = gyms.unavailable { return BattleReason.of(unavailable) }
        guard let catalog = gyms.catalog else { return BattleReason.failed }
        let team = Self.gymTeam(store: store, battleEntry: battleEntry)
        let badges = store.state.gymBadges
        gyms.dismissResult()
        var run: (id: String, battles: [GymOpponent])?
        switch fields["action"] as? String {
        case "fight":
            let id = fields["gym"] as? String
            guard let region = catalog.regions.first(where: { region in
                region.gyms.contains { $0.id == id } || region.hidden?.id == id
            }), let opponent = region.gyms.first(where: { $0.id == id }) ?? region.hidden else {
                return BattleReason.unknownOpponent
            }
            if opponent.id == region.hidden?.id, !badges.region(region.id).hallOfFame { return BattleReason.locked }
            await gyms.fightGym(opponent, region: region, team: team)
            if let record = gyms.last { reply = Self.gymRecord(record, language: store.language) }
        case "run":
            guard let region = (fields["region"] as? String).flatMap(catalog.region) else { return BattleReason.unknownOpponent }
            switch fields["run"] as? String {
            case "elite":
                guard badges.eliteOpen(region) else { return BattleReason.locked }
                run = (region.elite.run, region.elite.battles)
            case "hideout":
                run = (region.hideout.run, region.hideout.battles)
            default:
                return BattleReason.invalid
            }
            guard let run else { return BattleReason.invalid }
            let step = gyms.nextStep(of: run.id, battles: run.battles, team: team)
            await gyms.fightRun(run.id, battles: run.battles, region: region, team: team)
            if let record = gyms.last {
                reply = Self.gymRecord(record, language: store.language)
                reply["step"] = step
                reply["steps"] = run.battles.count
                reply["next_step"] = record.outcome.won && record.outcome.run?.next != nil
                    ? gyms.nextStep(of: run.id, battles: run.battles, team: team) : NSNull()
            }
        default:
            return BattleReason.invalid
        }
        return gyms.last == nil ? gymFailure(gyms) : nil
    }

    fileprivate func coworker(_ fields: [String: Any], store: CompanionStore, battleEntry: BattleEntryStore) async -> String? {
        guard let gyms else { return RemoteOpReason.unsupported }
        guard let id = fields["coworker"] as? String else { return BattleReason.invalid }
        guard link() != nil else { return BattleReason.notLinked }
        guard gyms.inFlight == nil else { return ControlReason.busy }
        guard let coworker = coworkers().first(where: { $0.id == id }) else { return BattleReason.unknownCoworker }
        gyms.dismissResult()
        await gyms.fightCoworker(coworker, l: store.l, team: Self.gymTeam(store: store, battleEntry: battleEntry))
        guard let record = gyms.last else { return gymFailure(gyms) }
        reply = Self.gymRecord(record, language: store.language)
        reply["opponent"] = coworker.label(store.l)
        reply["coworker"] = id
        reply["trophy"] = record.trophy
        return nil
    }

    private func gymFailure(_ gyms: GymService) -> String {
        if let unavailable = gyms.unavailable, gyms.failure == nil || gyms.failure == .failed {
            return BattleReason.of(unavailable)
        }
        return failure(gyms.failure)
    }

    private static func gymTeam(store: CompanionStore, battleEntry: BattleEntryStore) -> GymTeam.Team {
        GymTeam.team(state: store.state, slots: battleEntry.slots, moveChoices: battleEntry.moveChoices,
                     rentalSpeciesID: battleEntry.rentalSpeciesID)
    }

    /// The reason for a battle the bot did not fight; a 429 also leaves `retry_after` in the reply, a refusal its text.
    private func failure(_ failure: GymService.Failure?) -> String {
        reply.merge(BattleReason.details(of: failure)) { _, new in new }
        return BattleReason.of(failure)
    }
}

// MARK: Trades and the lineup rental

extension BattleControl {
    fileprivate func propose(_ fields: [String: Any], store: CompanionStore, battleEntry: BattleEntryStore) async -> String? {
        guard let uploader else { return RemoteOpReason.unsupported }
        guard let to = fields["to"] as? String, let give = fields["give"] as? String else { return BattleReason.invalid }
        guard link() != nil else { return BattleReason.notLinked }
        if let refusal = Self.tradeGate(give, store: store, battleEntry: battleEntry) { return refusal }
        guard let partners = await uploader.coworkers() else { return BattleReason.unreachable }
        guard let partner = partners.first(where: { $0.id == to }) else { return BattleReason.unknownCoworker }
        switch await uploader.proposeTrade(to: to, give: give) {
        case .sent:
            reply = ["to": to, "name": partner.name, "give": give]
            return nil
        case .refused(let message):
            reply = ["detail": message]
            return BattleReason.botRefused
        case .failed:
            return BattleReason.unreachable
        }
    }

    fileprivate func dismissArrival(_ fields: [String: Any], store: CompanionStore) -> String? {
        guard fields["action"] as? String == "dismiss" else { return BattleReason.invalid }
        guard store.tradeArrival != nil else { return BattleReason.unchanged }
        store.dismissTradeArrival()
        return nil
    }

    fileprivate func postMiracle(_ fields: [String: Any], store: CompanionStore, battleEntry: BattleEntryStore) async -> String? {
        guard let uploader else { return RemoteOpReason.unsupported }
        guard let give = fields["give"] as? String else { return BattleReason.invalid }
        guard link() != nil else { return BattleReason.notLinked }
        if let refusal = Self.tradeGate(give, store: store, battleEntry: battleEntry) { return refusal }
        switch await uploader.postMiracle(give: give) {
        case .posted(let offer):
            reply = ["offer": Self.offer(offer)]
            return nil
        case .refused(let message):
            reply = ["detail": message]
            return BattleReason.botRefused
        case .unavailable:
            return BattleReason.miracleUnavailable
        case .failed:
            return BattleReason.unreachable
        }
    }

    fileprivate func cancelMiracle() async -> String? {
        guard let uploader else { return RemoteOpReason.unsupported }
        guard link() != nil else { return BattleReason.notLinked }
        switch await uploader.miracleStatus() {
        case .open(let offer):
            guard await uploader.cancelMiracle() else { return BattleReason.unreachable }
            reply = ["cancelled": Self.offer(offer)]
            return nil
        case .nothingListed: return BattleReason.unchanged
        case .unavailable: return BattleReason.miracleUnavailable
        case nil: return BattleReason.unreachable
        }
    }

    fileprivate func chooseRental(_ fields: [String: Any], battleEntry: BattleEntryStore) -> String? {
        guard let species = fields["species"] as? Int, BattleEntry.rentalSpeciesIDs.contains(species) else {
            return BattleReason.invalid
        }
        guard battleEntry.rentalSpeciesID != species else { return BattleReason.unchanged }
        battleEntry.chooseRental(species)
        reply = ["species": species]
        return nil
    }

    /// The checks the Box's trade and miracle buttons make before they show.
    private static func tradeGate(_ id: String, store: CompanionStore, battleEntry: BattleEntryStore) -> String? {
        guard let entry = store.state.dex.first(where: { $0.id == id }) else { return BattleReason.gone }
        if store.isTradeLocked(id) { return BattleReason.tradeLocked }
        let fighting = TradePool.fightingIDs(state: store.state, slots: battleEntry.slots)
        return store.tradeRefusal(for: entry, fightingIDs: fighting).map(BattleReason.of)
    }
}

// MARK: JSON

extension BattleControl {
    static func run(_ run: TowerRun) -> [String: Any] {
        var object: [String: Any] = [
            "mode": run.mode, "streak": run.streak, "best": run.best, "trophies": run.trophies,
            "next": ["battle": run.next.battle, "set": run.next.set, "owner": run.next.owner],
        ]
        let rentals: [(String, [TowerRental]?)] = [("offer", run.offer), ("team", run.team), ("beaten", run.beaten)]
        for (key, list) in rentals {
            object[key] = list.map { $0.map(rental) } ?? NSNull()
        }
        return object
    }

    static func rental(_ rental: TowerRental) -> [String: Any] {
        ["pokemon_id": rental.pokemonId, "moves": rental.moves, "held_item": rental.heldItem ?? NSNull(),
         "ivs": rental.ivs, "nature": rental.nature ?? NSNull()]
    }

    static func towerFight(_ outcome: TowerOutcome, bp: Int, language: AppLanguage) -> [String: Any] {
        let opponent = outcome.opponent.trainer.displayName(language)
        let won = outcome.battle.won
        var summary = "\(won ? "Won" : "Lost") battle \(outcome.gain.battle) against \(opponent) in \(outcome.battle.turns) turns"
        if outcome.gain.bp > 0 { summary += ", +\(outcome.gain.bp) BP" }
        if let trophy = outcome.gain.trophy { summary += ", \(trophy) trophy" }
        return ["mode": outcome.run.mode, "won": won, "battle": outcome.gain.battle, "set": outcome.gain.set,
                "bp_won": outcome.gain.bp, "bp": bp, "streak": outcome.run.streak, "best": outcome.run.best,
                "trophy": outcome.gain.trophy ?? NSNull(), "opponent": opponent, "turns": outcome.battle.turns,
                "seed": outcome.battle.seed, "summary": summary,
                "player": fighters(outcome.battle.playerTeam), "foe": fighters(outcome.battle.foeTeam)]
    }

    static func gymRecord(_ record: GymFightRecord, language: AppLanguage) -> [String: Any] {
        let opponent = record.opponent.trainer.displayName(language)
        let outcome = record.outcome
        var summary = "\(outcome.won ? "Won" : "Lost") against \(opponent) in \(outcome.turns) turns"
        var reward: Any = NSNull()
        if let prize = record.reward {
            let kind = switch prize.kind {
            case .gymBadge: "gym_badge"
            case .hallOfFame: "hall_of_fame"
            case .orgBadge: "org_badge"
            case .hiddenBoss: "hidden_boss"
            }
            reward = ["kind": kind, "tm": prize.tmMoveID ?? NSNull()] as [String: Any]
            summary += ", \(kind.replacingOccurrences(of: "_", with: " "))"
            if let tm = prize.tmMoveID { summary += " and TM move \(tm)" }
        }
        if record.trophy { summary += ", trophy" }
        return ["won": outcome.won, "opponent": opponent, "gym": outcome.gymId, "turns": outcome.turns, "seed": outcome.seed,
                "reward": reward, "summary": summary,
                "player": fighters(outcome.playerTeam), "foe": fighters(outcome.foeTeam)]
    }

    static func offer(_ offer: MiracleOffer) -> [String: Any] {
        ["offer_id": offer.offerID, "give": offer.giveID, "name": offer.name, "expires_at": offer.expiresAt]
    }

    private static func fighters(_ team: [GymFighter]) -> [[String: Any]] {
        team.map { ["pokemon_id": $0.pokemonId, "name": $0.name, "level": $0.level, "hp": $0.hp ?? NSNull()] }
    }
}
