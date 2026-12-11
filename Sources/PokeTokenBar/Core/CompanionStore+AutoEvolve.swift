import Foundation

extension CompanionStore {
    /// Settings switch. Off, a step that would open by itself waits for the Evolve button and the XP keeps banking.
    var autoEvolve: Bool {
        get { state.autoEvolve }
        set {
            guard newValue != state.autoEvolve else { return }
            state.autoEvolve = newValue
            save()
        }
    }

    /// Lets one evolution through: always with the switch on, else only against steps the player asked for.
    func takesStep(_ requestedSteps: inout Int) -> Bool {
        if state.autoEvolve { return true }
        guard requestedSteps > 0 else { return false }
        requestedSteps -= 1
        return true
    }

    func isWaitingToEvolve(_ id: String) -> Bool { !state.autoEvolve && requestedStep(of: id) != nil }

    /// The raised Pokémon's id while the switch holds it at an open step.
    var raisedWaitingToEvolveID: String? {
        let id = raisedGraduate?.id ?? (isLineParked ? nil : state.active?.profile?.instanceID)
        return id.flatMap { isWaitingToEvolve($0) ? $0 : nil }
    }

    /// The Evolve button: one step, through the same path the automatic one takes. Saves.
    @discardableResult
    func evolveOnRequest(_ id: String) -> Bool {
        guard let step = requestedStep(of: id) else { return false }
        step()
        save()
        return true
    }

    /// The step the automatic path would take for `id` right now, ready to run as a request; nil when none is open.
    private func requestedStep(of id: String) -> (() -> Void)? {
        if let graduate = raisedGraduate, graduate.id == id {
            guard let evolving = evolvingGraduate, graduateStepIsOpen(evolving.entry, in: evolving.line, raised: true)
            else { return nil }
            return { _ = self.evolveGraduateIfReady(id: id, in: evolving.line, raised: true, requestedSteps: 1) }
        }
        if !isLineParked, let mon = state.active, mon.profile?.instanceID == id {
            return mainStepIsOpen(mon) ? { self.applyUsage(0, requestedSteps: 1) } : nil
        }
        guard partyGrowthIDs.contains(id) else { return nil }
        if let resting = restingLine(id) {
            guard let line = partyLines[resting.mon.baseID], restingStepIsOpen(resting, in: line) else { return nil }
            return { self.evolveRestingLineIfReady(id: id, in: line, requestedSteps: 1) }
        }
        guard let entry = state.dex.first(where: { $0.id == id && !$0.isReleased }), let line = partyLines[entry.baseID],
              graduateStepIsOpen(entry, in: line, raised: false) else { return nil }
        return { _ = self.evolveGraduateIfReady(id: id, in: line, raised: false, requestedSteps: 1) }
    }

    private func mainStepIsOpen(_ mon: MonState) -> Bool {
        guard let line = currentLine, mon.dittoDisguise == nil || mon.dittoRevealed,
              !holdsEverstone(mon.profile?.instanceID), mon.usedAtStage >= stageThreshold(for: mon),
              let node = line.tree.node(withID: mon.currentID) else { return false }
        let options = growthOptions(of: node, gender: mon.profile?.gender, form: mon.form)
        let context = evolutionContext(for: mon)
        return nextSteps(of: mon, among: options).contains {
            EvolutionRules.openPath(into: $0.speciesID, in: context) != nil
        }
    }

    private func restingStepIsOpen(_ stored: StoredLine, in line: EvoLine) -> Bool {
        let mon = stored.mon
        guard line.baseID == mon.baseID, mon.usedAtStage >= stageThreshold(for: mon),
              mon.dittoDisguise == nil || mon.dittoRevealed, !holdsEverstone(mon.profile?.instanceID),
              let node = growthNode(of: mon, in: line) else { return false }
        let options = growthOptions(of: node, gender: mon.profile?.gender, form: mon.form)
        let context = storedLineContext(stored)
        return nextSteps(of: mon, among: options).contains {
            EvolutionRules.pathOpenByItself(into: $0.speciesID, in: context) != nil
        }
    }

    private func graduateStepIsOpen(_ entry: DexEntry, in line: EvoLine, raised: Bool) -> Bool {
        guard line.baseID == entry.baseID, !holdsEverstone(entry.id), !isTradeLocked(entry.id) else { return false }
        let context = graduateContext(entry)
        return graduateOptions(entry, in: line).contains { option in
            (raised ? EvolutionRules.openPath(into: option.speciesID, in: context)
                    : EvolutionRules.pathOpenByItself(into: option.speciesID, in: context)) != nil
        }
    }

    /// `lineStep`'s target without its random draw: the planned child resolved for now, else every option.
    private func nextSteps(of mon: MonState, among options: [EvoNode]) -> [EvoNode] {
        let next = mon.stageIndex + 1
        guard mon.plannedPathIDs.indices.contains(next),
              let planned = options.first(where: { $0.speciesID == mon.plannedPathIDs[next] }) else { return options }
        let timed = EvoNode.resolvingTimeOfDay(planned, among: options, at: DayPeriod.at(clock()))
        return [EvolutionRules.resolvingSelector(timed, among: options, traits: evolutionTraits(of: mon))]
    }
}
