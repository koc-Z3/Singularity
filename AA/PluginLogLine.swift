// PluginLogLine.swift
// Singularity-specific: one line of ~/.singularity-app/plugin.log. Metadata only —
// event, session, source, tool, size — never the payload itself: hook
// payloads carry prompts, file contents and tool output, and this log
// sits unencrypted in the home folder. Foundation-only for the tests.

import Foundation

enum PluginLogLine {
    /// Start a fresh plugin.log (the old one becomes plugin.log.1) past this.
    static let maxLogBytes = 5 * 1024 * 1024

    static func make(payload: [String: Any], now: Date = Date()) -> String {
        let eventName = (payload["hook_event_name"] as? String) ?? "UnknownEvent"
        let sessionID = (payload["session_id"] as? String) ?? "-"
        var line = "[\(ISO8601DateFormatter().string(from: now))] event=\(eventName) session=\(sessionID)"
        if let source = payload["source"] as? String {
            line += " source=\(source)"
        }
        if let toolName = payload["tool_name"] as? String {
            line += " tool=\(toolName)"
        }
        if let expects = payload["expects_response"] as? Bool {
            line += " expects_response=\(expects)"
        }
        if let status = payload["completed"] as? Bool {
            line += " completed=\(status)"
        }
        let keys = payload.keys.sorted().joined(separator: ",")
        let bytes = (try? JSONSerialization.data(withJSONObject: payload))?.count ?? 0
        line += " keys=[\(keys)] bytes=\(bytes)"
        return line + "\n"
    }
}
