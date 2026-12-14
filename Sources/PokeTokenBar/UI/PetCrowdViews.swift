import SwiftUI

/// Hop, turn and bubble for one Pokémon of a `PetCrowd`. The hop is a one-shot keyframe per trigger change,
/// never a loop; the crowd only changes its state while motion is allowed.
@MainActor
struct CrowdMember: ViewModifier {
    let crowd: PetCrowd
    let slot: Int
    let size: CGFloat

    func body(content: Content) -> some View {
        content
            .petStageMark(.sprite(slot))
            .scaleEffect(x: crowd.isFacingRight(slot) ? -1 : 1, y: 1)
            .animation(crowd.motionAllowed ? .easeInOut(duration: 0.18) : nil, value: crowd.isFacingRight(slot))
            .keyframeAnimator(initialValue: 0.0, trigger: crowd.hopTick(slot)) { view, lift in
                view.offset(y: lift)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(-size * 0.16, duration: 0.14)
                    CubicKeyframe(0, duration: 0.14)
                }
            }
            .overlayPreferenceValue(SpriteVisibleTopKey.self, alignment: .top) { visibleTop in
                HungFromTop(top: { CrowdBubble.topOffset(visibleTop: visibleTop, bubbleHeight: $0.height) }) {
                    if let bubble = crowd.bubble(slot) {
                        CrowdBubble(bubble: bubble, size: size)
                            .petStageMark(.emote(slot))
                            .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                    }
                }
            }
            .animation(crowd.motionAllowed ? .spring(response: 0.3, dampingFraction: 0.7) : nil,
                       value: crowd.bubble(slot))
    }
}

extension View {
    func crowdMember(_ crowd: PetCrowd, slot: Int, size: CGFloat) -> some View {
        modifier(CrowdMember(crowd: crowd, slot: slot, size: size))
    }

    func petStageMark(_ mark: PetStageMark) -> some View {
        transformAnchorPreference(key: PetStageMarks.self, value: .bounds) { marks, bounds in
            marks[mark] = bounds
        }
    }
}

/// Where a pet's sprite box, emote and speech bubble sit, so tests read placement from SwiftUI's layout.
enum PetStageMark: Hashable, Sendable {
    case sprite(Int), emote(Int), speech
}

struct PetStageMarks: PreferenceKey {
    static var defaultValue: [PetStageMark: Anchor<CGRect>] { [:] }

    static func reduce(value: inout [PetStageMark: Anchor<CGRect>], nextValue: () -> [PetStageMark: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, next in next }
    }
}

/// The one emote over a Pokémon: a small speech bubble with one glyph, drawn inside the sprite's box so it never
/// grows the floating panel. Home and the floating pet, main pet and friends, all draw this.
@MainActor
struct CrowdBubble: View {
    let bubble: PetCrowd.Bubble
    let size: CGFloat

    static func emojiSize(for size: CGFloat) -> CGFloat { min(24, max(9, (size * 0.16).rounded())) }

    /// How far the tail tip sticks into the sprite's visible top.
    nonisolated static let tailOverlap: CGFloat = 2

    /// Y of the bubble's top from the box top: the tail on the sprite's visible top, never above the box,
    /// so it never grows the floating panel. A sprite that reports no visible top puts it at the box top.
    nonisolated static func topOffset(visibleTop: CGFloat?, bubbleHeight: CGFloat) -> CGFloat {
        max(0, SpriteVisibleTop.bubbleTopOffset(visibleTop: visibleTop ?? 0, bubbleHeight: bubbleHeight,
                                                overlap: tailOverlap))
    }

    /// The note emoji is a black glyph, unreadable on the dark bubble, so it is drawn as a text-colored symbol.
    @ViewBuilder private var glyph: some View {
        switch bubble {
        case .note: Image(systemName: "music.note").foregroundStyle(.primary)
        case .heart: Image(systemName: "heart.fill").foregroundStyle(Palette.heart)
        case .cheer, .prayer: Text(bubble.rawValue)
        }
    }

