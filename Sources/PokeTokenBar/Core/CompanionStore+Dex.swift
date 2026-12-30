import Foundation

extension CompanionStore {
    // MARK: 세대(지역) 도감 완성 추적

    /// Owned species reduced to the (dex number, shiny) pairs the generation math needs.
    private var ownedDexForProgress: [(id: Int, isShiny: Bool)] {
        dexSpecies.map { (id: $0.id, isShiny: $0.isShiny) }
    }

    /// Per-region owned/total progress, in National Dex order. Drives the Pokédex generation chips.
    var dexCompletions: [DexCompletion] {
        DexProgress.regionCompletions(owned: ownedDexForProgress)
    }

    /// National progress for the Pokédex header.
    var nationalDexProgress: (owned: Int, shinyOwned: Int, total: Int) {
        DexProgress.nationalProgress(owned: ownedDexForProgress)
    }

    /// Every completion badge currently earned — derived, never persisted (ownership only grows).
    var earnedDexBadges: [DexBadge] {
        DexProgress.earnedBadges(owned: ownedDexForProgress,
                                 unownFormsCollected: state.collectedForms(speciesID: PokemonForm.unownSpeciesID).count)
    }

    /// Fire a one-time completion notification for every badge earned since the last check.
    /// Idempotent: a badge already in `notifiedDexCompletions` never re-fires. Does not persist on its
    /// own — `save()` calls it just before encoding, so the recorded keys are written in the same pass.
    /// Guarded on seeding so pre-feature completions are announced by `seedDexCompletionsIfNeeded`, not here.
    func checkDexCompletions() {
        guard state.dexCompletionsSeeded else { return }
        let input = dexProgressInput
        guard input != lastDexProgressInput else { return }
        defer { lastDexProgressInput = dexProgressInput }
        let earned = earnedDexBadges
        let rewarded = grantRegionRewards(earned: earned)
        let newly = DexProgress.newlyEarnedBadges(earned: earned,
                                                  alreadyNotified: state.notifiedDexCompletions)
        for badge in newly {
            if case .region(let region) = badge, rewarded.contains(region) {
                state.notifiedDexCompletions.insert(badge.notificationKey)
                continue   // the reward notification already announced it
            }
            let (title, body) = dexCompletionNotification(badge)
            notifyCompanionEvent(title, body)
            state.notifiedDexCompletions.insert(badge.notificationKey)
        }
    }

    /// Everything `checkDexCompletions` reads: what `dexSpecies` and `collectedForms` count as owned, and what
    /// was already announced and paid. A check leaves every earned badge announced and paid, so the next check
    /// on an equal input finds nothing.
    struct DexProgressInput: Equatable {
        struct Owned: Equatable {
            let chainOrder: [Int]
            let form: PokemonForm?
            let isShiny: Bool
        }
        let dex: [Owned]
        let activeReached: ArraySlice<Int>
        let activeForm: PokemonForm?
        let activeShiny: Bool
        let notified: Set<String>
        let rewarded: Set<String>
    }

    var dexProgressInput: DexProgressInput {
        let active = state.active
        return DexProgressInput(
            dex: state.dex.map { DexProgressInput.Owned(chainOrder: $0.chainOrder, form: $0.form, isShiny: $0.isShiny) },
            activeReached: active.map { $0.pathIDs.prefix($0.stageIndex + 1) } ?? [],
            activeForm: active?.form,
            activeShiny: active?.displaysShiny ?? false,
            notified: state.notifiedDexCompletions,
            rewarded: state.rewardedDexRegions)
    }

    func isDexRegionRewarded(_ region: PokedexRegion) -> Bool {
        state.rewardedDexRegions.contains(region.rawValue)
    }

