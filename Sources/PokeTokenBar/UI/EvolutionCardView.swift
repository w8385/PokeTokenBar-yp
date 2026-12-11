import SwiftUI

/// "In the games … / In this app …" for one special evolution step, with progress when the raised Pokémon is on it.
@MainActor
struct EvolutionCardView: View {
    let store: CompanionStore
    let card: CompanionStore.EvolutionCard
    /// Capture hook: open with the skip confirmation already showing.
    var confirmingSkip = false

    private var l: L { store.l }

    private func speciesLabel(_ id: Int) -> String {
        store.speciesIndex?.entry(id)?.names[store.language.rawValue] ?? "#\(id)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(card.isNextStep ? l.evolutionNextStep(speciesLabel(card.rule.species)) : l.evolutionBecomesThisForm)
                .font(.callout.weight(.semibold))
            section(l.evolutionInGames) {
                ForEach(Array(card.rule.original.enumerated()), id: \.offset) { _, original in
                    Text(l.evolutionOriginalText(original, speciesName: speciesLabel))
                }
            }
            section(l.evolutionInApp) {
                if let selector = card.rule.selector { Text(l.evolutionSelectorText(selector)) }
                ForEach(Array(card.rule.paths.enumerated()), id: \.offset) { index, path in
                    if index > 0 { Text(l.evolutionOr).foregroundStyle(.secondary) }
                    ForEach(Array(path.enumerated()), id: \.offset) { _, requirement in
                        requirementRow(requirement)
                    }
                }
                if let trade = card.rule.trade {
                    if !card.rule.paths.isEmpty { Text(l.evolutionOr).foregroundStyle(.secondary) }
                    tradeRows(trade)
                }
                if card.itemBeforeGraduation {
                    Text(l.evolutionItemBeforeGraduation).font(.caption).foregroundStyle(.secondary)
                }
            }
            if card.offersSkip {
                Divider()
                SkipEvolutionControl(store: store, confirming: confirmingSkip)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptbPanel()
        .accessibilityElement(children: .contain)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content().font(.callout).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func tradeRows(_ trade: EvolutionTrade) -> some View {
        Text(l.evolutionTradeText(trade, speciesName: speciesLabel))
        if case .holding(let kind) = trade, let id = card.individualID {
            let held = store.heldItem(of: id) == kind
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: held ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(held ? Color.green : Color.secondary)
                Text(l.evolutionItemName(kind))
                Spacer(minLength: 4)
                if store.isTradeLocked(id) {
                    Image(systemName: "lock.fill").foregroundStyle(.secondary)
                }
            }
            if store.isTradeLocked(id) {
                Text(l.tradeLockedItemText).font(.caption2).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !held, store.itemCount(kind) > 0 {
                equipHint
            }
        }
    }

    @ViewBuilder
    private func requirementRow(_ requirement: EvolutionRequirement) -> some View {
        let progress = card.context.map { requirement.progress(in: $0) }
        let met = progress.map { $0.have >= $0.need } ?? false
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if progress != nil {
                Image(systemName: met ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(met ? Color.green : Color.secondary)
            } else {
                Text("•").foregroundStyle(.secondary)
            }
            Text(l.evolutionRequirementText(requirement, speciesName: speciesLabel))
            if case .time = requirement { dayNightClock }
            if let progress, progress.need > 1 {
                Text("\(min(progress.have, progress.need))/\(progress.need)")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if progress != nil, !met { action(for: requirement) }
        }
        if progress != nil, !met, case .holds(let kind) = requirement, store.itemCount(kind) > 0 {
            equipHint
        }
    }

    /// "Day now · night in 7 min", re-read every 15 seconds while the card is on screen.
    private var dayNightClock: some View {
        TimelineView(.periodic(from: .now, by: 15)) { _ in
            let now = store.dayPeriodNow()
            HStack(spacing: 3) {
                Image(systemName: now.period == .day ? "sun.max.fill" : "moon.stars.fill")
                Text(l.dayNightStatus(now.period, minutesLeft: CompanionStore.minutes(now.secondsLeft)))
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }

    /// The card shows what is held; the slot that changes it is at the top of the same Box page.
    private var equipHint: some View {
        Text(l.heldItemEquipAtTop).font(.caption2).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func action(for requirement: EvolutionRequirement) -> some View {
        switch requirement {
        case .towerChosen:
            Button(l.evolutionTowerDarkness) { store.chooseTower("darkness") }
                .buttonStyle(.borderless).controlSize(.small)
            Button(l.evolutionTowerWaters) { store.chooseTower("waters") }
                .buttonStyle(.borderless).controlSize(.small)
        default:
            EmptyView()
        }
    }
}

/// Home's line under a Pokémon the switch holds at an open step.
@MainActor
struct ReadyToEvolveRow: View {
    let store: CompanionStore
    let id: String

    var body: some View {
        HStack(spacing: 6) {
            Text(store.l.readyToEvolve)
                .font(.caption2.weight(.semibold)).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(store.l.evolveAction) { store.evolveOnRequest(id) }
                .buttonStyle(.borderedProminent).controlSize(.mini).fixedSize()
        }
    }
}

/// The Box page's card for an individual the switch holds at an open step: Evolve, and for the raised Pokémon
/// Skip and graduate.
@MainActor
struct ReadyToEvolveCard: View {
    let store: CompanionStore
    let id: String

    private var l: L { store.l }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(l.readyToEvolve).font(.callout.weight(.semibold))
            Text(l.readyToEvolveHint).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button { store.evolveOnRequest(id) } label: {
                Label(l.evolveAction, systemImage: "sparkles")
            }
            .buttonStyle(.borderedProminent).controlSize(.small)
            .boxDetailMark(.evolve)
            if store.raisedWaitingToEvolveID == id, store.canSkipEvolution {
                Divider()
                SkipEvolutionControl(store: store)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptbPanel()
        .accessibilityElement(children: .contain)
    }
}

/// Graduates the raised Pokémon in its current form, after one inline confirmation.
@MainActor
struct SkipEvolutionControl: View {
    let store: CompanionStore
    @State private var confirming: Bool

    init(store: CompanionStore, confirming: Bool = false) {
        self.store = store
        _confirming = State(initialValue: confirming)
    }

    private var l: L { store.l }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if confirming {
                Text(l.skipEvolutionConfirm(store.displayName))
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Spacing.sm) {
                    Button(l.skipEvolutionConfirmAction) {
                        confirming = false
                        store.skipEvolutionAndGraduate()
                    }
                    .buttonStyle(.borderedProminent).controlSize(.small)
                    Button(l.cancel) { confirming = false }
                        .buttonStyle(.bordered).controlSize(.small)
                }
            } else {
                Button { confirming = true } label: {
                    Label(l.skipEvolutionAction, systemImage: "graduationcap")
                }
                .buttonStyle(.bordered).controlSize(.small)
                Text(l.skipEvolutionHint).font(.caption2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
