import Foundation

extension CompanionStore {
    // MARK: Party growth

    var partyGrowthIDs: [String] {
        let main = state.mainPartyID
        let parked = state.active == nil ? nil : state.parkedPartyID
        return [parked].compactMap { $0 } + state.party.filter { $0 != main && $0 != parked && state.isBoxMember($0) }
    }

    func creditPartyMembers(_ ids: [String], _ delta: Int) {
        guard delta > 0 else { return }
        for id in ids {
            if let resting = restingLine(id) {
                var mon = resting.mon
                mon.usedAtStage = min(SaveTransfer.maxTokenValue, mon.usedAtStage + delta)
                setRestingMon(reconciledProfileGrowth(mon), id: id)
                if let line = partyLines[mon.baseID] { evolveRestingLineIfReady(id: id, in: line) }
            } else if let index = state.dex.firstIndex(where: { $0.id == id && !$0.isReleased }) {
                creditPartyGraduate(at: index, delta)
            }
        }
    }

    private func creditPartyGraduate(at index: Int, _ delta: Int) {
        growGraduate(at: index, by: delta)
        let entry = state.dex[index]
        let line = partyLines[entry.baseID]
        if var progress = state.graduateEvolution[entry.id] {
            progress.graduateXP = min(SaveTransfer.maxTokenValue, progress.graduateXP + delta)
            state.graduateEvolution[entry.id] = progress
        } else if let line, !graduateOptions(entry, in: line).isEmpty {
            var progress = EvolutionProgress(spentBaseline: state.spentTokens)
            progress.graduateXP = delta
            state.graduateEvolution[entry.id] = progress
        }
        if let line { _ = evolveGraduateIfReady(id: entry.id, in: line, raised: false) }
    }

    /// A line that grows off the main slot: a stored line, or the line parked under a raised graduate.
    func restingLine(_ id: String) -> StoredLine? {
        if let stored = state.storedLines[id] { return stored }
        guard isLineParked, let mon = state.active, mon.profile?.instanceID == id else { return nil }
        return StoredLine(mon: mon, spentAtStore: state.parkedSpentTokens ?? state.spentTokens)
    }

    private func setRestingMon(_ mon: MonState, id: String) {
        if state.storedLines[id] != nil { state.storedLines[id]?.mon = mon } else { state.active = mon }
    }

    private var partyGraduates: [DexEntry] {
        partyGrowthIDs.compactMap { id in state.dex.first { $0.id == id && !$0.isReleased } }
    }

    /// The party's lines, and every stored line full at its last planned form: that one graduates in the Box
    /// wherever it waits.
    private var restingLinesToCheck: [(id: String, baseID: Int)] {
        let party = partyGrowthIDs
        let parked = state.parkedPartyID.flatMap { id in restingLine(id).map { (id: id, baseID: $0.mon.baseID) } }
        return [parked].compactMap { $0 } + state.storedLines.filter { id, stored in
            party.contains(id) || (stored.mon.stageIndex + 1 >= stored.mon.plannedPathIDs.count
                                   && stored.mon.usedAtStage >= stageThreshold(for: stored.mon))
        }.map { (id: $0.key, baseID: $0.value.mon.baseID) }.sorted { $0.id < $1.id }
    }

    var hasPartyGrowthWork: Bool { !partyGrowthIDs.isEmpty || !restingLinesToCheck.isEmpty }

    /// Loads each member's line once, then takes any step that is open now (a clock gate opens on its own).
    func checkPartyEvolution() async {
        let everstoneLastForms = state.storedLines.filter { id, stored in
            holdsEverstone(id) && stored.mon.stageIndex + 1 >= stored.mon.plannedPathIDs.count
        }.map(\.value.mon.baseID)
        let baseIDs = Set(partyGraduates.map(\.baseID)).union(restingLinesToCheck.map(\.baseID))
            .union(everstoneLastForms)
        for baseID in baseIDs where partyLines[baseID] == nil {
            guard loadingPartyLines.insert(baseID).inserted else { continue }
            defer { loadingPartyLines.remove(baseID) }
            if let line = try? await dexNameLine(baseID: baseID) { partyLines[baseID] = line }
        }
        var evolved = false
        for entry in partyGraduates {
            guard let line = partyLines[entry.baseID] else { continue }
            if evolveGraduateIfReady(id: entry.id, in: line, raised: false) { evolved = true }
        }
        let party = partyGrowthIDs
        var graduated: [String] = []
        for resting in restingLinesToCheck {
            guard let line = partyLines[resting.baseID] else { continue }
            if party.contains(resting.id), evolveRestingLineIfReady(id: resting.id, in: line) { evolved = true }
            if isStoredLineGraduating(id: resting.id, in: line),
               let name = graduateStoredLine(id: resting.id, in: line) { graduated.append(l.boxGraduatedLine(name)) }
        }
        if evolved || !graduated.isEmpty { save() }
        guard !graduated.isEmpty else { return }
        notifyCompanionEvent(l.notifGraduateTitle, graduated.joined(separator: "\n"))
    }

