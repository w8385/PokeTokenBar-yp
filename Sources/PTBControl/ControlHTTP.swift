import Foundation

/// The subset of HTTP/1.1 the control socket speaks: one request per connection, a `Content-Length` body, no
/// chunking, and the server closes after the response.
public struct ControlRequest: Sendable, Equatable {
    public let method: String
    /// The path without the query, such as `/v1/box`.
    public let path: String
    public let query: [String: String]
    public let body: Data

    public init(method: String, path: String, query: [String: String] = [:], body: Data = Data()) {
        self.method = method
        self.path = path
        self.query = query
        self.body = body
    }

    public static let maxHeaderBytes = 16 * 1024
    public static let maxBodyBytes = 1024 * 1024

    public enum Parse: Equatable {
        case incomplete
        case invalid
        case complete(ControlRequest)
    }

    /// Reads one request from the bytes received so far.
    public static func parse(_ data: Data) -> Parse {
        guard let end = data.range(of: Data("\r\n\r\n".utf8)) else {
            return data.count > maxHeaderBytes ? .invalid : .incomplete
        }
        guard end.lowerBound <= maxHeaderBytes,
              let head = String(data: data[data.startIndex..<end.lowerBound], encoding: .utf8) else { return .invalid }
        let lines = head.components(separatedBy: "\r\n")
        let parts = lines[0].split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count == 3, parts[2].hasPrefix("HTTP/1."),
              let components = URLComponents(string: String(parts[1])), components.path.hasPrefix("/")
        else { return .invalid }
        var length = 0
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { return .invalid }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if name == "content-length" {
                guard let parsed = Int(value), (0...maxBodyBytes).contains(parsed) else { return .invalid }
                length = parsed
            } else if name == "transfer-encoding" {
                return .invalid
            }
        }
        let bodyStart = end.upperBound
        guard data.endIndex - bodyStart >= length else { return .incomplete }
        var query: [String: String] = [:]
        for item in components.queryItems ?? [] { query[item.name] = item.value ?? "" }
        return .complete(ControlRequest(method: String(parts[0]).uppercased(), path: components.path, query: query,
                                        body: Data(data[bodyStart..<(bodyStart + length)])))
    }

    public func serialized() -> Data {
        var path = self.path
        if !query.isEmpty {
            var components = URLComponents()
            components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            path += "?" + (components.percentEncodedQuery ?? "")
        }
        var head = "\(method) \(path) HTTP/1.1\r\nHost: \(ControlProtocol.host)\r\nConnection: close\r\n"
        if !body.isEmpty || method == "POST" {
            head += "Content-Type: application/json\r\nContent-Length: \(body.count)\r\n"
        }
        return Data((head + "\r\n").utf8) + body
    }
}

public struct ControlResponse: Sendable, Equatable {
    public let status: Int
    public let body: Data
    /// The server's `X-PTB-API`; nil when the peer did not send one.
    public var apiVersion: Int?

    public init(status: Int, body: Data, apiVersion: Int? = ControlProtocol.apiVersion) {
        self.status = status
        self.body = body
        self.apiVersion = apiVersion
    }

    /// A JSON response; an object that cannot be serialized becomes a 500.
    public static func json(_ status: Int, _ object: Any) -> ControlResponse {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        else { return refusal(500, reason: ControlReason.badRequest) }
        return ControlResponse(status: status, body: data)
    }

    /// `{"ok": false, "reason", "message"}` plus any extra fields.
    public static func refusal(_ status: Int, reason: String, extra: [String: Any] = [:]) -> ControlResponse {
        var object: [String: Any] = ["ok": false, "reason": reason, "message": ControlReason.message(for: reason)]
        object.merge(extra) { _, new in new }
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
        return ControlResponse(status: status, body: data)
    }

    public var jsonObject: [String: Any]? {
        (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
    }

    public func serialized() -> Data {
        let reason = HTTPURLResponse.localizedString(forStatusCode: status).capitalized
        var head = "HTTP/1.1 \(status) \(reason)\r\nContent-Type: application/json\r\n"
        head += "Content-Length: \(body.count)\r\nConnection: close\r\n"
        if let apiVersion { head += "\(ControlProtocol.apiHeader): \(apiVersion)\r\n" }
        return Data((head + "\r\n").utf8) + body
    }

    /// Reads a whole response; nil when the bytes are not one.
    public static func parse(_ data: Data) -> ControlResponse? {
        guard let end = data.range(of: Data("\r\n\r\n".utf8)),
              let head = String(data: data[data.startIndex..<end.lowerBound], encoding: .utf8) else { return nil }
        let lines = head.components(separatedBy: "\r\n")
        let status = lines[0].split(separator: " ")
        guard status.count >= 2, status[0].hasPrefix("HTTP/1."), let code = Int(status[1]) else { return nil }
        var api: Int?
        var length: Int?
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if name == ControlProtocol.apiHeader.lowercased() { api = Int(value) }
            if name == "content-length" { length = Int(value) }
        }
        var body = Data(data[end.upperBound...])
        if let length, length >= 0, body.count > length { body = body.prefix(length) }
        return ControlResponse(status: code, body: body, apiVersion: api)
    }
}
