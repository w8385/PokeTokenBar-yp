import XCTest

final class TestScratchGuardTests: XCTestCase {
    func testNoTestNamesAUUIDSuiteOrPtbFolderOutsideTheHelper() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: tests, includingPropertiesForKeys: nil))
        var offenders: [String] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            if ["TestScratch.swift", "TestScratchGuardTests.swift"].contains(url.lastPathComponent) { continue }
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            // `.prefix(8)` names keep a unix socket path under its length limit.
            for (index, line) in lines.enumerated() where line.contains("UUID") && !line.contains(".prefix(") {
                if line.lowercased().contains("suite") || line.contains("\"ptb-") {
                    offenders.append("\(url.lastPathComponent):\(index + 1)")
                }
            }
        }
        XCTAssertTrue(offenders.isEmpty, """
            A UUID-named defaults suite or ptb- folder leaks a file per run. Take the name from \
            TestScratch.suiteName / TestScratch.defaults / TestScratch.directory: \(offenders.joined(separator: ", "))
            """)
    }

    func testNoTestReachesForTheSharedTempFolderOutsideTheHelper() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: tests, includingPropertiesForKeys: nil))
        let banned = ["." + "temporaryDirectory", "NSTemporary" + "Directory", "mkdtemp", "mkstemp"]
        var offenders: [String] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            if ["TestScratch.swift", "TestScratchGuardTests.swift"].contains(url.lastPathComponent) { continue }
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated() where banned.contains(where: line.contains) {
                offenders.append("\(url.lastPathComponent):\(index + 1)")
            }
        }
        XCTAssertTrue(offenders.isEmpty, """
            Files written straight into $TMPDIR are never removed. Take the path from \
            TestScratch.directory / TestScratch.file: \(offenders.joined(separator: ", "))
            """)
    }

    func testASuiteNeverTouchesThePreferencesFolderAndCleanUpRemovesItsFileAndFolders() throws {
        let suite = TestScratch.suiteName("scratch-self")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.set(1, forKey: "k")
        defaults.synchronize()
        let file = URL(fileURLWithPath: suite + ".plist")
        let preferences = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Preferences/\(URL(fileURLWithPath: suite).lastPathComponent).plist")
        let folder = TestScratch.directory("ptb-scratch-self")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let json = TestScratch.file("ptb-scratch-self", extension: "json")
        try Data("{}".utf8).write(to: json)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: preferences.path))

        TestScratch.cleanUpNow()

        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: json.path))
    }
}
