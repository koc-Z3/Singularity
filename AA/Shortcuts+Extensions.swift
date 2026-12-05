// Shortcuts+Extensions.swift
// Notification names used across the app. (The speaktype-derived
// recording names and the KeyboardShortcuts name were removed with
// voice input on 2026-11-17.)

import Foundation

extension Notification.Name {
    static let openNotchRequested = Notification.Name("openNotchRequested")
    /// Collapse the notch (before showing a system panel or dialog).
    static let closeNotchRequested = Notification.Name("closeNotchRequested")
    /// Browser puzzle menu → "Manage extensions": Settings → Browser.
    static let openBrowserSettingsRequested = Notification.Name("openBrowserSettingsRequested")
    /// Settings → Display → "Show notch on" changed (§22).
    static let notchScreenSettingChanged = Notification.Name("notchScreenSettingChanged")
    /// An external agent session started/stopped needing a decision
    /// (approval or question) — drives the auto-expand popup.
    static let agentAttentionBegan = Notification.Name("agentAttentionBegan")
    static let agentAttentionEnded = Notification.Name("agentAttentionEnded")
    /// From the agent list: show the full attention panel again (for
    /// questions the inline buttons can't answer).
    static let showAttentionPanel = Notification.Name("showAttentionPanel")
}
