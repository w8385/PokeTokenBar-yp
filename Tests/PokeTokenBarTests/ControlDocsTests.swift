import Foundation
import PTBControl
import XCTest
@testable import PokeTokenBar

/// `docs/CONTROL.md` against the app: every action kind, every reason and the coverage count.
@MainActor
final class ControlDocsTests: XCTestCase {
    private static let doc = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("docs/CONTROL.md")

    private func text() throws -> String { try String(contentsOf: Self.doc, encoding: .utf8) }

    private func section(_ heading: String) throws -> [String] {
        let lines = try text().components(separatedBy: "\n")
        let start = try XCTUnwrap(lines.firstIndex(of: heading), "no \(heading)")
        let rest = lines[(start + 1)...]
        let end = rest.firstIndex { $0.hasPrefix("## ") } ?? lines.endIndex
        return Array(lines[(start + 1)..<end])
    }

    private func commandCells() throws -> [String] {
        try section("## Coverage").filter { $0.hasPrefix("| ") }.dropFirst().map { row in
            row.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.last ?? ""
        }
    }

    private func registryKinds() throws -> [String] {
        let suite = TestScratch.suiteName("ControlDocsTests")
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let battle = BattleEntryStore(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
        return RemoteOpAppliers.registry(battleEntry: battle).keys.sorted()
    }

    func testEveryActionKindHasACoveredRowAndASection() throws {
        let commands = try commandCells()
        let sections = try text().components(separatedBy: "\n")
        for kind in try registryKinds() {
            let spelled = kind.replacingOccurrences(of: "_", with: " ")
            XCTAssertTrue(commands.contains { $0.hasPrefix("`ptb \(kind)") || $0.hasPrefix("`ptb \(spelled)") },
                          "\(kind) has no row in the coverage table")
            XCTAssertTrue(sections.contains("### \(kind)"), "\(kind) has no section under Writes")
        }
    }

    func testTheCoverageLineCountsTheTable() throws {
        let commands = try commandCells()
        let covered = commands.filter { $0.hasPrefix("`ptb ") }.count
        XCTAssertEqual(covered + commands.filter { $0.hasPrefix("not yet") }.count, commands.count,
                       "a row is neither a command nor not yet")
        XCTAssertTrue(try section("## Coverage").contains("Coverage: \(covered) of \(commands.count) actions."),
                      "the coverage line should read \(covered) of \(commands.count)")
    }

    func testEveryReasonIsInTheReasonTable() throws {
        let rows = Set(try section("## Reason codes").compactMap { row -> String? in
            guard row.hasPrefix("| `") else { return nil }
            return row.split(separator: "`").dropFirst().first.map(String.init)
        })
        XCTAssertEqual(Set(ControlReason.messages.keys).subtracting(rows), [])
        XCTAssertEqual(rows.subtracting(ControlReason.messages.keys), [])
    }
}
