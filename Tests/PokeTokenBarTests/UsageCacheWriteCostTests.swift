import XCTest
@testable import PokeTokenBar

/// Opt-in cost probe for `LocalUsageCache` refreshes: CPU seconds and bytes written per refresh.
/// `PTB_PERF_USAGE_CACHE=<copy of usage-cache.json> swift test -c release -Xswiftc -enable-testing
/// --filter UsageCacheWriteCostTests`. The given file is copied again into a temp folder and never written.
final class UsageCacheWriteCostTests: XCTestCase {
    private struct FileStamp: Equatable {
        let inode: Int
        let size: Int
        let mtime: Date
    }

    private final class Clock: @unchecked Sendable {
        private let lock = NSLock()
        private var value = Date()
        var now: Date { lock.lock(); defer { lock.unlock() }; return value }
        func advance(_ seconds: TimeInterval) { lock.lock(); value += seconds; lock.unlock() }
    }

    private var dir: URL!

    override func setUpWithError() throws {
        guard ProcessInfo.processInfo.environment["PTB_PERF_USAGE_CACHE"] != nil else {
            throw XCTSkip("opt-in: set PTB_PERF_USAGE_CACHE")
        }
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("ptb-cache-cost-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("projects"),
                                                withIntermediateDirectories: true)
    }

    override func tearDown() {
        if let dir { try? FileManager.default.removeItem(at: dir) }
    }

    func testRefreshCostWithOneGrowingTranscript() async throws {
        try await measureRefreshes(label: "synthetic-root", roots: [projects])
    }

    func testRefreshCostOverRealClaudeRoots() async throws {
        try await measureRefreshes(label: "real-roots", roots: LocalUsageReader.claudeProjectRoots + [projects])
    }

    private var projects: URL { dir.appendingPathComponent("projects") }

    private func measureRefreshes(label: String, roots: [URL]) async throws {
        let source = try XCTUnwrap(ProcessInfo.processInfo.environment["PTB_PERF_USAGE_CACHE"])
        let cacheFile = dir.appendingPathComponent("usage-cache.json")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: source), to: cacheFile)
        let transcript = projects.appendingPathComponent("active.jsonl")
        try (0..<2_000).map(line).joined(separator: "\n").appending("\n")
            .write(to: transcript, atomically: true, encoding: .utf8)

        let clock = Clock()
        let cache = LocalUsageCache(claudeRoots: roots, fileURL: cacheFile, now: { clock.now })
        let since = Date().addingTimeInterval(-35 * 86_400)
        _ = await cache.claudeEntries(modifiedSince: since)   // load + first save, not counted

        var cpu: [Double] = []
        var written: [Int] = []
        for refresh in 1...6 {
            clock.advance(120)
            if refresh % 3 != 0 { try append(lines: (0..<20).map { line(2_000 + refresh * 20 + $0) }, to: transcript) }
            let before = stamps()
            let start = cpuSeconds()
            _ = await cache.claudeEntries(modifiedSince: since)
            cpu.append(cpuSeconds() - start)
            written.append(bytesWritten(from: before, to: stamps()))
        }
        let summary = zip(cpu, written).enumerated().map { i, pair in
            String(format: "r%d cpu=%.3fs written=%d", i + 1, pair.0, pair.1)
        }.joined(separator: " | ")
        print("USAGE-CACHE-COST \(label): \(summary)")
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()
        print("USAGE-CACHE-COST \(label) files: \(files)")

        let liveCount = await cache.cachedBlobCount
        let live = await cache.claudeEntries(modifiedSince: since)
        let fresh = LocalUsageCache(claudeRoots: roots, fileURL: cacheFile, now: { clock.now })
        let loadStart = cpuSeconds()
        let freshCount = await fresh.cachedBlobCount
        let loadCPU = cpuSeconds() - loadStart
        let reread = await fresh.claudeEntries(modifiedSince: since)
        print(String(format: "USAGE-CACHE-COST %@ reload: blobs live=%d fresh=%d load cpu=%.3fs entries live=%d fresh=%d",
                     label, liveCount, freshCount, loadCPU, live.count, reread.count))
        XCTAssertEqual(freshCount, liveCount)
        XCTAssertEqual(reread.count, live.count)
        XCTAssertEqual(reread.map(\.total).reduce(0, +), live.map(\.total).reduce(0, +))
    }

    private func line(_ i: Int) -> String {
        """
        {"type":"assistant","requestId":"r-\(i)","timestamp":"2026-12-14T01:00:00.000Z","sessionId":"s-cost","message":{"id":"m-\(i)","model":"claude-opus-4-8","usage":{"input_tokens":10,"output_tokens":\(i),"cache_creation_input_tokens":5,"cache_read_input_tokens":100}}}
        """
    }

    private func append(lines: [String], to url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((lines.joined(separator: "\n") + "\n").utf8))
    }

    private func stamps() -> [String: FileStamp] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        var result: [String: FileStamp] = [:]
        for name in names where name != "projects" {
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: dir.appendingPathComponent(name).path)
            else { continue }
            result[name] = FileStamp(inode: (attrs[.systemFileNumber] as? Int) ?? 0,
                                     size: (attrs[.size] as? Int) ?? 0,
                                     mtime: (attrs[.modificationDate] as? Date) ?? .distantPast)
        }
        return result
    }

    /// A replaced or rewritten file counts in full; a file that only grew counts its growth.
    private func bytesWritten(from before: [String: FileStamp], to after: [String: FileStamp]) -> Int {
        after.reduce(0) { total, item in
            let (name, now) = item
            guard let old = before[name] else { return total + now.size }
            if old == now { return total }
            if old.inode == now.inode, now.size > old.size { return total + now.size - old.size }
            return total + now.size
        }
    }

    private func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let user = Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1_000_000
        let system = Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1_000_000
        return user + system
    }
}