    /// The step a resting line takes now: the one the raised line would choose, through a path that asks nothing of
    /// the player. Nil while it waits.
    private func storedLineStep(_ stored: StoredLine, in line: EvoLine) -> (node: EvoNode, next: EvoNode, replans: Bool)? {
        let mon = stored.mon
        let threshold = stageThreshold(for: mon)
        guard line.baseID == mon.baseID, mon.usedAtStage >= threshold, mon.dittoDisguise == nil || mon.dittoRevealed,
              !holdsEverstone(mon.profile?.instanceID), let node = growthNode(of: mon, in: line) else { return nil }
        let options = growthOptions(of: node, gender: mon.profile?.gender, form: mon.form)
        guard !options.isEmpty else { return nil }
        let step = lineStep(of: mon, at: node, among: options)
        guard EvolutionRules.pathOpenByItself(into: step.next.speciesID, in: storedLineContext(stored)) != nil else {
            return nil
        }
        return (node, step.next, step.replans)
    }

    /// A stored line at its graduation point, as the raised line would graduate: no growth option left and its stage
    /// XP full. An Everstone doesn't stop it there.
    private func isStoredLineGraduating(id: String, in line: EvoLine) -> Bool {
        guard let mon = state.storedLines[id]?.mon, line.baseID == mon.baseID, !isTradeLocked(id),
              mon.dittoDisguise == nil || mon.dittoRevealed, mon.usedAtStage >= stageThreshold(for: mon),
              let node = growthNode(of: mon, in: line) else { return false }
        return growthOptions(of: node, gender: mon.profile?.gender, form: mon.form).isEmpty
    }

    /// Moves a stored line to the graduates under the same id: it keeps its party slot and held items.
    /// Returns its name for the notice. The caller saves.
    private func graduateStoredLine(id: String, in line: EvoLine) -> String? {
        guard let stored = state.storedLines.removeValue(forKey: id) else { return nil }
        state.dex.removeAll { $0.id == id && $0.isReleased }
        var record = graduateRecord(of: stored.mon, in: line)
        record.id = id
        state.dex.append(record)
        return formDisplayName(line.localizedName(record.finalID, state.language), speciesID: record.finalID,
                               form: record.form)
    }

    /// Takes every step a resting line can take by itself. The caller graduates a stored one once it can't go
    /// further; a parked one graduates when it is raised again. The caller saves.
    @discardableResult
    func evolveRestingLineIfReady(id: String, in line: EvoLine, requestedSteps: Int = 0) -> Bool {
        var requestedSteps = requestedSteps
        var evolved = false
        defer { if evolved, let mon = restingLine(id)?.mon { setRestingMon(reconciledProfileGrowth(mon), id: id) } }
        for _ in 0..<5 {
            guard let stored = restingLine(id), let step = storedLineStep(stored, in: line),
                  takesStep(&requestedSteps) else { break }
            var mon = stored.mon
            if step.replans {
                mon.plannedPathIDs = replannedPath(from: step.node, to: step.next, base: mon)
                mon.totalForms = mon.plannedPathIDs.count
            }
            spendHeldEvolutionItem(of: id, into: step.next.speciesID, form: mon.form)
            completeStoredEvolution(id: id, mon, to: step.next, in: line, spentAtStore: stored.spentAtStore)
            evolved = true
        }
        return evolved
    }