    /// Pay the one-time reward for every completed region not rewarded yet and announce each with the
    /// completion notification plus the reward. The first region ever rewarded also brings the Shiny Charm
    /// if it is not owned. Mutates state only; `save()` persists it in the same pass.
    private func grantRegionRewards(earned: [DexBadge]) -> Set<PokedexRegion> {
        let regions = DexProgress.unrewardedRegions(earned: earned, rewarded: state.rewardedDexRegions)
        for region in regions {
            let isFirst = state.rewardedDexRegions.isEmpty
            state.rewardedDexRegions.insert(region.rawValue)
            let count = DexRegionReward.candyCount
            state.inventory[ItemKind.rareCandy.rawValue, default: 0] += count
            var items = "\(l.itemName(.rareCandy)) ×\(count)"
            if isFirst, itemCount(.shinyCharm) == 0 {
                state.inventory[ItemKind.shinyCharm.rawValue] = 1
                items += ", \(l.itemName(.shinyCharm))"
            }
            notifyCompanionEvent(l.notifDexRegionCompleteTitle(l.regionName(region)),
                                 l.notifDexRegionRewardBody(l.regionName(region), items: items))
        }
        return Set(regions)
    }

    /// On first run after this feature ships, record already-earned badges as announced *without*
    /// firing — a player who finished a region months ago should not get a notification burst.
    func seedDexCompletionsIfNeeded() {
        guard !state.dexCompletionsSeeded else { return }
        state.dexCompletionsSeeded = true
        let keys = earnedDexBadges.map(\.notificationKey)
        // A fresh or just-reset save owns nothing — don't rewrite the state file just to seed an empty
        // set (that would clobber the "corrupt original moved aside, not recreated" invariant). The
        // seeded flag then persists on the next natural save; re-seeding meanwhile is idempotent.
        guard !keys.isEmpty else { return }
        state.notifiedDexCompletions.formUnion(keys)
        save()
    }

    private func dexCompletionNotification(_ badge: DexBadge) -> (title: String, body: String) {
        switch badge {
        case .region(let r):
            return (l.notifDexRegionCompleteTitle(l.regionName(r)), l.notifDexRegionCompleteBody(l.regionName(r)))
        case .regionShiny(let r):
            return (l.notifDexRegionShinyCompleteTitle(l.regionName(r)), l.notifDexRegionShinyCompleteBody(l.regionName(r)))
        case .unown:
            return (l.notifDexUnownCompleteTitle, l.notifDexUnownCompleteBody)
        case .national:
            return (l.notifDexNationalCompleteTitle, l.notifDexNationalCompleteBody)
        case .nationalShiny:
            return (l.notifDexNationalShinyCompleteTitle, l.notifDexNationalShinyCompleteBody)
        }
    }

    func collectedDexSpecies(groupForms: Bool) -> [DexSpecies] {
        // 종별 누적을 한 번에 훑는다(뷰가 body 에서 1회 소비 — 메모이즈 없이 충분).
        var acc: [DexKey: DexAccumulator] = [:]
        for entry in state.dex {
            for id in entry.chainOrder {
                let key = DexKey(id, form: entry.form, groupForms: groupForms)
                var a = acc[key] ?? DexAccumulator(rarity: entry.shownRarity)
                if a.names == nil { a.names = speciesNames(id, of: entry) }
                if entry.isShiny { a.isShiny = true } else { a.hasNormal = true }
                acc[key] = a
            }
        }
        if let active = state.active {
            // 도달분만 — stageIndex 가 pathIDs 범위 안임은 두 입구가 보장한다:
            // MonState.init(from:) 의 clamp, 그리고 SaveTransfer 의 가져오기 정규화.
            for id in active.pathIDs.prefix(active.stageIndex + 1) {
                let key = DexKey(id, form: active.form, groupForms: groupForms)
                var a = acc[key] ?? DexAccumulator(rarity: active.shownRarity)
                if let n = currentLine?.names[id] ?? speciesNames(id) { a.names = n }
                if active.displaysShiny { a.isShiny = true } else { a.hasNormal = true }   // 위장 중 숨김 규칙 재사용
                acc[key] = a
            }
        }
        return acc.sorted {
            ($0.key.speciesID, PokemonForm.sortOrder($0.key.form, speciesID: $0.key.speciesID))
                < ($1.key.speciesID, PokemonForm.sortOrder($1.key.form, speciesID: $1.key.speciesID))
        }.map { key, a in
            let name = a.names.flatMap { state.language.resolveName($0) } ?? "#\(key.speciesID)"
            return DexSpecies(
                id: key.speciesID,
                name: groupForms ? formDisplayName(name, speciesID: key.speciesID, form: key.form) : name,
                rarity: a.rarity,
                isShiny: a.isShiny,
                isRaising: key.speciesID == currentSpeciesID && (!groupForms || key.form == currentForm),
                form: key.form,
                names: a.names,
                hasNormal: a.hasNormal)
        }
    }

