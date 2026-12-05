// Settings.swift
// Singularity-specific: typed wrapper around UserDefaults for notch
// geometry + hover timing settings. Backed by @AppStorage for
// SwiftUI-native two-way binding without a third-party Defaults
// dependency.
//
// All keys live in the app's UserDefaults suite. 0 (Int) / false
// (Bool) are reserved as "use default" sentinels where applicable.

import Foundation

enum SettingsKey: String, CaseIterable {
    case notchClosedWidthOverride
    case notchClosedHeightOverride
    case notchOpenWidth
    case notchOpenHeight
    case notchShadowPadding
    case notchCornerRadiusClosedTop
    case notchCornerRadiusClosedBottom
    case notchCornerRadiusOpenTop
    case notchCornerRadiusOpenBottom
    case hoverOpenDelayMs
    case hoverCloseDelayMs
    case hoverGuardPadding
    case hoverGuardVertical
    case hoverToExpandEnabled
    case animationOpenResponse
    case animationCloseResponse
    case animationHoverResponse
    case fullscreenRevealHeight
    case terminalFontSize
    case notchBrightness
    case textBrightness
    case shortcutToggleNotch
    /// §41: lock the open notch (works only while it is open).
    case shortcutLockNotch
    case browserTabsEnabled
    case browserAppearance
    case browserBookmarksBar
    case topBarMedia
    case topBarBattery
    case topBarCalendar
    case finishAlerts
    case finishSound
    case topBarShelf
    case closedNotchMusic
    case notchScreen
    case topBarLayout
    case weatherUseLocation
    case weatherCity
    case weatherUnit
    case usageClaudeFile
    case usageCodexFile
    case usageCostLines
    /// §40: how long a decision pop-up stays (s).
    case decisionPopupSeconds
    case decisionPopupLeaveSeconds
}

enum Settings {
    private static let defaults = UserDefaults.standard

    // MARK: - Defaults

    enum Defaults {
        static let notchClosedWidthOverride: Int = 0
        static let notchClosedHeightOverride: Int = 0
        static let notchOpenWidth: Int = 640
        static let notchOpenHeight: Int = 380
        static let notchShadowPadding: Int = 20
        static let notchCornerRadiusClosedTop: Int = 6
        static let notchCornerRadiusClosedBottom: Int = 14
        static let notchCornerRadiusOpenTop: Int = 19
        static let notchCornerRadiusOpenBottom: Int = 24
        static let hoverOpenDelayMs: Int = 20
        static let hoverCloseDelayMs: Int = 100
        /// Extra transparent hover-catch zone, in points, on each side
        /// of the expanded notch (horizontal guard).
        static let hoverGuardPadding: Int = 40
        /// Extra transparent hover-catch zone, in points, below the
        /// expanded notch (vertical guard). Stacked on top of the fixed
        /// shadow-padding strip.
        static let hoverGuardVertical: Int = 20
        static let hoverToExpandEnabled: Bool = true
        static let animationOpenResponse: Double = 0.42
        static let animationCloseResponse: Double = 0.45
        static let animationHoverResponse: Double = 0.38
        static let fullscreenRevealHeight: Int = 8
        static let terminalFontSize: Int = 13
        static let notchBrightness: Int = 100
        static let textBrightness: Int = 100
        static let shortcutToggleNotch: String = "cmd+o"   // §35 (was ctrl+o)
        static let shortcutLockNotch: String = "cmd+l"     // §41
        /// Optional browser tabs (PLAN.md §7b): off until the user turns them on.
        static let browserTabsEnabled: Bool = false
        /// Browser page appearance: "system", "light" or "dark".
        static let browserAppearance: String = "system"
        /// Top-bar items in the open notch (PLAN.md §10). Calendar stays off
        /// until turned on, because turning it on asks for Calendar access.
        /// Bookmarks bar under the browser toolbar (PLAN.md §15).
        static let browserBookmarksBar: Bool = true
        static let topBarMedia: Bool = true
        static let topBarBattery: Bool = true
        static let topBarCalendar: Bool = false
        /// "Claude done · 4m 12s" in the closed notch (PLAN.md §11); sound
        /// "off", "tink" or "glass".
        static let finishAlerts: Bool = true
        static let finishSound: String = "off"
        /// File shelf (§12) and the closed-notch music visualizer (§13).
        static let topBarShelf: Bool = true
        static let closedNotchMusic: Bool = true
        /// Which screen the notch is on (§22): "builtin", "main",
        /// "followPointer" or "display:<uuid>".
        static let notchScreen: String = "builtin"
        /// Top-bar weather (§27): this Mac's location first, else the typed
        /// city; unit "" = from the system region, "celsius" or "fahrenheit".
        static let weatherUseLocation: Bool = true
        /// AI usage cost lines through ccusage (§31): on, as the owner chose.
        static let usageCostLines: Bool = true
        /// Decision pop-up (§40): stays 4 s untouched, closes 2 s after the
        /// pointer leaves it.
        static let decisionPopupSeconds: Int = 4
        static let decisionPopupLeaveSeconds: Int = 2
    }

