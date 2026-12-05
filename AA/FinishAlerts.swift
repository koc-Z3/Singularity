// FinishAlerts.swift
// Singularity-specific: the queue behind the agent finish chip (PLAN.md §11).
// - FinishAlert: one finished session worth telling the user about.
// - FinishAlertQueue: shows one alert for 4 s, then the next in turn.
// - FinishAlertText: "Claude done · 4m 12s" and its duration format.
// Foundation-only so SingularityHooksTest can cover the queue and text.

import Foundation

struct FinishAlert: Equatable, Identifiable {
    let id: UUID
    let sessionKey: String   // "source:sessionId"
    let agentName: String    // "Claude", "OpenCode", …
    let source: String       // "claude", "opencode", …
    let worked: TimeInterval
}

struct FinishAlertQueue {
    static let showFor: TimeInterval = 4
    static let minimumWork: TimeInterval = 5

    private(set) var pending: [FinishAlert] = []
    private(set) var current: FinishAlert?
    private(set) var currentSince: Date?

    /// Ignores worked < minimumWork, and a sessionKey already current or pending.
    mutating func add(_ alert: FinishAlert, now: Date) {
        guard alert.worked >= Self.minimumWork else { return }
        if current?.sessionKey == alert.sessionKey { return }
        if pending.contains(where: { $0.sessionKey == alert.sessionKey }) { return }
        if current == nil {
            current = alert
            currentSince = now
        } else {
            pending.append(alert)
        }
    }

    /// Drops `current` once shown for showFor and promotes the next. Returns current.
    mutating func tick(now: Date) -> FinishAlert? {
        if let since = currentSince, current != nil,
           now.timeIntervalSince(since) >= Self.showFor {
            current = pending.isEmpty ? nil : pending.removeFirst()
            currentSince = current == nil ? nil : now
        }
        return current
    }

    /// A click: next one at once.
    mutating func dismissCurrent(now: Date) {
        guard current != nil else { return }
        current = pending.isEmpty ? nil : pending.removeFirst()
        currentSince = current == nil ? nil : now
    }

    mutating func clear() {
        pending.removeAll()
        current = nil
        currentSince = nil
    }
}

enum FinishAlertText {
    /// "45s", "4m 12s", "1h 03m". Round down to whole seconds first (59.6 → "59s").
    /// From one hour up, show hours and minutes only.
    static func duration(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds).rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%dh %02dm", hours, minutes)
        }
        if minutes > 0 {
            return "\(minutes)m \(secs)s"
        }
        return "\(secs)s"
    }

    /// "Claude done · 4m 12s"
    static func label(_ alert: FinishAlert) -> String {
        "\(alert.agentName) done · \(duration(alert.worked))"
    }
}