    /// Resolves the primary localized name of an individual final species for sorting and display.
    func dexEntryName(_ entry: DexEntry) -> String {
        for id in [entry.finalID] + entry.chainOrder.reversed() {
            if let stored = speciesNames(id, of: entry), let localized = state.language.resolveName(stored) {
                return localized
            }
        }
        return "#\(entry.finalID)"
    }

    /// Every name of every species in the entry's chain, for `DexSearchMatcher`.
    func dexSearchNames(_ entry: DexEntry) -> [String] {
        entry.chainOrder.flatMap { speciesNames($0, of: entry)?.values.map { $0 } ?? [] }
    }

    /// The one search rule shared by the Pokédex grid and the Box, so the two screens cannot
    /// drift apart. A query matches a Pokédex number (`25` or `#25`) or part of any stored name
    /// in any language, ignoring case and diacritics ("flabebe" finds Flabébé).
    struct DexSearchMatcher: Sendable {
        private let query: String
        private let number: Int?

        /// `nil` for a blank query, which filters nothing out.
        init?(_ rawQuery: String) {
            let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            query = trimmed
            number = Int(trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed)
        }

        func matches(_ species: DexSpecies) -> Bool {
            matches(ids: [species.id], names: [species.name] + (species.names.map { Array($0.values) } ?? []))
        }

        /// An individual matches through any species of its chain, like its evolution line in the log row.
        func matches(_ entry: DexEntry, names: [String]) -> Bool {
            matches(ids: [entry.baseID, entry.finalID] + entry.chainOrder, names: names)
        }

