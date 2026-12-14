import Foundation

extension CompanionStore {
    // MARK: Ball skins (bought once, never used up, worn by any number of Pokémon)

    /// Bought balls. The standard ball is everyone's already, so an old save that bought it does not list it twice.
    var ownedBalls: [BallSkin] { BallSkin.forSale.filter(state.ownsBall) }

    func ownedBalls(in category: ItemCategory?) -> [BallSkin] {
        category == nil || category == .ball ? ownedBalls : []
    }

    /// What a Pokémon or egg can sit in: the standard ball first, then every bought one.
    var ballChoices: [BallSkin] { [BallSkin.standard] + ownedBalls }

    /// Every ball on sale, owned ones included: their card shows they are owned instead of a buy button.
    var ballShopEntries: [ShopEntry] { BallSkin.forSale.map(ShopEntry.ball) }

    func canBuy(_ ball: BallSkin) -> Bool {
        ball != .standard && !state.ownsBall(ball) && availableTokens >= ball.price
    }

    @discardableResult
    func buy(_ ball: BallSkin) -> Bool {
        guard canBuy(ball) else { return false }
        return completePurchase(key: ball.inventoryKey, count: 1, cost: ball.price)
    }

    func ballSkin(of id: String) -> BallSkin { state.ballSkin(of: id) ?? .standard }

    /// Puts an owned ball on a Pokémon or egg, or puts it back in the standard ball with nil or the standard ball.
    /// False when nothing changed.
    @discardableResult
    func setBallSkin(_ ball: BallSkin?, for id: String) -> Bool {
        let ball = ball == .standard ? nil : ball
        guard state.ballSkinHolderIDs.contains(id), ballSkin(of: id) != ball ?? .standard else { return false }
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
