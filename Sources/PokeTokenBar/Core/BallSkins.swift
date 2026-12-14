import Foundation

/// A ball a party Pokémon or egg sits in on Home. Every Pokémon starts in the Poké Ball; the others are bought once
/// in the token Shop and never used up: any number of Pokémon can wear the same one.
/// The raw value is the PokéAPI item name without "-ball".
enum BallSkin: String, CaseIterable, Sendable {
    case poke, great, ultra, master, premier, luxury, dusk, heal, quick, timer, net, dive, nest, `repeat`, level
    case lure, moon, friend, love, heavy, fast, sport, safari, park, beast, dream, cherish

    /// The ball a Pokémon or egg without a skin sits in. Never sold and never stored as a skin.
    static let standard: BallSkin = .poke

    static let forSale: [BallSkin] = allCases.filter { $0 != standard }

    /// PokéAPI `sprites/items/{slug}.png`.
    var slug: String { "\(rawValue)-ball" }

    static let inventoryPrefix = "ball."
    var inventoryKey: String { Self.inventoryPrefix + rawValue }

    init?(inventoryKey: String) {
        guard inventoryKey.hasPrefix(Self.inventoryPrefix) else { return nil }
        self.init(rawValue: String(inventoryKey.dropFirst(Self.inventoryPrefix.count)))
    }

    var price: Int {
        switch self {
        case .poke, .great, .premier: return PokemonBalance.Price.ballBasic
        case .beast, .dream, .cherish: return PokemonBalance.Price.ballRare
        case .master: return PokemonBalance.Price.ballMaster
        default: return PokemonBalance.Price.ballSpecial
        }
    }
}
