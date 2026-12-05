// UsageFormat.swift
// Singularity AI usage (PLAN.md §30): what the panel and the top-bar item
// show, as OpenUsage 0.6.28 (MIT) shows it — its plugin on/off/order rules
// (lib/settings.ts normalizePluginSettings), the menu-bar line choice
// (lib/tray-primary-progress.ts), amounts in "left" mode and reset labels
// (components/provider-card.tsx, lib/reset-tooltip.ts, lib/pace-tooltip.ts).
// Foundation only, tested headless.

import Foundation

/// Which plugins are on and in what order (OpenUsage's `plugins` setting).
struct UsagePluginSettings: Equatable, Codable {
    var order: [String]
    var disabled: [String]

    static let defaultEnabled: Set<String> = ["claude", "codex", "cursor"]

    /// Known ids only, no repeats; ids not yet in `order` are appended and,
    /// unless OpenUsage enables them by default, start disabled.
    func normalized(knownIds: [String]) -> UsagePluginSettings {
        let known = Set(knownIds)
        var seen = Set<String>()
        var order: [String] = []
        for id in self.order where known.contains(id) && !seen.contains(id) {
            seen.insert(id)
            order.append(id)
        }
        var added: [String] = []
        for id in knownIds where !seen.contains(id) {
            seen.insert(id)
            order.append(id)
            added.append(id)
        }
        var disabled = self.disabled.filter { known.contains($0) }
        for id in added where !Self.defaultEnabled.contains(id) && !disabled.contains(id) {
            disabled.append(id)
        }
        return UsagePluginSettings(order: order, disabled: disabled)
    }

    var enabledInOrder: [String] { order.filter { !disabled.contains($0) } }

    /// OpenUsage's settings.json → its `plugins` object, if there is one.
    static func fromOpenUsageSettings(_ data: Data) -> UsagePluginSettings? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let plugins = root["plugins"] as? [String: Any] else { return nil }
        return UsagePluginSettings(order: plugins["order"] as? [String] ?? [],
                                   disabled: plugins["disabled"] as? [String] ?? [])
    }
}

enum UsageFormat {
    /// formatCompactDuration: "2d 5h", "4h 12m", "45m", "<1m"; nil when ≤ 0.
    static func compactDuration(_ seconds: TimeInterval) -> String? {
        guard seconds.isFinite, seconds > 0 else { return nil }
        let totalMinutes = Int(seconds) / 60
        let totalHours = totalMinutes / 60
        let days = totalHours / 24
        if days > 0 { return "\(days)d \(totalHours % 24)h" }
        if totalHours > 0 { return "\(totalHours)h \(totalMinutes % 60)m" }
        if totalMinutes > 0 { return "\(totalMinutes)m" }
        return "<1m"
    }

    static func parseDate(_ text: String) -> Date? {
        let full = ISO8601DateFormatter()
        full.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = full.date(from: text) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: text)
    }

    /// "Resets soon" within 5 minutes, else "Resets in 3h 12m".
    static func resetLabel(_ resetsAt: String?, now: Date) -> String? {
        guard let resetsAt, let date = parseDate(resetsAt) else { return nil }
        let delta = date.timeIntervalSince(now)
        if delta < 5 * 60 { return "Resets soon" }
        return compactDuration(delta).map { "Resets in \($0)" }
    }

    private static func number(_ value: Double, fractionDigits: Int, minimumFraction: Bool) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = fractionDigits
        formatter.minimumFractionDigits = minimumFraction ? fractionDigits : 0
        return formatter.string(from: NSNumber(value: value)) ?? "0"
    }

    /// formatFixedPrecisionNumber: whole numbers plain, else exactly 2 decimals.
    static func fixedPrecision(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        let whole = value.rounded() == value
        return number(value, fractionDigits: whole ? 0 : 2, minimumFraction: true)
    }

    /// formatCountNumber: up to 2 decimals.
    static func countNumber(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        let whole = value.rounded() == value
        return number(value, fractionDigits: whole ? 0 : 2, minimumFraction: false)
    }

    /// The amount OpenUsage shows for a progress line: left (default) or used.
    static func amountText(used: Double, limit: Double, format: ProgressFormatKind, left: Bool = true) -> String {
        let shown = left ? max(0, limit - used) : used
        let suffix = left ? " left" : ""
        switch format {
        case .percent: return "\(Int(shown.rounded()))%\(suffix)"
        case .dollars: return "$\(fixedPrecision(shown))\(suffix)"
        case .count(let unit): return "\(countNumber(shown)) \(unit)\(suffix)"
        }
    }

    /// 0…1, the part of the bar that is filled (what's left, by default).
    static func barFraction(used: Double, limit: Double, left: Bool = true) -> Double {
        guard limit > 0 else { return 0 }
        let shown = left ? max(0, limit - used) : used
        return min(max(shown / limit, 0), 1)
    }

    /// Labels of the manifest's primary progress lines, by primaryOrder.
    static func primaryLabels(_ manifest: PluginManifest) -> [String] {
        manifest.lines
            .filter { $0.type == "progress" && $0.primaryOrder != nil }
            .sorted { ($0.primaryOrder ?? 0) < ($1.primaryOrder ?? 0) }
            .map(\.label)
    }

    /// The line the menu bar shows: the first primary label present in the
    /// output as a progress line. Nil for plugins with no primary lines.
    static func primaryProgress(_ output: PluginOutput, manifest: PluginManifest)
        -> (label: String, used: Double, limit: Double, format: ProgressFormatKind)? {
        for label in primaryLabels(manifest) {
            for line in output.lines {
                if case let .progress(lineLabel, used, limit, format, _, _, _) = line, lineLabel == label {
                    return (label, used, limit, format)
                }
            }
        }
        return nil
    }
}
