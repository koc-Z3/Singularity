// singularity-bridge — invoked by agent hook configs, forwards the hook
// payload to the Singularity app over its Unix domain socket and, for
// response events, blocks until the app decides.
//
// Adapted (heavily stripped) from ping-island's IslandBridge/main.swift
// (Apache-2.0, https://github.com/erha19/ping-island). Removed: remote
// agent service/attach modes, Codex SQLite polling, debug logging,
// non-target agents. Original copyright retained per Apache-2.0 terms;
// see THIRD_PARTY_LICENSES.md.
//
// Contract (HOOKS_DETAILED_PLAN.md §2.3):
//   1. Read hook payload JSON from stdin.
//   2. Wrap in a v1 envelope, write to the UDS.
//   3. Fire-and-forget events: exit 0 immediately.
//   4. Response events: block until the app replies (the hook config's
//      own timeout bounds this). If the app is not running, exit 0 fast
//      so agents never hang because Singularity is closed.
//   5. Translate the reply into the agent's expected stdout JSON.

import Darwin
import Foundation

let responseEvents: Set<String> = ["PermissionRequest"]

func main() {
    signal(SIGPIPE, SIG_IGN)

    let arguments = CommandLine.arguments
    let source = argumentValue("--source", in: arguments) ?? "claude"
    let clientKind = argumentValue("--client-kind", in: arguments) ?? protocolFamily(for: source)

    let stdinData = readStandardInputPayload()
    let payloadObject = (try? JSONSerialization.jsonObject(with: stdinData)) as? [String: Any] ?? [:]

    let event = argumentValue("--event", in: arguments)
        ?? payloadObject["hook_event_name"] as? String
        ?? payloadObject["event"] as? String
        ?? "UnknownEvent"

    let envelope = BridgeEnvelope(
        source: source,
        clientKind: clientKind,
        event: event,
        expectsResponse: responseEvents.contains(event),
        cwd: payloadObject["cwd"] as? String
            ?? ProcessInfo.processInfo.environment["PWD"],
        sessionId: payloadObject["session_id"] as? String
            ?? payloadObject["thread_id"] as? String,
        tty: detectTTY(),
        terminalBundleId: detectTerminalBundleId(),
        singularityTabId: ProcessInfo.processInfo.environment["SINGULARITY_TAB_ID"],
        payload: JSONValue(any: payloadObject) ?? .object([:])
    )

    guard let reply = sendEnvelope(envelope, socketPath: BridgePaths.socketPath) else {
        // App not running or reply unreadable: never fail the agent. With
        // no stdout the agent falls back to its own interactive prompt.
        exit(0)
    }

    if envelope.expectsResponse {
        let stdout = stdoutPayload(for: clientKind, event: event, reply: reply)
        FileHandle.standardOutput.write(Data(stdout.utf8))
    }
    exit(0)
}

func argumentValue(_ name: String, in arguments: [String]) -> String? {
    guard let index = arguments.firstIndex(of: name),
          arguments.indices.contains(index + 1) else { return nil }
    return arguments[index + 1]
}

/// OpenCode, Hermes, and OpenClaw hooks invoke the bridge with
/// claude-style event names, so they share the claude stdout family.
func protocolFamily(for source: String) -> String {
    source == "codex" ? "codex" : "claude"
}

func detectTTY() -> String? {
    for fd: Int32 in [STDIN_FILENO, STDOUT_FILENO, STDERR_FILENO] {
        if isatty(fd) == 1, let name = ttyname(fd) {
            return String(cString: name)
        }
    }
    // Hooks run with piped stdio: take the agent's terminal from the
    // nearest parent process that has one (exact-tab jump, PLAN.md §6a).
    return ProcessTTY.controllingTTY() ?? ProcessInfo.processInfo.environment["TTY"]
}

/// Hooks run inside the terminal's process tree, so the environment
/// tells us which app hosts the agent — used for jump-to-terminal.
func detectTerminalBundleId() -> String? {
    let environment = ProcessInfo.processInfo.environment
    if let bundleId = environment["__CFBundleIdentifier"], !bundleId.isEmpty {
        return bundleId
    }
    switch environment["TERM_PROGRAM"] {
    case "iTerm.app": return "com.googlecode.iterm2"
    case "Apple_Terminal": return "com.apple.Terminal"
    case "ghostty": return "com.mitchellh.ghostty"
    case "WarpTerminal": return "dev.warp.Warp-Stable"
    case "vscode": return "com.microsoft.VSCode"
    case "WezTerm": return "com.github.wez.wezterm"
    case "kitty": return "net.kovidgoyal.kitty"
    default: return nil
    }
}

// MARK: - stdin

