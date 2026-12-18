import Foundation
@testable import PTBControl
import SwiftUI
import XCTest
@testable import PokeTokenBar

/// Kanto species the scout rows draw from, with the details the tower team needs.
private struct TerminalShotProvider: PokeProviding, PokemonDetailProviding {
    static let kanto = [1, 4, 7, 25, 133, 143]
    private static let japanese = [25: "ピカチュウ"]

    func baseSpeciesIndex() async throws -> [BaseSpecies] { Self.kanto.map { BaseSpecies(id: $0, captureRate: 45) } }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        var names = SpeciesFacts.byID[baseSpeciesID].map { ["en": $0.en, "ko": $0.ko] } ?? [:]
        names["ja"] = Self.japanese[baseSpeciesID]
        return EvoLine(baseID: baseSpeciesID, tree: EvoNode(speciesID: baseSpeciesID, children: []), rarity: .common,
                       names: [baseSpeciesID: names])
    }
    func pokemonDetails(speciesID: Int) async throws -> PokemonDetails {
        try SpeciesFacts.details(speciesID, abilities: TrainingAbilities.byID[speciesID] ?? [])
    }
}

/// A `ptb` session against the real control router on a temp save, through a temp socket. No live app or save.
@MainActor
struct TerminalShotSession {
    static let commands: [[String]] = [
        ["status"], ["eggs"], ["scout", "auto", "kanto", "3"], ["tower", "fight", "-n", "3"],
        ["settings", "get", "language"],
    ]
    private static let server = "http://bot-host:8790"

    struct Step {
        let arguments: [String]
        let code: Int32
        let out: String
        let err: String
    }

    static func run(language: AppLanguage, test: XCTestCase) async throws -> [Step] {
        let fixture = try TrainingFixture(test)
        var state = TrainingFixture.state(dex: [
            TrainingFixture.graduate("pika", speciesID: 25),
            TrainingFixture.graduate("onix", speciesID: 95),
            TrainingFixture.graduate("pie", speciesID: 10),
        ], inventory: ["scout.kanto": 3], language: language)
        state.tower.entry = ["pika", "onix", "pie"]
        try JSONEncoder().encode(state).write(to: fixture.url)
        let store = CompanionStore(provider: TerminalShotProvider(), clock: { TrainingFixture.now }, fileURL: fixture.url,
                                   rng: SeededRNG(seed: 7), dittoDisguiseRollingEnabled: false, defaults: fixture.defaults)
        store.speciesIndex = SpeciesIndex(entries: try TerminalShotProvider.kanto.map { try SpeciesFacts.indexEntry($0) })
        await store.loadCurrentLine()

        fixture.defaults.set(1, forKey: BattleEntryStore.rentalDefaultsKey)
        let battleEntry = BattleEntryStore(defaults: fixture.defaults)
        let bot = TowerFakeBot()
        bot.replies["/v1/tower/battle"] = (1...3).map { (TowerFixtures.battle(won: true, battle: $0, best: $0, bp: $0), 200) }
        let link: @MainActor () -> GymService.Link? = { GymService.Link(server: Self.server, token: "synthetic") }
        let tower = TowerService(link: link, exchange: bot.exchange, boast: { store.state.tower.boast },
                                 defaults: fixture.defaults, sleep: { _ in },
                                 apply: { run, gain in store.applyTower(run, gain: gain) })
        let uploader = PartyUploader(
            tokenStore: PartyTokenStore(fileURL: fixture.url.deletingLastPathComponent().appendingPathComponent("token")),
            defaults: fixture.defaults, appVersion: "t", exchange: { _ in (Data(), 200) }, fetch: bot.exchange,
            partySource: { [] })
        let control = BattleControl(link: link, tower: tower, uploader: uploader)
        let settings = ControlSettings(usage: UsageStore.offline(providers: [], defaults: fixture.defaults),
                                       uploader: { uploader }, appVersion: "9.9.9", deviceName: "Mac")
        var registry = RemoteOpAppliers.registry(battleEntry: battleEntry, settings: settings)
        for action in RemoteOpAppliers.battleActions(battleEntry: battleEntry, battle: control) {
            registry[action.kind] = action
        }
        let router = ControlRouter(store: store, battleEntry: battleEntry, actions: ControlActions(registry: registry),
                                   appVersion: "9.9.9", settings: settings)

        let socketDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ptb-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: socketDirectory, withIntermediateDirectories: true)
        test.addTeardownBlock { try? FileManager.default.removeItem(at: socketDirectory) }
        let socket = socketDirectory.appendingPathComponent(ControlProtocol.socketName).path
        let server = ControlServer(path: socket) { request in await router.handle(request) }
        try server.start()
        defer { server.stop() }
        var steps: [Step] = []
        for arguments in commands {
            steps.append(await Task.detached {
                var command = PTBCommandLine(socketPath: socket, send: { try ControlClient(socketPath: socket).send($0) })
                command.pause = { _ in }
                let code = command.run(arguments)
                return Step(arguments: arguments, code: code, out: command.printed, err: command.printedErrors)
            }.value)
        }
        return steps
    }
}

/// The session as a terminal would print it: each prompt line, then the command's output.
struct TerminalTranscriptPanel: View {
    let steps: [TerminalShotSession.Step]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("$ ptb " + step.arguments.joined(separator: " "))
                        .foregroundStyle(Color.accentColor)
                    Text(step.out)
                        .foregroundStyle(.primary)
                }
            }
        }
        .font(.ptb(.body, design: .monospaced))
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.lg)
        .ptbCard()
    }
}

extension ReadmeScreenshotTests {
    static let terminalShotWidth: CGFloat = 560

    func testTheTerminalImageSessionRunsEveryCommandCleanly() async throws {
        let steps = try await TerminalShotSession.run(language: .en, test: self)
        XCTAssertEqual(steps.map(\.arguments), TerminalShotSession.commands)
        for step in steps {
            XCTAssertEqual(step.code, PTBCommandLine.Exit.ok, "ptb \(step.arguments.joined(separator: " ")): \(step.err)")
            XCTAssertFalse(step.out.isEmpty, "ptb \(step.arguments.joined(separator: " ")) printed nothing")
        }
        XCTAssertTrue(steps[0].out.contains("Raising Pikachu #25"), steps[0].out)
    }

    func testDrawTerminalCommandsReadmeImage() async throws {
        guard let output = ProcessInfo.processInfo.environment["PTB_README_SHOT_DIR"] else {
            throw XCTSkip("Set PTB_README_SHOT_DIR to draw the README images")
        }
        let dir = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for (language, suffix) in languages {
            let steps = try await TerminalShotSession.run(language: language, test: self)
            try await shot(TerminalTranscriptPanel(steps: steps).padding(PopoverMetrics.padding),
                           "screenshot-terminal-commands\(suffix)", in: dir, height: nil, width: Self.terminalShotWidth)
        }
    }
}
