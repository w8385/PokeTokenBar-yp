import SwiftUI
import XCTest
@testable import PokeTokenBar

private struct DefaultBallProvider: PokeProviding {
    func line(baseSpeciesID: Int) async throws -> EvoLine {
        EvoLine(baseID: 4, tree: EvoNode(speciesID: 4, children: []), rarity: .common, names: [4: ["en": "Charmander"]])
    }
    func baseSpeciesIndex() async throws -> [BaseSpecies] { [] }
    func baseSpecies(id: Int) async throws -> BaseSpecies? { nil }
}

@MainActor
final class DefaultBallTests: XCTestCase {
    nonisolated(unsafe) private var paths: [URL] = []
    nonisolated(unsafe) private var suites: [String] = []
    override func tearDown() {
        for path in paths { try? FileManager.default.removeItem(at: path) }
        for suite in suites { UserDefaults.standard.removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    private func makeStore(_ state: CompanionState) throws -> CompanionStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("default-ball-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        paths.append(dir)
        let file = dir.appendingPathComponent("state.json")
        try JSONEncoder().encode(state).write(to: file)
        let suite = TestScratch.suiteName("default-ball")
        suites.append(suite)
        return CompanionStore(provider: DefaultBallProvider(), clock: { Date(timeIntervalSince1970: 1_800_000_000) },
                              fileURL: file, rng: SeededRNG(seed: 3), dittoDisguiseRollingEnabled: false,
                              defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
    }

    private static func legacyPokeState() -> CompanionState {
        var state = BallSkinTests.partyState(owned: [.poke, .net])
        state.ballSkins = ["g1": "poke", "g2": "net"]
        return state
    }

    // MARK: The Poké Ball is everyone's

    func testAPokemonOrEggWithoutASkinSitsInThePokeBall() throws {
        XCTAssertEqual(BallSkin.standard, .poke)
        let store = try makeStore(BallSkinTests.partyState())
        for id in ["line", "g1", "g2", "egg-a"] { XCTAssertEqual(store.ballSkin(of: id), .poke, id) }
        XCTAssertTrue(store.state.ballSkins.isEmpty)
    }

    func testTheNoSkinChoiceIsThePokeBallInEveryLanguage() throws {
        let store = try makeStore(BallSkinTests.partyState(owned: [.master]))
        XCTAssertEqual(store.ballChoices, [.poke, .master])
        let expected: [AppLanguage: String] = [
            .ko: "몬스터볼", .en: "Poké Ball", .ja: "モンスターボール", .es: "Poké Ball", .fr: "Poké Ball",
            .pt: "Poké Bola", .de: "Pokéball", .ru: "Покебол",
        ]
        XCTAssertEqual(Set(expected.keys), Set(AppLanguage.allCases))
        for (language, name) in expected { XCTAssertEqual(L(language).ballName(store.ballChoices[0]), name) }
    }

    func testPickingThePokeBallTakesTheSkinOffAndNeverStoresIt() throws {
        let store = try makeStore(BallSkinTests.partyState(owned: [.master]))
        XCTAssertFalse(store.setBallSkin(.poke, for: "g1"))
        XCTAssertTrue(store.setBallSkin(.master, for: "g1"))
        XCTAssertTrue(store.setBallSkin(.poke, for: "g1"))
        XCTAssertEqual(store.ballSkin(of: "g1"), .poke)
        XCTAssertTrue(store.state.ballSkins.isEmpty)
    }

    // MARK: Not sold

    func testTheShopNoLongerSellsThePokeBall() throws {
        let store = try makeStore(BallSkinTests.partyState())
        let wallet = store.availableTokens
        XCTAssertFalse(store.shopEntries(in: .ball).contains(.ball(.poke)))
        XCTAssertEqual(store.shopEntries(in: .ball).count, BallSkin.allCases.count - 1)
        XCTAssertTrue(store.shopSearch("poké ball").balls.isEmpty)
        XCTAssertTrue(store.shopSearch("몬스터볼").balls.isEmpty)
        XCTAssertFalse(store.canBuy(.poke))
        XCTAssertFalse(store.buy(.poke))
        XCTAssertEqual(store.availableTokens, wallet)
        XCTAssertNil(store.state.inventory[BallSkin.poke.inventoryKey])
    }

    // MARK: Saves from before

    func testAnOldSaveThatOwnsAndWearsThePokeBallLooksTheSame() throws {
        let store = try makeStore(Self.legacyPokeState())
        XCTAssertEqual(store.ballSkin(of: "g1"), .poke)
        XCTAssertEqual(store.ballSkin(of: "g2"), .net)
        XCTAssertEqual(store.ownedBalls, [.net])
        XCTAssertEqual(store.ballChoices, [.poke, .net])
        XCTAssertEqual(store.state.inventory[BallSkin.poke.inventoryKey], 1)
        XCTAssertEqual(store.state.ballSkins["g1"], "poke")
        XCTAssertFalse(store.setBallSkin(nil, for: "g1"))
    }

    func testAnOldSaveThatOnlyOwnsThePokeBallHasNoBallsInTheBag() throws {
        let store = try makeStore(BallSkinTests.partyState(owned: [.poke]))
        XCTAssertTrue(store.ownedBalls.isEmpty)
        XCTAssertFalse(store.bagCategories.contains(.ball))
        XCTAssertEqual(store.ballChoices, [.poke])
    }

    func testASaveWrittenNowStillDecodesWithTheSameSkins() throws {
        let store = try makeStore(Self.legacyPokeState())
        XCTAssertTrue(store.setBallSkin(.poke, for: "g2"))
        store.save()
        let decoded = try JSONDecoder().decode(CompanionState.self, from: Data(contentsOf: store.fileURL))
        XCTAssertEqual(decoded.ballSkins, ["g1": "poke"])
        XCTAssertTrue(decoded.ballSkins.values.allSatisfy { BallSkin(rawValue: $0) != nil })
    }

    // MARK: Drawn as a Poké Ball

    private static let pokeRed = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)

    /// A 30×30 sprite whose middle 18×18, the part a ball sprite fills, is solid red.
    private func pinRedPokeBall() {
        let sprite = NSImage(size: NSSize(width: 30, height: 30), flipped: false) { _ in
            Self.pokeRed.setFill()
            NSRect(x: 6, y: 6, width: 18, height: 18).fill()
            return true
        }
        pinSprite(sprite, at: SpriteLoader.cacheDir.appendingPathComponent("item-poke-ball.png").path as NSString)
    }

    private func redPixels(in bitmap: NSBitmapImageRep) -> Int {
        var count = 0
        for x in 0..<bitmap.pixelsWide {
            for y in 0..<bitmap.pixelsHigh {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if color.redComponent > 0.9, color.greenComponent < 0.2, color.blueComponent < 0.2,
                   color.alphaComponent > 0.9 { count += 1 }
            }
        }
        return count
    }

    private func redPixels<V: View>(_ view: V, size: CGSize) async throws -> Int {
        let host = OffscreenRender.host(view.environment(\.colorScheme, .light), size: size, appearance: .aqua)
        try await OffscreenRender.settle(host)
        return redPixels(in: try OffscreenRender.bitmap(of: host))
    }

    func testAPartyBallWithoutASkinDrawsThePokeBall() async throws {
        pinRedPokeBall()
        let store = try makeStore(BallSkinTests.partyState())
        let side = PartyBallRow.ballSize
        let size = CGSize(width: side, height: side)
        let member = try await redPixels(PartyBall(isMain: false, skin: store.ballSkin(of: "g1")) { EmptyView() }
            .frame(width: side, height: side), size: size)
        let worn = try await redPixels(PartyBall(isMain: false, skin: .poke) { EmptyView() }
            .frame(width: side, height: side), size: size)
        XCTAssertGreaterThan(member, 0)
        XCTAssertEqual(member, worn)
    }

    func testBoxDetailShowsThePokeBallWithoutASkin() async throws {
        pinRedPokeBall()
        let store = try makeStore(BallSkinTests.partyState())
        let red = try await redPixels(BallSkinRow(store: store, id: "g1"), size: CGSize(width: 200, height: 30))
        XCTAssertGreaterThan(red, 0)
    }

    func testThePickersPokeBallRowShowsThePokeBallArt() throws {
        pinRedPokeBall()
        let art = try XCTUnwrap(BallMenuArt.image(.poke))
        XCTAssertEqual(art.size, NSSize(width: BallMenuArt.side, height: BallMenuArt.side))
        let rep = try XCTUnwrap(NSBitmapImageRep(data: try XCTUnwrap(art.tiffRepresentation)))
        XCTAssertGreaterThan(Double(redPixels(in: rep)) / Double(rep.pixelsWide * rep.pixelsHigh), 0.7,
                             "the art is cropped to the ball, not the whole 30×30 sprite")
    }
}
