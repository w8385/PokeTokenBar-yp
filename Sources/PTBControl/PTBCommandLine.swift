import Foundation

/// The `ptb` command: argument parsing, requests and text output. `main.swift` only wires it to the process.
public struct PTBCommandLine {
    public typealias Send = (ControlRequest) throws -> ControlResponse

    public enum Exit {
        public static let ok: Int32 = 0
        public static let refused: Int32 = 1
        public static let unreachable: Int32 = 2
        public static let usage: Int32 = 64
    }

    public static let usage = """
    usage: ptb [--json] [--yes] [--socket PATH] <command> [args]

    reads:
      status                     wallet, BP, the Pokémon being raised, the egg
      party                      party slots and the battle lineup
      box [QUERY] [--id A,B] [--offset N] [--limit N]
      bag                        what the bag holds
      shop [QUERY]               what the shop sells now
      kinds                      the write actions this app runs

    writes:
      buy KEY [COUNT]            buy at the shop's current price
    \(eggsUsage)
      lineup                     show the lineup
      lineup set ID[@ITEM|@none]...
                                 set the whole lineup; each member keeps its moves
      train ACTION ID [FIELD=VALUE]...
                                 one training action (see docs/CONTROL.md)
      call KIND JSON|-           send any action payload (- reads stdin)
    \(settingsUsage)

    box and Pokémon care:
    \(boxUsage)
    \(battleUsage)

    exit codes: 0 ok, 1 refused, 2 app not reachable, 64 bad usage
    """

    enum Failure: Error {
        case usage(String)
        case refused(ControlResponse?, String)
        case unreachable(String)
    }

    private let send: Send
    private let socketPath: String
    let readStandardInput: () -> Data
    var json = false
    var yes = false
    /// Prints a line at once, for commands that keep running; nil collects it in `printed`.
    var stream: ((String) -> Void)?
    var pause: (Double) -> Void = { Thread.sleep(forTimeInterval: $0) }
    private var output: [String] = []
    private var errors: [String] = []

    public init(socketPath: String, send: @escaping Send,
                readStandardInput: @escaping () -> Data = { FileHandle.standardInput.readDataToEndOfFile() }) {
        self.socketPath = socketPath
        self.send = send
        self.readStandardInput = readStandardInput
    }

    /// The process entry: reads `--socket`, `PTB_SOCKET` and `PTB_STATE_DIR` for the socket path.
    public static func main(arguments: [String], environment: [String: String]) -> (code: Int32, out: String, err: String) {
        var arguments = arguments
        var path = environment["PTB_SOCKET"].flatMap { $0.isEmpty ? nil : $0 }
            ?? ControlProtocol.socketURL(environment: environment).path
        if let index = arguments.firstIndex(of: "--socket") {
            guard index + 1 < arguments.count else { return (Exit.usage, "", "ptb: --socket needs a path\n") }
            path = arguments[index + 1]
            arguments.removeSubrange(index...(index + 1))
        }
        let client = ControlClient(socketPath: path)
        var command = PTBCommandLine(socketPath: path, send: { try client.send($0) })
        command.stream = { FileHandle.standardOutput.write(Data(($0 + "\n").utf8)) }
        let code = command.run(arguments)
        return (code, command.output.map { $0 + "\n" }.joined(), command.errors.map { $0 + "\n" }.joined())
    }

    /// Runs one command and returns its exit code; the text it printed is in `printed` and `printedErrors`.
    public mutating func run(_ arguments: [String]) -> Int32 {
        var rest: [String] = []
        for argument in arguments {
            switch argument {
            case "--json": json = true
            case "--yes", "-y": yes = true
            case "-h", "--help", "help":
                output.append(Self.usage)
                return Exit.ok
            default: rest.append(argument)
            }
        }
        guard let command = rest.first else {
            errors.append(Self.usage)
            return Exit.usage
        }
        do {
            try dispatch(command, Array(rest.dropFirst()))
            return Exit.ok
        } catch Failure.usage(let message) {
            errors.append("ptb: \(message)")
            errors.append("run `ptb --help` for the commands")
            return Exit.usage
        } catch Failure.refused(let response, let message) {
            if json, let response { output.append(String(decoding: response.body, as: UTF8.self)) }
            errors.append("ptb: refused: \(message)")
            return Exit.refused
        } catch Failure.unreachable(let message) {
            errors.append("ptb: \(message)")
            return Exit.unreachable
        } catch {
            errors.append("ptb: \(error)")
            return Exit.unreachable
        }
    }

