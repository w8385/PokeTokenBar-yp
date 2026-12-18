import SwiftUI

/// The bag button the Box toolbar uses, for any picker that filters to Pokémon holding an item.
@MainActor
struct BattleHeldItemToggle: View {
    let l: L
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            Image(systemName: isOn ? "bag.fill" : "bag")
                .font(.ptb(.control, weight: isOn ? .bold : .regular))
                .foregroundStyle(isOn ? Color.accentColor : Color.secondary)
                .frame(width: 16, height: 16)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(isOn ? Color.accentColor.opacity(0.12) : Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: Radius.chip))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.chip)
                        .strokeBorder(isOn ? Color.accentColor.opacity(0.5) : Color.secondary.opacity(0.2), lineWidth: 0.5)
                )
        }
        .buttonStyle(.plain)
        .help(l.boxFilterHasItem)
        .accessibilityLabel(l.boxFilterHasItem)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
