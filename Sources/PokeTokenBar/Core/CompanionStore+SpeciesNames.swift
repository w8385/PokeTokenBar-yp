import Foundation

/// Species names (speciesID → language code → name), kept in a file beside the save so the save carries none.
struct SpeciesNameBook: Codable, Equatable, Sendable {
    var names: [Int: [String: String]] = [:]
    /// Species learned from a save that kept only the app's languages; looked up again once online.
    var partial: Set<Int> = []

    /// A partial source never overwrites a complete entry.
    mutating func learn(_ id: Int, _ incoming: [String: String], complete: Bool) {
        guard !incoming.isEmpty else { return }
        if !complete, names[id] != nil, !partial.contains(id) { return }
        names[id] = (names[id] ?? [:]).merging(incoming) { _, new in new }
        if complete { partial.remove(id) } else { partial.insert(id) }
    }
}

extension CompanionStore {
    static func speciesNameBookURL(for stateURL: URL) -> URL {
        stateURL.deletingPathExtension().appendingPathExtension("species-names.json")
    }

    static func loadSpeciesNameBook(for stateURL: URL) -> SpeciesNameBook {
        (try? Data(contentsOf: speciesNameBookURL(for: stateURL)))
            .flatMap { try? JSONDecoder().decode(SpeciesNameBook.self, from: $0) } ?? SpeciesNameBook()
    }

    /// Every known name of one species: names still on `entry` (a synthesized or not yet saved entry), the book,
    /// then the species index when it is loaded.
    func speciesNames(_ id: Int, of entry: DexEntry? = nil) -> [String: String]? {
        entry?.names?[id] ?? speciesNameBook.names[id] ?? speciesIndex?.entry(id)?.names
    }

    func needsSpeciesNames(_ id: Int) -> Bool {
        if speciesIndex?.entry(id)?.names.isEmpty == false { return false }
        return speciesNameBook.names[id]?.isEmpty != false || speciesNameBook.partial.contains(id)
    }

    /// Moves names that Pokédex entries carry (old saves, imports, new records) into the book and clears them from
    /// the entries. The entries keep them when the book cannot be written, so a failed write loses nothing.
    func absorbDexNames() {
        guard state.dex.contains(where: { $0.names != nil || $0.namesVersion != nil }) else { return }
        var book = speciesNameBook
        for entry in state.dex {
            let complete = entry.namesVersion == DexEntry.currentNamesVersion
            for (id, names) in entry.names ?? [:] { book.learn(id, names, complete: complete) }
        }
        guard storeSpeciesNameBook(book) else { return }
        for index in state.dex.indices {
            state.dex[index].names = nil
            state.dex[index].namesVersion = nil
        }
    }

    func learnSpeciesNames(from line: EvoLine) {
        var book = speciesNameBook
        for (id, names) in line.names { book.learn(id, names, complete: true) }
        storeSpeciesNameBook(book)
    }

    /// The state with names written back onto each entry, as saves carried them before the book, so a save moved
    /// to another Mac or opened by an older build shows names before it is online.
    func stateWithDexNames() -> CompanionState {
        var copy = state
        for index in copy.dex.indices {
            let chain = copy.dex[index].chainOrder
            let names = Dictionary(chain.compactMap { id in speciesNames(id).map { (id, $0) } }) { first, _ in first }
            copy.dex[index].names = names.isEmpty ? nil : names
            copy.dex[index].namesVersion = chain.contains(where: needsSpeciesNames) ? nil : DexEntry.currentNamesVersion
        }
        return copy
    }

    @discardableResult
    private func storeSpeciesNameBook(_ book: SpeciesNameBook) -> Bool {
        if book != speciesNameBook {
            speciesNameBook = book
            speciesNameBookUnwritten = true
        }
        guard speciesNameBookUnwritten else { return true }
        guard let data = try? JSONEncoder().encode(book),
              (try? data.write(to: Self.speciesNameBookURL(for: fileURL), options: .atomic)) != nil else { return false }
        speciesNameBookUnwritten = false
        return true
    }
}
