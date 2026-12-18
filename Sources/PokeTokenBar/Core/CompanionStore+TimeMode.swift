import Foundation

extension CompanionStore {
    // MARK: Time mode

    var growthMode: GrowthMode { state.growthMode }

    func setGrowthMode(_ mode: GrowthMode) {
        guard mode != state.growthMode else { return }
        state.growthMode = mode
        if mode == .token {
            state.tokenModeSince = clock()
            rebaseUsageOnNextUpdate = true
        }
        timeMeter.reanchor()
        timeActiveNow = false
        save()
    }

    /// The monitor reports sleep, screen sleep or lock: the next tick only re-anchors.
    func noteActivityBreak() {
        timeMeter.reanchor()
        timeActiveNow = false
        flushPendingSave()
    }

    /// Writes time-mode credit and click growth that are still only in memory.
    func flushPendingSave() {
        guard savePending else { return }
        save()
    }

    /// One tick of time mode. `uptime` is monotonic and excludes sleep; `idle` is seconds since the last input.
    /// Credits active seconds as virtual tokens to growth and the wallet alike, and writes the save at most every
    /// `timeSaveInterval`. Returns the growth tokens credited.
    @discardableResult
    func creditActiveTime(uptime: TimeInterval, idle: TimeInterval, present: Bool) -> Int {
        if tokenModeSinceUnsaved {
            tokenModeSinceUnsaved = false
            save()
        }
        guard state.growthMode == .time else {
            timeMeter.reanchor()
            return 0
        }
        let seconds = timeMeter.step(uptime: uptime, idle: idle, present: present)
        timeActiveNow = present && idle <= PokemonBalance.timeIdleLimit
        let tokens = PokemonBalance.timeTokens(forActiveSeconds: seconds)
        guard tokens > 0 else {
            refreshTimeDisplayState()
            return 0
        }
        state.timeCredit += tokens
        state.installBaselineSet = true
        let milestone = growthMilestone
        deferSaves = true
        creditUsage(tokens)
        deferSaves = false
        let saveDue = lastTimeSaveUptime.map { uptime - $0 >= PokemonBalance.timeSaveInterval } ?? true
        if saveDue || growthMilestone != milestone {
            lastTimeSaveUptime = uptime
            save()
        } else {
            savePending = true
        }
        if state.active == nil, state.raisedEntry == nil, !isHatching {
            if state.eggUsage >= eggHatchThreshold {
                Task { await hatchIfNeeded() }
            } else if saveDue {
                Task { await ensureEggPrefetch() }
            }
        }
        refreshTimeDisplayState()
        return tokens
    }

    /// Changes here are written at once, not at the next throttled time-mode or click save.
    var growthMilestone: [String] {
        [state.active.map { "\($0.currentID)/\($0.stageIndex)" } ?? "egg", "\(state.dex.count)",
         state.raisedEntryID ?? "", "\(state.raisedEntry?.finalID ?? 0)"]
            + state.storedLines.map { "\($0.key):\($0.value.mon.currentID)" }.sorted()
            + state.dex.filter { state.isInParty($0.id) }.map { "\($0.id):\($0.finalID)" }.sorted()
    }

    @discardableResult
    func expireEventWindow() -> Bool {
        guard let until = eventUntil, clock() > until else { return false }
        justGraduated = nil; justEvolvedTo = nil; eventUntil = nil
        return true
    }

    private func refreshTimeDisplayState() {
        guard state.active != nil else { return }
        let next: CompanionStateKind = timeActiveNow ? .working : .sleep
        if expireEventWindow(), displayState == .levelUp { displayState = next }
        switch displayState {
        case .egg, .idle, .sulk: displayState = next
        case .working, .sleep: if displayState != next { displayState = next }
        default: break
        }
    }

    /// Token mode with no real usage for `idleTokenHintAfter`: offer time mode once.
    var showsIdleTokenHint: Bool {
        guard state.growthMode == .token, !state.idleHintDismissed else { return false }
        let since = [state.lastUsageAt, state.tokenModeSince].compactMap { $0 }.max() ?? clock()
        return clock().timeIntervalSince(since) >= PokemonBalance.idleTokenHintAfter
    }

    func dismissIdleTokenHint() {
        state.idleHintDismissed = true
        save()
    }

