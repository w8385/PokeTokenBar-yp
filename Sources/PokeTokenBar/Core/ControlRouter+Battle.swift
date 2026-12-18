import Foundation
import PTBControl

/// The tower, gym and trade reads. They ask the bot first, so they wait; any other path gets nil.
extension ControlRouter {
    static func battleRead(_ request: ControlRequest, store: CompanionStore, battleEntry: BattleEntryStore,
                           battle: BattleControl = .shared) async -> ControlResponse? {
        let reads: [String: @MainActor () async -> Result<[String: Any], BattleReadRefusal>] = [
            "/v1/tower": { await tower(store: store, battleEntry: battleEntry, battle: battle) },
            "/v1/gyms": { await gyms(store: store, battleEntry: battleEntry, battle: battle) },
            "/v1/trades": { await trades(store: store, battle: battle) },
        ]
        guard let read = reads[request.path] else { return nil }
        guard request.method == "GET" else { return ControlResponse.refusal(405, reason: ControlReason.badRequest) }
        switch await read() {
        case .success(var object):
            object["ok"] = true
            return ControlResponse.json(200, object)
        case .failure(let refusal):
            return ControlResponse.refusal(422, reason: refusal.reason)
        }
    }

    private static func tower(store: CompanionStore, battleEntry: BattleEntryStore,
                              battle: BattleControl) async -> Result<[String: Any], BattleReadRefusal> {
        guard let tower = battle.tower else { return .failure(BattleReadRefusal(RemoteOpReason.unsupported)) }
        let linked = battle.link() != nil
        if linked, tower.runs.isEmpty, !tower.busy { await tower.load() }
        let progress = store.state.tower
        let owned = Dictionary(BattleEntry.candidates(in: store.state).map { ($0.id, $0) },
                               uniquingKeysWith: { first, _ in first })
        var modes: [String: Any] = [:]
        for mode in TowerMode.allCases {
            if let run = tower.runs[mode] {
                modes[mode.rawValue] = BattleControl.run(run)
            } else {
                let record = progress.record(mode)
                modes[mode.rawValue] = ["mode": mode.rawValue, "streak": record.streak, "best": record.best,
                                        "trophies": record.trophies, "next": NSNull()] as [String: Any]
            }
        }
        let failure: Any = tower.shownFailure.map { failure in
            BattleReason.details(of: failure).merging(["reason": BattleReason.of(failure)]) { current, _ in current }
        } ?? NSNull()
        let entry: [[String: Any]] = progress.entry.map { id in
            var line: [String: Any] = ["id": id]
            if let candidate = owned[id] {
                line["pokemon_id"] = candidate.member.pokemonID
                line["species_id"] = candidate.speciesID
                line["level"] = candidate.member.level
            }
            return line
        }
        let goods: [[String: Any]] = store.towerGoods.map { good in
            ["key": good.inventoryKey, "bp": store.bpPrice(of: good) ?? NSNull(), "can_exchange": store.canExchange(good)]
        }
        return .success([
            "linked": linked, "unavailable": tower.unavailable.map(BattleReason.of) ?? NSNull(),
            "bp": progress.bp, "boast": progress.boast, "entry": entry, "entry_locked": progress.entryLocked,
            "auto_modes": tower.autoModes.map(\.rawValue).sorted(),
            "auto_running": tower.autoRunning?.rawValue ?? NSNull(), "busy": tower.busy, "modes": modes,
            "last": tower.last.map { BattleControl.towerFight($0, bp: progress.bp, language: store.language) } ?? NSNull(),
            "failure": failure, "goods": goods, "lineup_rental": battleEntry.rentalSpeciesID,
        ])
    }

