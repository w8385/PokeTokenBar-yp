import Foundation

extension CompanionStore {
    // MARK: 알 (현재 포켓몬은 박스로, 도감·확률 무영향)

    /// 현재 알이 보증하는 등급 하한(UI 표시용). 활성 포켓몬이 있으면 알이 없으므로 nil.
    var eggGuarantee: Rarity? { isEgg ? state.eggTier : nil }

    static let maxEggsPerPurchase = 10

    /// Shop eggs, scout picks and prize eggs can be added unless a raised graduate holds the line.
    var canAddEggs: Bool { !isLineParked }

    func canBuyEgg(_ tier: Rarity?) -> Bool { canBuyEggs(tier, count: 1) }

    func canBuyEggs(_ tier: Rarity?, count: Int) -> Bool {
        (1...Self.maxEggsPerPurchase).contains(count) && sellsEgg(tier)
            && availableTokens >= eggsPrice(tier, count: count)
    }

    func eggsPrice(_ tier: Rarity?, count: Int) -> Int { price(of: .egg(tier)) * max(0, count) }

    /// How many eggs of `tier` one purchase can take: what the wallet covers, at most `maxEggsPerPurchase`.
    func affordableEggCount(_ tier: Rarity?) -> Int {
        let unit = price(of: .egg(tier))
        guard unit > 0 else { return Self.maxEggsPerPurchase }
        return min(Self.maxEggsPerPurchase, availableTokens / unit)
    }

    private func sellsEgg(_ tier: Rarity?) -> Bool {
        // 파는 티어인지 먼저 확인한다 — 만족 불가능한 보증(전설: capture_rate 로 표현 불가)을 사면
        // 두 롤 경로 모두 후보가 0개라 알이 영영 안 깨지고, 부화가 없으니 보증도 안 풀리며, 그 뒤에 선
        // 대기열의 알도 같이 멈춘다. 판매 목록을 여기서 강제한다(호출부 하나가 실수하면 토큰이 통째로 사라진다).
        guard FreshEgg.shopTiers.contains(tier) else { return false }
        return canAddEggs
    }

    /// 알 구매 — 지갑에서 가격 차감. `collectedFinals`(최종체 완성·분기 가중)는 손대지 않는다.
    ///
    /// 여기서 종을 롤하지 않는다 — 롤에는 네트워크가 필요해서 오프라인이면 토큰만 사라진다. 보증만
    /// 알에 적고, 실제 롤은 프리패치/부화 경로가 그 보증을 읽어 수행한다.
    @discardableResult
    func buyEgg(_ tier: Rarity?) -> Bool { buyEggs(tier, count: 1) }

    @discardableResult
    func buyEggs(_ tier: Rarity?, count: Int) -> Bool {
        guard canBuyEggs(tier, count: count), spend(eggsPrice(tier, count: count)) else { return false }
        addEggs((0..<count).map { _ in QueuedEgg(egg: StoredEgg(tier: tier)) })
        return true
    }

    /// Queues `eggs` in order. While a Pokémon is raised, the head of the queue takes its slot at once.
    private func addEggs(_ eggs: [QueuedEgg]) {
        state.eggQueue += eggs
        AppLog.write("eggs queued: \(eggs.count), waiting \(state.eggQueue.count)")
        guard hasActive, !state.eggQueue.isEmpty else { save(); return }
        swapInNewEgg(state.eggQueue.removeFirst())
    }

    /// A new egg takes slot 1. The Pokémon it replaces keeps its progress as a stored line and takes the first free
    /// slot, or goes to the Box when the party is full; no other member moves.
    var newEggSendsActiveToBox: Bool { state.isPartyFull }

    /// `storeActiveForNewEgg` for an egg the player chose, with one event line saying where the replaced Pokémon went.
    private func swapInNewEgg(_ egg: QueuedEgg) {
        let name = activeDexEntry.map { formDisplayName(dexEntryName($0), speciesID: $0.finalID, form: $0.form) }
        let storedID = storeActiveForNewEgg(egg)
        guard let name, let storedID else { return }
        notifyCompanionEvent(l.newEggTitle, l.newEggMovedReplaced(name, toBox: !state.isInParty(storedID)))
    }

