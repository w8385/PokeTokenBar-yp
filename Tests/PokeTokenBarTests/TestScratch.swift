import Foundation
import XCTest

/// Throwaway UserDefaults suites and `ptb-` temp folders for tests. A suite named by a plain string puts
/// a plist in `~/Library/Preferences` that cfprefsd rewrites seconds after the domain is removed, so a
/// deleted file comes back. A suite named by an absolute path keeps its plist in `suitesDirectory`
/// instead; each test case's suites are removed when it finishes and the folder goes with the process.
enum TestScratch {
    static func suiteName(_ label: String) -> String {
        register(label, in: \.suites, under: suitesDirectory)
    }

    static func defaults(_ label: String) -> UserDefaults {
        UserDefaults(suiteName: suiteName(label))!
    }

    /// `short` keeps the path under a unix socket's length limit.
    static func directory(_ label: String, short: Bool = false) -> URL {
        URL(fileURLWithPath: register(label, short: short, in: \.directories, under: FileManager.default.temporaryDirectory),
            isDirectory: true)
    }

    static func file(_ label: String, extension fileExtension: String) -> URL {
        URL(fileURLWithPath: register(label, extension: fileExtension, in: \.directories,
                                      under: FileManager.default.temporaryDirectory))
    }

    static let suitesDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("ptb-test-suites-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)

    static func cleanUpNow() {
        let (suites, directories) = registry.drain()
        for suite in suites {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            for sibling in ["", ".plist", ".json"] { try? FileManager.default.removeItem(atPath: suite + sibling) }
        }
        for path in directories {
            for sibling in ["", ".species-names.json"] { try? FileManager.default.removeItem(atPath: path + sibling) }
        }
    }

    private static func register(_ label: String, extension fileExtension: String? = nil, short: Bool = false,
                                 in names: ReferenceWritableKeyPath<Registry, [String]>, under parent: URL) -> String {
        _ = observer
        try? FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let unique = short ? String(UUID().uuidString.prefix(8)) : UUID().uuidString
        var path = parent.appendingPathComponent("\(label)-\(unique)").path
        registry.add(path, to: names)
        if let fileExtension {
            path += "." + fileExtension
            registry.add(path, to: names)
        }
        return path
    }

    private static let registry = Registry()
    private static let observer: Observer = {
        let observer = Observer()
        XCTestObservationCenter.shared.addTestObserver(observer)
        return observer
    }()

    private final class Registry: @unchecked Sendable {
        private let lock = NSLock()
        fileprivate var suites: [String] = []
        fileprivate var directories: [String] = []

        func add(_ name: String, to names: ReferenceWritableKeyPath<Registry, [String]>) {
            lock.lock(); defer { lock.unlock() }
            self[keyPath: names].append(name)
        }

        func drain() -> (suites: [String], directories: [String]) {
            lock.lock(); defer { lock.unlock() }
            defer { suites = []; directories = [] }
            return (suites, directories)
        }
    }

    private final class Observer: NSObject, XCTestObservation, @unchecked Sendable {
        func testCaseDidFinish(_ testCase: XCTestCase) { TestScratch.cleanUpNow() }

        func testBundleDidFinish(_ testBundle: Bundle) {
            TestScratch.cleanUpNow()
            try? FileManager.default.removeItem(at: TestScratch.suitesDirectory)
        }
    }
}