/// Read the hook payload without ever hanging: agents are expected to
/// close stdin after writing, but a defensive poll loop (pattern from
/// ping-island) stops early once a complete top-level JSON object has
/// arrived or the pipe goes quiet.
func readStandardInputPayload() -> Data {
    let fd = FileHandle.standardInput.fileDescriptor
    guard isatty(fd) == 0 else { return Data() }

    let flags = fcntl(fd, F_GETFL)
    if flags >= 0 {
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
    }

    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 4096)
    var sawFirstChunk = false

    while true {
        if isCompleteJSONObject(data) { return data }

        var descriptor = pollfd(fd: fd, events: Int16(POLLIN | POLLHUP), revents: 0)
        let timeout: Int32 = sawFirstChunk ? 20 : 150
        let pollResult = poll(&descriptor, 1, timeout)
        if pollResult == 0 { return data }
        if pollResult < 0 {
            if errno == EINTR { continue }
            return data
        }

        while true {
            let count = read(fd, &buffer, buffer.count)
            if count > 0 {
                sawFirstChunk = true
                data.append(buffer, count: count)
                continue
            }
            if count == 0 { return data }
            if errno == EINTR { continue }
            if errno == EAGAIN || errno == EWOULDBLOCK { break }
            return data
        }

        if descriptor.revents & Int16(POLLHUP) != 0, !sawFirstChunk {
            return data
        }
    }
}

/// Cheap brace-depth scan (string-aware) so we can stop reading as soon
/// as one top-level JSON object is complete.
func isCompleteJSONObject(_ data: Data) -> Bool {
    var depth = 0
    var sawStart = false
    var insideString = false
    var escaping = false

    for byte in data {
        if insideString {
            if escaping {
                escaping = false
            } else if byte == 0x5C {
                escaping = true
            } else if byte == 0x22 {
                insideString = false
            }
            continue
        }
        switch byte {
        case 0x22: insideString = true
        case 0x7B: sawStart = true; depth += 1
        case 0x7D where sawStart:
            depth -= 1
            if depth == 0 { return true }
        default: break
        }
    }
    return false
}

// MARK: - Socket

/// Send the envelope; for response events block until the app replies.
/// Returns nil when the app is unreachable or sent nothing.
func sendEnvelope(_ envelope: BridgeEnvelope, socketPath: String) -> BridgeReply? {
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { return nil }
    defer { close(fd) }

    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let utf8 = socketPath.utf8CString.map(UInt8.init(bitPattern:))
    guard utf8.count <= MemoryLayout.size(ofValue: address.sun_path) else { return nil }
    withUnsafeMutableBytes(of: &address.sun_path) { buffer in
        buffer.copyBytes(from: utf8)
    }

    let connected = withUnsafePointer(to: &address) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    guard connected == 0 else { return nil }

    guard let data = try? JSONEncoder().encode(envelope) else { return nil }
    var written = 0
    data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
        while written < raw.count {
            let n = write(fd, raw.baseAddress!.advanced(by: written), raw.count - written)
            if n <= 0 { break }
            written += n
        }
    }
    guard written == data.count else { return nil }
    shutdown(fd, SHUT_WR)

    guard envelope.expectsResponse else { return nil }

    // Block until the app replies or closes the connection. The hook
    // config's own timeout (86 400 s) is the outer bound.
    var replyData = Data()
    var buffer = [UInt8](repeating: 0, count: 4096)
    while true {
        let count = read(fd, &buffer, buffer.count)
        if count > 0 {
            replyData.append(buffer, count: count)
            if let reply = try? JSONDecoder().decode(BridgeReply.self, from: replyData) {
                return reply
            }
            continue
        }
        if count < 0 && errno == EINTR { continue }
        break
    }
    return try? JSONDecoder().decode(BridgeReply.self, from: replyData)
}

// MARK: - stdout translation

/// Claude-family decision shape follows ping-island's field-tested
/// format (`decision.behavior`), not the sketch in the planning doc.
func stdoutPayload(for clientKind: String, event: String, reply: BridgeReply) -> String {
    switch reply.decision {
    case BridgeDecision.allow:
        return #"{"hookSpecificOutput":{"hookEventName":"\#(event)","decision":{"behavior":"allow"}}}"#
    case BridgeDecision.deny:
        let reason = reply.payload?["reason"]?.stringValue ?? "Denied from Singularity"
        let escaped = reason
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return #"{"hookSpecificOutput":{"hookEventName":"\#(event)","decision":{"behavior":"deny","message":"\#(escaped)"}}}"#
    case BridgeDecision.answer:
        let answers = reply.payload?.foundationObject ?? [:]
        guard JSONSerialization.isValidJSONObject(answers),
              let data = try? JSONSerialization.data(withJSONObject: answers, options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return #"{"hookSpecificOutput":{"hookEventName":"\#(event)","decision":{"behavior":"allow","updatedInput":\#(json)}}}"#
    default:
        return "{}"
    }
}

main()