    public var printed: String { output.joined(separator: "\n") }
    public var printedErrors: String { errors.joined(separator: "\n") }

    // MARK: Commands

    private mutating func dispatch(_ command: String, _ args: [String]) throws {
        switch command {
        case "pokemon", "raise", "representative", "item", "candy", "stone", "evolve", "graduate", "moves", "forget",
             "ball", "undo", "receipt", "party" where !args.isEmpty: try boxCommand(command, args)
        case "status": try show(get("/v1/status"), Self.statusText)
        case "party": try show(get("/v1/party"), Self.partyText)
        case "box": try box(args)
        case "bag": try show(get("/v1/bag"), { Self.lines($0, columns: ["key", "count", "name"]) })
        case "shop": try shop(args)
        case "kinds": try show(get("/v1/kinds"), Self.kindsText)
        case "eggs", "egg", "scout", "prize", "pet", "pray", "turn", "keep", "hint", "hatched": try eggsCommand(command, args)
        case "buy": try buy(args)
        case "lineup": try lineup(args)
        case "train": try train(args)
        case "call": try call(args)
        case "settings", "token", "save", "snapshot": try settingsCommand(command, args)
        case _ where Self.battleCommands.contains(command): try battle(command, args)
        default: throw Failure.usage("unknown command `\(command)`")
        }
    }

    private mutating func box(_ args: [String]) throws {
        var query: [String: String] = [:]
        var words: [String] = []
        var index = 0
        while index < args.count {
            let flag = args[index]
            if ["--id", "--offset", "--limit"].contains(flag) {
                guard index + 1 < args.count else { throw Failure.usage("\(flag) needs a value") }
                query[String(flag.dropFirst(2))] = args[index + 1]
                index += 2
            } else {
                words.append(flag)
                index += 1
            }
        }
        if !words.isEmpty { query["q"] = words.joined(separator: " ") }
        let object = try get("/v1/box", query: query)
        try show(object) { object in
            var text = Self.lines(object, columns: ["id", "pokemon_id", "name", "level", "item_key"])
            let total = object["total"] as? Int ?? 0, offset = object["offset"] as? Int ?? 0
            let shown = (object["items"] as? [Any])?.count ?? 0
            if offset + shown < total { text += "\n… \(offset + shown) of \(total); next page: --offset \(offset + shown)" }
            return text
        }
    }

    private mutating func shop(_ args: [String]) throws {
        var object = try get("/v1/shop")
        let text = args.joined(separator: " ").lowercased()
        if !text.isEmpty, let items = object["items"] as? [[String: Any]] {
            object["items"] = items.filter { item in
                ["key", "name", "category", "category_name"].contains { ((item[$0] as? String) ?? "").lowercased().contains(text) }
            }
        }
        try show(object) { Self.lines($0, columns: ["key", "price", "name", "category_name"]) }
    }

    private mutating func buy(_ args: [String]) throws {
        guard let key = args.first, args.count <= 2 else { throw Failure.usage("buy KEY [COUNT]") }
        guard let count = args.count == 2 ? Int(args[1]) : 1, count > 0 else { throw Failure.usage("COUNT is a whole number") }
        let items = try get("/v1/shop")["items"] as? [[String: Any]] ?? []
        guard let line = items.first(where: { $0["key"] as? String == key }), let price = line["price"] as? Int else {
            throw Failure.refused(nil, "\(ControlReason.message(for: "not_sold")) (not_sold)")
        }
        let result = try write("buy", ["key": key, "count": count, "price": price])
        try show(result) { result in
            let item = result["result"] as? [String: Any] ?? [:]
            return "Bought \(count) × \(line["name"] as? String ?? key) for \(price * count) tokens. Wallet: \(item["wallet"] ?? "?")."
        }
    }

