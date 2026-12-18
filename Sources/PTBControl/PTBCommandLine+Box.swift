import Foundation

/// Box and Pokémon care commands (`docs/CONTROL.md`): one Pokémon's details, the party, held items, evolution,
/// moves, ball skins, the Bag's candy and stones, and the shop receipt.
extension PTBCommandLine {
    static let boxUsage = """
      pokemon ID                 one Pokémon: moves, held item, evolution, what each action would do
      party add|remove|main ID   put a Box Pokémon in the party, send one back, or make it the main
      party move ID left|right   move a party member one slot
      raise ID                   raise a Box Pokémon (or take the parked line back)
      representative toggle ID | set SPECIES [FORM] | clear
      item equip ID KEY | item unequip ID
      candy ID [N]               Rare Candies on the line Pokémon
      stone ID KEY               an evolution stone from the Bag on the line Pokémon
      evolve ID [--tower NAME]   evolve one that waits, or pick the tower its step asks for
      graduate ID                skip the waiting evolution and graduate (needs --yes)
      moves ID | moves set ID MOVE... | moves choose ID SLOT MOVE | moves swap ID SLOT SLOT
                                 MOVE is a move id; tm:ID marks a TM move
      forget ID SLOT | forget ID --all
                                 forget a chosen move, or all of them (needs --yes)
      ball buy BALL | ball set ID BALL
      undo KEY                   undo a shop-screen purchase while its receipt shows (needs --yes)
      receipt dismiss KEY        close that receipt
    """

    mutating func boxCommand(_ command: String, _ args: [String]) throws {
        switch (command, args.first) {
        case ("pokemon", _):
            guard args.count == 1 else { throw Failure.usage("pokemon ID") }
            try pokemon(args[0])
        case ("party", "add"), ("party", "remove"), ("party", "main"):
            guard args.count == 2 else { throw Failure.usage("party add|remove|main ID") }
            try act("party", ["action": args[0], "id": args[1]], done: "party \(args[0]) \(args[1])")
        case ("party", "move"):
            guard args.count == 3, let by = ["left": -1, "right": 1][args[2]] else {
                throw Failure.usage("party move ID left|right")
            }
            try act("party", ["action": "move", "id": args[1], "by": by], done: "moved \(args[1]) \(args[2])")
        case ("raise", _):
            guard args.count == 1 else { throw Failure.usage("raise ID") }
            try act("raise", ["id": args[0]], done: "raising \(args[0])")
        case ("representative", "toggle"):
            guard args.count == 2 else { throw Failure.usage("representative toggle ID") }
            try act("representative", ["action": "toggle", "id": args[1]], done: "representative toggled")
        case ("representative", "set"):
            guard (2...3).contains(args.count), let species = Int(args[1]) else {
                throw Failure.usage("representative set SPECIES [FORM]")
            }
            var payload: [String: Any] = ["action": "set", "species_id": species]
            if args.count == 3 { payload["form"] = args[2] }
            try act("representative", payload, done: "representative set to #\(species)")
        case ("representative", "clear"):
            try act("representative", ["action": "clear"], done: "representative follows the raised Pokémon")
        case ("item", "equip"):
            guard args.count == 3 else { throw Failure.usage("item equip ID KEY") }
            try act("item", ["action": "equip", "id": args[1], "key": args[2]], done: "\(args[1]) holds \(args[2])")
        case ("item", "unequip"):
            guard args.count == 2 else { throw Failure.usage("item unequip ID") }
            try act("item", ["action": "unequip", "id": args[1]], done: "\(args[1]) holds nothing")
        case ("candy", _):
            guard (1...2).contains(args.count), let count = args.count == 2 ? Int(args[1]) : 1 else {
                throw Failure.usage("candy ID [N]")
            }
            try act("candy", ["id": args[0], "count": count], done: "used \(count) Rare Cand\(count == 1 ? "y" : "ies")")
        case ("stone", _):
            guard args.count == 2 else { throw Failure.usage("stone ID KEY") }
            try act("stone", ["id": args[0], "key": args[1]], done: "used \(args[1])")
        case ("evolve", _):
            try evolve(args)
        case ("graduate", _):
            guard args.count == 1 else { throw Failure.usage("graduate ID") }
            try act("graduate", ["id": args[0]], done: "\(args[0]) graduated")
        case ("moves", _):
            try moves(args)
        case ("forget", _):
            if args.count == 2, args[1] == "--all" {
                try act("forget", ["id": args[0], "all": true], done: "moves back to the defaults")
            } else {
                guard args.count == 2, let slot = Int(args[1]) else { throw Failure.usage("forget ID SLOT | forget ID --all") }
                try act("forget", ["id": args[0], "slot": slot], done: "forgot slot \(slot)")
            }
        case ("ball", "buy"):
            guard args.count == 2 else { throw Failure.usage("ball buy BALL") }
            try act("ball", ["action": "buy", "ball": args[1]], done: "bought a \(args[1]) ball")
        case ("ball", "set"):
            guard args.count == 3 else { throw Failure.usage("ball set ID BALL") }
            try act("ball", ["action": "set", "id": args[1], "ball": args[2]], done: "\(args[1]) is in a \(args[2]) ball")
        case ("undo", _):
            guard args.count == 1 else { throw Failure.usage("undo KEY") }
            try act("undo", ["key": args[0]], done: "purchase of \(args[0]) undone")
        case ("receipt", "dismiss"):
            guard args.count == 2 else { throw Failure.usage("receipt dismiss KEY") }
            try act("receipt", ["key": args[1]], done: "receipt closed")
        default:
            throw Failure.usage("unknown \(command) command; run `ptb --help`")
        }
    }

