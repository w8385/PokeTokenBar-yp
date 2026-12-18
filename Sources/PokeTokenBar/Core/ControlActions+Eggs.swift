import Foundation

/// Eggs, scouting, hatching and the Home buttons for the control API (`docs/CONTROL.md`). Local only: no Slack op.
extension RemoteOpAppliers {
    static func eggActions() -> [ControlAction] {
        let autoPicks = ScoutAutoPicks()
        return [
            ControlAction(kind: EggControl.Kind.eggBuy, summary: "Buy eggs from the shop: tier, count, the unit price you saw.",
                          apply: { store, payload in EggControl.buy(store, payload) },
                          result: { store, payload in
                              let buy = EggControl.decode(EggControl.Buy.self, payload)
                              return ["tier": buy?.tier ?? EggControl.plainTier, "count": buy?.count ?? 1,
                                      "wallet": store.availableTokens, "queued": store.state.eggQueue.count]
                          }),
            ControlAction(kind: EggControl.Kind.scoutDraw,
                          summary: "Draw the offers for the next tickets of a scout pool, with the default pick per row.",
                          apply: { _, _ in RemoteOpReason.unsupported },
                          waits: { _ in true },
                          applyWaiting: { store, payload in await EggControl.draw(store, payload) },
                          result: { store, payload in
                              guard let scout = EggControl.decode(EggControl.Scout.self, payload),
                                    let pool = ScoutPool(key: scout.ticketKey) else { return [:] }
                              let rows = Array(store.scoutRows(pool).prefix(scout.count ?? 1))
                              return ["ticket": pool.key, "rows": EggControl.rowObjects(rows, store: store)]
                          }),
            ControlAction(kind: EggControl.Kind.scoutPick, summary: "Pick one offer per drawn row, first row first.",
                          apply: { store, payload in EggControl.pick(store, payload) },
                          result: { store, payload in
                              let scout = EggControl.decode(EggControl.Scout.self, payload)
                              let pool = scout.flatMap { ScoutPool(key: $0.ticketKey) }
                              return ["ticket": pool?.key ?? "", "picked": scout?.picks ?? [],
                                      "tickets_left": pool.map(store.scoutTicketCount) ?? 0,
                                      "queued": store.state.eggQueue.count]
                          }),
            ControlAction(kind: EggControl.Kind.scoutAuto,
                          summary: "Draw the next tickets of a scout pool and take the default pick of each row.",
                          apply: { _, _ in RemoteOpReason.unsupported },
                          waits: { _ in true },
                          applyWaiting: { store, payload in await EggControl.auto(payload, store: store, picks: autoPicks) },
                          result: { store, payload in
                              let pool = EggControl.decode(EggControl.Scout.self, payload).flatMap { ScoutPool(key: $0.ticketKey) }
                              return ["ticket": pool?.key ?? "", "picked": autoPicks.last,
                                      "tickets_left": pool.map(store.scoutTicketCount) ?? 0,
                                      "queued": store.state.eggQueue.count]
                          }),
            ControlAction(kind: EggControl.Kind.prizeHatch, summary: "Hatch a prize egg from the bag: it joins the egg queue.",
                          apply: { store, payload in EggControl.prizeHatch(store, payload) },
                          result: { store, payload in
                              ["species_id": EggControl.decode(EggControl.Prize.self, payload)?.speciesId ?? 0,
                               "queued": store.state.eggQueue.count]
                          }),
            ControlAction(kind: EggControl.Kind.pet, summary: "Pet the Pokémon or the egg up to 100 times, like clicks on Home.",
                          saves: false,
                          apply: { store, payload in EggControl.pet(store, payload) },
                          result: { store, payload in
                              let count = EggControl.decode(EggControl.Count.self, payload)?.count ?? 1
                              return ["clicks": count, "xp": count * ClickGrowth.tokensPerClick, "egg": store.isEgg]
                          }),
            ControlAction(kind: EggControl.Kind.pray, summary: "Pray over the egg.",
                          apply: { store, payload in EggControl.pray(store, payload) },
                          result: { store, _ in ["prayers": store.state.eggPrayers?.count ?? 0] }),
            ControlAction(kind: EggControl.Kind.turn,
                          summary: "Flip or spin the raised Pokémon when its next evolution asks for it.",
                          apply: { store, payload in EggControl.turn(store, payload) },
                          result: { store, _ in ["gestures": store.evolutionGestures.map(EggControl.name)] }),
            ControlAction(kind: EggControl.Kind.keepWaiting,
                          summary: "Keep a stuck Pokémon raised instead of moving on.",
                          apply: { store, payload in EggControl.keepWaiting(store, payload) }),
            ControlAction(kind: EggControl.Kind.hintDismiss, summary: "Dismiss the idle token hint.",
                          apply: { store, payload in EggControl.hintDismiss(store, payload) }),
            ControlAction(kind: EggControl.Kind.hatchedDismiss,
                          summary: "Dismiss the card of Pokémon hatched while the popover was closed.",
                          apply: { store, payload in EggControl.hatchedDismiss(store, payload) }),
        ]
    }
}

