import Foundation

/// `ptb eggs`, `egg buy`, `scout`, `prize hatch` and the Home buttons (`docs/CONTROL.md`).
extension PTBCommandLine {
    static let eggsUsage = """
      eggs                       the egg, the queue, hatched since the last open, tickets
      egg buy [TIER] [N]         buy N eggs (TIER plain, uncommon or rare)
      scout draw [TICKET] [N]    draw offers for the next N tickets
      scout pick [TICKET] ROW=SPECIES...
                                 pick one offer per row; rows left out take the default
      scout auto [TICKET] [N]    draw and take the default pick of N tickets
      prize hatch KEY            hatch a prize egg (shiny-egg:150 or 150)
      pet [N]                    pet up to 100 times
      pray                       pray over the egg
      turn flip|spin             the gesture an evolution asks for
      keep waiting               keep a stuck Pokémon raised
      hint dismiss               dismiss the idle token hint
      hatched [--dismiss]        Pokémon hatched while the popover was closed
    """

    mutating func eggsCommand(_ command: String, _ args: [String]) throws {
        switch (command, args.first) {
        case ("eggs", _): try show(get("/v1/eggs"), Self.eggsText)
        case ("egg", "buy"): try eggBuy(Array(args.dropFirst()))
        case ("scout", "draw"): try scoutDraw(Array(args.dropFirst()))
        case ("scout", "pick"): try scoutPick(Array(args.dropFirst()))
        case ("scout", "auto"): try scoutAuto(Array(args.dropFirst()))
        case ("prize", "hatch"): try prizeHatch(Array(args.dropFirst()))
        case ("pet", _): try pet(args)
        case ("pray", nil): try simple("pray", [:]) { "Prayed. Prayers: \($0["prayers"] ?? 0)." }
        case ("turn", _): try turn(args)
        case ("keep", "waiting") where args.count == 1: try simple("keep_waiting", [:]) { _ in "Kept waiting." }
        case ("hint", "dismiss") where args.count == 1: try simple("hint_dismiss", [:]) { _ in "Hint dismissed." }
        case ("hatched", nil): try show(get("/v1/eggs"), Self.hatchedText)
        case ("hatched", "--dismiss"), ("hatched", "dismiss"):
            try simple("hatched_dismiss", [:]) { _ in "Hatched card dismissed." }
        default: throw Failure.usage("`\(([command] + args).joined(separator: " "))` is not an egg command")
        }
    }

    private mutating func simple(_ kind: String, _ payload: [String: Any], _ text: ([String: Any]) -> String) throws {
        let response = try write(kind, payload)
        try show(response) { text($0["result"] as? [String: Any] ?? [:]) }
    }

    private mutating func eggBuy(_ args: [String]) throws {
        var words = args
        let tier = words.first.flatMap { Int($0) == nil ? $0 : nil } ?? "plain"
        if Int(words.first ?? "") == nil, !words.isEmpty { words.removeFirst() }
        guard words.count <= 1, let count = words.first.map({ Int($0) }) ?? 1, count > 0 else {
            throw Failure.usage("egg buy [TIER] [N]")
        }
        let shop = try get("/v1/eggs")["shop"] as? [[String: Any]] ?? []
        guard let line = shop.first(where: { $0["tier"] as? String == tier }), let price = line["price"] as? Int else {
            throw Failure.refused(nil, "\(ControlReason.message(for: "not_sold")) (not_sold)")
        }
        try simple("egg_buy", ["tier": tier, "count": count, "price": price]) { result in
            "Bought \(count) \(tier) egg\(count == 1 ? "" : "s") for \(price * count) tokens. "
                + "Wallet: \(result["wallet"] ?? "?"). Waiting in the queue: \(result["queued"] ?? 0)."
        }
    }

    /// A TICKET and a count, either optional: the ticket defaults to the first pool the bag holds.
    private func ticketAndCount(_ args: [String], usage: String) throws -> (ticket: String, count: Int) {
        var words = args
        var ticket: String?
        if let first = words.first, Int(first) == nil {
            ticket = first
            words.removeFirst()
        }
        guard words.count <= 1, let count = words.first.map({ Int($0) }) ?? 1, count > 0 else {
            throw Failure.usage(usage)
        }
        return (try ticket ?? firstTicket { _ in true }, count)
    }

    private func firstTicket(where matches: ([String: Any]) -> Bool) throws -> String {
        let scout = try get("/v1/eggs")["scout"] as? [[String: Any]] ?? []
        guard let ticket = scout.first(where: matches)?["ticket"] as? String else {
            throw Failure.refused(nil, "\(ControlReason.message(for: "no_ticket")) (no_ticket)")
        }
        return ticket
    }

    private mutating func scoutDraw(_ args: [String]) throws {
        let (ticket, count) = try ticketAndCount(args, usage: "scout draw [TICKET] [N]")
        try simple("scout_draw", ["ticket": ticket, "count": count], Self.rowsText)
    }

    private mutating func scoutAuto(_ args: [String]) throws {
        let (ticket, count) = try ticketAndCount(args, usage: "scout auto [TICKET] [N]")
        try simple("scout_auto", ["ticket": ticket, "count": count], Self.pickedText)
    }

