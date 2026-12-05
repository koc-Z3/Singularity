// HookSocketServer.swift
// Singularity-specific. Slice 5 shipped the fire-and-forget listener at
// ~/.singularity-app/agent.sock (Hermes plugin pushes plain JSON lines).
// Hooks slice A upgrades it to bidirectional, following ping-island's
// HookSocketServer pattern (Apache-2.0, see THIRD_PARTY_LICENSES.md):
//   - `singularity-bridge` clients send a v1 `BridgeEnvelope`; when
//     `expectsResponse` is set the client's fd is parked until
//     `respond(to:decision:payload:)` writes a `BridgeReply` back.
//   - Held connections time out after the hook-config bound (24 h) and
//     are all closed on `stop()`; the bridge treats EOF-without-reply
//     as "no decision" and lets the agent fall back to its own prompt.
//   - Legacy non-envelope payloads (current Hermes plugin) keep the
//     old read-log-publish path until slice D unifies them.

import Foundation
import Combine

final class HookSocketServer {
    static let shared = HookSocketServer()

    static var socketPath: String { BridgePaths.socketPath }
    static let logPath = "\(NSHomeDirectory())/.singularity-app/plugin.log"

    /// Server-side bound on held response connections; matches the
    /// `timeout: 86400` written into hook configs.
    private static let responseTimeout: TimeInterval = BridgeTimeouts.response

    private let stateQueue = DispatchQueue(label: "io.github.koc-z3.singularity.hook-socket.state")
    private let acceptQueue = DispatchQueue(label: "io.github.koc-z3.singularity.hook-socket.accept")
    /// Serializes plugin.log appends: concurrent clients each opening a
    /// FileHandle and seeking to end overwrite each other's lines.
    private let logQueue = DispatchQueue(label: "io.github.koc-z3.singularity.hook-socket.log")
    private var listenSocketFD: Int32 = -1
    private var acceptThread: Thread?
    private var running = false

    private struct PendingResponse {
        let fd: Int32
        let timeout: DispatchWorkItem
    }

    /// Held connections for `expectsResponse` envelopes, keyed by
    /// envelope id. Guarded by `stateQueue`.
    private var pendingResponses: [UUID: PendingResponse] = [:]

    /// Internal flag the accept loop polls so it can exit cleanly during
    /// shutdown. Accessed from the static `acceptLoop` via the singleton.
    var isAcceptLoopRunning: Bool {
        stateQueue.sync { running }
    }

    private let payloadSubject = PassthroughSubject<[String: Any], Never>()
    var payloadPublisher: AnyPublisher<[String: Any], Never> {
        payloadSubject.eraseToAnyPublisher()
    }

    private let envelopeSubject = PassthroughSubject<BridgeEnvelope, Never>()
    /// Envelope events from `singularity-bridge`, delivered on the main queue.
    var envelopePublisher: AnyPublisher<BridgeEnvelope, Never> {
        envelopeSubject.eraseToAnyPublisher()
    }

    private init() {}

    func start() throws {
        var shouldStart = false
        stateQueue.sync {
            guard !running else { return }
            shouldStart = true
        }
        guard shouldStart else { return }

        let fm = FileManager.default
        let homeDir = (NSHomeDirectory() as NSString)
        let dataDir = homeDir.appendingPathComponent(".singularity-app")
        try fm.createDirectory(atPath: dataDir, withIntermediateDirectories: true)
        // Private to this user: it holds the socket, the terminal-tab logs
        // and the hook logs, and every client (bridge, plugins) runs as us.
        chmod(dataDir, 0o700)

        try bindAndListen()

        let fd = listenSocketFD
        let thread = Thread {
            HookSocketServer.acceptLoop(fd: fd)
        }
        thread.name = "io.github.koc-z3.singularity.hook-socket.accept"
        thread.start()

        stateQueue.sync {
            self.acceptThread = thread
            self.running = true
        }

        AppLogger.success(
            "HookSocketServer listening at \(HookSocketServer.socketPath)",
            category: AppLogger.service
        )
    }

