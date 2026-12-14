import Foundation

extension CompanionStore {
    // MARK: Ball skins (each bought ball sits in the Bag until a Pokémon or egg is put in it)

    /// Spare copies of `ball` in the Bag, not counting the ones Pokémon are wearing.
    func ballCount(_ ball: BallSkin) -> Int { state.inventory[ball.inventoryKey, default: 0] }

    /// Balls with a spare in the Bag. The standard ball is everyone's already, so an old save that bought it does not
    /// list it.
    var baggedBalls: [BallSkin] { BallSkin.forSale.filter(state.ownsBall) }

    func baggedBalls(in category: ItemCategory?) -> [BallSkin] {
        category == nil || category == .ball ? baggedBalls : []
    }

    /// Balls in the Bag or worn by any Pokémon or egg: what a ball menu lists.
    var ownedBalls: [BallSkin] { BallSkin.forSale.filter { state.ownsBall($0) || wearerCount(of: $0) > 0 } }

    /// What a Pokémon or egg can sit in: the standard ball first, then every owned one.
    var ballChoices: [BallSkin] { [BallSkin.standard] + ownedBalls }

    /// Whether picking `ball` for `id` would change it: the standard ball and the worn one always can, the others
    /// only with a spare in the Bag.
    func canPick(_ ball: BallSkin, for id: String) -> Bool {
        ball == .standard || ballSkin(of: id) == ball || state.ownsBall(ball)
    }

    /// Every ball on sale, bought ones included: their card shows how many are in the Bag.
    var ballShopEntries: [ShopEntry] { BallSkin.forSale.map(ShopEntry.ball) }

    func canBuy(_ ball: BallSkin) -> Bool {
        ball != .standard && availableTokens >= ball.price
    }

    @discardableResult
    func buy(_ ball: BallSkin) -> Bool {
        guard canBuy(ball) else { return false }
        return completePurchase(key: ball.inventoryKey, count: 1, cost: ball.price)
    }

    func ballSkin(of id: String) -> BallSkin { state.ballSkin(of: id) ?? .standard }

    /// Puts a Pokémon or egg in `ball`, using one from the Bag, or back in the standard ball with nil or the standard
    /// ball. The ball it wore before is spent, never returned. False when nothing changed.
    @discardableResult
    func setBallSkin(_ ball: BallSkin?, for id: String) -> Bool {
        let ball = ball == .standard ? nil : ball
        guard state.ballSkinHolderIDs.contains(id), ballSkin(of: id) != ball ?? .standard else { return false }
        if let ball {
            let left = ballCount(ball) - 1
            guard left >= 0 else { return false }
            state.inventory[ball.inventoryKey] = left > 0 ? left : nil
        }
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
