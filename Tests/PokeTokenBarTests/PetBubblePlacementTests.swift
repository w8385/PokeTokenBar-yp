import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct PikachuLine: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 25, tree: EvoNode(speciesID: 25, children: []), rarity: .common, names: [25: ["en": "Pikachu"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

@MainActor
private final class StageMarkRecorder {
    private(set) var marks: [PetStageMark: CGRect] = [:]
    func record(_ marks: [PetStageMark: CGRect]) { self.marks = marks }
}

private struct StageMarkReader<Content: View>: View {
    let content: Content
    let recorder: StageMarkRecorder

    var body: some View {
        content.overlayPreferenceValue(PetStageMarks.self) { marks in
            GeometryReader { proxy in
                let _ = recorder.record(marks.mapValues { proxy[$0] })
                Color.clear
            }
        }
    }
}

/// Speech and emote bubbles hang where the floating pet means them to, read from SwiftUI's layout.
@MainActor
final class PetBubblePlacementTests: XCTestCase {
    private func render<V: View>(_ view: V, size: CGSize,
                                 until ready: @escaping ([PetStageMark: CGRect]) -> Bool) async throws -> [PetStageMark: CGRect] {
        let recorder = StageMarkRecorder()
        let host = OffscreenRender.host(
            StageMarkReader(content: view.frame(width: size.width, height: size.height, alignment: .topLeading),
                            recorder: recorder),
            size: size, appearance: .darkAqua)
        try await OffscreenRender.settle(host) { ready(recorder.marks) }
        return recorder.marks
    }

    private func waitingPet(arrangement: FloatingPetArrangement? = nil) async throws -> (some View, CGFloat) {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("bubble-placement-\(UUID())")
        let sprites = scratch.appendingPathComponent("sprites")
        try FileManager.default.createDirectory(at: sprites, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: scratch) }
        for key in ["25-s", "25-f-s"] { try Self.spritePNG().write(to: sprites.appendingPathComponent("\(key).png")) }
        let suite = TestScratch.suiteName("bubble-placement")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        var state = CompanionState()
        state.installBaselineSet = true
        state.active = MonState(baseID: 25, pathIDs: [25], plannedPathIDs: [25], stageIndex: 0, usedAtStage: 0,
                                rarity: .common, totalForms: 1,
                                profile: PokemonProfile.generate(seed: 5, instanceID: "placement"))
        let file = scratch.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let companion = CompanionStore(provider: PikachuLine(), fileURL: file, defaults: defaults)
        try await waitUntil("the active Pikachu") { companion.representativeSubject.speciesID == 25 }
        let usage = UsageStore(providers: [], statusProvider: NoProviderStatus(), autoRefresh: false, defaults: defaults)
        let crowd = PetCrowd(settle: .seconds(120))
        crowd.configure(order: arrangement?.order ?? [0], motionAllowed: true, active: false)
        let model = arrangement.map { placed in
            let model = FloatingPetArrangementModel()
            model.arrangement = placed
            return model
        }
        crowd.speechOnMain = true
        let agent = FloatingPetAgentModel()
        agent.summary.waiting = .init(label: nil, message: nil)
        let view = FloatingPetView(animated: false, agent: agent, spriteStore: SpriteStore(directory: sprites),
                                   crowd: crowd, arrangement: model)
            .environment(usage).environment(companion)
        return (view, CGFloat(usage.floatingPetSize))
    }

    private func assertSpeechHangsOverTheMainPet(_ marks: [PetStageMark: CGRect], file: StaticString = #filePath,
                                                 line: UInt = #line) throws {
        let speech = try XCTUnwrap(marks[.speech], file: file, line: line)
        let sprite = try XCTUnwrap(marks[.sprite(0)], file: file, line: line)
        XCTAssertFalse(speech.intersects(sprite), "speech \(speech) over sprite \(sprite)", file: file, line: line)
        XCTAssertEqual(sprite.minY - speech.maxY, FloatingPetController.bubbleGap, accuracy: 0.5, file: file, line: line)
        XCTAssertEqual(speech.midX, sprite.midX, accuracy: 0.5, file: file, line: line)
        XCTAssertGreaterThanOrEqual(speech.minY, 0, "the panel clips the bubble's top", file: file, line: line)
    }

    func testSpeechBubbleHangsAboveASoloPetInsideThePanel() async throws {
        let (view, petSize) = try await waitingPet()
        let panel = FloatingPetController.panelSize(petSize: petSize, showingBubble: true)
        let marks = try await render(view, size: panel) { $0[.speech] != nil && $0[.sprite(0)] != nil }
        try assertSpeechHangsOverTheMainPet(marks)
    }

    func testSpeechBubbleHangsAboveTheMainPetInEveryPresetArrangement() async throws {
        let petSize: CGFloat = 96
        for preset in FloatingPetPreset.allCases {
            let placed = FloatingPetArrangement.make(prefs: .init(preset: preset), mainID: nil,
                                                     friendIDs: [nil, nil, nil], petSize: petSize, leftCount: 1)
            let (view, _) = try await waitingPet(arrangement: placed)
            let panel = placed.bounds(showingBubble: true).size
            let marks = try await render(view, size: panel) { $0[.speech] != nil && $0[.sprite(0)] != nil }
            try assertSpeechHangsOverTheMainPet(marks)
        }
    }

    func testEmoteTailRestsOnTheSpritesVisibleTop() async throws {
        let size: CGFloat = 96
        for visibleTop: CGFloat in [0, 40] {
            let crowd = PetCrowd(settle: .seconds(120))
            crowd.configure(order: [0], motionAllowed: true, active: false)
            XCTAssertTrue(crowd.touched(slot: 0))
            let pet = Color.clear.frame(width: size, height: size)
                .preference(key: SpriteVisibleTopKey.self, value: visibleTop)
                .crowdMember(crowd, slot: 0, size: size)
                .padding(.top, 40)
            let marks = try await render(pet, size: CGSize(width: 140, height: 140)) {
                $0[.emote(0)] != nil && $0[.sprite(0)] != nil
            }
            let emote = try XCTUnwrap(marks[.emote(0)])
            let sprite = try XCTUnwrap(marks[.sprite(0)])
            let expectedTop = sprite.minY + CrowdBubble.topOffset(visibleTop: visibleTop, bubbleHeight: emote.height)
            XCTAssertEqual(emote.minY, expectedTop, accuracy: 0.5, "visible top \(visibleTop)")
            XCTAssertGreaterThanOrEqual(emote.minY, sprite.minY, "visible top \(visibleTop)")
        }
    }

    private static func spritePNG() throws -> Data {
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 32, bitsPerSample: 8,
                                                 samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        for x in 4..<28 { for y in 4..<32 { rep.setColor(.systemGreen, atX: x, y: y) } }
        return try XCTUnwrap(rep.representation(using: .png, properties: [:]))
    }
}