    private mutating func lineup(_ args: [String]) throws {
        guard let sub = args.first else {
            let party = try get("/v1/party")
            return try show(["lineup": party["lineup"] ?? []]) { Self.lines($0, key: "lineup", columns: ["id", "pokemon_id", "name", "level", "item_key"]) }
        }
        guard sub == "set", args.count > 1 else { throw Failure.usage("lineup set ID[@ITEM|@none]...") }
        let picks = args.dropFirst().map { pick -> (id: String, item: String??) in
            let parts = pick.split(separator: "@", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return (pick, nil) }
            return (parts[0], .some(parts[1] == "none" ? nil : parts[1]))
        }
        let box = try get("/v1/box", query: ["id": picks.map(\.id).joined(separator: ","), "limit": "500"])
        let owned = Dictionary((box["items"] as? [[String: Any]] ?? []).compactMap { item in
            (item["id"] as? String).map { ($0, item) }
        }, uniquingKeysWith: { first, _ in first })
        let current = Dictionary((try get("/v1/party")["lineup"] as? [[String: Any]] ?? []).compactMap { member in
            (member["id"] as? String).map { ($0, member) }
        }, uniquingKeysWith: { first, _ in first })
        var members: [[String: Any]] = []
        for pick in picks {
            guard let line = owned[pick.id], let pokemonID = line["pokemon_id"] as? Int else {
                throw Failure.refused(nil, "\(ControlReason.message(for: "gone")) (gone: \(pick.id))")
            }
            let kept = current[pick.id].flatMap { $0["pokemon_id"] as? Int == pokemonID ? $0 : nil }
            let item: String? = pick.item ?? (line["item_key"] as? String)
            members.append(["id": pick.id, "pokemon_id": pokemonID, "moves": kept?["moves"] as? [Int] ?? [],
                            "machine": kept?["machine"] as? [Int] ?? [], "item": item ?? NSNull()])
        }
        let result = try write("lineup", ["members": members])
        try show(result) { _ in "Lineup set: " + picks.map(\.id).joined(separator: ", ") }
    }

    private mutating func train(_ args: [String]) throws {
        guard args.count >= 2 else { throw Failure.usage("train ACTION ID [FIELD=VALUE]...") }
        let action = args[0], id = args[1]
        let box = try get("/v1/box", query: ["id": id])
        guard let line = (box["items"] as? [[String: Any]])?.first, let pokemonID = line["pokemon_id"] as? Int else {
            throw Failure.refused(nil, "\(ControlReason.message(for: "gone")) (gone: \(id))")
        }
        var payload: [String: Any] = ["action": action, "id": id, "pokemon_id": pokemonID]
        for field in args.dropFirst(2) {
            guard let equals = field.firstIndex(of: "=") else { throw Failure.usage("`\(field)` is not FIELD=VALUE") }
            payload[String(field[..<equals])] = Self.value(String(field[field.index(after: equals)...]))
        }
        let result = try write("train", payload)
        try show(result) { _ in "Done: \(action) on \(line["name"] as? String ?? id)." }
    }

    private mutating func call(_ args: [String]) throws {
        guard args.count == 2 else { throw Failure.usage("call KIND JSON|-") }
        let body = args[1] == "-" ? readStandardInput() : Data(args[1].utf8)
        guard let payload = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else {
            throw Failure.usage("the payload is not a JSON object")
        }
        let result = try write(args[0], payload)
        try show(result) { result in
            let fields = result["result"] as? [String: Any] ?? [:]
            return (["ok"] + fields.keys.sorted().map { "\($0): \(fields[$0] ?? "")" }).joined(separator: "\n")
        }
    }

    // MARK: Transport

    mutating func write(_ kind: String, _ payload: [String: Any]) throws -> [String: Any] {
        let kinds = try get("/v1/kinds")["kinds"] as? [[String: Any]] ?? []
        guard let action = kinds.first(where: { $0["kind"] as? String == kind }) else {
            let names = kinds.compactMap { $0["kind"] as? String }.joined(separator: ", ")
            throw Failure.refused(nil, "no action `\(kind)`; this app runs: \(names)")
        }
        if action["destructive"] as? Bool == true, !yes {
            throw Failure.refused(nil, "`\(kind)` cannot be undone; add --yes to run it")
        }
        let body = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        return try exchange(ControlRequest(method: "POST", path: "/v1/actions/\(kind)", body: body))
    }

    func get(_ path: String, query: [String: String] = [:]) throws -> [String: Any] {
        try exchange(ControlRequest(method: "GET", path: path, query: query))
    }