    /// Like `completeEvolution` without the Home celebration; the released Pokédex record follows the new species.
    private func completeStoredEvolution(id: String, _ a: MonState, to next: EvoNode, in line: EvoLine, spentAtStore: Int) {
        var mon = a
        mon.pathIDs = Array(a.pathIDs.prefix(a.stageIndex + 1)) + [next.speciesID]
        mon.stageIndex += 1
        mon.usedAtStage = a.usedAtStage - stageThreshold(for: a)
        mon.evolution = a.evolution.nextForm(spentBaseline: spentAtStore)
        mon.form = EvolutionRules.rule(for: next.speciesID)?.form(through: [], in: evolutionContext(for: a)) ?? a.form
        if let details = pokemonDetailsByID[next.speciesID] {
            mon.profile?.enrich(with: details)
        } else if detailProvider != nil {
            Task { await self.loadPokemonDetails(speciesID: next.speciesID) }
        }
        setRestingMon(mon, id: id)
        if let index = state.dex.firstIndex(where: { $0.id == id && $0.isReleased }) {
            state.dex[index].chainOrder = Array(mon.pathIDs.prefix(mon.stageIndex + 1))
            state.dex[index].finalID = next.speciesID
            state.dex[index].form = mon.form
            Self.mergeNames(of: line, into: &state.dex[index])
        }
        if let companion = EvolutionRules.companions[next.speciesID] {
            registerCompanion(companion, evolvedFrom: a, in: line)
        }
        let oldName = formDisplayName(line.localizedName(a.currentID, state.language), speciesID: a.currentID, form: a.form)
        let newName = formDisplayName(line.localizedName(next.speciesID, state.language), speciesID: next.speciesID,
                                      form: mon.form)
        notifyCompanionEvent(l.notifEvolveTitle, l.notifEvolveBody(from: oldName, to: newName))
    }

    /// Spending while it waits in the Box does not count toward its gate (`resumeStoredLine`).
    func storedLineContext(_ stored: StoredLine) -> EvolutionContext {
        var context = evolutionContext(for: stored.mon)
        context.spentTokens = stored.spentAtStore
        return context
    }

    /// The step a stored line waits on in the Box and what it still lacks, for its Box page. Without a loaded line
    /// (it is not in the party) the step is its planned one.
    func storedLineGate(id: String) -> (rule: EvolutionRule, context: EvolutionContext)? {
        guard let stored = state.storedLines[id] else { return nil }
        guard state.isInParty(id), let line = partyLines[stored.mon.baseID],
              let node = growthNode(of: stored.mon, in: line) else {
            guard let rule = plannedStoredStep(stored.mon), !rule.paths.isEmpty else { return nil }
            return (rule, storedLineContext(stored))
        }
        let mon = stored.mon
        let options = growthOptions(of: node, gender: mon.profile?.gender, form: mon.form)
        let traits = evolutionTraits(of: mon)
        let nextIndex = mon.stageIndex + 1
        let planned = mon.plannedPathIDs.indices.contains(nextIndex)
            ? options.first { $0.speciesID == mon.plannedPathIDs[nextIndex] } : nil
        guard let target = planned ?? EvolutionRules.plannable(options, traits: traits).first else { return nil }
        let timed = EvoNode.resolvingTimeOfDay(target, among: options, at: DayPeriod.at(clock()))
        let next = EvolutionRules.resolvingSelector(timed, among: options, traits: traits)
        guard let rule = EvolutionRules.rule(for: next.speciesID), !rule.paths.isEmpty else { return nil }
        return (rule, storedLineContext(stored))
    }

    static func mergeNames(of line: EvoLine, into entry: inout DexEntry) {
        var names = entry.names ?? [:]
        for id in entry.chainOrder {
            if let incoming = line.names[id], !incoming.isEmpty {
                names[id] = (names[id] ?? [:]).merging(incoming) { _, new in new }
            }
        }
        entry.names = names.isEmpty ? nil : names
        entry.namesVersion = entry.chainOrder.allSatisfy { line.names[$0]?.isEmpty == false }
            ? DexEntry.currentNamesVersion : nil
    }