    /// Moves the active line to the Box and seats `egg`, else the head of the queue, else a fresh egg, which starts
    /// incubating from zero. Returns the stored line's Box id.
    @discardableResult
    func storeActiveForNewEgg(_ egg: QueuedEgg? = nil) -> String? {
        let storedID = storeActiveInBox()
        clearEggFields()
        if let egg { state.loadLineEgg(egg) }
        state.seatMain()
        state.reconcileRepresentativeSelection()
        activeGeneration += 1
        currentLine = nil
        isHatchRetryDelayed = false
        justGraduated = nil; justEvolvedTo = nil; eventUntil = nil
        celebration = nil
        displayState = isEgg ? .egg : .idle
        AppLog.write("new egg: active stored, tier=\(state.eggTier?.rawValue ?? "none") scouted=\(state.scoutedEgg ? state.pendingHatchID.map(String.init) ?? "?" : "no") waiting=\(state.eggQueue.count)")
        Task { await self.ensureEggPrefetch() }   // 다음 부화 예열
        save()
        return storedID
    }

    /// The egg of a species the player chose: a scout pick, or a prize egg that hatches shiny. It hatches in `form`,
    /// else the line's first form, which is the form its card showed.
    private func chosenEgg(speciesID: Int, form: PokemonForm?, shiny: Bool = false) -> QueuedEgg {
        QueuedEgg(egg: StoredEgg(pendingHatchID: speciesID,
                                 pendingForm: form ?? PokemonForm.hatchForms(baseID: speciesID).first,
                                 scouted: true, shiny: shiny))
    }

    // MARK: 스카우트 (티켓 → 후보 10종 → 하나 골라 그 종의 알)

    func scoutTicketCount(_ pool: ScoutPool) -> Int { max(0, state.inventory[pool.inventoryKey] ?? 0) }

    /// 가방에 든 티켓 — 지역 순서(전국 마지막).
    var ownedScoutTickets: [(pool: ScoutPool, count: Int)] {
        ScoutPool.every.compactMap { pool in
            let count = scoutTicketCount(pool)
            return count > 0 ? (pool, count) : nil
        }
    }

    var scoutPrice: Int { ScoutTicket.price }
    var canBuyScoutTicket: Bool { availableTokens >= scoutPrice }

    @discardableResult
    func buyScoutTicket(_ pool: ScoutPool) -> Bool {
        completePurchase(key: pool.inventoryKey, count: 1, cost: scoutPrice)
    }

    /// 이 티켓으로 이미 뽑아 둔 후보. 없으면 nil.
    func scoutDraw(for pool: ScoutPool) -> [Int]? {
        scoutRows(pool).first?.ids
    }

    /// The drawn rows of `pool`, one per ticket, first ticket first.
    func scoutRows(_ pool: ScoutPool) -> [ScoutDraw] {
        Array(storedScoutRows(pool).prefix(scoutTicketCount(pool)))
    }

    private func storedScoutRows(_ pool: ScoutPool) -> [ScoutDraw] {
        guard let first = state.scoutDraws[pool.key], !first.isEmpty else { return [] }
        return [ScoutDraw(ids: first, forms: state.scoutDrawForms[pool.key] ?? [:])] + (state.scoutMoreDraws[pool.key] ?? []).filter { !$0.ids.isEmpty }
    }

    /// 후보를 돌려준다 — 이미 뽑아 둔 게 있으면 그대로, 없으면 잡기 쉬움 값의 제곱근 가중치로 10종을 뽑아 저장한다.
    /// 티켓은 여기서 쓰지 않는다(고를 때 쓴다). 종 인덱스를 못 받으면 nil — 티켓은 그대로다.
    func drawScout(_ pool: ScoutPool) async -> [Int]? {
        await drawScoutRows(pool, count: 1)?.first
    }

