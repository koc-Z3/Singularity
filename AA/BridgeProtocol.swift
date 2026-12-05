// BridgeProtocol.swift
// Singularity-specific envelope protocol between `singularity-bridge` and
// `HookSocketServer`, per HOOKS_DETAILED_PLAN.md §2.3. Compiled into
// BOTH the app target and the bridge tool target.
//
// `JSONValue` is adapted from ping-island's IslandShared/Models.swift
// (Apache-2.0, https://github.com/erha19/ping-island). Original
// copyright retained per Apache-2.0 terms; see THIRD_PARTY_LICENSES.md.
//
// Design choice (slice A): unlike ping-island's rich envelope, Singularity
// sends the original hook JSON verbatim in `payload` and keeps the
// bridge thin — event interpretation happens app-side in the client
// profiles (slice B). Only routing essentials are lifted to the top
// level.

import Foundation

/// v1 wire format, bridge → app.
enum BridgeTimeouts {
    /// How long the app holds a bridge blocked on a decision (matches the
    /// 86 400 s hook timeout the installers write).
    static let response: TimeInterval = 86_400
}

struct BridgeEnvelope: Codable {
    var v: Int
    var id: UUID
    /// Which agent's hook invoked the bridge: claude | codex | opencode | hermes | openclaw.
    var source: String
    /// Protocol family for stdout translation: claude | codex.
    var clientKind: String
    /// Hook event name, e.g. PreToolUse, PermissionRequest.
    var event: String
    /// When true the bridge holds its connection open until the app replies.
    var expectsResponse: Bool
    var cwd: String?
    /// session_id extracted from the payload for routing convenience.
    var sessionId: String?
    /// Controlling tty of the hooked agent, for jump-to-terminal (slice E).
    var tty: String?
    /// Bundle id of the terminal app hosting the agent (slice E jump).
    var terminalBundleId: String?
    /// Set when the agent runs in one of the notch's own tabs: that tab's
    /// id, from the SINGULARITY_TAB_ID variable each tab's shell exports.
    var singularityTabId: String?
    /// Original hook JSON, verbatim.
    var payload: JSONValue

    init(
        id: UUID = UUID(),
        source: String,
        clientKind: String,
        event: String,
        expectsResponse: Bool,
        cwd: String? = nil,
        sessionId: String? = nil,
        tty: String? = nil,
        terminalBundleId: String? = nil,
        singularityTabId: String? = nil,
        payload: JSONValue
    ) {
        self.v = 1
        self.id = id
        self.source = source
        self.clientKind = clientKind
        self.event = event
        self.expectsResponse = expectsResponse
        self.cwd = cwd
        self.sessionId = sessionId
        self.tty = tty
        self.terminalBundleId = terminalBundleId
        self.singularityTabId = singularityTabId
        self.payload = payload
    }
}

/// App → bridge reply, written back over the held connection.
struct BridgeReply: Codable {
    var id: UUID
    /// "allow" | "deny" | "answer"
    var decision: String
    /// Decision context: answers for "answer", optional reason for "deny".
    var payload: JSONValue?
}

enum BridgeDecision {
    static let allow = "allow"
    static let deny = "deny"
    static let answer = "answer"
}

/// Type-safe arbitrary JSON. Adapted from ping-island (Apache-2.0).
indirect enum JSONValue: Codable, Equatable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if container.decodeNil() {
            self = .null
        } else if let bool = try? container.decode(Bool.self) {
            self = .bool(bool)
        } else if let int = try? container.decode(Int.self) {
            self = .int(int)
        } else if let double = try? container.decode(Double.self) {
            self = .double(double)
        } else if let string = try? container.decode(String.self) {
            self = .string(string)
        } else if let array = try? container.decode([JSONValue].self) {
            self = .array(array)
        } else if let object = try? container.decode([String: JSONValue].self) {
            self = .object(object)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported JSON value"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()

        switch self {
        case .null:
            try container.encodeNil()
        case .bool(let bool):
            try container.encode(bool)
        case .int(let int):
            try container.encode(int)
        case .double(let double):
            try container.encode(double)
        case .string(let string):
            try container.encode(string)
        case .array(let array):
            try container.encode(array)
        case .object(let object):
            try container.encode(object)
        }
    }

    /// Bridge from raw JSONSerialization output.
    init?(any: Any) {
        switch any {
        case is NSNull:
            self = .null
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                self = .bool(number.boolValue)
            } else if number.doubleValue == number.doubleValue.rounded(),
                      let int = Int(exactly: number) {
                self = .int(int)
            } else {
                self = .double(number.doubleValue)
            }
        case let string as String:
            self = .string(string)
        case let array as [Any]:
            self = .array(array.compactMap(JSONValue.init(any:)))
        case let object as [String: Any]:
            self = .object(object.compactMapValues(JSONValue.init(any:)))
        default:
            return nil
        }
    }

    var foundationObject: Any {
        switch self {
        case .null:
            return NSNull()
        case .bool(let bool):
            return bool
        case .int(let int):
            return int
        case .double(let double):
            return double
        case .string(let string):
            return string
        case .array(let array):
            return array.map(\.foundationObject)
        case .object(let object):
            return object.mapValues(\.foundationObject)
        }
    }

    var stringValue: String? {
        if case .string(let string) = self { return string }
        return nil
    }

    subscript(key: String) -> JSONValue? {
        if case .object(let object) = self { return object[key] }
        return nil
    }
}

enum BridgePaths {
    static var socketPath: String {
        ProcessInfo.processInfo.environment["SINGULARITY_SOCKET_PATH"]
            ?? "\(NSHomeDirectory())/.singularity-app/agent.sock"
    }

    static let installedBridgePath = "\(NSHomeDirectory())/.singularity-app/bin/singularity-bridge"
}
