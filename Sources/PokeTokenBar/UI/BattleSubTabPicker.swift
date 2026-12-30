import SwiftUI

/// The Battle tab's native segments. Segments share the widest label's width, so languages with a long
/// one drop to the small control size instead of being squeezed.
@MainActor
struct BattleSubTabPicker: View {
    static let maxWidth: CGFloat = PopoverMetrics.contentWidth - Spacing.md

    @Binding var selection: BattleSubTab
    let l: L

    var body: some View {
        ViewThatFits(in: .horizontal) {
            segments.fixedSize()
            segments.controlSize(.small).fixedSize()
        }
        .frame(maxWidth: Self.maxWidth)
    }

    private var segments: some View {
        Picker(l.battle, selection: $selection) {
            ForEach(BattleSubTab.allCases, id: \.self) { Text(l.title(of: $0)).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }
}
