import Foundation

/// `ptb settings`, `ptb token`, `ptb save` and `ptb snapshot` (`docs/CONTROL.md`).
extension PTBCommandLine {
    static let settingsUsage = """
      settings                   every setting with its value and allowed values
      settings get KEY
      settings set KEY VALUE     same checks as the Settings screen
      token set                  store the YPoke token; it is read from stdin only
      token clear
      save export PATH [--overwrite]
      save import PATH           replaces the save (needs --yes)
      snapshot take
      snapshot list
      snapshot restore ID        replaces the save (needs --yes)
    """

    mutating func settingsCommand(_ command: String, _ args: [String]) throws {
        switch command {
        case "settings": try settings(args)
        case "token": try token(args)
        case "save": try save(args)
        default: try snapshot(args)
        }
    }

    // MARK: settings

    private mutating func settings(_ args: [String]) throws {
        let object = try get("/v1/settings")
        let entries = object["settings"] as? [[String: Any]] ?? []
        switch args.first {
        case nil:
            try show(object) { _ in
                let rows = entries.map { entry -> [String: Any] in
                    let allowed = (entry["allowed"] as? [String] ?? []).joined(separator: "|")
                    let value = "\(entry["value"] ?? "")"
                    let free = entry["writable"] as? Bool == false ? "(read only)" : "(free text)"
                    return ["key": entry["key"] ?? "", "value": value.isEmpty ? "-" : value, "allowed": allowed.isEmpty ? free : allowed]
                }
                return Self.lines(["items": rows], columns: ["key", "value", "allowed"])
            }
        case "get":
            guard args.count == 2 else { throw Failure.usage("settings get KEY") }
            let entry = try Self.setting(args[1], in: entries)
            try show(entry) { "\($0["key"] ?? "")  \($0["value"] ?? "")" }
        case "set":
            guard args.count == 3 else { throw Failure.usage("settings set KEY VALUE") }
            let entry = try Self.setting(args[1], in: entries)
            let allowed = entry["allowed"] as? [String] ?? []
            if entry["writable"] as? Bool == false {
                throw Failure.refused(nil, "`\(args[1])` cannot be set here. \(entry["summary"] ?? "")")
            }
            let result: [String: Any]
            do {
                result = try write("settings", ["key": args[1], "value": args[2]])
            } catch Failure.refused(let response, let message) {
                guard response?.jsonObject?["reason"] as? String == "invalid", !allowed.isEmpty else {
                    throw Failure.refused(response, message)
                }
                throw Failure.refused(response, "\(message); allowed for \(args[1]): \(allowed.joined(separator: ", "))")
            }
            try show(result) { _ in "\(args[1]) = \((result["result"] as? [String: Any])?["value"] ?? args[2])" }
        default:
            throw Failure.usage("settings [get KEY | set KEY VALUE]")
        }
    }

    private static func setting(_ key: String, in entries: [[String: Any]]) throws -> [String: Any] {
        guard let entry = entries.first(where: { $0["key"] as? String == key }) else {
            let keys = entries.compactMap { $0["key"] as? String }.joined(separator: ", ")
            throw Failure.refused(nil, "no setting `\(key)`; settings: \(keys)")
        }
        return entry
    }

    // MARK: token

    /// The token comes from stdin so it never shows in `ps`, shell history or this process's arguments.
    private mutating func token(_ args: [String]) throws {
        switch args {
        case ["set"]:
            let token = String(decoding: readStandardInput(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else { throw Failure.usage("token set reads the token from stdin: pbpaste | ptb token set") }
            try show(write("token_set", ["token": token])) { _ in "YPoke token saved." }
        case ["clear"]:
            try show(write("token_clear", [:])) { _ in "YPoke token cleared." }
        default:
            throw Failure.usage("token set (token on stdin, no argument) | token clear")
        }
    }

    // MARK: save and snapshot

    private mutating func save(_ args: [String]) throws {
        var args = args
        let overwrite = args.contains("--overwrite")
        args.removeAll { $0 == "--overwrite" }
        guard args.count == 2, ["export", "import"].contains(args[0]) else {
            throw Failure.usage("save export PATH [--overwrite] | save import PATH")
        }
        let path = Self.absolute(args[1])
        if args[0] == "export" {
            let result = try write("save_export", ["path": path, "overwrite": overwrite])
            try show(result) { _ in "Saved to \(path)." }
        } else {
            let result = try write("save_import", ["path": path])
            try show(result) { Self.replaced($0, "Imported \(path)") }
        }
    }

    private mutating func snapshot(_ args: [String]) throws {
        switch args.first {
        case "take" where args.count == 1:
            try show(write("snapshot_take", [:])) { "Snapshot \(($0["result"] as? [String: Any])?["id"] ?? "") taken." }
        case "list" where args.count == 1:
            try show(get("/v1/snapshots")) { Self.lines($0, columns: ["id", "date", "dex_count", "lifetime_tokens"]) }
        case "restore" where args.count == 2:
            try show(write("snapshot_restore", ["id": args[1]])) { Self.replaced($0, "Restored \(args[1])") }
        default:
            throw Failure.usage("snapshot take | snapshot list | snapshot restore ID")
        }
    }

    /// The app works from its own folder, so a relative path would land somewhere else.
    private static func absolute(_ path: String) -> String {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL.path
    }

    private static func replaced(_ response: [String: Any], _ prefix: String) -> String {
        let result = response["result"] as? [String: Any] ?? [:]
        return "\(prefix): \(result["dex_count"] ?? 0) Pokémon in the Dex, \(result["lifetime_tokens"] ?? 0) lifetime tokens."
    }
}
