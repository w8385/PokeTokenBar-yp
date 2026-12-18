import Foundation

/// `ptb` commands for the tower, gyms, coworkers and trades (`docs/CONTROL.md`).
extension PTBCommandLine {
    static let battleCommands: Set<String> = [
        "tower", "tower_quit", "bp_exchange", "rental", "gyms", "gym", "coworker", "trades", "trade", "miracle",
        "miracle_cancel",
    ]

    static let battleUsage = """

    battles and trades:
      tower                      tower runs, BP, entry, auto mode, rentals, BP goods
      tower entry ID [ID [ID]]   set the tower entry
      tower fight [entry|rental] [-n N]
                                 fight up to N battles (stops at a loss), one line each
      tower auto [MODE] [--follow]
                                 turn auto mode on and start it; --follow prints each battle until it stops
      tower auto off [MODE]      turn auto mode off
      tower stop                 stop the auto run now
      tower offer                get the six rentals on offer
      tower pick I J K           pick three rentals by offer index
      tower swap GIVE TAKE       swap team slot GIVE for beaten member TAKE
      tower dismiss              close the last result
      tower boast on|off         let the bot post trophies and long streaks
      tower_quit MODE            end a run (needs --yes)
      bp_exchange KEY [N]        spend Battle Points (needs --yes)
      rental 1|4|7               the lineup's rental when nothing is picked
      gyms                       regions, badges, runs, coworkers to fight
      gym fight ID               fight one gym (or a region's hidden boss)
      gym run REGION elite|hideout
                                 fight the next battle of a run
      coworker ID|NAME           fight a coworker's party; the first win keeps their trophy
      trades                     trade partners, the miracle offer, locked Pokémon
      trade propose COWORKER ID  offer a Pokémon to a coworker
      trade dismiss              close the trade arrival banner
      miracle ID                 post a miracle trade
      miracle_cancel             take the miracle trade down (needs --yes)
    """

    /// How many 429s in a row a fight waits out before it gives up.
    static let rateLimitRetries = 20

    mutating func battle(_ command: String, _ args: [String]) throws {
        do {
            switch command {
            case "tower": try tower(args)
            case "tower_quit": try towerQuit(args)
            case "bp_exchange": try exchange(args)
            case "rental": try rental(args)
            case "gyms": try show(get("/v1/gyms"), Self.gymsText)
            case "gym": try gym(args)
            case "coworker": try coworker(args)
            case "trades": try show(get("/v1/trades"), Self.tradesText)
            case "trade": try trade(args)
            case "miracle": try miracle(args)
            default: try miracleCancel(args)
            }
        } catch Failure.refused(let response, var message) {
            let object = response?.jsonObject ?? [:]
            if let detail = object["detail"] as? String { message += ": \(detail)" }
            if let wait = object["retry_after"] { message += " (retry after \(wait) s)" }
            throw Failure.refused(response, message)
        }
    }

    // MARK: Tower

    private mutating func tower(_ args: [String]) throws {
        guard let sub = args.first else { return try show(get("/v1/tower"), Self.towerText) }
        let rest = Array(args.dropFirst())
        switch sub {
        case "entry":
            guard (1...3).contains(rest.count) else { throw Failure.usage("tower entry ID [ID [ID]]") }
            try show(write("tower", ["action": "entry", "ids": rest])) { _ in "Tower entry: " + rest.joined(separator: ", ") }
        case "fight": try towerFight(rest)
        case "auto": try towerAuto(rest)
        case "stop":
            try show(write("tower", ["action": "stop"])) { result in
                "Stopped auto mode in \((result["result"] as? [String: Any])?["stopped"] ?? "the tower")."
            }
        case "offer", "pick", "swap":
            var payload: [String: Any] = ["action": sub]
            let numbers = rest.compactMap { Int($0) }
            guard numbers.count == rest.count else { throw Failure.usage("tower pick I J K | tower swap GIVE TAKE") }
            switch (sub, numbers.count) {
            case ("offer", 0): break
            case ("pick", 3): payload["indexes"] = numbers
            case ("swap", 2): payload["give"] = numbers[0]; payload["take"] = numbers[1]
            default: throw Failure.usage("tower offer | tower pick I J K | tower swap GIVE TAKE")
            }
            try show(write("tower", payload)) { result in
                Self.rentalText((result["result"] as? [String: Any])?["run"] as? [String: Any] ?? [:])
            }
        case "dismiss":
            try show(write("tower", ["action": "dismiss"])) { _ in "Closed the tower result." }
        case "boast":
            guard rest.count == 1, ["on", "off"].contains(rest[0]) else { throw Failure.usage("tower boast on|off") }
            try show(write("tower", ["action": "boast", "on": rest[0] == "on"])) { _ in "Tower boast \(rest[0])." }
        case "quit": try towerQuit(rest)
        case "exchange": try exchange(rest)
        default: throw Failure.usage("unknown tower command `\(sub)`")
        }
    }

