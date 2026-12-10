import Foundation

extension CompanionStore {
    // MARK: Ball skins (bought once, never used up, worn by any number of Pokémon)

    var ownedBalls: [BallSkin] { BallSkin.allCases.filter(state.ownsBall) }

    func ownedBalls(in category: ItemCategory?) -> [BallSkin] {
        category == nil || category == .ball ? ownedBalls : []
    }

    /// Every ball, owned ones included: their card shows they are owned instead of a buy button.
    var ballShopEntries: [ShopEntry] { BallSkin.allCases.map(ShopEntry.ball) }

    func canBuy(_ ball: BallSkin) -> Bool { !state.ownsBall(ball) && availableTokens >= ball.price }

    @discardableResult
    func buy(_ ball: BallSkin) -> Bool {
        guard canBuy(ball) else { return false }
        return completePurchase(key: ball.inventoryKey, count: 1, cost: ball.price)
    }

    func ballSkin(of id: String) -> BallSkin? { state.ballSkin(of: id) }

    /// Puts an owned ball on a Pokémon or egg, or takes the skin off with nil. False when nothing changed.
    @discardableResult
    func setBallSkin(_ ball: BallSkin?, for id: String) -> Bool {
        guard state.ballSkinHolderIDs.contains(id), state.ballSkin(of: id) != ball else { return false }
        if let ball, !state.ownsBall(ball) { return false }
        state.ballSkins[id] = ball?.rawValue
        save()
        return true
    }

    /// Pokémon and eggs wearing `ball`, in the party or the Box.
    func wearerCount(of ball: BallSkin) -> Int {
        state.ballSkins.values.filter { $0 == ball.rawValue }.count
    }

    /// What a ball menu calls a party member: its name, or the egg's.
    func partyMemberName(_ id: String) -> String {
        guard let subject = partySubject(id: id), !subject.isEgg else { return l.eggName(nil) }
        let entry = id == state.linePartyID ? activeDexEntry : boxEntry(id: id)
        return entry.map(dexEntryName) ?? l.eggName(nil)
    }
}