    /// A row of candidates for each of the first `count` tickets, drawing the rows not drawn yet. Nil without a
    /// ticket or the species index.
    func drawScoutRows(_ pool: ScoutPool, count: Int) async -> [[Int]]? {
        guard count > 0, scoutTicketCount(pool) > 0 else { return nil }
        if scoutRows(pool).count >= min(count, scoutTicketCount(pool)) {
            return scoutRows(pool).prefix(count).map(\.ids)
        }
        guard let candidates = await scoutCandidates(pool) else { return nil }
        // await 사이에 다른 호출이 먼저 뽑았거나 티켓이 줄었을 수 있다.
        let wanted = min(count, scoutTicketCount(pool))
        guard wanted > 0 else { return nil }
        while scoutRows(pool).count < wanted {
            let drawn = SpeciesRoll.drawDistinct(from: candidates, count: ScoutTicket.drawSize, weighting: .sqrtCaptureRate,
                                                 isCollected: { state.hasCollectedFinal(forBaseID: $0) }, rng: &rng)
            guard !drawn.isEmpty else { break }
            let forms: [String: PokemonForm] = drawn.reduce(into: [:]) { forms, id in
                forms[String(id)] = rollLineForm(baseID: id)
            }
            if storedScoutRows(pool).isEmpty {
                state.scoutDraws[pool.key] = drawn
                state.scoutDrawForms[pool.key] = forms
            } else {
                state.scoutMoreDraws[pool.key, default: []].append(ScoutDraw(ids: drawn, forms: forms))
            }
        }
        save()
        let rows = scoutRows(pool).prefix(wanted).map(\.ids)
        return rows.isEmpty ? nil : rows
    }

    private func scoutCandidates(_ pool: ScoutPool) async -> [BaseSpecies]? {
        guard let full = try? await provider.baseSpeciesIndex() else { return nil }
        var legendaries: Set<Int>?
        if pool == .legendary {
            await loadSpeciesIndexIfNeeded()
            guard let index = speciesIndex else { return nil }
            legendaries = Set(index.all.filter { $0.evolvesFromID == nil && index.rarity(of: $0.id) == .legendary }.map(\.id))
        }
        return full.filter {
            pool.dexRange.contains($0.id) && PokemonAssets.isSupported(speciesID: $0.id)
                && legendaries?.contains($0.id) != false
        }
    }

    var canPickScout: Bool { canAddEggs }

    /// 고른 종의 알 — 티켓 1장과 첫 줄의 후보를 쓴다.
    @discardableResult
    func pickScout(_ pool: ScoutPool, speciesID: Int) -> Bool {
        pickScouts(pool, speciesIDs: [speciesID])
    }

    /// One pick per row, first row first: uses that many tickets and rows and queues the eggs in the same order.
    /// Changes nothing unless every pick is in its row.
    @discardableResult
    func pickScouts(_ pool: ScoutPool, speciesIDs: [Int]) -> Bool {
        let rows = scoutRows(pool)
        guard canPickScout, !speciesIDs.isEmpty, speciesIDs.count <= rows.count,
              zip(rows, speciesIDs).allSatisfy({ $0.ids.contains($1) }) else { return false }
        let eggs = zip(rows, speciesIDs).map { row, id in chosenEgg(speciesID: id, form: scoutForm(row, speciesID: id)) }
        let left = Array(storedScoutRows(pool).dropFirst(speciesIDs.count))
        state.inventory[pool.inventoryKey] = scoutTicketCount(pool) - speciesIDs.count
        state.scoutDraws[pool.key] = left.first?.ids
        state.scoutDrawForms[pool.key] = left.first.flatMap { $0.forms.isEmpty ? nil : $0.forms }
        state.scoutMoreDraws[pool.key] = left.count > 1 ? Array(left.dropFirst()) : nil
        addEggs(eggs)
        return true
    }