    // MARK: - Typed accessors

    static func int(_ key: SettingsKey) -> Int {
        guard defaults.object(forKey: key.rawValue) != nil else {
            return Self.defaultInt(for: key)
        }
        return clampedInt(defaults.integer(forKey: key.rawValue), for: key)
    }

    static func setInt(_ value: Int, for key: SettingsKey) {
        defaults.set(value, forKey: key.rawValue)
    }

    static func double(_ key: SettingsKey) -> Double {
        guard defaults.object(forKey: key.rawValue) != nil else {
            return Self.defaultDouble(for: key)
        }
        return clampedDouble(defaults.double(forKey: key.rawValue), for: key)
    }

    static func setDouble(_ value: Double, for key: SettingsKey) {
        defaults.set(value, forKey: key.rawValue)
    }

    static func bool(_ key: SettingsKey) -> Bool {
        guard defaults.object(forKey: key.rawValue) != nil else {
            return Self.defaultBool(for: key)
        }
        return defaults.bool(forKey: key.rawValue)
    }

    static func setBool(_ value: Bool, for key: SettingsKey) {
        defaults.set(value, forKey: key.rawValue)
    }

    static func string(_ key: SettingsKey) -> String {
        guard let value = defaults.string(forKey: key.rawValue), !value.isEmpty else {
            return defaultString(for: key)
        }
        return value
    }

    static func setString(_ value: String, for key: SettingsKey) {
        defaults.set(value, forKey: key.rawValue)
    }

    static func resetAll() {
        for key in SettingsKey.allCases {
            defaults.removeObject(forKey: key.rawValue)
        }
    }

    // MARK: - Valid ranges
    //
    // Persisted values are clamped at read time so a bad value written by
    // the settings TextFields (or any external `defaults write`) can never
    // collapse the notch window or disable hover. Closed-size overrides
    // keep 0 as the "auto-detect" sentinel and only clamp when positive.

    static func clampedInt(_ value: Int, for key: SettingsKey) -> Int {
        switch key {
        case .notchClosedWidthOverride:
            return value <= 0 ? 0 : min(max(value, 120), 600)
        case .notchClosedHeightOverride:
            return value <= 0 ? 0 : min(max(value, 24), 64)
        case .notchOpenWidth:
            return min(max(value, 300), 2000)
        case .notchOpenHeight:
            return min(max(value, 150), 1200)
        case .notchShadowPadding:
            return min(max(value, 0), 60)
        case .notchCornerRadiusClosedTop, .notchCornerRadiusClosedBottom,
             .notchCornerRadiusOpenTop, .notchCornerRadiusOpenBottom:
            return min(max(value, 0), 40)
        case .hoverOpenDelayMs, .hoverCloseDelayMs:
            return min(max(value, 0), 5000)
        case .decisionPopupSeconds, .decisionPopupLeaveSeconds:
            return min(max(value, 1), 30)
        case .hoverGuardPadding, .hoverGuardVertical:
            return min(max(value, 0), 200)
        case .fullscreenRevealHeight:
            return min(max(value, 4), 64)
        case .terminalFontSize:
            return min(max(value, 8), 32)
        case .notchBrightness, .textBrightness:
            return min(max(value, 10), 100)
        default:
            return value
        }
    }