/// What `scout_auto` picked, for its result: the pick has used the rows by the time the result is built.
@MainActor
final class ScoutAutoPicks {
    var last: [Int] = []
}

@MainActor
enum EggControl {
    enum Kind {
        static let eggBuy = "egg_buy"
        static let scoutDraw = "scout_draw"
        static let scoutPick = "scout_pick"
        static let scoutAuto = "scout_auto"
        static let prizeHatch = "prize_hatch"
        static let pet = "pet"
        static let pray = "pray"
        static let turn = "turn"
        static let keepWaiting = "keep_waiting"
        static let hintDismiss = "hint_dismiss"
        static let hatchedDismiss = "hatched_dismiss"
    }

    enum Reason {
        static let lineParked = "line_parked"
        static let noTicket = "no_ticket"
        static let notDrawn = "not_drawn"
        static let notOffered = "not_offered"
    }

    static let plainTier = "plain"
    static let maxPets = 100

    struct Buy: Decodable {
        var tier: String?
        var count: Int?
        var price: Int?
    }

    struct Scout: Decodable {
        var ticket: String
        var count: Int?
        var picks: [Int]?
        var ticketKey: String { ticket.hasPrefix("scout.") ? String(ticket.dropFirst(6)) : ticket }
    }

    struct Prize: Decodable { var speciesId: Int }
    struct Count: Decodable { var count: Int? }
    struct Turn: Decodable { var gesture: String }