    /// The pick a row starts with: a species not in the Pokédex yet before one that is, then the rarest, then the
    /// first drawn. Species in `alsoOwned` count as in the Pokédex.
    func defaultScoutPick(_ row: ScoutDraw, alsoOwned: Set<Int> = []) -> Int? {
        func key(_ pick: (offset: Int, element: ScoutPick)) -> (Int, Int, Int) {
            let owned = pick.element.species.isOwned || alsoOwned.contains(pick.element.id)
            return (owned ? 1 : 0, -pick.element.species.rarity.sortRank, pick.offset)
        }
        return scoutPicks(row).enumerated().min { key($0) < key($1) }?.element.id
    }

    /// The picks a batch starts with, one per row: a species an earlier row already picks counts as owned.
    func defaultScoutPicks(_ rows: [ScoutDraw]) -> [Int] {
        var taken = Set<Int>()
        return rows.map { row in
            let pick = defaultScoutPick(row, alsoOwned: taken) ?? row.ids[0]
            taken.insert(pick)
            return pick
        }
    }

    // MARK: Hidden boss prize eggs

    func prizeEggCount(speciesID: Int) -> Int {
        max(0, state.inventory[HiddenBossPrize.eggKey(speciesID)] ?? 0)
    }

    /// Prize eggs in the bag, in prize-table order.
    var ownedPrizeEggs: [(speciesID: Int, count: Int)] {
        HiddenBossPrize.all.compactMap { prize in
            let count = prizeEggCount(speciesID: prize.eggSpeciesID)
            return count > 0 ? (prize.eggSpeciesID, count) : nil
        }
    }

    var canHatchPrizeEgg: Bool { canAddEggs }

    @discardableResult
    func hatchPrizeEgg(speciesID: Int) -> Bool {
        guard canHatchPrizeEgg, prizeEggCount(speciesID: speciesID) > 0 else { return false }
        state.inventory[HiddenBossPrize.eggKey(speciesID)] = prizeEggCount(speciesID: speciesID) - 1
        addEggs([chosenEgg(speciesID: speciesID, form: nil, shiny: true)])
        return true
    }

    /// 후보 한 칸의 표시 정보 — 종 인덱스(이름·타입·전설 여부)가 있어야 만든다.
    struct ScoutPick: Identifiable {
        let species: DexSpecies
        let types: [String]
        var id: Int { species.id }
    }

    /// The first row's candidates.
    func scoutPicks(_ pool: ScoutPool, _ ids: [Int]) -> [ScoutPick] {
        scoutPicks(ScoutDraw(ids: ids, forms: state.scoutDrawForms[pool.key] ?? [:]))
    }

    /// Each candidate in the form its egg hatches as (`scoutForm`), with that form's name and types.
    func scoutPicks(_ row: ScoutDraw) -> [ScoutPick] {
        guard let speciesIndex else { return [] }
        return row.ids.compactMap { id in
            guard let entry = speciesIndex.entry(id), let rarity = speciesIndex.rarity(of: id) else { return nil }
            let form = scoutForm(row, speciesID: id)
            let name = formDisplayName(state.language.resolveName(entry.names) ?? "#\(id)", speciesID: id, form: form)
            let species = DexSpecies(id: id, name: name, rarity: rarity, isShiny: false, isRaising: false,
                                     form: form, names: entry.names, isOwned: state.ownsSpecies(id))
            return ScoutPick(species: species, types: types(speciesID: id, form: form, gender: nil))
        }
    }

    /// The form a first-row candidate shows and hatches as.
    func scoutForm(_ pool: ScoutPool, speciesID: Int) -> PokemonForm? {
        scoutForm(ScoutDraw(ids: [], forms: state.scoutDrawForms[pool.key] ?? [:]), speciesID: speciesID)
    }

    /// The form rolled with the row, else the line's first form.
    func scoutForm(_ row: ScoutDraw, speciesID: Int) -> PokemonForm? {
        row.forms[String(speciesID)] ?? PokemonForm.hatchForms(baseID: speciesID).first
    }
}