    static func clampedDouble(_ value: Double, for key: SettingsKey) -> Double {
        switch key {
        case .animationOpenResponse, .animationCloseResponse, .animationHoverResponse:
            return min(max(value, 0.05), 2.0)
        default:
            return value
        }
    }

    // MARK: - Default lookups

    private static func defaultInt(for key: SettingsKey) -> Int {
        switch key {
        case .notchClosedWidthOverride: return Defaults.notchClosedWidthOverride
        case .notchClosedHeightOverride: return Defaults.notchClosedHeightOverride
        case .notchOpenWidth: return Defaults.notchOpenWidth
        case .notchOpenHeight: return Defaults.notchOpenHeight
        case .notchShadowPadding: return Defaults.notchShadowPadding
        case .notchCornerRadiusClosedTop: return Defaults.notchCornerRadiusClosedTop
        case .notchCornerRadiusClosedBottom: return Defaults.notchCornerRadiusClosedBottom
        case .notchCornerRadiusOpenTop: return Defaults.notchCornerRadiusOpenTop
        case .notchCornerRadiusOpenBottom: return Defaults.notchCornerRadiusOpenBottom
        case .hoverOpenDelayMs: return Defaults.hoverOpenDelayMs
        case .hoverCloseDelayMs: return Defaults.hoverCloseDelayMs
        case .decisionPopupSeconds: return Defaults.decisionPopupSeconds
        case .decisionPopupLeaveSeconds: return Defaults.decisionPopupLeaveSeconds
        case .hoverGuardPadding: return Defaults.hoverGuardPadding
        case .hoverGuardVertical: return Defaults.hoverGuardVertical
        case .hoverToExpandEnabled: return 0
        case .fullscreenRevealHeight: return Defaults.fullscreenRevealHeight
        case .animationOpenResponse: return 0
        case .animationCloseResponse: return 0
        case .animationHoverResponse: return 0
        case .terminalFontSize: return Defaults.terminalFontSize
        case .notchBrightness: return Defaults.notchBrightness
        case .textBrightness: return Defaults.textBrightness
        case .shortcutToggleNotch, .shortcutLockNotch: return 0
        case .browserTabsEnabled: return 0
        case .browserAppearance: return 0
        case .topBarMedia, .topBarBattery, .topBarCalendar, .browserBookmarksBar,
             .finishAlerts, .finishSound, .topBarShelf, .closedNotchMusic, .notchScreen,
             .topBarLayout, .weatherUseLocation, .weatherCity, .weatherUnit,
             .usageClaudeFile, .usageCodexFile, .usageCostLines: return 0
        }
    }

    private static func defaultDouble(for key: SettingsKey) -> Double {
        switch key {
        case .animationOpenResponse: return Defaults.animationOpenResponse
        case .animationCloseResponse: return Defaults.animationCloseResponse
        case .animationHoverResponse: return Defaults.animationHoverResponse
        default: return 0.0
        }
    }

    private static func defaultBool(for key: SettingsKey) -> Bool {
        switch key {
        case .hoverToExpandEnabled: return Defaults.hoverToExpandEnabled
        case .browserTabsEnabled: return Defaults.browserTabsEnabled
        case .topBarMedia: return Defaults.topBarMedia
        case .browserBookmarksBar: return Defaults.browserBookmarksBar
        case .finishAlerts: return Defaults.finishAlerts
        case .topBarShelf: return Defaults.topBarShelf
        case .closedNotchMusic: return Defaults.closedNotchMusic
        case .topBarBattery: return Defaults.topBarBattery
        case .topBarCalendar: return Defaults.topBarCalendar
        case .weatherUseLocation: return Defaults.weatherUseLocation
        case .usageCostLines: return Defaults.usageCostLines
        default: return false
        }
    }

    private static func defaultString(for key: SettingsKey) -> String {
        switch key {
        case .shortcutToggleNotch: return Defaults.shortcutToggleNotch
        case .shortcutLockNotch: return Defaults.shortcutLockNotch
        case .browserAppearance: return Defaults.browserAppearance
        case .finishSound: return Defaults.finishSound
        case .notchScreen: return Defaults.notchScreen
        default: return ""
        }
    }
}