    private mutating func towerFight(_ args: [String]) throws {
        var count = 1
        var words: [String] = []
        var index = 0
        while index < args.count {
            if ["-n", "--count"].contains(args[index]) {
                guard index + 1 < args.count, let number = Int(args[index + 1]), number > 0 else {
                    throw Failure.usage("-n needs a whole number")
                }
                count = number
                index += 2
            } else {
                words.append(args[index])
                index += 1
            }
        }
        guard words.count <= 1 else { throw Failure.usage("tower fight [entry|rental] [-n N]") }
        let mode = try Self.mode(words.first)
        for _ in 0..<count {
            let response = try retrying { try $0.write("tower", ["action": "fight", "mode": mode]) }
            let fight = response["result"] as? [String: Any] ?? [:]
            try emit(response, Self.fightLine(fight))
            if fight["won"] as? Bool != true { break }
        }
    }

    private mutating func towerAuto(_ args: [String]) throws {
        var follow = false
        var on = true
        var word: String?
        for argument in args {
            switch argument {
            case "--follow", "-f": follow = true
            case "off": on = false
            case "on": on = true
            default:
                guard word == nil else { throw Failure.usage("tower auto [entry|rental] [--follow]") }
                word = argument
            }
        }
        let mode = try Self.mode(word)
        guard on else {
            return try show(write("tower", ["action": "auto", "mode": mode, "on": false])) { _ in "Auto mode off for \(mode)." }
        }
        var seen = follow ? Self.lastKey(try get("/v1/tower")) : nil
        let started = try write("tower", ["action": "auto", "mode": mode, "on": true])
        try emit(started, "Auto mode on for \(mode); the app keeps fighting until a loss or `ptb tower stop`.")
        guard follow else { return }
        while true {
            pause(1)
            let state = try get("/v1/tower")
            if let key = Self.lastKey(state), key != seen, let fight = state["last"] as? [String: Any] {
                seen = key
                try emit(state, Self.fightLine(fight))
            }
            guard state["auto_running"] is String else {
                let reason = (state["failure"] as? [String: Any])?["reason"] as? String
                try emit(state, "Auto mode stopped" + (reason.map { " (\($0))" } ?? "") + ".")
                return
            }
        }
    }

    private mutating func towerQuit(_ args: [String]) throws {
        guard args.count == 1 else { throw Failure.usage("tower_quit entry|rental --yes") }
        let mode = try Self.mode(args[0])
        try show(write("tower_quit", ["mode": mode])) { result in
            let run = (result["result"] as? [String: Any])?["run"] as? [String: Any]
            return "Ended the \(mode) run" + (run?["best"].map { "; best \($0)" } ?? "") + "."
        }
    }