    /// The same individual (id, profile, shininess, held item) becomes the next species; the old one stays in
    /// its chain, so the Pokédex still counts it.
    func evolveGraduate(at index: Int, to speciesID: Int, through path: [EvolutionRequirement], in line: EvoLine,
                        context: EvolutionContext, celebrate: Bool) {
        let progress = context.progress
        var entry = state.dex[index]
        let fromID = entry.finalID
        let fromForm = entry.form
        if !entry.chainOrder.contains(speciesID) { entry.chainOrder.append(speciesID) }
        entry.finalID = speciesID
        if let form = EvolutionRules.rule(for: speciesID)?.form(through: path, in: context) { entry.form = form }
        Self.mergeNames(of: line, into: &entry)
        if let details = pokemonDetailsByID[speciesID] {
            entry.profile?.enrich(with: details)
        } else if detailProvider != nil {
            Task { await self.loadPokemonDetails(speciesID: speciesID) }
        }
        state.dex[index] = entry
        state.collectedFinals.insert("\(entry.baseID):\(speciesID)")
        state.graduateEvolution[entry.id] = progress.nextForm(spentBaseline: state.spentTokens)
        state.reconcileRepresentativeSelection()
        let oldName = formDisplayName(line.localizedName(fromID, state.language), speciesID: fromID, form: fromForm)
        let newName = formDisplayName(line.localizedName(speciesID, state.language), speciesID: speciesID, form: entry.form)
        if celebrate {
            justEvolvedTo = newName
            fireCelebration(.evolve)
            eventUntil = clock().addingTimeInterval(4)
        }
        notifyCompanionEvent(l.notifEvolveTitle, l.notifEvolveBody(from: oldName, to: newName))
    }

    /// The progress record the raised Pokémon's next step reads: the line's, or the evolving graduate's.
    var raisedEvolutionProgress: EvolutionProgress? {
        if hasActive { return state.active!.evolution }
        if let id = raisedGraduate?.id, let saved = state.graduateEvolution[id] { return saved }
        guard evolvingGraduate != nil else { return nil }
        return EvolutionProgress(spentBaseline: state.spentTokens)
    }

    func setRaisedEvolutionProgress(_ progress: EvolutionProgress) {
        if hasActive {
            state.active!.evolution = progress
        } else if let id = raisedGraduate?.id, state.graduateEvolution[id] != nil || evolvingGraduate != nil {
            state.graduateEvolution[id] = progress
        }
    }

    /// A gate may be waiting for what just happened (a pet, a friend, a gesture): run the stage check again.
    func reevaluateEvolution() {
        if raisedGraduate != nil {
            evolveRaisedGraduateIfReady()
            save()
            return
        }
        guard let a = state.active, !isLineParked, currentLine != nil, a.usedAtStage >= stageThreshold(for: a) else {
            save()
            return
        }
        applyUsage(0)
    }

    func recordPet() {
        guard var progress = raisedEvolutionProgress else { return }
        progress.pets += 1
        setRaisedEvolutionProgress(progress)
        reevaluateEvolution()
    }

    func recordFlip() {
        guard var progress = raisedEvolutionProgress, !progress.flipped else { return }
        progress.flipped = true
        setRaisedEvolutionProgress(progress)
        reevaluateEvolution()
    }

    func recordSpin() {
        guard var progress = raisedEvolutionProgress, !progress.spun else { return }
        progress.spun = true
        setRaisedEvolutionProgress(progress)
        reevaluateEvolution()
    }

    func recordGesture(_ gesture: EvolutionGesture) {
        if gesture == .flip { recordFlip() } else { recordSpin() }
    }

    func recordTokenRain() {
        guard var progress = raisedEvolutionProgress, !progress.rained else { return }
        progress.rained = true
        setRaisedEvolutionProgress(progress)
        reevaluateEvolution()
    }

    /// The towers the raised Pokémon may pick now: its waiting step asks for one and none is picked yet.
    var towerChoices: [String] {
        guard let gate = pendingEvolutionGate(), gate.context.progress.tower == nil,
              gate.rule.paths.contains(where: { $0.contains(.towerChosen) }) else { return [] }
        return gate.rule.towerForms.keys.sorted()
    }

    func chooseTower(_ tower: String) {
        guard var progress = raisedEvolutionProgress, progress.tower == nil else { return }
        progress.tower = tower
        setRaisedEvolutionProgress(progress)
        reevaluateEvolution()
    }

    func recordBattle(key: String, result: EvolutionRequirement.Tally) {
        guard var progress = raisedEvolutionProgress else { return }
        progress.record(battle: key, result: result)
        setRaisedEvolutionProgress(progress)
        reevaluateEvolution()
    }

    /// Reads the bot's recent-battle list. Only battles after the cursor count; the first read just sets it.
    func syncBattles(_ battles: [BattleInfo.RecentBattle]) {
        guard var progress = raisedEvolutionProgress else { return }
        guard let cursor = progress.battleCursor else {
            progress.battleCursor = clock()
            setRaisedEvolutionProgress(progress)
            save()
            return
        }
        var newest = cursor
        for battle in battles.sorted(by: { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }) {
            guard let date = battle.date, date > cursor else { continue }
            newest = max(newest, date)
            let key = "\(battle.at ?? "")|\(battle.opponentName ?? "")|\(battle.result)"
            let result: EvolutionRequirement.Tally = battle.isWin ? .won : (battle.result == "loss" ? .lost : .played)
            progress.record(battle: key, result: result)
        }
        progress.battleCursor = newest
        setRaisedEvolutionProgress(progress)
        reevaluateEvolution()
    }