    static func decode<T: Decodable>(_ type: T.Type, _ payload: Data) -> T? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try? decoder.decode(type, from: payload)
    }

    /// The shop tier a name stands for: `.some(nil)` is the plain egg, nil a name that is no tier.
    static func tier(named name: String?) -> Rarity?? {
        guard let name, name != plainTier else { return .some(nil) }
        return Rarity(rawValue: name).map { .some($0) }
    }

    static func name(_ gesture: CompanionStore.EvolutionGesture) -> String { gesture == .flip ? "flip" : "spin" }

    // MARK: Appliers

    static func buy(_ store: CompanionStore, _ payload: Data) -> String? {
        guard let buy = decode(Buy.self, payload), let tier = tier(named: buy.tier) else { return RemoteBuy.Reason.invalid }
        let count = buy.count ?? 1
        guard (1...CompanionStore.maxEggsPerPurchase).contains(count) else { return RemoteBuy.Reason.invalid }
        guard FreshEgg.shopTiers.contains(tier) else { return RemoteBuy.Reason.notSold }
        guard store.canAddEggs else { return Reason.lineParked }
        if let price = buy.price, price != store.eggsPrice(tier, count: 1) { return RemoteBuy.Reason.priceChanged }
        guard store.availableTokens >= store.eggsPrice(tier, count: count) else { return RemoteBuy.Reason.noTokens }
        return store.buyEggs(tier, count: count) ? nil : RemoteBuy.Reason.invalid
    }

    static func draw(_ store: CompanionStore, _ payload: Data) async -> String? {
        switch scoutGate(store, payload) {
        case .refused(let reason): return reason
        case .open(let pool, let count):
            await store.loadSpeciesIndexIfNeeded()
            guard store.speciesIndex != nil, await store.drawScoutRows(pool, count: count) != nil else {
                return RemoteTrain.Reason.noData
            }
            return nil
        }
    }

    static func pick(_ store: CompanionStore, _ payload: Data) -> String? {
        guard let scout = decode(Scout.self, payload), let pool = ScoutPool(key: scout.ticketKey),
              let picks = scout.picks, !picks.isEmpty else { return RemoteBuy.Reason.invalid }
        guard store.scoutTicketCount(pool) >= picks.count else { return Reason.noTicket }
        guard store.canPickScout else { return Reason.lineParked }
        let rows = store.scoutRows(pool)
        guard picks.count <= rows.count else { return Reason.notDrawn }
        guard zip(rows, picks).allSatisfy({ $0.ids.contains($1) }) else { return Reason.notOffered }
        return store.pickScouts(pool, speciesIDs: picks) ? nil : RemoteBuy.Reason.invalid
    }

    static func auto(_ payload: Data, store: CompanionStore, picks: ScoutAutoPicks) async -> String? {
        picks.last = []
        switch scoutGate(store, payload) {
        case .refused(let reason): return reason
        case .open(let pool, let count):
            guard store.canPickScout else { return Reason.lineParked }
            if let reason = await draw(store, payload) { return reason }
            let defaults = store.defaultScoutPicks(Array(store.scoutRows(pool).prefix(count)))
            guard defaults.count == count, store.pickScouts(pool, speciesIDs: defaults) else { return RemoteBuy.Reason.invalid }
            picks.last = defaults
            return nil
        }
    }

    private enum ScoutGate {
        case open(ScoutPool, count: Int)
        case refused(String)
    }

    private static func scoutGate(_ store: CompanionStore, _ payload: Data) -> ScoutGate {
        guard let scout = decode(Scout.self, payload), let pool = ScoutPool(key: scout.ticketKey) else {
            return .refused(RemoteBuy.Reason.invalid)
        }
        let count = scout.count ?? 1
        guard count >= 1 else { return .refused(RemoteBuy.Reason.invalid) }
        guard store.scoutTicketCount(pool) >= count else { return .refused(Reason.noTicket) }
        return .open(pool, count: count)
    }

    static func prizeHatch(_ store: CompanionStore, _ payload: Data) -> String? {
        guard let prize = decode(Prize.self, payload) else { return RemoteBuy.Reason.invalid }
        guard store.prizeEggCount(speciesID: prize.speciesId) > 0 else { return RemoteTrain.Reason.noItem }
        guard store.canHatchPrizeEgg else { return Reason.lineParked }
        return store.hatchPrizeEgg(speciesID: prize.speciesId) ? nil : RemoteBuy.Reason.invalid
    }

    static func pet(_ store: CompanionStore, _ payload: Data) -> String? {
        guard let request = decode(Count.self, payload), (1...maxPets).contains(request.count ?? 1) else {
            return RemoteBuy.Reason.invalid
        }
        let count = request.count ?? 1
        for _ in 0..<count { store.growByClick() }
        return nil
    }

    static func pray(_ store: CompanionStore, _ payload: Data) -> String? {
        guard store.state.active == nil, store.state.raisedEntry == nil else { return RemoteTrain.Reason.notApplicable }
        store.pray()
        return nil
    }

    static func turn(_ store: CompanionStore, _ payload: Data) -> String? {
        guard let name = decode(Turn.self, payload)?.gesture,
              let gesture = [CompanionStore.EvolutionGesture.flip, .spin].first(where: { Self.name($0) == name }) else {
            return RemoteBuy.Reason.invalid
        }
        guard store.evolutionGestures.contains(gesture) else { return RemoteTrain.Reason.notApplicable }
        store.recordGesture(gesture)
        return nil
    }

    static func keepWaiting(_ store: CompanionStore, _ payload: Data) -> String? {
        guard store.moveOnStatus != nil else { return RemoteTrain.Reason.notApplicable }
        store.keepWaitingOnStuck()
        return nil
    }

    static func hintDismiss(_ store: CompanionStore, _ payload: Data) -> String? {
        guard store.showsIdleTokenHint else { return RemoteTrain.Reason.unchanged }
        store.dismissIdleTokenHint()
        return nil
    }

    static func hatchedDismiss(_ store: CompanionStore, _ payload: Data) -> String? {
        guard !store.hatchSummary.isEmpty || !store.state.unseenHatches.isEmpty else { return RemoteTrain.Reason.unchanged }
        store.takeHatchSummary()
        store.dismissHatchSummary()
        return nil
    }

    // MARK: Read

    /// `GET /v1/eggs`. Reading leaves the hatched card alone; `hatched_dismiss` clears it.
    static func read(_ store: CompanionStore) -> [String: Any] {
        let state = store.state
        let egg: Any = store.isEgg
            ? ["id": state.eggID ?? NSNull(), "tier": state.eggTier?.rawValue ?? plainTier,
               "progress": store.eggProgress, "tokens_to_hatch": store.eggTokensToHatch,
               "species_id": (state.scoutedEgg || state.shinyEgg ? state.pendingHatchID : nil) ?? NSNull(),
               "scouted": state.scoutedEgg, "shiny": state.shinyEgg, "prayers": state.eggPrayers?.count ?? 0] as [String: Any]
            : NSNull()
        let queue: [[String: Any]] = state.eggQueue.map { queued in
            ["id": queued.id, "tier": queued.egg.tier?.rawValue ?? plainTier,
             "species_id": queued.shownSpeciesID ?? NSNull(), "scouted": queued.egg.scouted, "shiny": queued.egg.shiny]
        }
        let hatched: [[String: Any]] = (store.hatchSummary + state.unseenHatches).map { record in
            ["id": record.id, "chain": record.chain, "names": record.names, "final_id": record.finalID,
             "shiny": record.isShiny, "destination": record.destination.rawValue]
        }
        let shop: [[String: Any]] = FreshEgg.shopTiers.map { tier in
            ["tier": tier?.rawValue ?? plainTier, "price": store.eggsPrice(tier, count: 1),
             "most": store.canAddEggs ? store.affordableEggCount(tier) : 0]
        }
        let scout: [[String: Any]] = store.ownedScoutTickets.map { owned in
            ["ticket": owned.pool.key, "count": owned.count, "rows": rowObjects(store.scoutRows(owned.pool), store: store)]
        }
        let prizes: [[String: Any]] = store.ownedPrizeEggs.map { prize in
            ["key": HiddenBossPrize.eggKey(prize.speciesID), "species_id": prize.speciesID, "count": prize.count]
        }
        return ["egg": egg, "queue": queue, "hatched": hatched, "shop": shop, "scout": scout, "prize_eggs": prizes,
                "can_add_eggs": store.canAddEggs, "gestures": store.evolutionGestures.map(name),
                "stuck": store.moveOnStatus != nil, "idle_hint": store.showsIdleTokenHint]
    }

    /// One object per drawn row. `default` is null until the species index has loaded, since the pick depends on it.
    static func rowObjects(_ rows: [ScoutDraw], store: CompanionStore) -> [[String: Any]] {
        let defaults: [Any] = store.speciesIndex == nil
            ? rows.map { _ in NSNull() } : store.defaultScoutPicks(rows)
        return rows.enumerated().map { index, row in
            let named = Dictionary(store.scoutPicks(row).map { ($0.id, $0.species.name) }, uniquingKeysWith: { first, _ in first })
            return ["row": index + 1, "default": defaults[index],
                    "offers": row.ids.map { ["species_id": $0, "name": named[$0] ?? NSNull()] as [String: Any] }]
        }
    }
}
