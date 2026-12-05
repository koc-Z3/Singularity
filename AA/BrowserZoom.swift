// BrowserZoom.swift
// Singularity-specific: browser page zoom (PLAN.md §25) — Chrome's zoom steps
// and a per-site memory (host → level in UserDefaults), so every tab on a
// site opens at the zoom last chosen for it. Applied with WKWebView.pageZoom
// in BrowserTabView.swift. Foundation-only so SingularityHooksTest can cover it.

import Foundation

enum BrowserZoom {
    /// Chrome's zoom steps.
    static let levels: [Double] = [0.25, 0.33, 0.5, 0.67, 0.75, 0.8, 0.9, 1.0,
                                   1.1, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0, 4.0, 5.0]

    static func zoomIn(from level: Double) -> Double {
        levels.first { $0 > level + 0.001 } ?? levels[levels.count - 1]
    }

    static func zoomOut(from level: Double) -> Double {
        levels.last { $0 < level - 0.001 } ?? levels[0]
    }

    static func label(_ level: Double) -> String { "\(Int((level * 100).rounded()))%" }

    static func isDefault(_ level: Double) -> Bool { abs(level - 1) < 0.001 }
}

/// host → zoom level; 100 % is stored as "no entry".
final class BrowserZoomStore {
    static let shared = BrowserZoomStore()
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults = .standard, key: String = "browserZoomBySite") {
        self.defaults = defaults
        self.key = key
    }

    private var table: [String: Double] {
        get { defaults.dictionary(forKey: key) as? [String: Double] ?? [:] }
        set { defaults.set(newValue, forKey: key) }
    }

    static func siteKey(_ host: String?) -> String? {
        guard let host = host?.lowercased(), !host.isEmpty else { return nil }
        return host
    }

    func level(forHost host: String?) -> Double {
        guard let site = Self.siteKey(host) else { return 1 }
        return table[site] ?? 1
    }

    func set(_ level: Double, forHost host: String?) {
        guard let site = Self.siteKey(host) else { return }
        var t = table
        if BrowserZoom.isDefault(level) { t.removeValue(forKey: site) } else { t[site] = level }
        table = t
    }
}
