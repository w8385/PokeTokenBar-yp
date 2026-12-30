import AppKit
import SwiftUI

/// A menu item that runs a closure; the menu keeps it, and it is its own target.
final class ClosureMenuItem: NSMenuItem {
    let run: () -> Void

    init(title: String, state: NSControl.StateValue = .off, enabled: Bool = true, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire(_:)), keyEquivalent: "")
        target = self
        self.state = state
        isEnabled = enabled
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    @objc private func fire(_ sender: Any?) { run() }
}

/// The floating pet's layout items for its right-click menu: the clicked member's own controls, then the presets.
@MainActor
enum FloatingPetLayoutMenu {
    /// `partyIDs` are slot 1 first; `target` is the pet under the click.
    static func items(l: L, store: FloatingPetLayoutStore, partyIDs: [String], target: PetRowLayout.Hit) -> [NSMenuItem] {
        let prefs = store.prefs
        var items: [NSMenuItem] = []
        let targetID: String? = switch target {
        case .main: partyIDs.first
        case .friend(let index): partyIDs.indices.contains(index + 1) ? partyIDs[index + 1] : nil
        }
        if let id = targetID {
            if case .friend = target {
                items.append(ClosureMenuItem(title: l.floatingLayoutHidePet) { store.setHidden(id, true) })
                items.append(ClosureMenuItem(title: l.floatingLayoutResetPosition,
                                             enabled: prefs.member(id).position != nil) { store.setPosition(id, nil) })
            }
            items.append(submenu(l.floatingPetSizeLabel, FloatingPetMemberSize.allCases.map { size in
                ClosureMenuItem(title: l.floatingLayoutSize(size), state: prefs.member(id).size == size ? .on : .off) {
                    store.setSize(id, size)
                }
            }))
        }
        let friends = partyIDs.dropFirst()
        var layout: [NSMenuItem] = FloatingPetPreset.allCases.map { preset in
            ClosureMenuItem(title: l.floatingLayoutPreset(preset), state: prefs.preset == preset ? .on : .off) {
                store.setPreset(preset)
            }
        }
        layout.append(.separator())
        layout.append(ClosureMenuItem(title: l.floatingLayoutResetPositions,
                                      enabled: friends.contains { prefs.member($0).position != nil }) {
            store.resetPositions()
        })
        layout.append(ClosureMenuItem(title: l.floatingLayoutShowAll,
                                      enabled: friends.contains { prefs.member($0).hidden }) {
            store.showAll(Array(friends))
        })
        items.append(submenu(l.floatingLayoutLabel, layout))
        return items
    }

    private static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        menu.autoenablesItems = false
        items.forEach(menu.addItem)
        item.submenu = menu
        return item
    }
}

/// Settings → Floating pet: the preset, then one row per party member with its show switch, size and position.
@MainActor
struct FloatingPetLayoutSection: View {
    let layout: FloatingPetLayoutStore
    let companion: CompanionStore
    var spriteStore: SpriteStore = .shared

    static var spriteSize: CGFloat { 24 }

    var body: some View {
        let l = companion.l
        let prefs = layout.prefs
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(l.floatingLayoutLabel)
                    Text(l.floatingLayoutHint).font(.caption2).foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Picker(l.floatingLayoutLabel, selection: Binding(get: { prefs.preset }, set: { layout.setPreset($0) })) {
                    ForEach(FloatingPetPreset.allCases, id: \.self) { Text(l.floatingLayoutPreset($0)).tag($0) }
                }
                .labelsHidden().controlSize(.small).fixedSize()
            }
            ForEach(Array(companion.partySubjects.enumerated()), id: \.element.id) { index, member in
                FloatingPetMemberRow(layout: layout, member: member, isMain: index == 0, slot: index + 1,
                                     prefs: prefs.member(member.id), mainOnly: prefs.preset == .mainOnly,
                                     l: l, spriteStore: spriteStore)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }
}

@MainActor
struct FloatingPetMemberRow: View {
    let layout: FloatingPetLayoutStore
    let member: FriendSubject
    let isMain: Bool
    let slot: Int
    let prefs: FloatingPetMemberPrefs
    let mainOnly: Bool
    let l: L
    var spriteStore: SpriteStore = .shared

    /// One line, or the size picker on a second line in languages too wide for that.
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.md) {
                identity
                Spacer(minLength: 0)
                sizePicker
                trailingControls
            }
            VStack(alignment: .trailing, spacing: Spacing.xs) {
                HStack(spacing: Spacing.md) {
                    identity
                    Spacer(minLength: 0)
                    trailingControls
                }
                sizePicker
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var title: String { isMain ? l.partyMain : l.floatingLayoutSlot(slot) }

    @ViewBuilder
    private var identity: some View {
        FriendSprite(friend: member, size: FloatingPetLayoutSection.spriteSize, animated: false,
                     spriteStore: spriteStore)
        Text(title).font(.caption).foregroundStyle(.secondary).fixedSize()
    }

    private var sizePicker: some View {
        FloatingPetSizePicker(selection: Binding(get: { prefs.size }, set: { layout.setSize(member.id, $0) }), l: l)
    }

    @ViewBuilder
    private var trailingControls: some View {
        Button { layout.setPosition(member.id, nil) } label: { Image(systemName: "arrow.uturn.backward") }
            .buttonStyle(.borderless).controlSize(.small)
            .disabled(isMain || prefs.position == nil)
            .help(l.floatingLayoutResetPosition)
            .accessibilityLabel(l.floatingLayoutResetPosition)
        Toggle(l.floatingLayoutShow, isOn: Binding(get: { isMain || !prefs.hidden },
                                                   set: { layout.setHidden(member.id, !$0) }))
            .labelsHidden().toggleStyle(.switch).controlSize(.mini)
            .disabled(isMain || mainOnly)
            .accessibilityLabel(l.floatingLayoutShow)
    }
}

@MainActor
struct FloatingPetSizePicker: View {
    @Binding var selection: FloatingPetMemberSize
    let l: L

    var body: some View {
        Picker(l.floatingPetSizeLabel, selection: $selection) {
            ForEach(FloatingPetMemberSize.allCases, id: \.self) { Text(l.floatingLayoutSize($0)).tag($0) }
        }
        .labelsHidden().pickerStyle(.segmented).controlSize(.mini).fixedSize()
    }
}
