import SwiftUI
import XCTest
@testable import PokeTokenBar

/// Segmented controls that share a row with other controls.
@MainActor
final class SegmentedRowWidthTests: XCTestCase {
    /// The popover less the settings content padding and the floating-pet section padding.
    private static let floatingRowWidth: CGFloat = PopoverMetrics.width - Spacing.xl * 2 - Spacing.lg * 2
    /// The tower card row less a four-digit BP button and gaps.
    private static let towerModeBudget: CGFloat = 200

    private func floatingRow(_ language: AppLanguage, isMain: Bool, offered: CGFloat) -> CGSize {
        let suite = TestScratch.suiteName("SegmentedRowWidth")
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let row = FloatingPetMemberRow(layout: FloatingPetLayoutStore(defaults: UserDefaults(suiteName: suite)!),
                                       member: .egg(id: "egg"), isMain: isMain, slot: 6, prefs: .init(),
                                       mainOnly: false, l: L(language))
        return LayoutMeasure.size(row, width: offered)
    }

    func testFloatingPetRowFitsTheSettingsCardInEveryLanguage() {
        for language in AppLanguage.allCases {
            for isMain in [true, false] {
                XCTAssertLessThanOrEqual(floatingRow(language, isMain: isMain, offered: Self.floatingRowWidth).width,
                                         Self.floatingRowWidth, "\(language) main=\(isMain)")
                XCTAssertLessThanOrEqual(floatingRow(language, isMain: isMain, offered: 1).width,
                                         Self.floatingRowWidth - Spacing.xl,
                                         "\(language) main=\(isMain): the two-line row has no spare width")
            }
        }
    }

    func testKoreanAndEnglishFloatingPetRowsStayOnOneLine() {
        for language in [AppLanguage.ko, .en] {
            for isMain in [true, false] {
                let fitted = floatingRow(language, isMain: isMain, offered: Self.floatingRowWidth)
                XCTAssertLessThan(fitted.height, floatingRow(language, isMain: isMain, offered: 1).height,
                                  "\(language) main=\(isMain)")
            }
        }
    }

    func testTowerModeControlLeavesRoomForTheBalanceInEveryLanguage() {
        for language in AppLanguage.allCases {
            let picker = TowerModePicker(selection: .constant(.entry), l: L(language))
            XCTAssertLessThanOrEqual(LayoutMeasure.size(picker).width, Self.towerModeBudget, "\(language)")
        }
    }
}
