import XCTest
@testable import PokeTokenBar

/// The usage cache writes the whole snapshot once and then appends only changed blobs to
/// `usage-cache.json.journal`. These tests pin what a fresh instance reads back from that pair.
final class UsageCacheJournalTests: XCTestCase {
    private final class Clock: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Date
        init(_ start: Date) { value = start }
        var now: Date { lock.lock(); defer { lock.unlock() }; return value }
        func advance(_ seconds: TimeInterval) { lock.lock(); value += seconds; lock.unlock() }
    }

    private var root: URL!
    private var cacheFile: URL!
    private var journal: URL { cacheFile.appendingPathExtension("journal") }
    private let since = Date(timeIntervalSince1970: 0)
    private let start = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970))
    private var clock: Clock!

    override func setUpWithError() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("ptb-journal-\(UUID().uuidString)")
        root = base.appendingPathComponent("projects")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        cacheFile = base.appendingPathComponent("usage-cache.json")
        clock = Clock(start)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root.deletingLastPathComponent())
    }

    private func makeCache(journalLimit: Int? = nil) -> LocalUsageCache {
        let clock = clock!
        return LocalUsageCache(claudeRoot: root, codexRoot: root, fileURL: cacheFile,
                               journalLimit: journalLimit, now: { clock.now })
    }

    private func line(_ id: String, output: Int) -> String {
        """
        {"type":"assistant","requestId":"r-\(id)","timestamp":"2026-07-02T01:00:00.000Z","message":{"id":"m-\(id)","model":"claude-opus-4-8","usage":{"input_tokens":10,"output_tokens":\(output),"cache_creation_input_tokens":5,"cache_read_input_tokens":100}}}
        """
    }

    private func write(_ name: String, outputs: [Int], mtime: Date) throws {
        let url = root.appendingPathComponent(name)
        let text = outputs.enumerated().map { line("\(name)-\($0.offset)", output: $0.element) }.joined(separator: "\n")
        try (text + "\n").write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: mtime], ofItemAtPath: url.path)
    }

    private func writeRollout(_ name: String, output: Int, mtime: Date) throws {
        let url = root.appendingPathComponent(name)
        let lines = [
            #"{"type":"session_meta","timestamp":"2026-07-30T01:00:00.000Z","payload":{"id":"\#(name)","session_id":"\#(name)"}}"#,
            #"{"type":"event_msg","timestamp":"2026-07-30T01:00:01.000Z","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":100,"cached_input_tokens":0,"output_tokens":\#(output),"reasoning_output_tokens":0,"total_tokens":\#(100 + output)},"last_token_usage":{"input_tokens":100,"cached_input_tokens":0,"output_tokens":\#(output),"reasoning_output_tokens":0,"total_tokens":\#(100 + output)}}}}"#,
        ]
        try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: mtime], ofItemAtPath: url.path)
    }

    /// Advances past the 60 s save throttle and refreshes.
    private func refresh(_ cache: LocalUsageCache) async -> [Int] {
        clock.advance(61)
        return await cache.claudeEntries(modifiedSince: since).map(\.output).sorted()
    }

    private func journalSize() -> Int {
        ((try? FileManager.default.attributesOfItem(atPath: journal.path))?[.size] as? Int) ?? 0
    }

    func testChangeAfterFirstSaveIsAppendedAndReadBackWithoutTouchingTheSnapshot() async throws {
        let m0 = start.addingTimeInterval(-3_600)
        try write("a.jsonl", outputs: [111], mtime: m0)
        let cache = makeCache()
        _ = await refresh(cache)
        let snapshot = try Data(contentsOf: cacheFile)
        XCTAssertFalse(FileManager.default.fileExists(atPath: journal.path))

        try write("a.jsonl", outputs: [111, 222], mtime: m0.addingTimeInterval(60))
        _ = await refresh(cache)

        XCTAssertEqual(try Data(contentsOf: cacheFile), snapshot, "a changed blob must not rewrite the snapshot")
        XCTAssertGreaterThan(journalSize(), 0)
        // Same size and mtime: only a cache that kept 111/222 from the journal returns them.
        try write("a.jsonl", outputs: [999, 888], mtime: m0.addingTimeInterval(60))
        let restored = await refresh(makeCache())
        XCTAssertEqual(restored, [111, 222])
    }

    func testRefreshWithoutChangesWritesNothing() async throws {
        let m0 = start.addingTimeInterval(-3_600)
        try write("a.jsonl", outputs: [111], mtime: m0)
        let cache = makeCache()
        _ = await refresh(cache)
        let snapshot = try Data(contentsOf: cacheFile)

        _ = await refresh(cache)
        XCTAssertEqual(try Data(contentsOf: cacheFile), snapshot)
        XCTAssertEqual(journalSize(), 0)

        let m1 = m0.addingTimeInterval(60)
        try write("a.jsonl", outputs: [111, 222], mtime: m1)
        _ = await refresh(cache)
        let saved = journalSize()
        XCTAssertGreaterThan(saved, 0)

        // Changed and changed back inside one throttle window: dirty, but the disk already matches.
        clock.advance(10)
        try write("a.jsonl", outputs: [111, 222, 333], mtime: m1.addingTimeInterval(60))
        _ = await cache.claudeEntries(modifiedSince: since)
        try write("a.jsonl", outputs: [111, 222], mtime: m1)
        clock.advance(10)
        _ = await cache.claudeEntries(modifiedSince: since)
        _ = await refresh(cache)
        XCTAssertEqual(journalSize(), saved, "a blob that changed back has nothing new to persist")
    }

    func testPrunedBlobIsJournaledAsRemoval() async throws {
        try write("a.jsonl", outputs: [111], mtime: start.addingTimeInterval(-3_600))
        let old = start.addingTimeInterval(-39 * 86_400)
        try write("old.jsonl", outputs: [5], mtime: old)
        try writeRollout("rollout-old.jsonl", output: 10, mtime: old)
        let cache = makeCache()
        _ = await refresh(cache)
        clock.advance(61)
        _ = await cache.codexEntries(modifiedSince: since)
        let fresh = makeCache()
        let before = await fresh.cachedBlobCount

        clock.advance(2 * 86_400)
        try write("a.jsonl", outputs: [111, 222], mtime: start)
        _ = await refresh(cache)

        let live = await cache.cachedBlobCount
        let reloaded = makeCache()
        let after = await reloaded.cachedBlobCount
        XCTAssertLessThan(live, before, "the 41-day-old Claude and Codex blobs are pruned")
        XCTAssertEqual(after, live, "replay drops what the live cache pruned")
    }

    func testFailedJournalWriteIsRetriedOnTheNextSave() async throws {
        let m0 = start.addingTimeInterval(-3_600)
        try write("a.jsonl", outputs: [111], mtime: m0)
        let cache = makeCache()
        _ = await refresh(cache)

        try FileManager.default.createDirectory(at: journal, withIntermediateDirectories: false)
        let m1 = m0.addingTimeInterval(60)
        try write("a.jsonl", outputs: [111, 222], mtime: m1)
        _ = await refresh(cache)

        try FileManager.default.removeItem(at: journal)
        _ = await refresh(cache)
        try write("a.jsonl", outputs: [999, 888], mtime: m1)
        let restored = await refresh(makeCache())
        XCTAssertEqual(restored, [111, 222], "the change that failed to write is saved on the next try")
    }

    /// Writes the snapshot, then one journal record per new file. Returns the journal size after each record.
    private func snapshotThenRecords(_ names: [String]) async throws -> [Int] {
        try write("a.jsonl", outputs: [1], mtime: start.addingTimeInterval(-3_600))
        let cache = makeCache()
        _ = await refresh(cache)
        var sizes: [Int] = []
        for name in names {
            try write(name, outputs: [2], mtime: start.addingTimeInterval(-3_600))
            _ = await refresh(cache)
            sizes.append(journalSize())
        }
        return sizes
    }

    func testTornTailRecordIsDroppedAndTheNextAppendIsStillRead() async throws {
        let sizes = try await snapshotThenRecords(["b.jsonl", "c.jsonl"])
        let full = makeCache()
        let all = await full.cachedBlobCount
        XCTAssertEqual(all, 3)

        let handle = try FileHandle(forWritingTo: journal)
        try handle.truncate(atOffset: UInt64(sizes[1] - 5))
        try handle.close()

        let afterTear = makeCache()
        let survivors = await afterTear.cachedBlobCount
        XCTAssertEqual(survivors, 2, "the torn record is skipped, the one before it is kept")

        try write("d.jsonl", outputs: [3], mtime: start.addingTimeInterval(-3_600))
        _ = await refresh(afterTear)   // re-reads c.jsonl and adds d.jsonl in one record
        let next = makeCache()
        let count = await next.cachedBlobCount
        XCTAssertEqual(count, 4, "a record appended after a torn tail must not sit behind the garbage")
    }

    func testRecordWithBadChecksumStopsReplay() async throws {
        let sizes = try await snapshotThenRecords(["b.jsonl", "c.jsonl"])
        var data = try Data(contentsOf: journal)
        data[sizes[0] + 4] ^= 0xFF   // second record's checksum field; its payload is intact
        try data.write(to: journal)

        let cache = makeCache()
        let count = await cache.cachedBlobCount
        XCTAssertEqual(count, 2)
    }

    /// Compaction writes the new snapshot first and removes the journal after. A crash in between
    /// leaves the old journal next to the new snapshot; it must not be replayed.
    func testJournalPastLimitCompactsAndAnOldJournalIsIgnored() async throws {
        let m0 = start.addingTimeInterval(-3_600)
        try write("a.jsonl", outputs: [1], mtime: m0)
        try write("b.jsonl", outputs: [111], mtime: m0)
        let cache = makeCache(journalLimit: 0)
        _ = await refresh(cache)

        try write("b.jsonl", outputs: [222], mtime: m0.addingTimeInterval(60))
        _ = await refresh(cache)
        let oldJournal = try Data(contentsOf: journal)
        XCTAssertFalse(oldJournal.isEmpty)

        let m2 = m0.addingTimeInterval(120)
        try write("b.jsonl", outputs: [333], mtime: m2)
        _ = await refresh(cache)
        XCTAssertFalse(FileManager.default.fileExists(atPath: journal.path), "past the limit the snapshot is rewritten")

        // Replaying the stale record would put b back at its older mtime and force a re-read of 444.
        try oldJournal.write(to: journal)
        try write("b.jsonl", outputs: [444], mtime: m2)
        let restored = await refresh(makeCache())
        XCTAssertEqual(restored, [1, 333], "b comes from the new snapshot, not the stale journal")
    }

    func testSnapshotFromBeforeTheJournalLoadsAndIsRewrittenOnFirstSave() async throws {
        let m0 = start.addingTimeInterval(-3_600)
        try write("a.jsonl", outputs: [111], mtime: m0)
        _ = await refresh(makeCache())
        let raw = try Data(contentsOf: cacheFile)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: (raw as NSData).decompressed(using: .zlib) as Data) as? [String: Any])
        XCTAssertNotNil(json.removeValue(forKey: "generation"))
        let legacy = try (JSONSerialization.data(withJSONObject: json) as NSData).compressed(using: .zlib) as Data
        try legacy.write(to: cacheFile)

        try write("a.jsonl", outputs: [999], mtime: m0)
        let cache = makeCache()
        let loaded = await refresh(cache)
        XCTAssertEqual(loaded, [111], "the legacy snapshot is read")

        try write("b.jsonl", outputs: [222], mtime: m0)
        _ = await refresh(cache)
        XCTAssertNotEqual(try Data(contentsOf: cacheFile), legacy, "no journal without a generation: rewrite")
        XCTAssertFalse(FileManager.default.fileExists(atPath: journal.path))
    }

    func testCodexRolloutAndSessionIndexRoundTripThroughTheJournal() async throws {
        let m0 = start.addingTimeInterval(-3_600)
        try write("a.jsonl", outputs: [1], mtime: m0)
        let cache = makeCache()
        _ = await refresh(cache)

        try writeRollout("rollout-session.jsonl", output: 10, mtime: m0)
        clock.advance(61)
        let live = await cache.codexEntries(modifiedSince: since).map(\.total)
        XCTAssertEqual(live, [110])
        XCTAssertGreaterThan(journalSize(), 0)
        let liveIndex = await cache.codexSessionIndexCount()
        XCTAssertGreaterThan(liveIndex, 0)

        try writeRollout("rollout-session.jsonl", output: 20, mtime: m0)
        let restored = makeCache()
        let fromJournal = await restored.codexEntries(modifiedSince: since).map(\.total)
        XCTAssertEqual(fromJournal, [110])
        let indexed = await restored.codexSessionIndexCount()
        XCTAssertEqual(indexed, liveIndex)
    }
}