    private mutating func act(_ kind: String, _ payload: [String: Any], done: String) throws {
        let result = try write(kind, payload)
        try show(result) { _ in "Done: \(done)." }
    }

    private mutating func evolve(_ args: [String]) throws {
        switch args.count {
        case 1:
            try act("evolve", ["id": args[0]], done: "\(args[0]) evolved")
        case 3 where args[1] == "--tower":
            try act("evolve", ["action": "tower", "id": args[0], "tower": args[2]], done: "tower \(args[2]) chosen")
        default:
            throw Failure.usage("evolve ID [--tower NAME]")
        }
    }

    private mutating func moves(_ args: [String]) throws {
        guard let first = args.first else { throw Failure.usage("moves ID | moves set|choose|swap ...") }
        switch first {
        case "set":
            guard args.count >= 3 else { throw Failure.usage("moves set ID MOVE...") }
            let picks = try args.dropFirst(2).map(Self.move)
            let line = try pokemonLine(args[1])
            try act("train", ["action": "moves", "id": args[1], "pokemon_id": line["pokemon_id"] ?? 0,
                               "moves": picks.map(\.id), "machine": picks.filter(\.machine).map(\.id)],
                     done: "moves set")
        case "choose":
            guard args.count == 4, let slot = Int(args[2]) else { throw Failure.usage("moves choose ID SLOT MOVE") }
            let pick = try Self.move(args[3])
            try act("moves", ["action": "choose", "id": args[1], "slot": slot, "move": pick.id, "machine": pick.machine],
                     done: "slot \(slot) is move \(pick.id)")
        case "swap":
            guard args.count == 4, let slot = Int(args[2]), let with = Int(args[3]) else {
                throw Failure.usage("moves swap ID SLOT SLOT")
            }
            try act("moves", ["action": "swap", "id": args[1], "slot": slot, "with": with],
                     done: "swapped slots \(slot) and \(with)")
        default:
            guard args.count == 1 else { throw Failure.usage("moves ID") }
            let line = try pokemonLine(first)
            let moves = line["moves"] as? [String: Any] ?? [:]
            try show(["moves": moves]) { _ in
                let chosen = (moves["chosen"] as? [Int] ?? []).map(String.init)
                return chosen.isEmpty ? "(server defaults)" : chosen.joined(separator: " ")
            }
        }
    }

    /// `85` or `tm:85`.
    private static func move(_ text: String) throws -> (id: Int, machine: Bool) {
        let machine = text.hasPrefix("tm:")
        guard let id = Int(machine ? String(text.dropFirst(3)) : text), id > 0 else {
            throw Failure.usage("`\(text)` is not a move id (tm:ID for a TM move)")
        }
        return (id, machine)
    }

    private func pokemonLine(_ id: String) throws -> [String: Any] {
        guard let line = try get("/v1/pokemon", query: ["id": id])["pokemon"] as? [String: Any] else {
            throw Failure.refused(nil, "\(ControlReason.message(for: "gone")) (gone: \(id))")
        }
        return line
    }

    private mutating func pokemon(_ id: String) throws {
        let line = try pokemonLine(id)
        try show(["pokemon": line]) { _ in Self.pokemonText(line) }
    }

    static func pokemonText(_ line: [String: Any]) -> String {
        func text(_ value: Any?) -> String { value.map { $0 is NSNull ? "-" : "\($0)" } ?? "-" }
        let moves = line["moves"] as? [String: Any] ?? [:]
        let chosen = (moves["chosen"] as? [Int] ?? []).map(String.init)
        let evolution = line["evolution"] as? [String: Any] ?? [:]
        var lines = [
            "\(text(line["name"])) #\(text(line["pokemon_id"])) Lv \(text(line["level"])) · \(text(line["role"])) · id \(text(line["id"]))",
            "Item    \(text(line["item_key"]))   Ball \(text(line["ball"]))",
            "Moves   \(chosen.isEmpty ? "(server defaults)" : chosen.joined(separator: " "))",
            "Evolve  \(evolution["waiting"] as? Bool == true ? "waiting" : "-")",
        ]
        if let towers = evolution["towers"] as? [String], !towers.isEmpty {
            lines.append("Towers  \(towers.joined(separator: ", "))")
        }
        let actions = line["actions"] as? [String: String] ?? [:]
        lines.append("Actions")
        lines += actions.keys.sorted().map { "  \($0.padding(toLength: 22, withPad: " ", startingAt: 0))\(actions[$0] ?? "")" }
        return lines.joined(separator: "\n")
    }
}