    /// A gate that waits on the clock (day/night) opens without any new usage. Called from every usage update and
    /// from the app's 30-second tick; at most one check per 20 seconds.
    func checkEvolutionGate() {
        checkStuckMoveOn()
        if hasPartyGrowthWork, clock() >= nextPartyCheck {
            nextPartyCheck = clock().addingTimeInterval(20)
            Task { await checkPartyEvolution() }
        }
        if raisedGraduate != nil {
            guard clock() >= nextEvolutionGateCheck else { return }
            nextEvolutionGateCheck = clock().addingTimeInterval(20)
            Task { await checkRaisedGraduateEvolution() }
            return
        }
        guard let a = state.active, !isLineParked, currentLine != nil, a.dittoDisguise == nil || a.dittoRevealed,
              a.usedAtStage >= stageThreshold(for: a), clock() >= nextEvolutionGateCheck else { return }
        nextEvolutionGateCheck = clock().addingTimeInterval(20)
        applyUsage(0)
    }

    /// The period now and the seconds left in it, on the app's clock.
    func dayPeriodNow() -> (period: DayPeriod, secondsLeft: TimeInterval, degrees: Double) {
        let now = clock()
        return (DayPeriod.at(now), DayPeriod.secondsUntilSwitch(from: now), DayPeriod.cycleDegrees(from: now))
    }

    /// The main takes `delta` as the raised graduate, else the line in `active`, else the egg. Every other party
    /// Pokémon takes the same `delta` (`partyGrowthIDs`); a waiting egg takes none.
    func creditUsage(_ delta: Int) {
        let partners = partyGrowthIDs
        if state.raisedEntry != nil {
            creditRaisedGraduate(delta)
        } else if state.active != nil {
            applyUsage(delta)
        } else {
            state.eggUsage += delta
        }
        creditPartyMembers(partners, delta)
    }

    /// A graduate grows by level only, on the same curve as the line.
    func growGraduate(at index: Int, by delta: Int) {
        guard var profile = state.dex[index].profile else { return }
        profile.applyGrowth(delta, rarity: state.dex[index].rarity)
        if let details = pokemonDetailsByID[state.dex[index].finalID] { profile.enrich(with: details) }
        state.dex[index].profile = profile
    }

    func creditRaisedGraduate(_ delta: Int) {
        guard delta > 0, let index = state.dex.firstIndex(where: { $0.id == state.raisedEntryID }),
              state.dex[index].profile != nil else { return }
        growGraduate(at: index, by: delta)
        if var progress = raisedEvolutionProgress {
            progress.graduateXP += delta
            setRaisedEvolutionProgress(progress)
            evolveRaisedGraduateIfReady()
        }
    }

    /// 토큰 증분을 현재 포켓몬에 적용 — 임계 도달 시 진화/졸업.
    /// 라인 미로딩(재시작 직후·오프라인)이어도 사용량은 항상 적립한다 — 여기서 드롭하면
    /// 프로바이더별 ledger 는 이미 전진해 델타가 영구 유실된다. 진화 판정만 라인 로드 후로 미룬다.
    func applyUsage(_ delta: Int, requestedSteps: Int = 0) {
        guard state.active != nil, !isLineParked else { return }
        var requestedSteps = requestedSteps
        state.active!.usedAtStage += delta
        reconcileActiveProfileGrowth()
        guard let line = currentLine else { save(); return }
        var guardCount = 0
        growth: while state.active != nil, guardCount < 50 {
            guardCount += 1
            let a = state.active!
            let thr = stageThreshold(for: a)
            guard a.usedAtStage >= thr else { break }
            guard let node = line.tree.node(withID: a.currentID) else { break }
            switch growthBoundary(of: a, at: node, threshold: thr, resolve: lineStep(of:at:among:)) {
            case .disguised:
                if !isRevealingDitto { Task { await revealDitto() } }
                break growth
            case .graduates:
                graduate()
                break growth
            case .everstone:
                break growth
            case let .closed(next, context):
                notifyEvolutionStuckIfNeeded(of: a, into: next, in: line, context: context)
                break growth
            case let .opens(next, replans, openPath):
                guard takesStep(&requestedSteps) else { break growth }
                if replans {
                    replanEvolution(from: node, to: next, base: a)
                    AppLog.write("evolve: replanned path for base \(a.baseID)")
                }
                spendEvolutionRequirements(of: openPath, into: next.speciesID, instanceID: a.profile?.instanceID,
                                           form: a.form)
                completeEvolution(of: a, to: next, through: openPath, in: line,
                                  usedAtStage: a.usedAtStage - thr)   // 초과분 이월
            }
        }
        reconcileActiveProfileGrowth()
        save()
    }

