import SwiftUI

/// Where a Box cell, a Battle tab row or a party member's actions show lineup and party membership, by instance ID,
/// so tests read which Pokémon carry a mark from SwiftUI's layout.
struct LineupMarkKey: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case growing, notGrowing, growthHint, boxLineup, boxParty
        case lineupJoin, lineupJoinBlocked, lineupLeave, lineupLeaveBlocked, lineupReason
        case partyJoin, partyJoinBlocked, partyFullReason
    }

    let kind: Kind
    var id = ""
}

struct LineupMarks: PreferenceKey {
    static var defaultValue: [LineupMarkKey: Anchor<CGRect>] { [:] }

    static func reduce(value: inout [LineupMarkKey: Anchor<CGRect>],
                       nextValue: () -> [LineupMarkKey: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, next in next }
    }
}

extension View {
    func lineupMark(_ kind: LineupMarkKey.Kind, id: String = "") -> some View {
        transformAnchorPreference(key: LineupMarks.self, value: .bounds) { marks, bounds in
            marks[LineupMarkKey(kind: kind, id: id)] = bounds
        }
    }
}

/// Whether a lineup member is in the party and so grows with usage.
@MainActor
struct LineupGrowthBadge: View {
    let l: L
    let grows: Bool

    var body: some View {
        Label(l.lineupGrowthBadge(grows: grows), systemImage: grows ? "arrow.up.circle.fill" : "pause.circle")
            .font(.ptb(.small, weight: .semibold))
            .foregroundStyle(grows ? Color.green : Color.secondary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Spacing.xs).padding(.vertical, 1)
            .background((grows ? Color.green : Color.secondary).opacity(0.12), in: Capsule())
    }
}