    var body: some View {
        glyph
            .font(.system(size: Self.emojiSize(for: size)))
            .padding(.horizontal, 3).padding(.vertical, 1)
            .speechBubbleSurface(.mini)
            .allowsHitTesting(false)
    }
}

/// The pet tile inside the Home header and the floating pet: one friend, shrunk to `size`.
@MainActor
struct FriendSprite: View {
    let friend: FriendSubject
    let size: CGFloat
    var animated = true
    var minFrameDelay: TimeInterval = 0
    var spriteStore: SpriteStore = .shared
    var megaEvent: MegaEvolveEvent?
    var reportsVisibleTop = false

    var body: some View {
        MegaEvolveStage(megaSpriteID: friend.megaSpriteID, size: size, event: megaEvent, animated: animated) { mega in
            SpriteView(speciesID: friend.isEgg ? nil : mega ?? friend.speciesID, size: size, animated: animated,
                       shiny: friend.isShiny,
                       minFrameDelay: minFrameDelay, spriteStore: spriteStore, form: mega == nil ? friend.heldForm ?? friend.form : nil,
                       female: mega == nil && friend.isFemale, reportsVisibleTop: reportsVisibleTop)
        }
        .frame(width: size, height: size)
    }
}

/// Home: the main Pokémon's tile, standing on a floor line. The rest of the party sits in `PartyBallRow`.
@MainActor
struct HomePetRow<Main: View>: View {
    @ViewBuilder let main: Main

    static var mainSize: CGFloat { 58 }
    static var tileWidth: CGFloat { mainSize + 2 * tileInset + 2 * Spacing.md }
    static var tileHeight: CGFloat { 72 }
    static var tileInset: CGFloat { 4 }
    static var floorInset: CGFloat { 7 }
    /// Space between the tile and the text column.
    static var headerGap: CGFloat { 10 }

    var body: some View {
        main
            .padding(.bottom, Self.floorInset)
            .frame(width: Self.tileWidth, height: Self.tileHeight, alignment: .bottom)
            .background(alignment: .bottom) {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: Radius.sheet, style: .continuous).fill(Color.secondary.opacity(0.06))
                    Capsule().fill(Color.secondary.opacity(0.22)).frame(height: 1)
                        .padding(.horizontal, 10).padding(.bottom, Self.floorInset + 2)
                }
            }
    }
}

/// Home: the six party balls, slot 1 the main. A member's ball opens its moves, an empty ball the picker.
@MainActor
struct PartyBallRow: View {
    let store: CompanionStore
    let crowd: PetCrowd
    var spriteStore: SpriteStore = .shared
    var cryPlayer: CryPlayer = .shared
    @Environment(BattleEntryStore.self) private var battleEntry: BattleEntryStore?
    @Environment(PartyUploader.self) private var uploader: PartyUploader?
    @State private var openMember: String?
    @State private var pickingSlot: Int?

    static var ballSize: CGFloat { 32 }
    static var spacing: CGFloat { Spacing.sm }
    static var rowWidth: CGFloat {
        CGFloat(CompanionState.partySize) * ballSize + CGFloat(CompanionState.partySize - 1) * spacing
    }

