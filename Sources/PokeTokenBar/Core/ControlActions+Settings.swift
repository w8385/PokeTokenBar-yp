import Foundation

/// What the settings, YPoke link, save-file and snapshot actions reach besides the `CompanionStore`. The uploader
/// comes from a closure because the app builds it after the action table.
@MainActor
final class ControlSettings {
    struct Entry {
        let key: String
        let summary: String
        /// The values `set` accepts; empty when the value is free text.
        let allowed: [String]
        var writable = true
        let value: @MainActor () -> String
        /// False when the text is not a valid value.
        let set: @MainActor (String) -> Bool
    }

    let usage: UsageStore
    let uploader: @MainActor () -> PartyUploader?
    let appVersion: String
    let deviceName: String

    init(usage: UsageStore, uploader: @escaping @MainActor () -> PartyUploader?,
         appVersion: String = SettingsView.appVersion, deviceName: String = SettingsView.deviceName) {
        self.usage = usage
        self.uploader = uploader
        self.appVersion = appVersion
        self.deviceName = deviceName
    }

    func entries(_ store: CompanionStore) -> [Entry] {
        var entries = [
            Entry(key: "growth_mode", summary: "What feeds growth: real tokens or active time.",
                  allowed: GrowthMode.allCases.map(\.rawValue),
                  value: { store.growthMode.rawValue },
                  set: { text in GrowthMode(rawValue: text.lowercased()).map(store.setGrowthMode) != nil }),
            Entry(key: "language", summary: "The app language.", allowed: AppLanguage.allCases.map(\.rawValue),
                  value: { store.language.rawValue },
                  set: { [usage] text in
                      guard let language = AppLanguage(rawValue: text.lowercased()) else { return false }
                      store.setLanguage(language)
                      usage.localizationLanguage = language
                      return true
                  }),
            toggle("floating_pet", "The floating pet on the desktop (off is the pet's Hide).",
                   { $0.floatingPetEnabled }, { $0.floatingPetEnabled = $1 }),
            toggle("pet_faces_back", "Always show the back sprite.", { $0.alwaysFacesBack }, { $0.alwaysFacesBack = $1 }),
            toggle("agent_activity", "Show what the coding agents are doing next to the pet.",
                   { $0.floatingPetAgentActivity }, { $0.floatingPetAgentActivity = $1 }),
        ]
        entries += usage.registeredProviders.map { provider in
            toggle("provider.\(provider.id)", "Track \(provider.displayName).",
                   { $0.isProviderEnabled(provider.id) }, { $0.setProviderEnabled(provider.id, $1) })
        }
        entries += [
            toggle("menu_bar.tokens", "Show today's tokens in the menu bar.", { $0.showTokensInMenu }, { $0.showTokensInMenu = $1 }),
            toggle("menu_bar.cost", "Show today's cost in the menu bar.", { $0.showCostInMenu }, { $0.showCostInMenu = $1 }),
            toggle("menu_bar.growth", "Show the Pokémon's growth percent in the menu bar.",
                   { $0.showGrowthInMenu }, { $0.showGrowthInMenu = $1 }),
            toggle("menu_bar.limit", "Show the limit percent in the menu bar.", { $0.showLimitInMenu }, { $0.showLimitInMenu = $1 }),
            Entry(key: "menu_bar.limit_color", summary: "How the menu bar limit is colored.",
                  allowed: UsageStore.MenuLimitColorMode.allCases.map(\.rawValue),
                  value: { [usage] in usage.menuLimitColorMode.rawValue },
                  set: { [usage] text in
                      guard let mode = UsageStore.MenuLimitColorMode(rawValue: text.lowercased()) else { return false }
                      usage.menuLimitColorMode = mode
                      return true
                  }),
        ]
        if let uploader = uploader() {
            entries += [
                Entry(key: "ypoke_server", summary: "The YPoke bot address, such as http://bot-host:8790; empty clears it.",
                      allowed: [], value: { uploader.serverURL },
                      set: { text in
                          let server = text.trimmingCharacters(in: .whitespacesAndNewlines)
                          guard server.isEmpty || PartyUploader.baseURL(server) != nil else { return false }
                          uploader.serverURL = server
                          return true
                      }),
                Entry(key: "ypoke_token", summary: "Whether a YPoke token is stored. Set it with `ptb token set`.",
                      allowed: [], writable: false, value: { uploader.hasToken ? "set" : "not set" }, set: { _ in false }),
            ]
        }
        return entries
    }

    private func toggle(_ key: String, _ summary: String, _ get: @escaping @MainActor (UsageStore) -> Bool,
                        _ set: @escaping @MainActor (UsageStore, Bool) -> Void) -> Entry {
        Entry(key: key, summary: summary, allowed: ["on", "off"],
              value: { [usage] in get(usage) ? "on" : "off" },
              set: { [usage] text in
                  guard let on = Self.flag(text) else { return false }
                  set(usage, on)
                  return true
              })
    }

    static func flag(_ text: String) -> Bool? {
        switch text.lowercased() {
        case "on", "true": true
        case "off", "false": false
        default: nil
        }
    }

    /// The text of a JSON value: a string as is, a boolean as on or off, a number as written.
    static func text(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        guard let number = value as? NSNumber else { return nil }
        return CFGetTypeID(number) == CFBooleanGetTypeID() ? (number.boolValue ? "on" : "off") : number.stringValue
    }

    func settingsRead(_ store: CompanionStore) -> [String: Any] {
        ["settings": entries(store).map { entry in
            ["key": entry.key, "value": entry.value(), "allowed": entry.allowed, "summary": entry.summary,
             "writable": entry.writable] as [String: Any]
        }]
    }