    func stop() {
        stateQueue.sync {
            guard running else { return }
            running = false
            // Release every bridge blocked on a decision: EOF without a
            // reply makes the bridge exit quietly and the agent fall
            // back to its own prompt.
            for pending in pendingResponses.values {
                pending.timeout.cancel()
                close(pending.fd)
            }
            pendingResponses.removeAll()
        }
        if listenSocketFD >= 0 {
            shutdown(listenSocketFD, SHUT_RDWR)
            close(listenSocketFD)
            listenSocketFD = -1
        }
        try? FileManager.default.removeItem(atPath: HookSocketServer.socketPath)
        AppLogger.info("HookSocketServer stopped", category: AppLogger.service)
    }

    /// Answer a held `expectsResponse` envelope. Safe to call from any
    /// thread; no-op if the envelope already timed out or was never held.
    func respond(to id: UUID, decision: String, payload: JSONValue? = nil) {
        stateQueue.async { [weak self] in
            guard let self, let pending = self.pendingResponses.removeValue(forKey: id) else {
                return
            }
            pending.timeout.cancel()
            defer { close(pending.fd) }

            let reply = BridgeReply(id: id, decision: decision, payload: payload)
            guard let data = try? JSONEncoder().encode(reply) else { return }
            var written = 0
            data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
                while written < raw.count {
                    let n = write(pending.fd, raw.baseAddress!.advanced(by: written), raw.count - written)
                    if n <= 0 { break }
                    written += n
                }
            }
        }
    }

    /// Let go of a held envelope without a decision: the bridge sees EOF,
    /// prints nothing, and the agent falls back to its own prompt.
    func release(_ id: UUID) {
        stateQueue.async { [weak self] in
            guard let self, let pending = self.pendingResponses.removeValue(forKey: id) else { return }
            pending.timeout.cancel()
            close(pending.fd)
        }
    }

    private func holdForResponse(id: UUID, fd: Int32) {
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, let pending = self.pendingResponses.removeValue(forKey: id) else {
                return
            }
            close(pending.fd)
            AppLogger.warning(
                "HookSocketServer: response for \(id) timed out",
                category: AppLogger.service
            )
        }
        stateQueue.sync {
            pendingResponses[id] = PendingResponse(fd: fd, timeout: timeout)
        }
        stateQueue.asyncAfter(deadline: .now() + Self.responseTimeout, execute: timeout)
    }

    private func bindAndListen() throws {
        try? FileManager.default.removeItem(atPath: HookSocketServer.socketPath)

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        if fd < 0 {
            throw POSIXError(.EIO)
        }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(HookSocketServer.socketPath.utf8)
        let pathLength = pathBytes.count
        guard pathLength < MemoryLayout.size(ofValue: addr.sun_path) else {
            close(fd)
            throw POSIXError(.ENAMETOOLONG)
        }
        _ = withUnsafeMutableBytes(of: &addr.sun_path) { rawBuf -> Int in
            let dest = rawBuf.bindMemory(to: CChar.self)
            var copied = 0
            for byte in pathBytes {
                dest[copied] = CChar(bitPattern: byte)
                copied += 1
            }
            dest[copied] = 0
            return copied + 1
        }

        let bindResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                bind(fd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        if bindResult != 0 {
            let err = errno
            close(fd)
            throw POSIXError(POSIXErrorCode(rawValue: err) ?? .EIO)
        }

        chmod(HookSocketServer.socketPath, 0o600)

        if listen(fd, 16) != 0 {
            let err = errno
            close(fd)
            throw POSIXError(POSIXErrorCode(rawValue: err) ?? .EIO)
        }

        listenSocketFD = fd
    }

    private static func acceptLoop(fd: Int32) {
        var pollFD = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        while true {
            if !HookSocketServer.shared.isAcceptLoopRunning { break }
            let result = poll(&pollFD, 1, 500)
            if result < 0 {
                if errno == EINTR { continue }
                break
            }
            if result == 0 {
                continue
            }
            if Int32(pollFD.revents) & (POLLIN | POLLERR | POLLHUP) != 0 {
                acceptOne(fd: fd)
            }
        }
    }

    private static func acceptOne(fd: Int32) {
        while true {
            let clientFD = accept(fd, nil, nil)
            if clientFD < 0 {
                if errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR {
                    return
                }
                AppLogger.error(
                    "HookSocketServer accept failed",
                    error: POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO),
                    category: AppLogger.service
                )
                return
            }
            // A client that connects and never finishes sending would
            // otherwise pin a worker thread forever; enough of them starve
            // hook handling for every agent. Reads only: a held approval's
            // reply is a write and is unaffected.
            var readTimeout = timeval(tv_sec: 10, tv_usec: 0)
            setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &readTimeout, socklen_t(MemoryLayout<timeval>.size))
            let fdCopy = clientFD
            DispatchQueue.global(qos: .utility).async {
                handleClient(fd: fdCopy)
            }
        }
    }

    private static func handleClient(fd: Int32) {
        let chunkSize = 4096
        var accumulated = Data()

        // The bridge half-closes its write side (shutdown SHUT_WR) after
        // sending, so EOF here still leaves the fd writable for a reply.
        while true {
            var chunk = [UInt8](repeating: 0, count: chunkSize)
            let bytesRead = chunk.withUnsafeMutableBufferPointer { buf -> Int in
                read(fd, buf.baseAddress, buf.count)
            }
            if bytesRead <= 0 { break }
            accumulated.append(contentsOf: chunk.prefix(bytesRead))
        }

        guard !accumulated.isEmpty else {
            close(fd)
            return
        }

        // Envelope path (singularity-bridge, slice A+).
        if let envelope = try? JSONDecoder().decode(BridgeEnvelope.self, from: accumulated) {
            if envelope.expectsResponse {
                HookSocketServer.shared.holdForResponse(id: envelope.id, fd: fd)
            } else {
                close(fd)
            }
            HookSocketServer.shared.appendLog(payload: [
                "hook_event_name": envelope.event,
                "session_id": envelope.sessionId ?? "-",
                "source": envelope.source,
                "expects_response": envelope.expectsResponse,
            ])
            DispatchQueue.main.async {
                HookSocketServer.shared.envelopeSubject.send(envelope)
            }
            return
        }

        // Legacy path (current Hermes plugin): plain JSON, no response.
        close(fd)

        guard let payload = try? JSONSerialization.jsonObject(with: accumulated) as? [String: Any] else {
            AppLogger.warning(
                "HookSocketServer received non-JSON payload (\(accumulated.count) bytes)",
                category: AppLogger.service
            )
            return
        }

        HookSocketServer.shared.appendLog(payload: payload)
        HookSocketServer.shared.payloadSubject.send(payload)
    }

    private func appendLog(payload: [String: Any]) {
        logQueue.async {
            self.appendLogLocked(payload: payload)
        }
    }

    private func appendLogLocked(payload: [String: Any]) {
        let logPath = HookSocketServer.logPath
        let parent = (logPath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(
            atPath: parent,
            withIntermediateDirectories: true
        )

        let line = PluginLogLine.make(payload: payload)
        if let size = (try? FileManager.default.attributesOfItem(atPath: logPath)[.size]) as? Int,
           size > PluginLogLine.maxLogBytes {
            let previous = logPath + ".1"
            try? FileManager.default.removeItem(atPath: previous)
            try? FileManager.default.moveItem(atPath: logPath, toPath: previous)
        }

        guard let data = line.data(using: .utf8) else { return }

        if FileManager.default.fileExists(atPath: logPath) {
            if let handle = try? FileHandle(forWritingTo: URL(fileURLWithPath: logPath)) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
                try? handle.close()
            }
        } else {
            FileManager.default.createFile(atPath: logPath, contents: data)
        }
    }
}
