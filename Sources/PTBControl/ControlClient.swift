import Darwin
import Foundation

/// A blocking client for one request at a time. Call it off the main actor of a process that also serves.
public struct ControlClient: Sendable {
    public enum Failure: Error, Equatable {
        /// No socket file, or nobody accepts on it: the app is not running.
        case notRunning(String)
        /// Connected, but the exchange broke or the answer was not HTTP.
        case io(String)
    }

    public let socketPath: String
    public var timeoutSeconds = 60

    public init(socketPath: String) {
        self.socketPath = socketPath
    }

    public func send(_ request: ControlRequest) throws -> ControlResponse {
        let fd = try UnixSocket.make()
        defer { close(fd) }
        do {
            try UnixSocket.connect(fd, to: socketPath)
        } catch UnixSocketError.pathTooLong(let path) {
            throw Failure.io("socket path too long: \(path)")
        } catch {
            throw Failure.notRunning(socketPath)
        }
        UnixSocket.setTimeout(fd, seconds: timeoutSeconds)
        guard UnixSocket.writeAll(fd, request.serialized()) else { throw Failure.io("could not send the request") }
        var data = Data()
        while let chunk = UnixSocket.readChunk(fd) { data += chunk }
        guard let response = ControlResponse.parse(data) else { throw Failure.io("the answer was not HTTP") }
        return response
    }

    public func get(_ path: String, query: [String: String] = [:]) throws -> ControlResponse {
        try send(ControlRequest(method: "GET", path: path, query: query))
    }

    public func post(_ path: String, json: Data) throws -> ControlResponse {
        try send(ControlRequest(method: "POST", path: path, body: json))
    }
}
