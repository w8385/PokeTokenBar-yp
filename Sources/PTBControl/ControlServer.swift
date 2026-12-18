import Darwin
import Foundation

/// Serves the control API on a Unix domain socket. Socket I/O runs on background queues; each parsed request goes
/// to `handler`, which the app hops to the main actor. One request per connection.
public final class ControlServer: @unchecked Sendable {
    public typealias Handler = @Sendable (ControlRequest) async -> ControlResponse

    public enum StartError: Error, Equatable {
        /// Another process serves this path; it is left alone.
        case inUse(String)
    }

    public let path: String
    private let handler: Handler
    private let queue = DispatchQueue(label: "ptb.control.accept")
    private let lock = NSLock()
    private var source: DispatchSourceRead?
    private var bound: (dev: dev_t, ino: ino_t)?

    public init(path: String, handler: @escaping Handler) {
        self.path = path
        self.handler = handler
    }

    /// Binds and listens before returning, so a client may connect as soon as this returns. A socket file nobody
    /// answers on is a leftover of a crash and is replaced.
    public func start() throws {
        _ = try UnixSocket.address(path)
        if FileManager.default.fileExists(atPath: path) {
            guard !UnixSocket.isLive(path) else { throw StartError.inUse(path) }
            unlink(path)
        }
        let fd = try UnixSocket.make()
        do {
            var address = try UnixSocket.address(path)
            let bound = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
                }
            }
            guard bound == 0 else { throw UnixSocketError.system("bind", errno) }
            guard chmod(path, 0o600) == 0 else { throw UnixSocketError.system("chmod", errno) }
            guard listen(fd, 16) == 0 else { throw UnixSocketError.system("listen", errno) }
            _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        } catch {
            close(fd)
            unlink(path)
            throw error
        }
        var info = stat()
        lstat(path, &info)
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.acceptPending(fd) }
        source.setCancelHandler { close(fd) }
        lock.withLock {
            self.bound = (info.st_dev, info.st_ino)
            self.source = source
        }
        source.resume()
    }

    /// Stops accepting and removes the socket file, unless another process has bound the path since.
    public func stop() {
        let (source, bound) = lock.withLock {
            defer { self.source = nil; self.bound = nil }
            return (self.source, self.bound)
        }
        source?.cancel()
        guard let bound else { return }
        var info = stat()
        if lstat(path, &info) == 0, info.st_dev == bound.dev, info.st_ino == bound.ino { unlink(path) }
    }

    private func acceptPending(_ listener: Int32) {
        while true {
            let client = accept(listener, nil, nil)
            guard client >= 0 else { return }
            _ = fcntl(client, F_SETFL, fcntl(client, F_GETFL) & ~O_NONBLOCK)
            var on: Int32 = 1
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            UnixSocket.setTimeout(client, seconds: 10)
            DispatchQueue.global(qos: .userInitiated).async { [handler] in
                Self.serve(client, handler: handler)
            }
        }
    }

    private static func serve(_ fd: Int32, handler: @escaping Handler) {
        var data = Data()
        var parsed = ControlRequest.Parse.incomplete
        while parsed == .incomplete, let chunk = UnixSocket.readChunk(fd) {
            data += chunk
            parsed = ControlRequest.parse(data)
        }
        guard case .complete(let request) = parsed else {
            finish(fd, ControlResponse.refusal(400, reason: ControlReason.badRequest))
            return
        }
        Task {
            let response = await handler(request)
            DispatchQueue.global(qos: .userInitiated).async { finish(fd, response) }
        }
    }

    private static func finish(_ fd: Int32, _ response: ControlResponse) {
        _ = UnixSocket.writeAll(fd, response.serialized())
        close(fd)
    }
}