    private mutating func exchange(_ args: [String]) throws {
        guard let key = args.first, args.count <= 2 else { throw Failure.usage("bp_exchange KEY [N] --yes") }
        guard let count = args.count == 2 ? Int(args[1]) : 1, count > 0 else { throw Failure.usage("N is a whole number") }
        let goods = try get("/v1/tower")["goods"] as? [[String: Any]] ?? []
        guard let price = goods.first(where: { $0["key"] as? String == key })?["bp"] as? Int else {
            throw Failure.refused(nil, "\(ControlReason.message(for: "not_sold")) (not_sold)")
        }
        try show(write("bp_exchange", ["key": key, "count": count, "bp": price])) { result in
            let done = result["result"] as? [String: Any] ?? [:]
            return "Exchanged \(done["count"] ?? count) × \(key) for \(done["bp_spent"] ?? price * count) BP. BP left: \(done["bp"] ?? "?")."
        }
    }

    // MARK: Lineup rental, gyms, coworkers

    private mutating func rental(_ args: [String]) throws {
        let names = ["bulbasaur": 1, "charmander": 4, "squirtle": 7]
        guard args.count == 1, let species = Int(args[0]) ?? names[args[0].lowercased()] else {
            throw Failure.usage("rental 1|4|7")
        }
        try show(write("rental", ["species": species])) { _ in "Lineup rental: #\(species)." }
    }

    private mutating func gym(_ args: [String]) throws {
        let payload: [String: Any]
        switch (args.first, args.count) {
        case ("fight", 2): payload = ["action": "fight", "gym": args[1]]
        case ("run", 3): payload = ["action": "run", "region": args[1], "run": args[2]]
        default: throw Failure.usage("gym fight ID | gym run REGION elite|hideout")
        }
        let response = try retrying { try $0.write("gym", payload) }
        let fight = response["result"] as? [String: Any] ?? [:]
        var line = fight["summary"] as? String ?? "Done."
        if let step = fight["step"], let steps = fight["steps"] { line = "Step \(step)/\(steps): " + line }
        if let next = fight["next_step"] as? Int { line += "; next step \(next)" }
        try emit(response, line + ".")
    }

    private mutating func coworker(_ args: [String]) throws {
        guard !args.isEmpty else { throw Failure.usage("coworker ID|NAME") }
        let wanted = args.joined(separator: " ")
        let coworkers = try get("/v1/gyms")["coworkers"] as? [[String: Any]] ?? []
        let id = Self.pick(wanted, in: coworkers) ?? wanted
        let response = try retrying { try $0.write("coworker", ["coworker": id]) }
        let fight = response["result"] as? [String: Any] ?? [:]
        try emit(response, (fight["summary"] as? String ?? "Done") + ".")
    }

    // MARK: Trades

    private mutating func trade(_ args: [String]) throws {
        switch (args.first, args.count) {
        case ("dismiss", 1):
            try show(write("trade", ["action": "dismiss"])) { _ in "Closed the trade arrival." }
        case ("propose", 3):
            let partners = try get("/v1/trades")["partners"] as? [[String: Any]] ?? []
            let to = Self.pick(args[1], in: partners) ?? args[1]
            try show(write("trade", ["action": "propose", "to": to, "give": args[2]])) { result in
                let name = (result["result"] as? [String: Any])?["name"] as? String ?? to
                return "Offered \(args[2]) to \(name). The trade finishes once both accept in Slack."
            }
        default: throw Failure.usage("trade propose COWORKER ID | trade dismiss")
        }
    }

    private mutating func miracle(_ args: [String]) throws {
        if args == ["cancel"] { return try miracleCancel([]) }
        let ids = args.first == "post" ? Array(args.dropFirst()) : args
        guard ids.count == 1 else { throw Failure.usage("miracle ID") }
        try show(write("miracle", ["give": ids[0]])) { result in
            let offer = (result["result"] as? [String: Any])?["offer"] as? [String: Any] ?? [:]
            return "Posted \(offer["name"] ?? ids[0]) as a miracle trade until \(offer["expires_at"] ?? "?")."
        }
    }

    private mutating func miracleCancel(_ args: [String]) throws {
        guard args.isEmpty else { throw Failure.usage("miracle_cancel --yes") }
        try show(write("miracle_cancel", [:])) { _ in "Took the miracle trade down." }
    }

