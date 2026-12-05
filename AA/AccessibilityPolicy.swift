// AccessibilityPolicy.swift
// Singularity-specific (PLAN.md §39 D8): when to ask for the Accessibility
// permission and what Settings says about it. Foundation only: also
// compiled into SingularityHooksTest.

import Foundation

enum AccessibilityPolicy {
    /// UserDefaults key: Singularity already asked the system to prompt once.
    static let promptedKey = "accessibilityPrompted"
    /// How often to check again while the permission is missing (s).
    static let pollInterval: TimeInterval = 2
    /// System Settings → Privacy & Security → Accessibility.
    static let settingsURL = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"

    /// Ask only when the permission is missing and Singularity never asked before.
    static func shouldPrompt(trusted: Bool, alreadyPrompted: Bool) -> Bool {
        !trusted && !alreadyPrompted
    }

    /// The description under the Accessibility row in Settings.
    static func statusText(trusted: Bool) -> String {
        trusted
            ? "On. The shortcut works in every app."
            : "Off. The shortcut needs this permission. Click Open System Settings, then turn on Singularity under Accessibility."
    }
}