    /// What the raised line does at a full stage. `applyUsage` acts on it and the Rare Candy plan reads it.
    enum GrowthBoundary {
        /// A Ditto in disguise shows itself first, so it never graduates as the species it imitates.
        case disguised
        case graduates
        case everstone
        /// The XP keeps adding up and carries over once the gate opens.
        case closed(next: EvoNode, context: EvolutionContext)
        case opens(next: EvoNode, replans: Bool, path: [EvolutionRequirement])
    }

    func growthBoundary(of a: MonState, at node: EvoNode, threshold: Int,
                        resolve: (MonState, EvoNode, [EvoNode]) -> (next: EvoNode, replans: Bool)) -> GrowthBoundary {
        if a.dittoDisguise != nil, !a.dittoRevealed { return .disguised }
        let options = growthOptions(of: node, gender: a.profile?.gender, form: a.form)
        if options.isEmpty { return .graduates }
        if holdsEverstone(a.profile?.instanceID) { return .everstone }
        let step = resolve(a, node, options)
        let context = evolutionContext(for: a, thresholdOverride: threshold)
        guard let path = EvolutionRules.openPath(into: step.next.speciesID, in: context) else {
            return .closed(next: step.next, context: context)
        }
        return .opens(next: step.next, replans: step.replans, path: path)
    }

    /// Tells the player once per blocking reason that the form is ready but a condition is unmet. Time is one
    /// reason however many times the period flips, so a day/night wait is not announced every ten minutes.
    private func notifyEvolutionStuckIfNeeded(of a: MonState, into next: EvoNode, in line: EvoLine, context: EvolutionContext) {
        guard let rule = EvolutionRules.rule(for: next.speciesID) else { return }
        let block = rule.block(in: context)
        let blocking: [EvolutionRequirement]
        switch block {
        case .open: return
        case .clock: blocking = []
        case .dusk: blocking = rule.unmetRequirements(in: context)
        case .conditions(let conditions): blocking = conditions
        }
        let key = ([String(next.speciesID)] + blocking.map { String(describing: $0) }).joined(separator: "|")
        guard a.evolution.stuckNotified != key else { return }
        state.active!.evolution.stuckNotified = key
        let name = formDisplayName(line.localizedName(a.currentID, state.language),
                                   speciesID: a.currentID, form: a.form)
        if case .clock(let period) = block {
            let what = l.notifEvolveStuckWaitsFor(period, minutes: Self.minutes(DayPeriod.secondsUntilSwitch(from: clock())))
            notifyCompanionEvent(l.notifEvolveStuckTitle, l.notifEvolveStuckBody(name, what))
            return
        }
        let what = blocking.map {
            l.evolutionRequirementText($0, speciesName: { speciesIndex?.entry($0)?.names[language.rawValue] ?? "#\($0)" })
        }.joined(separator: " + ")
        notifyCompanionEvent(l.notifEvolveStuckTitle, block == .dusk ? l.notifEvolveStuckBody(name, what)
                                                                     : l.notifEvolveStuckSkippableBody(name, what))
    }

    static func minutes(_ seconds: TimeInterval) -> Int { max(1, Int((seconds / 60).rounded(.up))) }

    /// The form a line moves into next: its planned child (else a fresh pick), resolved for the clock and its traits.
    /// `replans` when that is not the plan. The raised line and a stored holder both choose here.
    func lineStep(of a: MonState, at node: EvoNode, among options: [EvoNode]) -> (next: EvoNode, replans: Bool) {
        let planned = plannedChild(of: a, among: options)
        let picked = planned ?? pickPlannedChild(node, baseID: a.baseID, gender: a.profile?.gender, form: a.form,
                                                 traits: evolutionTraits(of: a))
        let next = resolvedStep(of: a, from: picked, among: options)
        return (next, planned == nil || next.speciesID != picked.speciesID)
    }

    /// The step a preview shows: `lineStep`'s, except an unplanned stage shows the first child a plan may pick
    /// instead of rolling one.
    func previewStep(of a: MonState, among options: [EvoNode]) -> EvoNode? {
        guard let picked = plannedChild(of: a, among: options)
                ?? EvolutionRules.plannable(options, traits: evolutionTraits(of: a)).first else { return nil }
        return resolvedStep(of: a, from: picked, among: options)
    }