    enum EvolutionGesture: Equatable { case flip, spin }

    /// Gestures the waiting step still asks for; the Home sprite offers them in its context menu.
    var evolutionGestures: [EvolutionGesture] {
        guard let pending = pendingEvolutionGate(), let progress = raisedEvolutionProgress else { return [] }
        let requirements = pending.rule.paths.flatMap { $0 }
        var gestures: [EvolutionGesture] = []
        if requirements.contains(.flipped), !progress.flipped { gestures.append(.flip) }
        if requirements.contains(.spun), !progress.spun { gestures.append(.spin) }
        return gestures
    }

    /// Where a line waiting in the Box stands in its line. A gated line leaves out the trade steps it hasn't taken,
    /// as the raised line does (`loadCurrentLine`).
    func growthNode(of mon: MonState, in line: EvoLine) -> EvoNode? {
        let tree = mon.tradeGated == true ? line.tree.prunedTradeOnly(keeping: Set(mon.reachedIDs)) : line.tree
        return tree.node(withID: mon.currentID)
    }

    /// Children growth reaches by itself. Item-only forms (an apple, an armor) are reached by using the item.
    func growthOptions(of node: EvoNode, gender: PokemonGender?, form: PokemonForm?) -> [EvoNode] {
        EvolutionRules.growthChildren(node.children(for: gender), from: node.speciesID, form: form)
    }

    func evolutionTraits(of mon: MonState) -> EvolutionTraits? {
        mon.profile.map { EvolutionTraits(seed: $0.seed, ivs: $0.ivs, nature: mon.nature) }
    }

    func pickPlannedChild(_ node: EvoNode, baseID: Int, gender: PokemonGender?, form: PokemonForm?,
                                  traits: EvolutionTraits?) -> EvoNode {
        let options = EvolutionRules.plannable(growthOptions(of: node, gender: gender, form: form), traits: traits)
        let fresh = options.filter { ch in
            ch.finalIDs(for: gender).contains { !state.collectedFinals.contains("\(baseID):\($0)") }
        }
        let pool = fresh.isEmpty ? options : fresh
        return pool[Int(rng.next() % UInt64(pool.count))]
    }

    func makeEvolutionPlan(from root: EvoNode, baseID: Int, gender: PokemonGender?, form: PokemonForm?,
                                   traits: EvolutionTraits? = nil) -> [Int] {
        var plan = [root.speciesID]
        var node = root
        while !growthOptions(of: node, gender: gender, form: form).isEmpty {
            let next = pickPlannedChild(node, baseID: baseID, gender: gender, form: form, traits: traits)
            plan.append(next.speciesID)
            node = next
        }
        return plan
    }

    static func repairedPlan(realizedPath: [Int], stageIndex: Int, fallbackRoute: [Int]) -> [Int] {
        guard !realizedPath.isEmpty else { return fallbackRoute }
        let currentIndex = min(stageIndex, realizedPath.count - 1)
        let prefix = Array(realizedPath.prefix(currentIndex + 1))
        guard fallbackRoute.first == prefix.last else { return prefix }
        return prefix + fallbackRoute.dropFirst()
    }

    /// 루트부터 실제로 이어지는 가장 긴 ID 경로와 마지막 유효 노드. 첫 ID가 루트와 다르면 루트로 복구한다.
    private func longestValidPath(_ ids: [Int], from root: EvoNode, gender: PokemonGender?,
                                  admitting form: PokemonForm?? = nil) -> (path: [Int], lastNode: EvoNode) {
        var path = [root.speciesID]
        var node = root
        guard ids.first == root.speciesID else { return (path, node) }
        for id in ids.dropFirst() {
            var children = node.children(for: gender)
            if let form { children = EvolutionRules.admitted(children, from: node.speciesID, form: form) }
            guard let child = children.first(where: { $0.speciesID == id }) else { break }
            path.append(id)
            node = child
        }
        return (path, node)
    }

