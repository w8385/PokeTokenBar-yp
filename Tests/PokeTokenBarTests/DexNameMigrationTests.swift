import XCTest
@testable import PokeTokenBar

private actor MigratingNameProvider: PokeProviding {
    var value: EvoLine
    var offline = false
    private(set) var calls = 0
    init(_ names: [Int: [String: String]], offline: Bool = false) {
        value = EvoLine(baseID: 1, tree: EvoNode(speciesID: 1, children: [EvoNode(speciesID: 2, children: [])]),
                        rarity: .common, names: names)
        self.offline = offline
    }
    func configure(names: [Int: [String: String]], offline: Bool = false) {
        value = EvoLine(baseID: 1, tree: value.tree, rarity: .common, names: names)
        self.offline = offline
    }
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        calls += 1
        await Task.yield()
        if offline { throw URLError(.notConnectedToInternet) }
        return value
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
}

@MainActor
final class DexNameMigrationTests: XCTestCase {
    let allNames = [1: ["ko": "이상해씨", "en": "Bulbasaur", "it": "Bulbasaur", "de": "Bisasam"],
                    2: ["ko": "이상해풀", "en": "Ivysaur", "it": "Ivysaur", "de": "Bisaknosp"]]

    private func entry(_ id: String = "old-catch", names: [Int: [String: String]]? = nil) -> DexEntry {
        DexEntry(id: id, baseID: 1, finalID: 2, chainOrder: [1, 2], rarity: .common,
                 caughtAt: Date(timeIntervalSince1970: 123), isShiny: true, nature: .brave,
                 names: names ?? [1: ["en": "Bulbasaur"], 2: ["en": "Ivysaur"]])
    }