    private static func gyms(store: CompanionStore, battleEntry: BattleEntryStore,
                             battle: BattleControl) async -> Result<[String: Any], BattleReadRefusal> {
        guard let gyms = battle.gyms else { return .failure(BattleReadRefusal(RemoteOpReason.unsupported)) }
        guard battle.link() != nil else { return .failure(BattleReadRefusal(BattleReason.notLinked)) }
        await gyms.loadCatalog()
        if let unavailable = gyms.unavailable { return .failure(BattleReadRefusal(BattleReason.of(unavailable))) }
        guard let catalog = gyms.catalog else { return .failure(BattleReadRefusal(BattleReason.failed)) }
        let language = store.language
        let badges = store.state.gymBadges
        let team = GymTeam.team(state: store.state, slots: battleEntry.slots, moveChoices: battleEntry.moveChoices,
                                rentalSpeciesID: battleEntry.rentalSpeciesID)
        let regions: [[String: Any]] = catalog.regions.map { region in
            let progress = badges.region(region.id)
            return [
                "id": region.id, "name": region.name, "badges": badges.badgeCount(region.id),
                "gyms": region.gyms.map { gym in
                    ["id": gym.id, "index": gym.index, "leader": gym.trainer.displayName(language), "types": gym.types,
                     "level": gym.level, "badge": badges.hasGymBadge(region.id, index: gym.index)] as [String: Any]
                },
                "hideout": ["run": region.hideout.run, "name": region.hideout.org.displayName(language),
                            "battles": region.hideout.battles.map(\.id), "cleared": progress.orgBeaten,
                            "next_step": gyms.nextStep(of: region.hideout.run, battles: region.hideout.battles, team: team)] as [String: Any],
                "elite": ["run": region.elite.run, "open": badges.eliteOpen(region), "badges_needed": region.elite.badgesNeeded,
                          "battles": region.elite.battles.map(\.id), "cleared": progress.hallOfFame,
                          "next_step": gyms.nextStep(of: region.elite.run, battles: region.elite.battles, team: team)] as [String: Any],
                "hidden": region.hidden.map { hidden in
                    ["id": hidden.id, "name": hidden.trainer.displayName(language), "unlocked": progress.hallOfFame,
                     "beaten": progress.hiddenBeaten] as [String: Any]
                } ?? NSNull(),
            ]
        }
        let trophies = store.state.coworkerTrophies
        let coworkers: [[String: Any]] = battle.coworkers().compactMap { coworker in
            coworker.id.map { id in
                ["id": id, "name": coworker.label(store.l), "pokemon_id": coworker.pokemonId, "level": coworker.level,
                 "trophy": trophies.contains(id)]
            }
        }
        return .success(["regions": regions, "team": team.ids, "coworkers": coworkers])
    }

    private static func trades(store: CompanionStore, battle: BattleControl) async -> Result<[String: Any], BattleReadRefusal> {
        guard let uploader = battle.uploader else { return .failure(BattleReadRefusal(RemoteOpReason.unsupported)) }
        guard battle.link() != nil else { return .failure(BattleReadRefusal(BattleReason.notLinked)) }
        let partners: Any = await uploader.coworkers().map { list in list.map { ["id": $0.id, "name": $0.name] } } ?? NSNull()
        var miracle: [String: Any] = ["available": NSNull(), "offer": NSNull()]
        switch await uploader.miracleStatus() {
        case .open(let offer): miracle = ["available": true, "offer": BattleControl.offer(offer)]
        case .nothingListed: miracle["available"] = true
        case .unavailable: miracle["available"] = false
        case nil: break
        }
        let arrival: Any = store.tradeArrival.map { arrival in
            ["entry_id": arrival.entryID, "from": arrival.fromName ?? NSNull(), "pokemon_id": arrival.evolvedID ?? arrival.receivedID,
             "name": arrival.evolvedName ?? arrival.receivedName, "shiny": arrival.isShiny] as [String: Any]
        } ?? NSNull()
        return .success([
            "partners": partners, "miracle": miracle, "arrival": arrival,
            "locked": store.tradeLocks.keys.filter(store.isTradeLocked).sorted(),
        ])
    }
}

struct BattleReadRefusal: Error {
    let reason: String
    init(_ reason: String) { self.reason = reason }
}