    func snapshotsRead(_ store: CompanionStore) -> [String: Any] {
        let formatter = ISO8601DateFormatter()
        return ["items": SaveSnapshotManager.listSnapshots(for: store.fileURL).map { snapshot in
            ["id": snapshot.id, "date": formatter.string(from: snapshot.date), "dex_count": snapshot.dexCount,
             "lifetime_tokens": snapshot.lifetimeTokens] as [String: Any]
        }]
    }
}

extension RemoteOpAppliers {
    private typealias Run = @MainActor (ControlSettings, CompanionStore, [String: Any]) -> String?
    private typealias Reply = @MainActor (ControlSettings, CompanionStore, [String: Any]) -> [String: Any]

    /// Settings, the YPoke token, save files and snapshots. Each is `unsupported` until the app hands over its stores.
    static func settingsActions(_ settings: ControlSettings?) -> [ControlAction] {
        func action(_ kind: String, _ summary: String, destructive: Bool = false, run: @escaping Run,
                    result: @escaping Reply = { _, _, _ in [:] }) -> ControlAction {
            ControlAction(kind: kind, summary: summary, destructive: destructive,
                          apply: { [weak settings] store, payload in
                              guard let settings else { return RemoteOpReason.unsupported }
                              guard let object = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any]
                              else { return "invalid" }
                              return run(settings, store, object)
                          },
                          result: { [weak settings] store, payload in
                              guard let settings,
                                    let object = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any]
                              else { return [:] }
                              return result(settings, store, object)
                          })
        }
        return [
            action("settings", "Set one setting: key and value (`ptb settings` lists them).",
                   run: { settings, store, object in
                       guard let key = object["key"] as? String, let text = ControlSettings.text(object["value"]),
                             let entry = settings.entries(store).first(where: { $0.key == key }), entry.writable,
                             entry.set(text)
                       else { return "invalid" }
                       return nil
                   },
                   result: { settings, store, object in
                       let key = object["key"] as? String ?? ""
                       return ["key": key, "value": settings.entries(store).first { $0.key == key }?.value() ?? ""]
                   }),
            action("token_set", "Store the YPoke token (never echoed back).",
                   run: { settings, _, object in
                       guard let uploader = settings.uploader() else { return RemoteOpReason.unsupported }
                       guard let token = object["token"] as? String, uploader.saveToken(token) else { return "invalid" }
                       Task { await uploader.tick() }
                       return nil
                   },
                   result: { _, _, _ in ["token": "set"] }),
            action("token_clear", "Remove the stored YPoke token.",
                   run: { settings, _, _ in
                       guard let uploader = settings.uploader() else { return RemoteOpReason.unsupported }
                       uploader.clearToken()
                       return nil
                   },
                   result: { _, _, _ in ["token": "not set"] }),
            action("save_export", "Write the save to a file, like Settings → Export.",
                   run: { settings, store, object in
                       guard let path = absolutePath(object) else { return "invalid" }
                       if FileManager.default.fileExists(atPath: path), object["overwrite"] as? Bool != true { return "exists" }
                       do {
                           let data = try store.exportedSaveData(appVersion: settings.appVersion, deviceName: settings.deviceName)
                           try data.write(to: URL(fileURLWithPath: path), options: .atomic)
                       } catch {
                           AppLog.write("control: save export failed: \(error)")
                           return "file_error"
                       }
                       return nil
                   },
                   result: { _, _, object in ["path": object["path"] as? String ?? ""] }),
            action("save_import", "Replace the save with a file, like Settings → Import. The old save is backed up.",
                   destructive: true,
                   run: { settings, store, object in
                       guard let path = absolutePath(object) else { return "invalid" }
                       guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return "file_error" }
                       let envelope: SaveEnvelope
                       do { envelope = try SaveTransfer.decode(data) } catch { return "invalid_save" }
                       do {
                           try store.applySave(envelope, todayTokensByProvider: settings.usage.todayTokensByProvider,
                                               todayDate: LocalUsageReader.todayKey(), hasUsageData: settings.usage.hasUsageData)
                       } catch {
                           AppLog.write("control: save import failed: \(error)")
                           return "file_error"
                       }
                       return nil
                   },
                   result: { _, store, _ in summary(store) }),
            action("snapshot_take", "Take a snapshot of the save, like Settings → Create snapshot.",
                   run: { _, store, _ in
                       do { try store.createManualSnapshot() } catch {
                           AppLog.write("control: snapshot failed: \(error)")
                           return "file_error"
                       }
                       return nil
                   },
                   result: { _, store, _ in ["id": store.availableSnapshots.first?.id ?? ""] }),
            action("snapshot_restore", "Restore a snapshot by id. The current save is snapshotted first.",
                   destructive: true,
                   run: { settings, store, object in
                       guard let id = object["id"] as? String, !id.isEmpty else { return "invalid" }
                       guard let snapshot = SaveSnapshotManager.listSnapshots(for: store.fileURL).first(where: { $0.id == id })
                       else { return "no_snapshot" }
                       do {
                           try store.restoreSnapshot(snapshot, todayTokensByProvider: settings.usage.todayTokensByProvider,
                                                     todayDate: LocalUsageReader.todayKey(), hasUsageData: settings.usage.hasUsageData)
                       } catch {
                           AppLog.write("control: snapshot restore failed: \(error)")
                           return "file_error"
                       }
                       return nil
                   },
                   result: { _, store, _ in summary(store) }),
        ]
    }

    private static func absolutePath(_ object: [String: Any]) -> String? {
        (object["path"] as? String).flatMap { $0.hasPrefix("/") ? $0 : nil }
    }

    private static func summary(_ store: CompanionStore) -> [String: Any] {
        let summary = store.transferSummary
        return ["dex_count": summary.dexCount, "lifetime_tokens": summary.lifetimeTokens]
    }
}
