import SwiftUI
import XCTest
@testable import PokeTokenBar

@MainActor
final class PartySkinBadgeLayoutTests: XCTestCase {
    func testTheBadgeIsTwoFifthsOfTheSlotAtEverySlotSize() {
        for slot: CGFloat in [PartyBallRow.ballSize, 48, 64] {
            let size = LayoutMeasure.size(PartySkinBadge(skin: .master, slot: slot))
            XCTAssertEqual(size.width, slot * 0.4, accuracy: 0.01, "slot \(slot)")
            XCTAssertEqual(size.height, slot * 0.4, accuracy: 0.01, "slot \(slot)")
        }
    }

    func testTheBadgeGrowsWithTheSlot() {
        let small = LayoutMeasure.size(PartySkinBadge(skin: .poke, slot: 32)).width
        let large = LayoutMeasure.size(PartySkinBadge(skin: .poke, slot: 64)).width
        XCTAssertEqual(large, small * 2, accuracy: 0.01)
    }
}
