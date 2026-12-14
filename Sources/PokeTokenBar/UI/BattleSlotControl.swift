import SwiftUI

/// The Box page's six lineup slots under a caption with the lineup count: each shows who holds it, this
/// Pokémon's own slot is highlighted.
@MainActor
struct BattleSlotControl: View {
    let store: CompanionStore
    let entry: DexEntry
    let battleEntry: BattleEntryStore
    /// Called once per change, so the bot's copy of the lineup follows.
    let onChange: () -> Void

    private var l: L { store.l }

    var body: some View {
        let lineup = BattleEntry.lineup(state: store.state, slots: battleEntry.slots)
        let mine = battleEntry.slotIndex(of: entry, in: store)
        let candidate = store.battleCandidate(for: entry)
        let locked = candidate.map { store.isTradeLocked($0.id) } ?? false
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Label(Self.caption(l, state: store.state, slots: battleEntry.slots), systemImage: "flame")
                .font(.caption).foregroundStyle(.secondary)
                .boxDetailMark(.battleCaption)
            slots(lineup: lineup, mine: mine, candidate: candidate, locked: locked)
        }
        .padding(Spacing.sm)
        .ptbPanel()
    }

    static func caption(_ l: L, state: CompanionState, slots: [BattleEntrySlot]) -> String {
        "\(l.battleEntryLabel) · \(BattleEntry.lineup(state: state, slots: slots).count)/\(BattleEntry.maxSlots)"
    }

    private func slots(lineup: [BattleCandidate], mine: Int?, candidate: BattleCandidate?, locked: Bool) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<BattleEntry.maxSlots, id: \.self) { index in
                let holder = index < lineup.count ? lineup[index] : nil
                let isMine = mine == index
                let last = isMine && lineup.count == 1
                let sameSpecies = !isMine && candidate.map {
                    BattleEntry.speciesClash($0.id, replacing: holder?.id, among: lineup.map(\.id), state: store.state)
                } == true
                let itemClash = !isMine && candidate.map {
                    BattleEntry.itemClash($0.id, replacing: holder?.id, among: lineup.map(\.id), state: store.state)
                } == true
                let clash = sameSpecies || itemClash
                Button {
                    if battleEntry.place(entry, at: index, in: store) { onChange() }
                } label: {
                    slotLabel(index: index, holder: holder, isMine: isMine)
                }
                .buttonStyle(.plain)
                .disabled(locked || last || clash)
                .opacity(clash ? 0.4 : 1)
                .help(locked ? l.battleSlotLocked : sameSpecies ? l.battleSpeciesClause
                      : itemClash ? l.battleItemClause : last ? l.battleSlotLast
                      : isMine ? l.battleSlotRemove(index + 1) : l.battleSlotPlace(index + 1))
                .accessibilityLabel(isMine ? l.battleSlotRemove(index + 1) : l.battleSlotPlace(index + 1))
            }
        }
        .opacity(locked ? 0.5 : 1)
    }

    private func slotLabel(index: Int, holder: BattleCandidate?, isMine: Bool) -> some View {
        let dex = holder.flatMap { store.dexEntry(for: $0) }
        return ZStack {
            if let holder, let dex {
                let sprite = store.drawnSprite(instanceID: holder.id, speciesID: dex.finalID, form: dex.form,
                                               female: dex.profile?.gender == .female)
                SpriteView(speciesID: sprite.speciesID, size: 26, shiny: holder.member.shiny, form: sprite.form,
                           female: sprite.female)
                    .frame(width: 26, height: 26)
            }
        }
        .frame(width: 34, height: 34)
        .background(RoundedRectangle(cornerRadius: Radius.chip).fill(isMine ? Color.accentColor.opacity(0.18) : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: Radius.chip)
            .strokeBorder(isMine ? Color.accentColor : Color.secondary.opacity(0.4), lineWidth: isMine ? 1.5 : 1))
        .overlay(alignment: .topLeading) {
            Text("\(index + 1)").font(.ptb(.caption, weight: .bold)).monospacedDigit()
                .foregroundStyle(isMine ? Color.accentColor : Color.secondary)
                .padding(.leading, 3).padding(.top, 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: Radius.chip))
    }
}