        private func matches(ids: [Int], names: [String]) -> Bool {
            if let number, ids.contains(number) { return true }
            // Partial numbers keep working: "25" also finds #125, "#25" finds #25 and #250.
            if ids.contains(where: { "#\($0)".contains(query) }) { return true }
            return names.contains { $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    /// Filters and sorts DexSpecies for the Pokédex grid.
    func filteredDexSpecies(
        query: String = "",
        rarity: Rarity? = nil,
        shinyOnly: Bool = false,
        region: PokedexRegion? = nil,
        includeUnowned: Bool = false,
        sort: DexSortOption = .numberAsc
    ) -> [DexSpecies] {
        let matcher = DexSearchMatcher(query)
        var result = dexSpecies
        if matcher != nil || includeUnowned { result += unownedDexSpecies }
        if let rarity {
            result = result.filter { $0.rarity == rarity }
        }
        if let region {
            result = result.filter { region.dexRange.contains($0.id) }
        }
        if shinyOnly {
            result = result.filter { $0.isShiny }
        }
        if let matcher {
            result = result.filter { matcher.matches($0) }
        }
        return sortDexSpecies(result, by: sort)
    }

    enum SpeciesIndexStatus: Equatable, Sendable { case idle, loading, ready, unavailable }

    /// Fetched on the first search, so people who never search never hit the network.
    func loadSpeciesIndexIfNeeded() async {
        guard speciesIndexStatus == .idle || speciesIndexStatus == .unavailable,
              let speciesIndexProvider else { return }
        speciesIndexStatus = .loading
        do {
            speciesIndex = try await speciesIndexProvider.speciesIndex()
            speciesIndexStatus = .ready
        } catch {
            speciesIndexStatus = .unavailable
            AppLog.write("species index unavailable: \(error)")
        }
    }

    /// Supported species with no entry in the dex, as grid cells. Empty until the index is loaded.
    var unownedDexSpecies: [DexSpecies] {
        guard let speciesIndex else { return [] }
        let owned = Set(dexSpecies.map(\.id))
        return speciesIndex.all.compactMap { entry in
            guard !owned.contains(entry.id), PokemonAssets.isSupported(speciesID: entry.id),
                  let rarity = speciesIndex.rarity(of: entry.id) else { return nil }
            return DexSpecies(id: entry.id,
                              name: state.language.resolveName(entry.names) ?? "#\(entry.id)",
                              rarity: rarity, isShiny: false, isRaising: false,
                              names: entry.names, isOwned: false)
        }
    }

    /// Sorts DexSpecies by the given option.
    func sortDexSpecies(_ species: [DexSpecies], by sort: DexSortOption) -> [DexSpecies] {
        switch sort {
        case .numberAsc:
            return species.sorted { $0.id < $1.id }
        case .numberDesc:
            return species.sorted { $0.id > $1.id }
        case .nameAsc:
            return species.sorted {
                let cmp = $0.name.localizedCompare($1.name)
                return cmp == .orderedAscending ? true : (cmp == .orderedSame ? $0.id < $1.id : false)
            }
        case .nameDesc:
            return species.sorted {
                let cmp = $0.name.localizedCompare($1.name)
                return cmp == .orderedDescending ? true : (cmp == .orderedSame ? $0.id < $1.id : false)
            }
        case .rarityDesc:
            return species.sorted {
                if $0.rarity.sortRank != $1.rarity.sortRank {
                    return $0.rarity.sortRank > $1.rarity.sortRank
                }
                return $0.id < $1.id
            }
        }
    }

    /// Looks up each evolution line that has a species without a known name, once per line.
    ///
    /// 격자는 이름 책만 읽으므로 이게 없으면 칸이 종 번호(`#41`)로 남는다. 성공한 라인만 책에 쓰고,
    /// 오프라인이면 아무것도 안 바뀌어 다음 진입에서 다시 시도한다. 세이브는 쓰지 않는다.
    func backfillMissingDexNames() async {
        var seenBases: Set<Int> = []
        let pending = state.dex.filter { $0.chainOrder.contains(where: needsSpeciesNames) && seenBases.insert($0.baseID).inserted }
        for entry in pending { _ = await dexResolveChainNames(entry) }
    }

    /// The entry's chain names in the current language, looking its line up first when a species has no known name.
    /// Offline, known names stay and the rest show as species numbers.
    func dexResolveChainNames(_ entry: DexEntry) async -> [Int: String] {
        let entry = state.dex.first { $0.id == entry.id } ?? entry
        if entry.chainOrder.contains(where: needsSpeciesNames), let line = try? await dexNameLine(baseID: entry.baseID) {
            learnSpeciesNames(from: line)
        }
        return Dictionary(entry.chainOrder.map { id in
            (id, speciesNames(id, of: entry).flatMap { state.language.resolveName($0) } ?? "#\(id)")
        }) { first, _ in first }
    }

    /// 도감 항목 진화 체인 각 종의 이름(speciesID → 현재 언어 이름). 아는 이름이 없으면 nil.
    func dexStoredChainNames(_ entry: DexEntry) -> [Int: String]? {
        let names = entry.chainOrder.compactMap { id in
            speciesNames(id, of: entry).flatMap { state.language.resolveName($0) }.map { (id, $0) }
        }
        return names.isEmpty ? nil : Dictionary(names) { first, _ in first }
    }

    /// One request per evolution line at a time, shared by every caller.
    func dexNameLine(baseID: Int) async throws -> EvoLine {
        if let request = dexNameRequests[baseID] { return try await request.value }
        let provider = self.provider
        let request = Task { try await provider.line(baseSpeciesID: baseID) }
        dexNameRequests[baseID] = request
        defer { dexNameRequests[baseID] = nil }
        return try await request.value
    }
}
