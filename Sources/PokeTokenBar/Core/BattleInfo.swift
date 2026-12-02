import Foundation

/// The battle info the YPoke bot adds to its `POST /v1/party` reply (`bot/API.md`).
struct BattleInfo: Codable, Equatable, Sendable {
    var recentBattles: [RecentBattle] = []
    var coworkers: [Coworker] = []

    struct RecentBattle: Codable, Equatable, Sendable {
        /// Nil when the bot could not look the name up.
        var opponentName: String?
        /// Nil for battles the bot stored before it kept the species.
        var myPokemonId: Int?
        var opponentPokemonId: Int?
        /// `"win"` or `"loss"`, from the uploader's side.
        var result: String
        var turns: Int?
        /// ISO 8601 UTC.
        var at: String?

        var isWin: Bool { result == "win" }

        var date: Date? { at.flatMap { ISO8601DateFormatter().date(from: $0) } }
    }

    struct Coworker: Codable, Equatable, Sendable {
        /// Nil when the bot could not look the name up.
        var name: String?
        var pokemonId: Int
        var level: Int
        var shiny: Bool = false
        /// The bot's opaque id for a ghost battle; nil from a bot before ghosts.
        var id: String? = nil
        /// The lead's held item slug (`bot/API.md` `held_item`); nil from a bot before it sent one.
        var heldItem: String? = nil

        /// The name the Coworkers list shows; every screen that names a coworker uses it.
        func label(_ l: L) -> String { name ?? l.battleUnnamed }

        var sprite: (speciesID: Int, form: PokemonForm?, female: Bool)? {
            BattleInfo.spriteTarget(pokemonID: pokemonId, heldItem: heldItem)
        }
    }

    /// A bot-side Pokémon as it is drawn: its Mega or the forme its held item slug gives it, else `spriteTarget`.
    static func spriteTarget(pokemonID: Int, heldItem: String?) -> (speciesID: Int, form: PokemonForm?, female: Bool)? {
        guard let target = spriteTarget(pokemonID: pokemonID) else { return nil }
        guard let heldItem else { return target }
        let variety = pokemonID == target.speciesID ? nil : pokemonID
        if let stone = MegaStone.stone(slug: heldItem) {
            let mega = MegaStone.form(speciesID: target.speciesID, heldKey: stone.inventoryKey, moves: [],
                                      pokemonID: variety)
            return mega.map { ($0.megaID, nil, false) } ?? target
        }
        let item = ItemKind.allCases.first { $0.heldItemSlug == heldItem }
        guard let held = HeldItemForm.of(item, speciesID: target.speciesID, pokemonID: variety) else { return target }
        if let spriteID = held.spriteID { return (spriteID, nil, false) }
        return (target.speciesID, held.form, target.female)
    }

    /// The sprite for a bot-side Pokémon id: the species itself, or the species and form that own an
    /// alternate-form id. Nil for ids the app has no sprite for.
    static func spriteTarget(pokemonID: Int) -> (speciesID: Int, form: PokemonForm?, female: Bool)? {
        if (1...1025).contains(pokemonID) { return (pokemonID, nil, false) }
        if let speciesID = GenderVariety.species(ofPokemonID: pokemonID) { return (speciesID, nil, true) }
        for (speciesID, entries) in PokemonForm.catalog {
            if let entry = entries.first(where: { $0.pokemonID == pokemonID }) { return (speciesID, entry.form, false) }
        }
        return nil
    }

    private struct Reply: Decodable {
        var recentBattles: [RecentBattle]?
        var coworkers: [Coworker]?
    }

    /// Nil for a reply from a bot without these fields, so the caller keeps what it has.
    static func decode(_ data: Data) -> BattleInfo? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let reply = try? decoder.decode(Reply.self, from: data),
              reply.recentBattles != nil || reply.coworkers != nil
        else { return nil }
        return BattleInfo(recentBattles: reply.recentBattles ?? [], coworkers: reply.coworkers ?? [])
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        return try encoder.encode(self)
    }
}
