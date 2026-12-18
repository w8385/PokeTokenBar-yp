import SwiftUI

/// The eggs waiting behind the one on Home, in hatch order. A queued egg shows its species only when it is
/// already settled (scouted or a prize); a shop egg rolls at hatch, so it shows its tier badge or a plain egg.
@MainActor
struct EggQueueRow: View {
    let store: CompanionStore
    var spriteStore: SpriteStore = .shared

    var body: some View {
        let queue = store.state.eggQueue
        if !queue.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text(store.l.eggsWaiting(queue.count))
                    .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(queue) { queued in chip(queued) }
                    }
                }
            }
        }
    }

    private func chip(_ queued: QueuedEgg) -> some View {
        HStack(spacing: 3) {
            if let id = queued.shownSpeciesID {
                SpriteView(speciesID: id, size: 22, shiny: queued.egg.shiny, spriteStore: spriteStore,
                           form: queued.egg.pendingForm)
                Text(store.speciesName(id).map {
                    store.formDisplayName($0, speciesID: id, form: queued.egg.pendingForm)
                } ?? "#\(id)").font(.caption2).lineLimit(1)
            } else {
                Text("🥚").font(.caption)
                if let tier = queued.egg.tier {
                    Badge(store.l.rarityLabel(tier).uppercased(), tint: .rarity(tier))
                        .help(store.l.eggGuaranteeHint(tier))
                }
            }
        }
        .padding(.horizontal, Spacing.xs).padding(.vertical, Spacing.xxs)
        .ptbChip()
    }
}

/// Every Pokémon that hatched since the popover was last opened, with where it went. It stays until the next open.
@MainActor
struct HatchSummaryCard: View {
    let store: CompanionStore
    var spriteStore: SpriteStore = .shared

    var body: some View {
        let records = store.hatchSummary
        if !records.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(store.l.hatchedWhileAway).font(.caption.weight(.semibold))
                    Spacer()
                    Button { store.dismissHatchSummary() } label: { Image(systemName: "xmark") }
                        .buttonStyle(.borderless).controlSize(.small)
                        .accessibilityLabel(store.l.close)
                }
                ForEach(records) { record in row(record) }
            }
            .padding(Spacing.md)
            .ptbPanel()
        }
    }

    private func row(_ record: HatchRecord) -> some View {
        HStack(spacing: 6) {
            SpriteView(speciesID: record.finalID, size: 26, shiny: record.isShiny, spriteStore: spriteStore,
                       form: record.form, female: record.isFemale)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    Text(record.names.last ?? "").font(.caption2.weight(.semibold)).lineLimit(1)
                    if record.isShiny { Text("✨").font(.caption2) }
                }
                if record.names.count > 1 {
                    Text(record.names.joined(separator: " → "))
                        .font(.caption2).foregroundStyle(.tertiary).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 4)
            Text(store.l.hatchDestination(record.destination))
                .font(.caption2).foregroundStyle(.secondary).fixedSize()
        }
    }
}