    private func exchange(_ request: ControlRequest) throws -> [String: Any] {
        let response: ControlResponse
        do {
            response = try send(request)
        } catch ControlClient.Failure.notRunning {
            throw Failure.unreachable("PokeTokenBar is not running (no control socket at \(socketPath)). Start the app and retry.")
        } catch {
            throw Failure.unreachable("could not talk to PokeTokenBar at \(socketPath): \(error)")
        }
        guard let api = response.apiVersion else {
            throw Failure.unreachable("\(socketPath) is not a PokeTokenBar control socket, or the app is too old for this ptb. Update PokeTokenBar.")
        }
        guard api >= ControlProtocol.apiVersion else {
            throw Failure.unreachable("PokeTokenBar speaks control API \(api); this ptb needs \(ControlProtocol.apiVersion). Update PokeTokenBar.")
        }
        let object = response.jsonObject ?? [:]
        guard (200..<300).contains(response.status), object["ok"] as? Bool != false else {
            let reason = object["reason"] as? String ?? "http_\(response.status)"
            var message = (object["message"] as? String ?? ControlReason.message(for: reason)) + " (\(reason))"
            if let kinds = object["kinds"] as? [String] { message += "; kinds: " + kinds.joined(separator: ", ") }
            throw Failure.refused(response, message)
        }
        return object
    }

    // MARK: Output

    mutating func show(_ object: [String: Any], _ text: ([String: Any]) -> String) throws {
        if json {
            let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .prettyPrinted])
            output.append(String(decoding: data, as: UTF8.self))
        } else {
            output.append(text(object))
        }
    }

    /// A JSON literal when the text is one (`3`, `[1,2]`, `true`), otherwise the text as a string.
    static func value(_ text: String) -> Any {
        guard let data = text.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              !(parsed is String) else { return text }
        return parsed
    }

    static func lines(_ object: [String: Any], key: String = "items", columns: [String]) -> String {
        let rows = (object[key] as? [[String: Any]] ?? []).map { item in
            columns.map { column in item[column].map { $0 is NSNull ? "-" : "\($0)" } ?? "-" }
        }
        guard !rows.isEmpty else { return "(none)" }
        let widths = columns.indices.map { index in rows.map { $0[index].count }.max() ?? 0 }
        return rows.map { row in
            row.enumerated().map { index, cell in
                index == row.count - 1 ? cell : cell.padding(toLength: widths[index], withPad: " ", startingAt: 0)
            }.joined(separator: "  ")
        }.joined(separator: "\n")
    }

    static func statusText(_ object: [String: Any]) -> String {
        var lines = ["PokeTokenBar \(object["app_version"] as? String ?? "?") · control API \(object["api"] ?? "?")",
                     "Wallet  \(object["wallet"] ?? 0) tokens",
                     "BP      \(object["bp"] ?? 0)"]
        if let active = object["active"] as? [String: Any] {
            let shiny = active["shiny"] as? Bool == true ? " shiny" : ""
            lines.append("Raising \(active["name"] ?? "?") #\(active["pokemon_id"] ?? "?") Lv \(active["level"] ?? "?")\(shiny) (id \(active["id"] ?? "?"))")
        }
        if let egg = object["egg"] as? [String: Any] {
            let percent = Int(((egg["progress"] as? Double) ?? 0) * 100)
            var line = "Egg     \(percent)% · \(egg["tokens_to_hatch"] ?? 0) tokens to hatch"
            if let tier = egg["tier"] as? String { line += " · \(tier)" }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }

    static func partyText(_ object: [String: Any]) -> String {
        let party = (object["party"] as? [[String: Any]] ?? []).map { slot -> String in
            let name = slot["egg"] as? Bool == true ? "(egg)" : "\(slot["name"] ?? "?") Lv \(slot["level"] ?? "?")"
            return "\(slot["slot"] ?? "?")  \(slot["id"] ?? "?")  \(name)"
        }
        let lineup = lines(object, key: "lineup", columns: ["id", "pokemon_id", "name", "level", "item_key"])
        return (["Party"] + (party.isEmpty ? ["(none)"] : party) + ["", "Lineup", lineup]).joined(separator: "\n")
    }

    static func kindsText(_ object: [String: Any]) -> String {
        (object["kinds"] as? [[String: Any]] ?? []).map { kind in
            let flag = kind["destructive"] as? Bool == true ? " [needs --yes]" : ""
            return "\(kind["kind"] ?? "?")  \(kind["summary"] ?? "")\(flag)"
        }.joined(separator: "\n")
    }
}