    /// A save file as older builds wrote it: names on every entry, `namesVersion` dropped when `legacy`.
    private func fixture(_ entries: [DexEntry], legacy: Bool = true) throws -> URL {
        var state = CompanionState()
        state.dex = entries
        state.language = .ko
        state.usedSinceInstall = 1234567
        state.inventory = ["rareCandy": 3]
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        if legacy {
            json["dex"] = try XCTUnwrap(json["dex"] as? [[String: Any]]).map { row in
                var row = row
                row.removeValue(forKey: "namesVersion")
                return row
            }
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dex-names-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("companion-state.json")
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        return url
    }

    private func savedDexRows(_ url: URL) throws -> [[String: Any]] {
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        return try XCTUnwrap(json["dex"] as? [[String: Any]])
    }

    private func newStore(_ url: URL, _ provider: MigratingNameProvider) -> CompanionStore {
        CompanionStore(provider: provider, fileURL: url)
    }

    func testCompleteOldSaveMovesNamesToTheBookAndTheSaveDropsThem() async throws {
        let entries = ["old-catch", "second-catch"].map { id in
            var entry = entry(id, names: allNames)
            entry.profile = PokemonProfile.generate(seed: 3, instanceID: id)
            return entry
        }
        let url = try fixture(entries, legacy: false)
        let provider = MigratingNameProvider(allNames)
        let store = newStore(url, provider)
        XCTAssertNil(store.state.dex[0].names)
        XCTAssertEqual(store.dexEntryName(store.state.dex[0]), "이상해풀")
        await store.backfillMissingDexNames()
        let callsBeforeSave = await provider.calls
        XCTAssertEqual(callsBeforeSave, 0, "Loading alone moves the names, so opening the dex fetches nothing")
        store.save()

        for row in try savedDexRows(url) {
            XCTAssertNil(row["names"])
            XCTAssertNil(row["namesVersion"])
        }
        XCTAssertEqual(store.state.usedSinceInstall, 1234567)
        XCTAssertEqual(store.state.inventory["rareCandy"], 3)
        XCTAssertEqual(store.state.dex.map(\.id), ["old-catch", "second-catch"])

        let reopened = newStore(url, provider)
        XCTAssertEqual(reopened.dexStoredChainNames(reopened.state.dex[0]), [1: "이상해씨", 2: "이상해풀"])
        await reopened.backfillMissingDexNames()
        let calls = await provider.calls
        XCTAssertEqual(calls, 0, "Names from a complete old save need no lookup")
    }

    func testLegacyNamedEntriesRefreshAllLanguagesOnceAndPreserveProgress() async throws {
        let url = try fixture([entry(), entry("second-catch")])
        let provider = MigratingNameProvider(allNames)
        let store = newStore(url, provider)
        let old = try XCTUnwrap(store.state.dex.first)
        XCTAssertEqual(store.dexStoredChainNames(old)?[1], "Bulbasaur")
        XCTAssertTrue(store.needsSpeciesNames(1), "App-languages-only names are looked up again")
        await store.backfillMissingDexNames()
        XCTAssertEqual(store.state.dex.count, 2)
        XCTAssertEqual(store.state.dex[0].caughtAt, old.caughtAt)
        XCTAssertEqual(store.state.dex[0].nature, old.nature)
        XCTAssertFalse(store.needsSpeciesNames(1) || store.needsSpeciesNames(2))
        XCTAssertEqual(store.dexStoredChainNames(store.state.dex[0])?[1], "이상해씨")
        XCTAssertEqual(PokemonNameLocalization.resolve(try XCTUnwrap(store.speciesNames(2)), preferredCodes: ["it"]), "Ivysaur")
        _ = await store.dexResolveChainNames(old) // A mounted row can still hold its old value.
        await store.backfillMissingDexNames()
        let calls = await provider.calls
        XCTAssertEqual(calls, 1, "Duplicate catches and stale row values must reuse the refreshed names")

        let restored = newStore(url, provider)
        restored.setLanguage(.pt) // No Portuguese names in the API response: English is complete fallback.
        await restored.backfillMissingDexNames()
        XCTAssertEqual(restored.dexStoredChainNames(restored.state.dex[0])?[1], "Bulbasaur")
        let restoredCalls = await provider.calls
        XCTAssertEqual(restoredCalls, 1, "Absent translation is not an expired cache")
    }

    func testOfflineLegacyNamesRemainVisibleAndRetryAfterRecovery() async throws {
        let url = try fixture([entry()])
        let provider = MigratingNameProvider(allNames, offline: true)
        let store = newStore(url, provider)
        let fallback = await store.dexResolveChainNames(store.state.dex[0])
        XCTAssertEqual(fallback, [1: "Bulbasaur", 2: "Ivysaur"])
        XCTAssertTrue(store.needsSpeciesNames(1))
        await provider.configure(names: allNames)
        await store.backfillMissingDexNames()
        XCTAssertEqual(store.dexStoredChainNames(store.state.dex[0])?[2], "이상해풀")
        XCTAssertFalse(store.needsSpeciesNames(2))
    }

    func testSimultaneouslyMountedCatchRowsShareOneRequest() async throws {
        let url = try fixture([entry(), entry("second-catch")])
        let provider = MigratingNameProvider(allNames)
        let store = newStore(url, provider)
        async let a = store.dexResolveChainNames(store.state.dex[0])
        async let b = store.dexResolveChainNames(store.state.dex[1])
        let names = await (a, b)
        XCTAssertEqual(names.0, names.1)
        XCTAssertEqual(names.0[1], "이상해씨")
        let calls = await provider.calls
        XCTAssertEqual(calls, 1)
    }

    func testPartialResponsePreservesOldNamesWithoutMarkingThemComplete() async throws {
        let url = try fixture([entry()])
        let provider = MigratingNameProvider([1: allNames[1]!])
        let store = newStore(url, provider)
        await store.backfillMissingDexNames()
        XCTAssertEqual(store.dexStoredChainNames(store.state.dex[0]), [1: "이상해씨", 2: "Ivysaur"])
        XCTAssertTrue(store.needsSpeciesNames(2))
        await provider.configure(names: allNames)
        await store.backfillMissingDexNames()
        XCTAssertFalse(store.needsSpeciesNames(2))
        XCTAssertEqual(store.speciesNames(2)?["it"], "Ivysaur")
    }

    func testPartialNamesNeverReplaceCompleteOnes() {
        var book = SpeciesNameBook()
        book.learn(1, ["en": "Bulbasaur", "ko": "이상해씨"], complete: true)
        book.learn(1, ["en": "Old"], complete: false)
        XCTAssertEqual(book.names[1], ["en": "Bulbasaur", "ko": "이상해씨"])
        XCTAssertFalse(book.partial.contains(1))
        book.learn(2, ["en": "Ivysaur"], complete: false)
        book.learn(2, [:], complete: true)
        XCTAssertTrue(book.partial.contains(2))
        book.learn(2, ["ko": "이상해풀"], complete: true)
        XCTAssertEqual(book.names[2], ["en": "Ivysaur", "ko": "이상해풀"])
        XCTAssertFalse(book.partial.contains(2))
    }

    func testNewRecordsLeaveTheirNamesInTheBookNotTheSave() throws {
        let url = try fixture([])
        let store = newStore(url, MigratingNameProvider(allNames, offline: true))
        store.state.dex.append(entry(names: allNames))
        store.save()
        XCTAssertNil(try savedDexRows(url).first?["names"])
        XCTAssertNil(store.state.dex[0].names)
        XCTAssertEqual(CompanionStore.loadSpeciesNameBook(for: url).names[2]?["ko"], "이상해풀")
    }

    func testUnwritableBookKeepsNamesInTheSave() throws {
        let url = try fixture([entry(names: allNames)], legacy: false)
        try FileManager.default.createDirectory(at: CompanionStore.speciesNameBookURL(for: url),
                                                withIntermediateDirectories: true)
        let store = newStore(url, MigratingNameProvider(allNames, offline: true))
        store.save()
        XCTAssertNotNil(try savedDexRows(url).first?["names"], "Names stay in the save until the book is on disk")
        XCTAssertEqual(store.dexEntryName(store.state.dex[0]), "이상해풀")

        try FileManager.default.removeItem(at: CompanionStore.speciesNameBookURL(for: url))
        store.save()
        XCTAssertEqual(CompanionStore.loadSpeciesNameBook(for: url).names[2]?["de"], "Bisaknosp",
                       "The next save writes the book it could not write before")
        XCTAssertNil(try savedDexRows(url).first?["names"])
    }

    func testExportCarriesNamesAndAnImportShowsThemOffline() throws {
        let source = newStore(try fixture([entry(names: allNames)], legacy: false),
                              MigratingNameProvider(allNames, offline: true))
        source.save()
        let envelope = try SaveTransfer.decode(source.exportedSaveData(appVersion: "3.0.0", deviceName: "Old Mac"))
        XCTAssertEqual(envelope.state.dex[0].names?[2]?["de"], "Bisaknosp")
        XCTAssertEqual(envelope.state.dex[0].namesVersion, DexEntry.currentNamesVersion,
                       "Older builds take exported names as complete and skip the lookup")

        let targetURL = try fixture([])
        let target = newStore(targetURL, MigratingNameProvider(allNames, offline: true))
        try target.applySave(envelope, todayTokensByProvider: [:], todayDate: "", hasUsageData: false)
        XCTAssertEqual(target.dexEntryName(target.state.dex[0]), "이상해풀")
        XCTAssertNil(try savedDexRows(targetURL).first?["names"])
        XCTAssertFalse(target.needsSpeciesNames(1))
    }

    func testEmptyBookOfflineShowsNumbersThenTheSpeciesIndex() async throws {
        let url = try fixture([entry()], legacy: false)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        json["dex"] = try savedDexRows(url).map { row in
            var row = row
            row.removeValue(forKey: "names")
            return row
        }
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        let store = newStore(url, MigratingNameProvider(allNames, offline: true))
        XCTAssertEqual(store.dexEntryName(store.state.dex[0]), "#2")
        let offline = await store.dexResolveChainNames(store.state.dex[0])
        XCTAssertEqual(offline, [1: "#1", 2: "#2"])
        XCTAssertEqual(store.collectedDexSpecies(groupForms: true).map(\.name), ["#1", "#2"])

        store.speciesIndex = SpeciesIndex(entries: [try SpeciesFacts.indexEntry(2)])
        XCTAssertEqual(store.dexEntryName(store.state.dex[0]), "이상해풀")
        XCTAssertFalse(store.needsSpeciesNames(2))
    }

    func testEveryReaderUsesTheBook() async throws {
        var owned = entry(names: allNames)
        owned.profile = PokemonProfile.generate(seed: 5, instanceID: owned.id)
        let url = try fixture([owned], legacy: false)
        let store = newStore(url, MigratingNameProvider(allNames, offline: true))
        store.save()
        let record = store.state.dex[0]
        XCTAssertEqual(store.filteredBattleCandidates(query: "Bisaknosp").map(\.id), [record.id],
                       "Battle picker search reads every language")
        XCTAssertEqual(store.filteredBattleCandidates().compactMap { store.battleSpecies(for: $0)?.names?["de"] },
                       ["Bisaknosp"])
        XCTAssertNil(record.names)
        XCTAssertEqual(store.dexEntryName(record), "이상해풀")
        XCTAssertEqual(store.collectedDexSpecies(groupForms: true).map(\.name), ["이상해씨", "이상해풀"])
        XCTAssertEqual(store.dexStoredChainNames(record), [1: "이상해씨", 2: "이상해풀"])
        XCTAssertEqual(store.filteredBoxIndividuals(query: "Bisaknosp").map(\.id), [record.id],
                       "Box search reads every language")
        XCTAssertEqual(store.filteredBoxIndividuals(query: "Bisasam").map(\.id), [record.id],
                       "An earlier species of the chain matches too")
        XCTAssertEqual(store.filteredBoxIndividuals(query: "없는이름").map(\.id), [])
        XCTAssertEqual(store.dexSearchNames(record).contains("Bisaknosp"), true)
    }
}
