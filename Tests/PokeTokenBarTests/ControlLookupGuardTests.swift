import XCTest

/// macOS 27.3 backs SwiftUI menu pickers, menus and sliders with no `NSPopUpButton` or `NSSlider`, so a test that
/// looks for one fails, or passes an absence check without looking. `AccessibilityTree` finds them by role.
final class ControlLookupGuardTests: XCTestCase {
    func testNoTestLooksForAPopUpButtonOrSliderAmongTheAppKitViews() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        var offenders: [String] = []
        for name in try FileManager.default.contentsOfDirectory(atPath: tests.path)
        where name.hasSuffix(".swift") && name != "ControlLookupGuardTests.swift" {
            let source = try String(contentsOf: tests.appendingPathComponent(name), encoding: .utf8)
            for (index, line) in source.split(separator: "\n", omittingEmptySubsequences: false).enumerated()
            where line.range(of: #"\b(as[?!]?|is)\s+NS(PopUpButton|Slider)\b"#, options: .regularExpression) != nil {
                offenders.append("\(name):\(index + 1)")
            }
        }
        XCTAssertTrue(offenders.isEmpty, "look the control up with AccessibilityTree: \(offenders)")
    }
}
