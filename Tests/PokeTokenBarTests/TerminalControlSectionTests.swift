import AppKit
import SwiftUI
import XCTest
@testable import PokeTokenBar

@MainActor
final class TerminalControlSectionTests: XCTestCase {
    private func bundle(withHelper: Bool) throws -> Bundle {
        let app = FileManager.default.temporaryDirectory.appendingPathComponent("ptb-\(UUID().uuidString).app")
        let helpers = app.appendingPathComponent("Contents/Helpers", isDirectory: true)
        try FileManager.default.createDirectory(at: helpers, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: app) }
        if withHelper {
            let helper = helpers.appendingPathComponent("ptb")
            try Data("#!/bin/sh\n".utf8).write(to: helper)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
        }
        return try XCTUnwrap(Bundle(url: app))
    }

    func testTheBundledHelperGivesAQuotedLinkLine() throws {
        let bundle = try bundle(withHelper: true)
        let command = try XCTUnwrap(TerminalControlCommand.bundled(in: bundle))
        XCTAssertEqual(command.helper.lastPathComponent, "ptb")
        XCTAssertEqual(command.linkLine, "ln -s \"\(bundle.bundleURL.path)/Contents/Helpers/ptb\" /usr/local/bin/ptb")
    }

    func testABundleWithoutTheHelperHasNoCommand() throws {
        XCTAssertNil(TerminalControlCommand.bundled(in: try bundle(withHelper: false)))
    }

    func testTheSectionWrapsItsTextAtTheSettingsWidthInEveryLanguage() throws {
        let command = TerminalControlCommand(helper: URL(fileURLWithPath: "/Applications/PokeTokenBar.app/Contents/Helpers/ptb"))
        let width = PopoverMetrics.width - 32
        for language in AppLanguage.allCases {
            for shown in [command, nil] {
                let controller = NSHostingController(rootView: TerminalControlSection(l: L(language), command: shown))
                let size = controller.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
                XCTAssertLessThanOrEqual(size.width, width + 0.5, "\(language): a line does not wrap")
            }
        }
    }
}
