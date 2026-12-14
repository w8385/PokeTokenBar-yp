import SwiftUI

/// One ball in the Shop's Balls tab: bought once, then marked as owned.
@MainActor
struct BallShopCard: View {
    let store: CompanionStore
    let ball: BallSkin

    var body: some View {
        let l = store.l
        let owned = store.state.ownsBall(ball)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                ItemIconView(ball: ball, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(l.ballName(ball)).font(.callout.weight(.semibold))
                        if owned { Badge(l.ownedAlready, tint: .accent) }
                        Spacer(minLength: 4)
                    }
                    Text(l.ballDescription)
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Text("\(l.shopPriceLabel) \(TokenFormatter.compact(ball.price))")
                    .font(.caption2).foregroundStyle(.tertiary).monospacedDigit()
                Spacer()
                if store.canBuy(ball) {
                    Button(l.buy) { store.buy(ball) }
                        .buttonStyle(.bordered).controlSize(.small)
                } else if !owned {
                    Text(l.notEnoughTokens).font(.caption2).foregroundStyle(.tertiary)
                }
            }
            PurchaseUndoLine(store: store, inventoryKey: ball.inventoryKey)
        }
        .padding(10)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel))
    }
}

/// An owned ball in the Bag, with a menu that puts it on or takes it off any party member.
@MainActor
struct BallBagCard: View {
    let store: CompanionStore
    let ball: BallSkin

    var body: some View {
        let l = store.l
        let wearers = store.wearerCount(of: ball)
        HStack(alignment: .center, spacing: 10) {
            ItemIconView(ball: ball, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(l.ballName(ball)).font(.callout.weight(.semibold))
                Text(wearers == 0 ? l.ballNotWorn : l.ballWornBy(wearers))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Menu(l.ballPutOn) {
                ForEach(store.state.party, id: \.self) { id in
                    Toggle(store.partyMemberName(id), isOn: Binding(
                        get: { store.ballSkin(of: id) == ball },
                        set: { store.setBallSkin($0 ? ball : nil, for: id) }))
                }
            }
            .controlSize(.small).fixedSize()
        }
        .padding(10)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel))
    }
}

/// The choices for one Pokémon or egg: the Poké Ball and every owned ball, the worn one checked.
@MainActor
struct BallSkinChoices: View {
    let store: CompanionStore
    let id: String

    var body: some View {
        let l = store.l
        Picker(l.ballLabel, selection: Binding(get: { store.ballSkin(of: id) },
                                               set: { store.setBallSkin($0, for: id) })) {
            ForEach(store.ballChoices, id: \.self) { ball in
                Label {
                    Text(l.ballName(ball))
                } icon: {
                    if let art = BallMenuArt.image(ball) { Image(nsImage: art) }
                }
                .tag(ball)
            }
        }
        .pickerStyle(.inline)
    }
}

/// A ball's sprite cropped to the ball and sized for a menu row. Menus draw only `Image`, not `ItemIconView`.
@MainActor
enum BallMenuArt {
    static let side: CGFloat = 16

    static func image(_ ball: BallSkin, directory: URL = SpriteLoader.cacheDir) -> NSImage? {
        guard let sprite = SpriteLoader.cachedItemImage(name: ball.slug, directory: directory) else { return nil }
        let ballSide = sprite.size.width * PartySkinBadge.ballFillOfSprite
        let source = NSRect(x: (sprite.size.width - ballSide) / 2, y: (sprite.size.height - ballSide) / 2,
                            width: ballSide, height: ballSide)
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSGraphicsContext.current?.imageInterpolation = .none
            sprite.draw(in: rect, from: source, operation: .sourceOver, fraction: 1)
            return true
        }
    }
}

/// Box detail: the ball this Pokémon sits in, and a menu to change it while any ball is owned.
@MainActor
struct BallSkinRow: View {
    let store: CompanionStore
    let id: String

    var body: some View {
        let l = store.l
        let ball = store.ballSkin(of: id)
        HStack(spacing: Spacing.sm) {
            ItemIconView(ball: ball, size: 18)
            Text(l.ballName(ball)).font(.caption).foregroundStyle(.secondary)
            if !store.ownedBalls.isEmpty {
                Menu(l.ballLabel) { BallSkinChoices(store: store, id: id) }
                    .menuStyle(.borderlessButton).controlSize(.small).fixedSize()
            }
        }
    }
}