    var body: some View {
        let l = store.l
        let members = store.partySubjects
        HStack(spacing: Self.spacing) {
            ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                memberBall(member, index: index, count: members.count, l: l)
            }
            ForEach(members.count..<max(members.count, CompanionState.partySize), id: \.self) { slot in
                emptyBall(slot, l: l)
            }
        }
    }

    private func memberBall(_ member: FriendSubject, index: Int, count: Int, l: L) -> some View {
        Button {
            if !member.isEgg { cryPlayer.play(speciesID: member.speciesID, form: member.form) }
            if index == 0 { crowd.clicked(slot: 0) } else { openMember = member.id }
        } label: {
            PartyBall(isMain: index == 0, skin: store.ballSkin(of: member.id)) {
                FriendSprite(friend: member, size: Self.ballSize - 4, animated: false, spriteStore: spriteStore)
            }
            .frame(width: Self.ballSize, height: Self.ballSize)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(index == 0 ? l.partyMain : l.friendLabel)
        .accessibilityLabel(index == 0 ? l.partyMain : l.friendLabel)
        .contextMenu {
            if !store.ownedBalls.isEmpty { BallSkinChoices(store: store, id: member.id) }
        }
        .popover(isPresented: Binding(get: { openMember == member.id }, set: { if !$0 { openMember = nil } }),
                 arrowEdge: .bottom) {
            PartyMemberActions(store: store, id: member.id, index: index, count: count, battleEntry: battleEntry,
                               uploader: uploader) { openMember = nil }
        }
    }

    private func emptyBall(_ slot: Int, l: L) -> some View {
        Button { pickingSlot = slot } label: {
            PartyBall(isMain: false) { EmptyView() }
                .frame(width: Self.ballSize, height: Self.ballSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(store.partyCandidates.isEmpty)
        .help(l.friendAdd)
        .accessibilityLabel(l.friendAdd)
        .popover(isPresented: Binding(get: { pickingSlot == slot }, set: { if !$0 { pickingSlot = nil } }),
                 arrowEdge: .bottom) {
            FriendPicker(store: store, spriteStore: spriteStore) { pickingSlot = nil }
        }
    }
}

/// A party ball in outline, the main's in the accent color, with its member standing in front.
/// A worn ball skin sits in the corner.
@MainActor
struct PartyBall<Content: View>: View {
    let isMain: Bool
    var skin: BallSkin?
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Circle().fill(Color.secondary.opacity(isMain ? 0.14 : 0.07))
            Rectangle().fill(Color.secondary.opacity(0.18)).frame(height: 1)
            Circle().strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1).padding(Spacing.lg)
            Circle().strokeBorder(isMain ? Color.accentColor : Color.secondary.opacity(0.35), lineWidth: isMain ? 1.5 : 1)
            content
        }
        .overlay {
            if let skin {
                GeometryReader { geo in
                    PartySkinBadge(skin: skin, slot: min(geo.size.width, geo.size.height))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
            }
        }
    }
}

@MainActor
struct PartySkinBadge: View {
    static let slotFraction: CGFloat = 0.4
    /// PokéAPI ball sprites are 30×30 with the ball in the middle 18×18.
    static let ballFillOfSprite: CGFloat = 18.0 / 30.0

    let skin: BallSkin
    let slot: CGFloat

    static func side(forSlot slot: CGFloat) -> CGFloat { slot * slotFraction }

    var body: some View {
        let side = Self.side(forSlot: slot)
        ItemIconView(ball: skin, size: side / Self.ballFillOfSprite)
            .frame(width: side, height: side)
            .clipped()
    }
}

/// A new egg needs a slot: with a full party the player taps the member that goes to the Box.
@MainActor
struct EggSendPicker: View {
    let store: CompanionStore
    @Binding var selection: String?
    var spriteStore: SpriteStore = .shared

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(store.l.partyFullPickForEgg).font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Spacing.xs) {
                ForEach(store.eggSendCandidates, id: \.self) { id in
                    if let member = store.partySubject(id: id) {
                        Button { selection = id } label: {
                            PartyBall(isMain: selection == id) {
                                FriendSprite(friend: member, size: PartyBallRow.ballSize - 4, animated: false,
                                             spriteStore: spriteStore)
                            }
                            .frame(width: PartyBallRow.ballSize, height: PartyBallRow.ballSize)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(store.l.friendRemove)
                    }
                }
            }
        }
    }
}

/// What a party member other than the main can do: take slot 1, move, go to the Box, or join or leave the
/// battle lineup.
@MainActor
struct PartyMemberActions: View {
    static let width: CGFloat = 240

    let store: CompanionStore
    let id: String
    let index: Int
    let count: Int
    var battleEntry: BattleEntryStore?
    var uploader: PartyUploader?
    let onDone: () -> Void

