import SwiftUI

/// One ball in the Shop's Balls tab: bought one at a time, as often as the wallet allows, with the Bag count shown.
@MainActor
struct BallShopCard: View {
    let store: CompanionStore
    let ball: BallSkin

    var body: some View {
        let l = store.l
        let count = store.ballCount(ball)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                ItemIconView(ball: ball, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(l.ballName(ball)).font(.callout.weight(.semibold))
                        if count > 0 { Badge(l.ownedCount(count), tint: .accent) }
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
                } else {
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

/// A ball in the Bag with its count, and a menu that puts one on a party member.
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
                HStack(spacing: 6) {
                    Text(l.ballName(ball)).font(.callout.weight(.semibold))
                    Badge(l.ownedCount(store.ballCount(ball)), tint: .accent)
                }
                Text(wearers == 0 ? l.ballNotWorn : l.ballWornBy(wearers))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Menu(l.ballPutOn) {
                ForEach(store.state.party, id: \.self) { id in
                    let worn = store.ballSkin(of: id) == ball
                    Toggle(store.partyMemberName(id), isOn: Binding(
                        get: { worn },
                        set: { if $0 { store.setBallSkin(ball, for: id) } }))
                        .disabled(worn || !store.canPick(ball, for: id))
                }
                Divider()
                Text(l.ballSpendNote)
            }
            .controlSize(.small).fixedSize()
        }
        .padding(10)
        .background(Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: Radius.panel))
    }
}

/// Menu rows for one Pokémon or egg: the Poké Ball and every owned ball, the worn one checked, a ball with none left
/// in the Bag disabled, and a last line saying a pick spends the ball.
@MainActor
struct BallSkinChoices: View {
    let store: CompanionStore
    let id: String

    var body: some View {
        let l = store.l
        let worn = store.ballSkin(of: id)
        ForEach(store.ballChoices, id: \.self) { ball in
            Toggle(isOn: Binding(get: { worn == ball }, set: { if $0 { store.setBallSkin(ball, for: id) } })) {
                Label {
                    Text(l.ballChoiceTitle(ball, spare: store.ballCount(ball), isWorn: worn == ball))
                } icon: {
                    if let art = BallMenuArt.image(ball) { Image(nsImage: art) }
                }
            }
            .disabled(!store.canPick(ball, for: id))
        }
        Divider()
        Text(l.ballSpendNote)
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

/// Box detail: the ball this Pokémon sits in, and a menu to change it while any ball is in the Bag or worn.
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
