import SwiftUI

/// Sprite grid of the owned Pokémon that can battle. It does not know which slot it fills: the
/// caller passes that slot's `current` pick and handles `onPick`, so one view serves any slot.
@MainActor
struct BattleFighterPicker: View {
    let store: CompanionStore
    /// `BattleCandidate.id` of the Pokémon now in this slot.
    let current: String?
    /// Candidates already in other slots; they are not offered again.
    let excluding: Set<String>
    /// Candidates shown but not pickable: their item matches another lineup member's.
    let blocked: Set<String>
    /// Candidates shown but not pickable: their species is already in another slot.
    let sameSpecies: Set<String>
    /// Whether "follow the Pokémon being raised" is offered; only a lone pick can do that.
    let allowsAuto: Bool
    /// A candidate id, or nil for "follow the Pokémon being raised".
    let onPick: (String?) -> Void
    let onBack: () -> Void

    @State private var query: String
    @State private var rarity: Rarity?
    @State private var shinyOnly = false
    @State private var hasItemOnly = false

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 4)

    init(store: CompanionStore, current: String?, excluding: Set<String> = [], blocked: Set<String> = [],
         sameSpecies: Set<String> = [], allowsAuto: Bool = true, initialQuery: String = "", initialHasItemOnly: Bool = false,
         onPick: @escaping (String?) -> Void, onBack: @escaping () -> Void) {
        self.store = store
        self.current = current
        self.excluding = excluding
        self.blocked = blocked
        self.sameSpecies = sameSpecies
        self.allowsAuto = allowsAuto
        self.onPick = onPick
        self.onBack = onBack
        _query = State(initialValue: initialQuery)
        _hasItemOnly = State(initialValue: initialHasItemOnly)
    }

    var body: some View {
        let l = store.l
        let all = BattleEntry.candidates(in: store.state).filter { !excluding.contains($0.id) }
        let visible = store.filteredBattleCandidates(query: query, rarity: rarity, shinyOnly: shinyOnly,
                                                  hasItemOnly: hasItemOnly)
            .filter { !excluding.contains($0.id) }
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button(action: onBack) { Label(l.back, systemImage: "chevron.left") }
                    .buttonStyle(.borderless)
                Spacer()
                Text(l.battleEntryLabel).font(.callout.weight(.semibold))
            }
            HStack(spacing: 6) {
                DexSearchField(l: l, text: $query)
                DexShinyToggle(l: l, isOn: $shinyOnly)
                BattleHeldItemToggle(l: l, isOn: $hasItemOnly)
            }
            rarityChips(all)
            if allowsAuto {
                Button { onPick(nil) } label: {
                    Label(l.battleEntryAutoPick, systemImage: "arrow.triangle.2.circlepath").font(.caption)
                }
                .buttonStyle(.borderless)
            }
            if visible.isEmpty {
                emptyResults
            } else {
                ScrollView {
                    LazyVGrid(columns: Self.columns, spacing: 4) {
                        ForEach(visible) { candidate in
                            if let species = store.battleSpecies(for: candidate) {
                                DexSpeciesCell(store: store, species: species,
                                               isSelected: candidate.id == current, isRepresentative: false,
                                               formCount: nil, level: candidate.member.level,
                                               held: store.heldItemRef(of: candidate.id)) {
                                    onPick(candidate.id)
                                }
                                .disabled(refusal(of: candidate.id) != nil)
                                .opacity(refusal(of: candidate.id) != nil ? 0.4 : 1)
                                .help(refusal(of: candidate.id) ?? "")
                            }
                        }
                    }
                    .reservesScrollerLane()
                }
            }
        }
    }

    /// Why `id` cannot take this slot; nil when it can.
    func refusal(of id: String) -> String? {
        sameSpecies.contains(id) ? store.l.battleSpeciesClause : blocked.contains(id) ? store.l.battleItemClause : nil
    }

    private func rarityChips(_ all: [BattleCandidate]) -> some View {
        let counts = Dictionary(grouping: all.compactMap { store.dexEntry(for: $0)?.shownRarity }, by: { $0 })
            .mapValues(\.count)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(rarityDisplayOrder, id: \.self) { r in
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { rarity = (rarity == r) ? nil : r }
                    } label: {
                        RarityTally(label: store.l.rarityLabel(r), count: counts[r] ?? 0,
                                    color: rarityColor(r), isSelected: rarity == r)
                    }
                    .buttonStyle(.plain)
                    .disabled((counts[r] ?? 0) == 0)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var emptyResults: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "magnifyingglass").font(.ptb(.display)).foregroundStyle(.tertiary)
            Text(store.l.noSearchResults).font(.callout.weight(.medium)).foregroundStyle(.secondary)
            Button(store.l.clearFilters) {
                query = ""; rarity = nil; shinyOnly = false; hasItemOnly = false
            }
            .buttonStyle(.bordered).controlSize(.small)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