    /// 저장된 실제 경로와 계획을 현재 에셋 트리에 맞춘다. 완전한 계획만 재사용해 재시작 시 RNG를 소비하지 않는다.
    func normalizedEvolutionState(_ saved: MonState, from root: EvoNode) -> MonState {
        var normalized = saved
        let gender = saved.profile?.gender
        // Evolutions already taken stay, whatever the gender rules say now.
        let realized = longestValidPath(saved.pathIDs, from: root, gender: nil)
        let candidate = longestValidPath(saved.plannedPathIDs, from: root, gender: gender, admitting: .some(saved.form))
        let ahead = candidate.path.dropFirst(max(0, realized.path.count - 1))
        let aheadNeedsMoreThanGrowth = zip(ahead, ahead.dropFirst()).contains {
            !EvolutionRules.grows(into: $1, from: $0, form: saved.form)
        }
        let canReusePlan = candidate.path == saved.plannedPathIDs
            && candidate.path.starts(with: realized.path)
            && growthOptions(of: candidate.lastNode, gender: gender, form: saved.form).isEmpty
            && !aheadNeedsMoreThanGrowth
        let plan: [Int]
        if canReusePlan {
            plan = candidate.path
        } else {
            let suffix = makeEvolutionPlan(from: realized.lastNode, baseID: saved.baseID, gender: gender,
                                           form: saved.form, traits: evolutionTraits(of: saved))
            plan = realized.path + suffix.dropFirst()
        }
        normalized.pathIDs = realized.path
        normalized.plannedPathIDs = plan
        normalized.stageIndex = realized.path.count - 1
        normalized.totalForms = plan.count
        return normalized
    }

    /// Returns the new dex entry's id.
    @discardableResult
    func graduate() -> String? {
        guard let a = state.active else { return nil }
        let record = graduateRecord(of: a, in: currentLine)
        let finalID = record.finalID
        let entryID = record.id
        state.dex.append(record)
        AppLog.write("graduate: base=\(record.baseID) final=\(finalID) rarity=\(record.rarity) shiny=\(record.isShiny)")
        let name = formDisplayName(currentLine?.localizedName(finalID, state.language) ?? "",
                                   speciesID: finalID, form: a.form)
        justGraduated = name
        if hatchCarry != nil {
            hatchCarry?.graduated = true
        } else {
            notifyCompanionEvent(l.notifGraduateTitle, l.notifGraduateBody(name))
        }
        eventUntil = clock().addingTimeInterval(6)
        state.active = nil
        state.seatMain(replacedLeaves: true)
        cheerSeq += 1
        state.reconcileRepresentativeSelection()   // 졸업 체인이 dex 로 옮겨져 선택은 정상적으로 유지된다
        activeGeneration += 1
        currentLine = nil
        state.eggUsage = 0   // 새 알은 처음부터 인큐베이션
        state.resetEggPrayers()
        isHatchRetryDelayed = false
        // eggTier 는 손대지 않는다 — 여기 도달했다는 건 활성 포켓몬이 있었다는 뜻이라 보증은 이미 nil 이다
        // (부화가 소비, 디스크/불러오기는 sanitized 가 정규화). 소비 지점은 hatchCore 한 곳으로 유지한다.
        // "알을 받는 순간" 즉시 프리패칭 시작 — 다음 부화의 종·라인·스프라이트 예열.
        Task { await self.ensureEggPrefetch() }
        return entryID
    }

    /// The graduate `a` becomes, wherever it graduates. Records its final in `collectedFinals`; the caller adds it.
    private func graduateRecord(of mon: MonState, in line: EvoLine?) -> DexEntry {
        var a = mon
        a.profile?.advanceGrowth(to: PokemonBalance.graduationTotal(a.rarity), rarity: a.rarity)
        if let details = pokemonDetailsByID[a.currentID] { a.profile?.enrich(with: details) }
        state.collectedFinals.insert("\(a.baseID):\(a.currentID)")
        return DexEntry(id: a.profile?.instanceID ?? UUID().uuidString,
                        baseID: a.baseID, finalID: a.currentID,
                        chainOrder: a.pathIDs, rarity: a.rarity, caughtAt: clock(),
                        isShiny: a.isShiny, nature: a.nature,
                        profile: a.profile,
                        names: line.map { line in
                            Dictionary(uniqueKeysWithValues: a.pathIDs.compactMap { id in line.names[id].map { (id, $0) } })
                        }, form: a.form, prayers: a.prayers)
    }
}