    var body: some View {
        let l = store.l
        VStack(alignment: .leading, spacing: Spacing.sm) {
            action(l.partyMakeMain, systemImage: "star", enabled: store.canSetMain(id)) { store.setMain(id) }
            action(l.partyMoveLeft, systemImage: "arrow.left", enabled: index > 1) {
                store.movePartyMember(id, by: -1)
            }
            action(l.partyMoveRight, systemImage: "arrow.right", enabled: index < count - 1) {
                store.movePartyMember(id, by: 1)
            }
            action(l.friendRemove, systemImage: "tray.and.arrow.down", enabled: store.canSendToBox(id)) {
                store.sendToBox(id)
            }
            if let battleEntry, battleEntry.canJoin(id, in: store) {
                lineupAction(battleEntry, l: l)
            }
            if !store.ownedBalls.isEmpty {
                Menu {
                    BallSkinChoices(store: store, id: id)
                } label: {
                    Label(l.ballLabel, systemImage: "circle.bottomhalf.filled")
                }
                .menuStyle(.borderlessButton).fixedSize()
            }
        }
        .padding(Spacing.md)
        .frame(width: Self.width, alignment: .leading)
    }

    @ViewBuilder
    private func lineupAction(_ battleEntry: BattleEntryStore, l: L) -> some View {
        let inLineup = battleEntry.isInLineup(id, in: store)
        let refusal = inLineup ? battleEntry.leaveRefusal(id, in: store) : battleEntry.joinRefusal(id, in: store)
        let kind: LineupMarkKey.Kind = switch (inLineup, refusal == nil) {
        case (false, true): .lineupJoin
        case (false, false): .lineupJoinBlocked
        case (true, true): .lineupLeave
        case (true, false): .lineupLeaveBlocked
        }
        action(inLineup ? l.lineupLeave : l.lineupJoin, systemImage: inLineup ? "flame.fill" : "flame",
               enabled: refusal == nil) {
            let changed = inLineup ? battleEntry.leave(id, in: store) : battleEntry.join(id, in: store)
            if changed, let uploader { Task { await uploader.tick() } }
            return changed
        }
        .lineupMark(kind, id: id)
        if let refusal {
            Text(l.lineupRefusal(refusal))
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .lineupMark(.lineupReason, id: id)
        }
    }

    private func action(_ title: String, systemImage: String, enabled: Bool, run: @escaping () -> Bool) -> some View {
        Button {
            _ = run()
            onDone()
        } label: {
            Label(title, systemImage: systemImage).frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.borderless)
        .disabled(!enabled)
    }
}

/// Graduates and stored lines that can join the party. Tapping one adds it and closes the picker.
@MainActor
struct FriendPicker: View {
    let store: CompanionStore
    var spriteStore: SpriteStore = .shared
    let onDone: () -> Void

    private static let columns = Array(repeating: GridItem(.fixed(48), spacing: 6), count: 5)

    var body: some View {
        let l = store.l
        VStack(alignment: .leading, spacing: 8) {
            Text(l.friendPickerTitle(CompanionState.partySize)).font(.caption.weight(.semibold))
            ScrollView {
                LazyVGrid(columns: Self.columns, spacing: 6) {
                    ForEach(store.partyCandidates) { entry in
                        let friend = FriendSubject(entry)
                        Button {
                            store.addToParty(entryID: entry.id)
                            onDone()
                        } label: {
                            FriendSprite(friend: friend, size: 40, spriteStore: spriteStore)
                                .frame(width: 48, height: 48)
                                .ptbPanel()
                                .overlay(alignment: .topTrailing) {
                                    if friend.isShiny { Text("✨").font(.ptb(.small)) }
                                }
                                .overlay(alignment: .bottom) {
                                    if store.state.storedLines[entry.id] != nil {
                                        Text(l.storedBadge).font(.ptb(.tiny, weight: .bold)).foregroundStyle(.secondary)
                                            .lineLimit(1).minimumScaleFactor(0.6)
                                            .padding(.horizontal, 3).padding(.vertical, 1)
                                            .background(Color(nsColor: .windowBackgroundColor).opacity(0.9), in: Capsule())
                                            .offset(y: 4)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .reservesScrollerLane()
            }
            .frame(maxHeight: 210)
        }
        .padding(10)
        .frame(width: 5 * 48 + 4 * 6 + 24)
    }
}