    private mutating func scoutPick(_ args: [String]) throws {
        var words = args
        var ticket: String?
        if let first = words.first, !first.contains("=") {
            ticket = first.hasPrefix("scout.") ? String(first.dropFirst(6)) : first
            words.removeFirst()
        }
        var chosen: [Int: Int] = [:]
        for word in words {
            let parts = word.split(separator: "=").map { Int($0) }
            guard parts.count == 2, let row = parts[0], let species = parts[1], row > 0 else {
                throw Failure.usage("scout pick [TICKET] ROW=SPECIES...")
            }
            chosen[row] = species
        }
        guard let last = chosen.keys.max() else { throw Failure.usage("scout pick [TICKET] ROW=SPECIES...") }
        let pool = try ticket ?? firstTicket { !(($0["rows"] as? [Any]) ?? []).isEmpty }
        let scout = try get("/v1/eggs")["scout"] as? [[String: Any]] ?? []
        let rows = scout.first { $0["ticket"] as? String == pool }?["rows"] as? [[String: Any]] ?? []
        let picks = try (1...last).map { row -> Int in
            if let species = chosen[row] { return species }
            guard row <= rows.count, let pick = rows[row - 1]["default"] as? Int else {
                throw Failure.refused(nil, "\(ControlReason.message(for: "not_drawn")) (not_drawn: row \(row))")
            }
            return pick
        }
        try simple("scout_pick", ["ticket": pool, "picks": picks], Self.pickedText)
    }

    private mutating func prizeHatch(_ args: [String]) throws {
        guard args.count == 1, let species = Int(args[0].split(separator: ":").last ?? "") else {
            throw Failure.usage("prize hatch KEY")
        }
        try simple("prize_hatch", ["species_id": species]) { result in
            "Prize egg #\(species) joins the queue. Waiting: \(result["queued"] ?? 0)."
        }
    }

    private mutating func pet(_ args: [String]) throws {
        guard args.count <= 1, let count = args.first.map({ Int($0) }) ?? 1, count > 0 else {
            throw Failure.usage("pet [N]")
        }
        try simple("pet", ["count": count]) { "Petted \(count)× for \($0["xp"] ?? 0) XP." }
    }

    private mutating func turn(_ args: [String]) throws {
        guard args.count == 1, ["flip", "spin"].contains(args[0]) else { throw Failure.usage("turn flip|spin") }
        try simple("turn", ["gesture": args[0]]) { _ in "Done: \(args[0])." }
    }

    // MARK: Text

    static func eggsText(_ object: [String: Any]) -> String {
        var lines: [String] = []
        if let egg = object["egg"] as? [String: Any] {
            let percent = Int(((egg["progress"] as? Double) ?? 0) * 100)
            var line = "Egg      \(egg["tier"] ?? "plain") · \(percent)% · \(egg["tokens_to_hatch"] ?? 0) tokens to hatch"
            if let species = egg["species_id"] as? Int { line += " · #\(species)" }
            if egg["shiny"] as? Bool == true { line += " shiny" }
            lines.append(line)
        } else {
            lines.append("Egg      (none: a Pokémon is being raised)")
        }
        let queue = (object["queue"] as? [[String: Any]] ?? []).map { egg in
            (egg["species_id"] as? Int).map { "#\($0)" } ?? "\(egg["tier"] ?? "plain")"
        }
        lines.append("Queue    " + (queue.isEmpty ? "(empty)" : queue.joined(separator: ", ")))
        lines.append("Hatched  \((object["hatched"] as? [Any])?.count ?? 0) since the last open (ptb hatched)")
        let shop = (object["shop"] as? [[String: Any]] ?? []).map { "\($0["tier"] ?? "?") \($0["price"] ?? "?")" }
        lines.append("Shop     " + shop.joined(separator: " · "))
        let scout = (object["scout"] as? [[String: Any]] ?? []).map { ticket in
            "\(ticket["ticket"] ?? "?") ×\(ticket["count"] ?? 0) (\((ticket["rows"] as? [Any])?.count ?? 0) drawn)"
        }
        lines.append("Tickets  " + (scout.isEmpty ? "(none)" : scout.joined(separator: ", ")))
        let prizes = (object["prize_eggs"] as? [[String: Any]] ?? []).map { "\($0["key"] ?? "?") ×\($0["count"] ?? 0)" }
        if !prizes.isEmpty { lines.append("Prizes   " + prizes.joined(separator: ", ")) }
        var asks: [String] = (object["gestures"] as? [String] ?? []).map { "ptb turn \($0)" }
        if object["stuck"] as? Bool == true { asks.append("ptb keep waiting") }
        if object["idle_hint"] as? Bool == true { asks.append("ptb hint dismiss") }
        if !asks.isEmpty { lines.append("Waiting  " + asks.joined(separator: ", ")) }
        return lines.joined(separator: "\n")
    }

    static func hatchedText(_ object: [String: Any]) -> String {
        let hatched = (object["hatched"] as? [[String: Any]] ?? []).map { record in
            let names = (record["names"] as? [String] ?? []).joined(separator: " → ")
            let shiny = record["shiny"] as? Bool == true ? " shiny" : ""
            return "\(names)\(shiny) · \(record["destination"] ?? "?")"
        }
        return hatched.isEmpty ? "(none)" : hatched.joined(separator: "\n")
    }

    static func rowsText(_ result: [String: Any]) -> String {
        (result["rows"] as? [[String: Any]] ?? []).map { row in
            let offers = (row["offers"] as? [[String: Any]] ?? []).map { offer in
                let id = offer["species_id"] as? Int ?? 0
                let name = offer["name"] as? String ?? "#\(id)"
                return id == row["default"] as? Int ? "\(id) \(name)*" : "\(id) \(name)"
            }
            return "row \(row["row"] ?? "?"): " + offers.joined(separator: ", ")
        }.joined(separator: "\n") + "\n* the default pick; `ptb scout pick ROW=SPECIES` takes another"
    }

    static func pickedText(_ result: [String: Any]) -> String {
        let picked = (result["picked"] as? [Int] ?? []).map { "#\($0)" }.joined(separator: ", ")
        return "Picked \(picked). Tickets left: \(result["tickets_left"] ?? 0). Waiting in the queue: \(result["queued"] ?? 0)."
    }
}