    private func plannedChild(of a: MonState, among options: [EvoNode]) -> EvoNode? {
        let nextIndex = a.stageIndex + 1
        guard a.plannedPathIDs.indices.contains(nextIndex) else { return nil }
        return options.first { $0.speciesID == a.plannedPathIDs[nextIndex] }
    }

    private func resolvedStep(of a: MonState, from picked: EvoNode, among options: [EvoNode]) -> EvoNode {
        let timed = EvoNode.resolvingTimeOfDay(picked, among: options, at: DayPeriod.at(clock()))
        return EvolutionRules.resolvingSelector(timed, among: options, traits: evolutionTraits(of: a))
    }

    func replanEvolution(from node: EvoNode, to next: EvoNode, base a: MonState) {
        let plan = replannedPath(from: node, to: next, base: a)
        state.active!.plannedPathIDs = plan
        state.active!.totalForms = plan.count
    }

    /// 실제로 간 갈래가 계획과 다르면 계획을 그 갈래 아래로 다시 세운다.
    func replannedPath(from node: EvoNode, to next: EvoNode, base a: MonState) -> [Int] {
        let fallbackRoute = [node.speciesID]
            + makeEvolutionPlan(from: next, baseID: a.baseID, gender: a.profile?.gender, form: a.form,
                                traits: evolutionTraits(of: a))
        return Self.repairedPlan(realizedPath: a.pathIDs, stageIndex: a.stageIndex, fallbackRoute: fallbackRoute)
    }

    /// The form `a` takes stepping into `speciesID` through `path`: the one the step picks, else its own.
    func evolvedForm(of a: MonState, into speciesID: Int, through path: [EvolutionRequirement]) -> PokemonForm? {
        EvolutionRules.rule(for: speciesID)?.form(through: path, in: evolutionContext(for: a)) ?? a.form
    }

    /// The form the home line draws for the raised Pokémon's next step when the step changes it: the path open now,
    /// else the first way its form may take, so a chosen tower or a nature already shows. Nil when it keeps its own.
    func nextStepForm(of a: MonState, into speciesID: Int) -> PokemonForm? {
        guard let rule = EvolutionRules.rule(for: speciesID) else { return nil }
        let path = rule.openPath(in: evolutionContext(for: a)) ?? rule.shown(to: a.form).paths.first ?? []
        let form = PokemonForm.resolved(speciesID: speciesID, form: evolvedForm(of: a, into: speciesID, through: path))
        return form == PokemonForm.resolved(speciesID: speciesID, form: a.form) ? nil : form
    }

    /// 다음 형태로 넘어가는 공통 처리 — 경로·단계·프로필·연출·알림. 저장은 호출부가 한다.
    func completeEvolution(of a: MonState, to next: EvoNode, through path: [EvolutionRequirement], in line: EvoLine,
                           usedAtStage: Int) {
        let form = evolvedForm(of: a, into: next.speciesID, through: path)
        state.active!.pathIDs = Array(a.pathIDs.prefix(a.stageIndex + 1)) + [next.speciesID]
        state.active!.stageIndex += 1
        state.active!.usedAtStage = usedAtStage
        state.active!.form = form
        state.active!.evolution = a.evolution.nextForm(spentBaseline: state.spentTokens)
        if let details = pokemonDetailsByID[next.speciesID] {
            state.active!.profile?.enrich(with: details)
        } else if detailProvider != nil {
            Task { await self.loadPokemonDetails(speciesID: next.speciesID) }
        }
        let oldName = formDisplayName(line.localizedName(a.currentID, state.language),
                                      speciesID: a.currentID, form: a.form)
        let newName = formDisplayName(line.localizedName(next.speciesID, state.language),
                                      speciesID: next.speciesID, form: form)
        if let companion = EvolutionRules.companions[next.speciesID] {
            registerCompanion(companion, evolvedFrom: a, in: line)
        }
        justEvolvedTo = newName
        fireCelebration(.evolve)
        // 짧은 levelUp 창 — 진화 순간 "…(으)로 진화했어요" 문구 노출(hatch/graduate 와 동일 패턴).
        // 이게 없으면 computeState 가 .levelUp 을 안 내 statusEvolved 가 도달 불가(dead code)였다.
        eventUntil = clock().addingTimeInterval(4)
        if hatchCarry != nil {
            hatchCarry?.steps.append(HatchCarry.Step(id: next.speciesID, name: newName, form: form))
        } else {
            notifyCompanionEvent(l.notifEvolveTitle, l.notifEvolveBody(from: oldName, to: newName))
        }
    }
}
