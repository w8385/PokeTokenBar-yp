import Darwin
import Foundation
@testable import PTBControl
import XCTest

final class ControlSocketTests: XCTestCase {
    private var directory: URL!
    private var path: String { directory.appendingPathComponent(ControlProtocol.socketName).path }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ptb-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    private static let echo: ControlServer.Handler = { request in
        ControlResponse.json(200, ["method": request.method, "path": request.path, "query": request.query,
                                   "body": String(decoding: request.body, as: UTF8.self)])
    }

    private func send(_ request: ControlRequest, to path: String? = nil) async throws -> ControlResponse {
        let client = ControlClient(socketPath: path ?? self.path)
        return try await Task.detached { try client.send(request) }.value
    }

    func testARequestRoundTripsThroughTheSocket() async throws {
        let server = ControlServer(path: path, handler: Self.echo)
        try server.start()
        defer { server.stop() }
        let response = try await send(ControlRequest(method: "POST", path: "/v1/actions/buy", query: ["q": "a b"],
                                                     body: Data(#"{"key":"x"}"#.utf8)))
        XCTAssertEqual(response.status, 200)
        XCTAssertEqual(response.apiVersion, ControlProtocol.apiVersion)
        let object = try XCTUnwrap(response.jsonObject)
        XCTAssertEqual(object["method"] as? String, "POST")
        XCTAssertEqual(object["path"] as? String, "/v1/actions/buy")
        XCTAssertEqual(object["query"] as? [String: String], ["q": "a b"])
        XCTAssertEqual(object["body"] as? String, #"{"key":"x"}"#)
    }

    func testCurlTalksToTheSocket() async throws {
        let server = ControlServer(path: path, handler: Self.echo)
        try server.start()
        defer { server.stop() }
        let read = try await curl(["http://ptb/v1/box?q=a%20b&limit=10"])
        XCTAssertEqual(read["method"] as? String, "GET")
        XCTAssertEqual(read["path"] as? String, "/v1/box")
        XCTAssertEqual(read["query"] as? [String: String], ["q": "a b", "limit": "10"])
        let write = try await curl(["-d", #"{"key":"x"}"#, "http://ptb/v1/actions/buy"])
        XCTAssertEqual(write["method"] as? String, "POST")
        XCTAssertEqual(write["body"] as? String, #"{"key":"x"}"#)
    }

    private func curl(_ arguments: [String]) async throws -> [String: Any] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        process.arguments = ["-sS", "--max-time", "10", "--unix-socket", path] + arguments
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let data = try await Task.detached { output.fileHandleForReading.readDataToEndOfFile() }.value
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testTheSocketIsOwnerOnlyAndGoneAfterStop() throws {
        let server = ControlServer(path: path, handler: Self.echo)
        try server.start()
        var info = stat()
        XCTAssertEqual(lstat(path, &info), 0)
        XCTAssertEqual(info.st_mode & 0o777, 0o600)
        XCTAssertEqual(info.st_mode & S_IFMT, S_IFSOCK)
        server.stop()
        XCTAssertFalse(FileManager.default.fileExists(atPath: path))
    }

    func testAStaleSocketFileIsReplaced() async throws {
        let stale = try UnixSocket.make()
        var address = try UnixSocket.address(path)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(stale, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        XCTAssertEqual(bound, 0)
        close(stale)
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))

        let server = ControlServer(path: path, handler: Self.echo)
        try server.start()
        defer { server.stop() }
        let status = try await send(ControlRequest(method: "GET", path: "/v1/status")).status
        XCTAssertEqual(status, 200)
    }

    func testALiveSocketIsLeftToItsServer() async throws {
        let first = ControlServer(path: path, handler: Self.echo)
        try first.start()
        defer { first.stop() }
        let second = ControlServer(path: path) { _ in ControlResponse.json(500, [:]) }
        XCTAssertThrowsError(try second.start()) { XCTAssertEqual($0 as? ControlServer.StartError, .inUse(path)) }
        second.stop()
        let status = try await send(ControlRequest(method: "GET", path: "/v1/status")).status
        XCTAssertEqual(status, 200)
    }

    func testAMalformedRequestGetsABadRequest() async throws {
        let server = ControlServer(path: path, handler: Self.echo)
        try server.start()
        defer { server.stop() }
        let path = self.path
        let raw = try await Task.detached { () throws -> Data in
            let fd = try UnixSocket.make()
            defer { close(fd) }
            try UnixSocket.connect(fd, to: path)
            _ = UnixSocket.writeAll(fd, Data("NOT HTTP\r\n\r\n".utf8))
            var data = Data()
            while let chunk = UnixSocket.readChunk(fd) { data += chunk }
            return data
        }.value
        let response = try XCTUnwrap(ControlResponse.parse(raw))
        XCTAssertEqual(response.status, 400)
        XCTAssertEqual(response.jsonObject?["reason"] as? String, ControlReason.badRequest)
    }

    func testNoServerReadsAsNotRunning() async {
        do {
            _ = try await send(ControlRequest(method: "GET", path: "/v1/status"))
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? ControlClient.Failure, .notRunning(path))
        }
    }

    func testAPathTooLongForSunPathIsRefused() {
        let long = "/tmp/" + String(repeating: "x", count: 120)
        XCTAssertThrowsError(try ControlServer(path: long, handler: Self.echo).start()) {
            XCTAssertEqual($0 as? UnixSocketError, .pathTooLong(long))
        }
    }

    // MARK: HTTP

    func testARequestIsIncompleteUntilItsBodyArrives() {
        let whole = ControlRequest(method: "POST", path: "/v1/actions/buy", body: Data(#"{"a":1}"#.utf8)).serialized()
        XCTAssertEqual(ControlRequest.parse(whole.dropLast(3)), .incomplete)
        guard case .complete(let request) = ControlRequest.parse(whole) else { return XCTFail("not parsed") }
        XCTAssertEqual(request.body, Data(#"{"a":1}"#.utf8))
    }

    func testOversizedOrChunkedRequestsAreInvalid() {
        let big = Data("POST /v1/actions/buy HTTP/1.1\r\nContent-Length: \(ControlRequest.maxBodyBytes + 1)\r\n\r\n".utf8)
        XCTAssertEqual(ControlRequest.parse(big), .invalid)
        let chunked = Data("POST /x HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n".utf8)
        XCTAssertEqual(ControlRequest.parse(chunked), .invalid)
        XCTAssertEqual(ControlRequest.parse(Data(repeating: 65, count: ControlRequest.maxHeaderBytes + 1)), .invalid)
    }

    func testABadContentLengthIsInvalidAndNeverTraps() {
        for length in ["-1", "abc", ""] {
            let request = Data("POST /v1/actions/buy HTTP/1.1\r\nContent-Length: \(length)\r\n\r\n{}".utf8)
            XCTAssertEqual(ControlRequest.parse(request), .invalid, length)
            let response = Data("HTTP/1.1 200 OK\r\nContent-Length: \(length)\r\n\r\n{}".utf8)
            XCTAssertEqual(ControlResponse.parse(response)?.body, Data("{}".utf8), length)
        }
    }

    func testTheSocketLivesInTheStateFolder() {
        let url = ControlProtocol.socketURL(environment: ["PTB_STATE_DIR": "/tmp/ptb-state"])
        XCTAssertEqual(url.path, "/tmp/ptb-state/control.sock")
        XCTAssertTrue(ControlProtocol.socketURL(environment: [:]).path
            .hasSuffix("Library/Application Support/PokeTokenBar/control.sock"))
    }
}
