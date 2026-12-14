import XCTest
@testable import PokeTokenBar

private struct DexGateProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: baseSpeciesID, tree: EvoNode(speciesID: baseSpeciesID, children: []), rarity: .common,
                names: [baseSpeciesID: ["en": "Mon"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

@MainActor
final class DexCompletionGateTests: XCTestCase {
    nonisolated(unsafe) private var urls: [URL] = []
    override func tearDown() {
        for url in urls { try? FileManager.default.removeItem(at: url) }
        super.tearDown()
    }

    private let kanto = PokedexRegion.kanto.dexRange

    private func store(_ state: CompanionState) throws -> CompanionStore {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("dex-gate-\(UUID()).json")
        urls.append(url)
        try JSONEncoder().encode(state).write(to: url)
        return CompanionStore(provider: DexGateProvider(), fileURL: url, dittoDisguiseRollingEnabled: false)
    }

    private func entry(_ chain: [Int], shiny: Bool = false, form: PokemonForm? = nil) -> DexEntry {
        DexEntry(baseID: chain[0], finalID: chain[chain.count - 1], chainOrder: chain, rarity: .common,
                 caughtAt: Date(timeIntervalSince1970: 1_000), isShiny: shiny, form: form)
    }

    /// Kanto owned except Mew (#151); the last entry's chain is `lastChain`.
    private func almostKanto(lastChain: [Int] = [150], shiny: Bool = false) -> CompanionState {
        var state = CompanionState()
        state.dex = [entry(Array(kanto.lowerBound...149), shiny: shiny), entry(lastChain, shiny: shiny)]
        return state
    }

    private func kantoAnnounced(_ store: CompanionStore) -> Bool {
        store.state.notifiedDexCompletions.contains(DexBadge.region(.kanto).notificationKey)
            && store.isDexRegionRewarded(.kanto)
    }

    // MARK: what opens the gate

    func testANewDexEntryCompletesTheRegion() throws {
        let s = try store(almostKanto())
        s.save()
        XCTAssertFalse(kantoAnnounced(s))
        s.state.dex.append(entry([151]))
        s.save()
        XCTAssertTrue(kantoAnnounced(s))
    }

    func testAnEvolutionInPlaceCompletesTheRegion() throws {
        let s = try store(almostKanto())
        s.save()
        s.state.dex[1].chainOrder = [150, 151]
        s.save()
        XCTAssertTrue(kantoAnnounced(s))
    }

    func testTheRaisedPokemonEvolvingCompletesTheRegion() throws {
        var state = almostKanto()
        state.active = MonState(baseID: 150, pathIDs: [150, 151], plannedPathIDs: [150, 151], stageIndex: 0,
                                usedAtStage: 0, rarity: .common, totalForms: 2)
        let s = try store(state)
        s.save()
        XCTAssertFalse(kantoAnnounced(s))
        s.state.active?.stageIndex = 1
        s.save()
        XCTAssertTrue(kantoAnnounced(s))
    }

    func testAShinyCompletesTheShinyRegion() throws {
        var state = almostKanto(lastChain: [150, 151], shiny: true)
        state.dex[1].isShiny = false
        let s = try store(state)
        s.save()
        let shinyKanto = DexBadge.regionShiny(.kanto).notificationKey
        XCTAssertFalse(s.state.notifiedDexCompletions.contains(shinyKanto))
        s.state.dex[1].isShiny = true
        s.save()
        XCTAssertTrue(s.state.notifiedDexCompletions.contains(shinyKanto))
    }

    func testADittoRevealCompletesTheShinyRegion() throws {
        var state = CompanionState()
        state.dex = [entry(Array(kanto.lowerBound...150), shiny: true)]
        var ditto = MonState(baseID: 151, pathIDs: [151], plannedPathIDs: [151], stageIndex: 0, usedAtStage: 0,
                             rarity: .common, totalForms: 1, isShiny: true)
        ditto.dittoDisguise = 151
        state.active = ditto
        let s = try store(state)
        s.save()
        let shinyKanto = DexBadge.regionShiny(.kanto).notificationKey
        XCTAssertFalse(s.state.notifiedDexCompletions.contains(shinyKanto))
        s.state.active?.dittoRevealed = true
        s.save()
        XCTAssertTrue(s.state.notifiedDexCompletions.contains(shinyKanto))
    }

    func testTheLastUnownFormCompletesUnown() throws {
        let letters = PokemonForm.forms(speciesID: PokemonForm.unownSpeciesID)
        var state = CompanionState()
        state.dex = letters.dropLast().map { entry([201], form: $0) } + [entry([201], form: letters[0])]
        let s = try store(state)
        s.save()
        XCTAssertFalse(s.state.notifiedDexCompletions.contains(DexBadge.unown.notificationKey))
        s.state.dex[s.state.dex.count - 1].form = letters.last
        s.save()
        XCTAssertTrue(s.state.notifiedDexCompletions.contains(DexBadge.unown.notificationKey))
    }

    func testAnImportThatForgotTheAnnouncementAnnouncesAgain() throws {
        var state = almostKanto()
        state.dex.append(entry([151]))
        let s = try store(state)
        s.save()
        XCTAssertTrue(kantoAnnounced(s))
        s.state.notifiedDexCompletions = []
        s.state.rewardedDexRegions = []
        s.save()
        XCTAssertTrue(kantoAnnounced(s))
    }

    // MARK: what the gate ignores

    func testGrowthItemsNamesAndPartyLeaveTheInputUnchanged() throws {
        var state = almostKanto()
        state.dex[1].profile = PokemonProfile.generate(seed: 1, instanceID: "x")
        let s = try store(state)
        let before = s.dexProgressInput
        s.state.dex[1].profile?.growthTokens += 5_000
        s.state.dex[1].names = [150: ["en": "Mewtwo"]]
        s.state.inventory["rare-candy"] = 4
        s.state.party = [s.state.dex[1].id]
        s.state.usedSinceInstall += 5_000
        XCTAssertEqual(s.dexProgressInput, before)
    }

    func testEveryOwnershipFieldChangesTheInput() throws {
        var state = almostKanto()
        state.active = MonState(baseID: 150, pathIDs: [150, 151], plannedPathIDs: [150, 151], stageIndex: 0,
                                usedAtStage: 0, rarity: .common, totalForms: 2, isShiny: true)
        state.active?.dittoDisguise = 132
        let s = try store(state)
        let base = s.dexProgressInput
        func changes(_ what: String, _ edit: (inout CompanionState) -> Void) {
            let saved = s.state
            edit(&s.state)
            XCTAssertNotEqual(s.dexProgressInput, base, what)
            s.state = saved
        }
        changes("dex count") { $0.dex.append(entry([151])) }
        changes("chain") { $0.dex[1].chainOrder = [150, 151] }
        changes("form") { $0.dex[1].form = PokemonForm(rawValue: "alola") }
        changes("shiny") { $0.dex[1].isShiny = true }
        changes("stage") { $0.active?.stageIndex = 1 }
        changes("active form") { $0.active?.form = PokemonForm(rawValue: "alola") }
        changes("ditto reveal") { $0.active?.dittoRevealed = true }
        changes("notified") { $0.notifiedDexCompletions.insert("x") }
        changes("rewarded") { $0.rewardedDexRegions.insert("x") }
    }
}
