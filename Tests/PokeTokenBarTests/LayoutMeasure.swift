import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

/// How a production view lays itself out, read from SwiftUI's own layout and not from pixels. The
/// view decides its own `ViewThatFits` branch on the machine that runs the test, so nothing here
/// depends on a pixel budget or on how a font renders. Tests must not read rendered text with
/// OCR; `NoOCRInTestsGuardTests` fails the build when one does.
@MainActor
enum LayoutMeasure {
    private static let unbounded: CGFloat = 100_000

    /// The size `view` takes when offered `width`. `nil` offers unlimited width: the ideal size.
    static func size<V: View>(_ view: V, width: CGFloat? = nil) -> CGSize {
        NSHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: width ?? unbounded, height: unbounded))
    }

    /// Fails when a row of labels that may stack (`ViewThatFits`) overflows `width`, or when any label
    /// wraps. Side by side it must be exactly one line tall; stacked, below three lines.
    static func assertLabelsNeverWrap<V: View>(_ row: V, within width: CGFloat, _ message: String = "",
                                               file: StaticString = #filePath, line: UInt = #line) {
        let ideal = size(row)
        let offered = size(row, width: width)
        XCTAssertLessThanOrEqual(offered.width, width + 0.5,
                                 "\(message) overflows: \(offered.width)pt in \(width)pt",
                                 file: file, line: line)
        if ideal.width <= width + 0.5 {
            XCTAssertEqual(offered.height, ideal.height, accuracy: 0.5,
                           "\(message) fits on one row but is \(offered.height)pt tall, one line is \(ideal.height)pt",
                           file: file, line: line)
        } else {
            XCTAssertLessThan(offered.height, ideal.height * 3,
                              "\(message) stacked but a label wraps: \(offered.height)pt, one line is \(ideal.height)pt",
                              file: file, line: line)
        }
    }
}

@MainActor
enum NativeControls {
    static func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
}

/// What each control is and reads, from SwiftUI's accessibility tree. Which controls get a native view differs
/// between macOS versions, so menus, buttons and sliders are looked up here and not among the AppKit subviews.
@MainActor
enum AccessibilityTree {
    struct Node: CustomStringConvertible {
        let role: NSAccessibility.Role
        /// Title, label and value, whichever of them the control fills.
        let texts: [String]
        var description: String { "\(role.rawValue) \(texts)" }
    }

    struct Screen {
        let host: NSView
        let nodes: [Node]
        func nodes(_ role: NSAccessibility.Role) -> [Node] { nodes.filter { $0.role == role } }
        func has(_ text: String) -> Bool { nodes.contains { $0.texts.contains(text) } }
        func has(_ role: NSAccessibility.Role, _ text: String) -> Bool { nodes(role).contains { $0.texts.contains(text) } }
    }

    /// Renders `view` and reads it once `ready` accepts the tree. An absence check needs `ready` to name
    /// something that is on the screen, or an unbuilt tree would pass it.
    static func screen<V: View>(of view: V, width: CGFloat = PopoverMetrics.contentWidth, height: CGFloat = 700,
                                until ready: (Screen) -> Bool, file: StaticString = #filePath,
                                line: UInt = #line) async throws -> Screen {
        let host = OffscreenRender.host(
            view.frame(width: width).environment(\.colorScheme, .light),
            size: CGSize(width: width, height: height), appearance: .aqua)
        try await OffscreenRender.settle(host)
        // SwiftUI builds the tree only while an assistive client is announced. The switch is process-wide, and a
        // view still laying out under it may never settle, so it is on only for the reads.
        let client = NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")
        let app = NSApplication.shared
        let before = app.accessibilityAttributeValue(client) as? Bool ?? false
        app.accessibilitySetValue(true, forAttribute: client)
        defer { app.accessibilitySetValue(before, forAttribute: client) }
        var screen = Screen(host: host, nodes: [])
        try await OffscreenRender.waitUntil("the accessibility tree to be ready: \(screen.nodes)",
                                            in: host, file: file, line: line) {
            screen = Screen(host: host, nodes: nodes(under: host, depth: 0))
            return ready(screen)
        }
        return screen
    }

    private static func nodes(under element: Any, depth: Int) -> [Node] {
        guard depth < 64, let object = element as? NSObject else { return [] }
        func read(_ name: String) -> Any? {
            let selector = NSSelectorFromString(name)
            return object.responds(to: selector) ? object.perform(selector)?.takeUnretainedValue() : nil
        }
        let texts = ["accessibilityTitle", "accessibilityLabel", "accessibilityValue"].compactMap {
            read($0).map { ($0 as? NSAttributedString)?.string ?? "\($0)" }
        }
        let role = (read("accessibilityRole") as? String).map(NSAccessibility.Role.init(rawValue:))
        let children = read("accessibilityChildren") as? [Any] ?? []
        return (role.map { [Node(role: $0, texts: texts)] } ?? [])
            + children.flatMap { nodes(under: $0, depth: depth + 1) }
    }
}
