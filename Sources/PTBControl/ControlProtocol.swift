import Foundation

/// The local control API's fixed parts, shared by the app's server and the `ptb` CLI (`docs/CONTROL.md`).
public enum ControlProtocol {
    /// Raised when a response shape changes in a way an older `ptb` would misread.
    public static let apiVersion = 1
    /// Sent on every response, so a client can tell this server from anything else on the socket.
    public static let apiHeader = "X-PTB-API"
    public static let socketName = "control.sock"
    /// The host name clients put in the URL; the server ignores it.
    public static let host = "ptb"

    /// `PTB_STATE_DIR` when set, the same override the app's state files use.
    public static func stateDirectory(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        let override = (environment["PTB_STATE_DIR"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !override.isEmpty { return URL(fileURLWithPath: override, isDirectory: true) }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PokeTokenBar", isDirectory: true)
    }

    public static func socketURL(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        stateDirectory(environment: environment).appendingPathComponent(socketName)
    }
}

/// Reason codes the server answers with besides the action reasons (`bot/contract/remote_ops.json`).
public enum ControlReason {
    public static let unknownKind = "unknown_kind"
    public static let notFound = "not_found"
    public static let invalidJSON = "invalid_json"
    public static let badRequest = "bad_request"
    public static let busy = "busy"
    public static let unsupported = "unsupported"

    /// English text for a reason code; an unknown code gets a generic line that still names it.
    public static func message(for reason: String) -> String {
        messages[reason] ?? "The app refused the request (\(reason))."
    }

    public static let messages: [String: String] = [
        unknownKind: "No action of that kind. Run `ptb kinds` for the list.",
        notFound: "No such endpoint.",
        invalidJSON: "The request body is not a JSON object.",
        badRequest: "The request could not be read.",
        busy: "Another action is still running. Try again.",
        unsupported: "This app does not run that action.",
        "invalid": "The payload is missing a field or has a value out of range.",
        "not_sold": "The shop does not sell that now.",
        "price_changed": "The price changed since you looked. Check again and retry.",
        "no_tokens": "Not enough tokens in the wallet.",
        "gone": "That Pokémon is no longer in the Box.",
        "evolved": "That Pokémon changed species since you looked.",
        "trade_locked": "That Pokémon is listed in a trade.",
        "no_item": "The bag does not have the item this needs.",
        "no_machine": "A move needs a TM the bag does not have.",
        "species_clause": "Two members are the same species.",
        "item_clause": "Two members hold the same item.",
        "unchanged": "Nothing would change.",
        "line_parked": "A raised graduate holds the line. Resume the line before adding eggs.",
        "no_ticket": "The bag does not hold that many scout tickets of that kind.",
        "not_drawn": "Those scout rows are not drawn yet. Run `ptb scout draw` first.",
        "not_offered": "That species is not an offer in its scout row.",
        "not_applicable": "That does not apply to this Pokémon.",
        "no_herb": "Egg moves need a Mirror Herb used on this Pokémon first.",
        "no_data": "The app has not loaded the data this needs yet. Open the Pokémon in the app once and retry.",
        "wrong_target": "That item does not work on this Pokémon.",
        "not_ready": "This Pokémon cannot evolve that way yet.",
        "everstone": "This Pokémon holds an Everstone.",
        "night": "This only works during the day.",
        "exists": "A file is already there. Pick another path or add --overwrite.",
        "file_error": "The app could not read or write that file.",
        "invalid_save": "That file is not a PokeTokenBar save.",
        "no_snapshot": "No snapshot has that id. Run `ptb snapshot list`.",
        "no_receipt": "No purchase of that item can be undone now; the shop screen's receipt is gone.",
        "party_full": "The party has no free slot.",
        "pinned": "The main Pokémon, a parked line and eggs stay in their party slots.",
        "hatching": "An egg is hatching or a Ditto is changing. Try again in a moment.",
        "too_many": "That is more than this Pokémon can use now. `ptb pokemon ID` shows `candy_max`.",
        "auto_evolve": "Auto-evolve is on, so the app evolves it by itself.",
        "not_owned": "Your Pokédex does not have that species or form.",
        "no_moves": "This Pokémon uses the server's default moves. Set its moves first with `ptb moves set`.",
        "last_move": "A Pokémon keeps at least one move.",
        "not_linked": "The app is not linked to a YPoke bot. Set it up in Settings → YPoke.",
        "token_rejected": "The YPoke bot rejected the app's token. Link the app again in Settings → YPoke.",
        "unreachable": "The YPoke bot could not be reached. Try again later.",
        "bot_too_old": "The YPoke bot is too old for this. It needs an update.",
        "failed": "The YPoke bot answered with something the app could not read.",
        "rate_limited": "The bot allows one battle every few seconds. Wait `retry_after` seconds and retry.",
        "bot_refused": "The YPoke bot refused; `detail` has its reason.",
        "no_team": "The tower entry needs three owned Pokémon of different species.",
        "team_locked": "A live entry run keeps its team until it ends.",
        "no_rental": "Pick three rentals before a rental battle.",
        "no_offer": "The rental team is already picked.",
        "nothing_to_swap": "No rental swap is open now.",
        "entry_locked": "The tower entry cannot change while an entry run is live.",
        "unknown_opponent": "No gym, run or region with that id.",
        "unknown_coworker": "No coworker with that id on your list now.",
        "locked": "That run is still locked.",
        "no_bp": "Not enough Battle Points.",
        "sold_out": "That cannot be exchanged now (sold out, or a Mega Stone you already have).",
        "raising": "That Pokémon is being raised.",
        "parked": "That line is set aside while a graduate is raised. Resume it first.",
        "fighting": "That Pokémon is in the battle lineup.",
        "arriving": "That Pokémon arrived by trade and has not finished evolving.",
        "pool_full": "That Pokémon is past the newest 2,000 tradable ones, so the bot does not have it.",
        "miracle_unavailable": "The YPoke bot does not run miracle trades.",
    ]
}