    // MARK: Helpers

    /// Waits out the bot's rate limit and sends again; any other refusal goes up.
    private mutating func retrying(_ send: (inout PTBCommandLine) throws -> [String: Any]) throws -> [String: Any] {
        var tries = 0
        while true {
            do {
                return try send(&self)
            } catch Failure.refused(let response, let message) {
                let object = response?.jsonObject ?? [:]
                guard object["reason"] as? String == "rate_limited", tries < Self.rateLimitRetries else {
                    throw Failure.refused(response, message)
                }
                tries += 1
                pause(max((object["retry_after"] as? Double) ?? 3, 0.5))
            }
        }
    }

    /// A line printed now when the command streams, else collected like any other output.
    private mutating func emit(_ object: [String: Any], _ line: String) throws {
        guard let stream else { return try show(object) { _ in line } }
        if json {
            stream(String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self))
        } else {
            stream(line)
        }
    }

    private static func mode(_ word: String?) throws -> String {
        guard let word else { return "entry" }
        guard ["entry", "rental"].contains(word) else { throw Failure.usage("the mode is entry or rental") }
        return word
    }

    /// The id of the line whose id or name is `wanted`.
    private static func pick(_ wanted: String, in lines: [[String: Any]]) -> String? {
        let lower = wanted.lowercased()
        let line = lines.first { $0["id"] as? String == wanted }
            ?? lines.first { ($0["name"] as? String)?.lowercased() == lower }
        return line?["id"] as? String
    }

    private static func lastKey(_ state: [String: Any]) -> String? {
        guard let last = state["last"] as? [String: Any] else { return nil }
        return ["mode", "battle", "won", "streak", "best", "seed"].map { "\(last[$0] ?? "")" }.joined(separator: "/")
    }

    static func fightLine(_ fight: [String: Any]) -> String {
        "\(fight["summary"] ?? "Fought") · streak \(fight["streak"] ?? 0) · BP \(fight["bp"] ?? 0)"
    }

    static func towerText(_ object: [String: Any]) -> String {
        var header = "BP \(object["bp"] ?? 0) · boast \(object["boast"] as? Bool == false ? "off" : "on")"
        let auto = object["auto_modes"] as? [String] ?? []
        if !auto.isEmpty { header += " · auto: " + auto.joined(separator: ", ") }
        if let running = object["auto_running"] as? String { header += " · running: \(running)" }
        var lines = [header]
        if let reason = object["unavailable"] as? String { lines.append("Tower unavailable: \(reason)") }
        let modes = object["modes"] as? [String: Any] ?? [:]
        for mode in ["entry", "rental"] {
            guard let run = modes[mode] as? [String: Any] else { continue }
            var line = "\(mode.padding(toLength: 7, withPad: " ", startingAt: 0)) streak \(run["streak"] ?? 0) · best \(run["best"] ?? 0)"
            if let next = (run["next"] as? [String: Any])?["battle"] { line += " · next battle \(next)" }
            let trophies = run["trophies"] as? [String] ?? []
            if !trophies.isEmpty { line += " · trophies: " + trophies.joined(separator: ", ") }
            lines.append(line)
            if mode == "rental", run["team"] is [Any] || run["offer"] is [Any] { lines.append("        " + rentalText(run)) }
        }
        let entry = (object["entry"] as? [[String: Any]] ?? []).map { "\($0["id"] ?? "?") #\($0["pokemon_id"] ?? "?")" }
        lines.append("Entry: " + (entry.isEmpty ? "(none)" : entry.joined(separator: ", "))
                     + (object["entry_locked"] as? Bool == true ? " (locked by the live run)" : ""))
        if let last = object["last"] as? [String: Any] { lines.append("Last: " + fightLine(last)) }
        if let failure = object["failure"] as? [String: Any] { lines.append("Failure: \(failure["reason"] ?? "?")") }
        return lines.joined(separator: "\n")
    }

    static func rentalText(_ run: [String: Any]) -> String {
        func list(_ key: String) -> String? {
            guard let members = run[key] as? [[String: Any]] else { return nil }
            return members.enumerated().map { "\($0.offset):#\($0.element["pokemon_id"] ?? "?")" }.joined(separator: " ")
        }
        let parts = [("offer", list("offer")), ("team", list("team")), ("beaten", list("beaten"))]
            .compactMap { key, text in text.map { "\(key) \($0)" } }
        return parts.isEmpty ? "(no rentals yet; `ptb tower offer`)" : parts.joined(separator: " · ")
    }

    static func gymsText(_ object: [String: Any]) -> String {
        var lines: [String] = []
        for region in object["regions"] as? [[String: Any]] ?? [] {
            let gyms = region["gyms"] as? [[String: Any]] ?? []
            lines.append("\(region["id"] ?? "?")  \(region["name"] ?? "")  badges \(region["badges"] ?? 0)/\(gyms.count)")
            for gym in gyms {
                lines.append("  \(gym["id"] ?? "?")  \(gym["leader"] ?? "")\(gym["badge"] as? Bool == true ? "  badge" : "")")
            }
            if let hideout = region["hideout"] as? [String: Any] {
                let steps = (hideout["battles"] as? [Any])?.count ?? 0
                lines.append("  hideout  step \(hideout["next_step"] ?? 1)/\(steps)\(hideout["cleared"] as? Bool == true ? "  cleared" : "")")
            }
            if let elite = region["elite"] as? [String: Any] {
                let steps = (elite["battles"] as? [Any])?.count ?? 0
                let state = elite["open"] as? Bool == true ? "step \(elite["next_step"] ?? 1)/\(steps)"
                    : "locked (\(elite["badges_needed"] ?? "?") badges)"
                lines.append("  elite    \(state)\(elite["cleared"] as? Bool == true ? "  cleared" : "")")
            }
            if let hidden = region["hidden"] as? [String: Any] {
                let state = hidden["beaten"] as? Bool == true ? "beaten" : hidden["unlocked"] as? Bool == true ? "open" : "locked"
                lines.append("  hidden   \(hidden["id"] ?? "?")  \(state)")
            }
        }
        let coworkers = object["coworkers"] as? [[String: Any]] ?? []
        lines.append("Coworkers")
        lines.append(coworkers.isEmpty ? "  (none)" : coworkers.map { coworker in
            "  \(coworker["id"] ?? "?")  \(coworker["name"] ?? "")  #\(coworker["pokemon_id"] ?? "?") Lv \(coworker["level"] ?? "?")"
                + (coworker["trophy"] as? Bool == true ? "  trophy" : "")
        }.joined(separator: "\n"))
        return lines.joined(separator: "\n")
    }

    static func tradesText(_ object: [String: Any]) -> String {
        let partners = (object["partners"] as? [[String: Any]])?.map { "\($0["id"] ?? "?") \($0["name"] ?? "")" }
        let miracle = object["miracle"] as? [String: Any] ?? [:]
        let offer = miracle["offer"] as? [String: Any]
        let miracleLine = offer.map { "posted \($0["name"] ?? "?") (\($0["give"] ?? "?")) until \($0["expires_at"] ?? "?")" }
            ?? (miracle["available"] as? Bool == false ? "not run by this bot" : "none")
        var lines = ["Partners: " + (partners.map { $0.isEmpty ? "(none)" : $0.joined(separator: ", ") } ?? "(bot unreachable)"),
                     "Miracle: " + miracleLine]
        let locked = object["locked"] as? [String] ?? []
        lines.append("Locked in trades: " + (locked.isEmpty ? "(none)" : locked.joined(separator: ", ")))
        if let arrival = object["arrival"] as? [String: Any] {
            lines.append("Arrived: \(arrival["name"] ?? "?")" + ((arrival["from"] as? String).map { " from \($0)" } ?? ""))
        }
        return lines.joined(separator: "\n")
    }
}
