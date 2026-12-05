// ClaudeHookInstaller.swift
// Singularity-specific: writes Singularity-managed hook entries into agents'
// Claude-style JSON hook configs, preserving any non-Singularity hooks
// (HOOKS_DETAILED_PLAN.md §2.1). Managed entries are identified by the
// "singularity-bridge" marker in their command string, so reinstalls are
// idempotent and uninstall is surgical.
//
// `JSONHookInstaller` is the shared core; Claude Code and Codex both
// speak this format (Codex uses Claude-style event names per the plan's
// per-agent matrix). Pattern from ping-island's HookInstaller
// (Apache-2.0). Foundation-only: also compiled into SingularityHooksTest.

import Foundation

enum ClaudeHookInstallerError: Error {
    case unparseableSettings
}

enum JSONHookInstaller {
    static let commandMarker = "singularity-bridge"
    /// The bridge's name before the rebrand (PLAN.md §43): entries that run it
    /// are ours too, so install and uninstall remove them.
    static let legacyCommandMarker = "askagent-bridge"

    /// Install/refresh managed entries for `source` into a Claude-style
    /// hooks JSON file. Returns true when the file changed. Throws
    /// rather than clobbering a settings file it cannot parse.
    @discardableResult
    static func install(
        settingsPath: String,
        bridgePath: String,
        source: String,
        events: [String],
        matcherEvents: Set<String>
    ) throws -> Bool {
        try rewrite(settingsPath: settingsPath) { hooks in
            for event in events {
                var entries = strippedOfManagedEntries(hooks[event] as? [[String: Any]] ?? [])

                var command: [String: Any] = [
                    "type": "command",
                    "command": "\(ShellQuote.quote(bridgePath)) --source \(source) --event \(event)",
                ]
                if event == "PermissionRequest" {
                    command["timeout"] = 86_400
                }
                var entry: [String: Any] = ["hooks": [command]]
                if matcherEvents.contains(event) {
                    entry["matcher"] = "*"
                }
                entries.append(entry)
                hooks[event] = entries
            }
        }
    }

    /// Strip every Singularity-managed entry. Returns true when the file changed.
    @discardableResult
    static func uninstall(
        settingsPath: String,
        markers: [String] = [commandMarker, legacyCommandMarker]
    ) throws -> Bool {
        try rewrite(settingsPath: settingsPath) { hooks in
            for (event, value) in hooks {
                guard let entries = value as? [[String: Any]] else { continue }
                let kept = strippedOfManagedEntries(entries, markers: markers)
                if kept.isEmpty {
                    hooks.removeValue(forKey: event)
                } else {
                    hooks[event] = kept
                }
            }
        }
    }

    private static func strippedOfManagedEntries(
        _ entries: [[String: Any]],
        markers: [String] = [commandMarker, legacyCommandMarker]
    ) -> [[String: Any]] {
        entries.filter { entry in
            let commands = entry["hooks"] as? [[String: Any]] ?? []
            return !commands.contains { command in
                guard let text = command["command"] as? String else { return false }
                return markers.contains { text.contains($0) }
            }
        }
    }

    private static func rewrite(
        settingsPath: String,
        mutate: (inout [String: Any]) -> Void
    ) throws -> Bool {
        let url = URL(fileURLWithPath: settingsPath)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let existingData = try? Data(contentsOf: url)
        var root: [String: Any] = [:]
        if let existingData, !existingData.isEmpty {
            guard let parsed = (try? JSONSerialization.jsonObject(with: existingData)) as? [String: Any] else {
                throw ClaudeHookInstallerError.unparseableSettings
            }
            root = parsed
        }

        var hooks = root["hooks"] as? [String: Any] ?? [:]
        mutate(&hooks)
        if hooks.isEmpty {
            root.removeValue(forKey: "hooks")
        } else {
            root["hooks"] = hooks
        }

        let newData = try ConfigJSON.data(root)
        if existingData == newData {
            return false
        }
        try ConfigJSON.write(newData, to: url)
        return true
    }
}

/// Writing another tool's JSON config (Claude Code, Codex, OpenCode,
/// OpenClaw): follow a symlinked file to its target, so a dotfiles link
/// survives the atomic replace, and don't escape "/" — JSONSerialization
/// would otherwise rewrite every path in the user's file as "\\/".
enum ConfigJSON {
    static let writeOptions: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]

    static func data(_ root: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: root, options: writeOptions)
    }

    static func write(_ data: Data, to url: URL) throws {
        try data.write(to: url.resolvingSymlinksInPath(), options: .atomic)
    }
}

/// Paths we put into shell commands other tools run (hook commands, the
/// statusLine, the statusline script): quoted only when needed, so a home
/// folder like "/Users/John Smith" works and ordinary installs stay
/// byte-identical (no config rewrite).
enum ShellQuote {
    private static let safe = CharacterSet(charactersIn:
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/._-+=:,@%")

    static func quote(_ value: String) -> String {
        if !value.isEmpty, value.unicodeScalars.allSatisfy(safe.contains) { return value }
        return "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

enum ClaudeHookInstaller {
    static let commandMarker = JSONHookInstaller.commandMarker

    /// §2.2 Claude Code event set.
    static let allEvents = [
        "SessionStart", "SessionEnd", "UserPromptSubmit",
        "PreToolUse", "PostToolUse", "PermissionRequest",
        "Notification", "Stop", "SubagentStop", "PreCompact",
    ]
    /// Tool-scoped events take a matcher; lifecycle events do not.
    static let matcherEvents: Set<String> = ["PreToolUse", "PostToolUse", "PermissionRequest"]

    static var defaultSettingsPath: String {
        "\(NSHomeDirectory())/.claude/settings.json"
    }

    @discardableResult
    static func install(
        settingsPath: String = defaultSettingsPath,
        bridgePath: String = BridgePaths.installedBridgePath
    ) throws -> Bool {
        try JSONHookInstaller.install(
            settingsPath: settingsPath,
            bridgePath: bridgePath,
            source: "claude",
            events: allEvents,
            matcherEvents: matcherEvents
        )
    }

    @discardableResult
    static func uninstall(settingsPath: String = defaultSettingsPath) throws -> Bool {
        try JSONHookInstaller.uninstall(settingsPath: settingsPath)
    }
}

enum CodexHookInstaller {
    /// §2.2 Codex event set (Claude-style names in ~/.codex/hooks.json).
    static let allEvents = [
        "SessionStart", "UserPromptSubmit",
        "PreToolUse", "PostToolUse", "PermissionRequest", "Stop",
    ]

    static var defaultSettingsPath: String {
        "\(NSHomeDirectory())/.codex/hooks.json"
    }

    /// Only installs when ~/.codex exists — never creates config for an
    /// agent the user doesn't have.
    @discardableResult
    static func installIfPresent(
        settingsPath: String = defaultSettingsPath,
        bridgePath: String = BridgePaths.installedBridgePath
    ) throws -> Bool {
        let directory = (settingsPath as NSString).deletingLastPathComponent
        guard FileManager.default.fileExists(atPath: directory) else { return false }
        return try JSONHookInstaller.install(
            settingsPath: settingsPath,
            bridgePath: bridgePath,
            source: "codex",
            events: allEvents,
            matcherEvents: ClaudeHookInstaller.matcherEvents
        )
    }

    @discardableResult
    static func uninstall(settingsPath: String = defaultSettingsPath) throws -> Bool {
        guard FileManager.default.fileExists(atPath: settingsPath) else { return false }
        return try JSONHookInstaller.uninstall(settingsPath: settingsPath)
    }
}
