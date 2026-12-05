// NotchLock.swift
// Singularity-specific (PLAN.md §41): lock the open notch so it does not shrink
// by itself. Foundation only: also compiled into SingularityHooksTest.

import Foundation

enum NotchLock {
    /// Hover-out, the §17 pop-up timer and the attention auto-close close
    /// only an unlocked notch. Explicit closes (⌘O, ✕) always work and unlock.
    static func autoCloseAllowed(isLocked: Bool) -> Bool { !isLocked }

    /// The lock shortcut works only while the notch is open, so other apps
    /// keep it (Safari / Chrome use ⌘L for the address bar). Returns the new
    /// lock state, or nil when the key goes on to the app in front.
    static func shortcut(isOpen: Bool, isLocked: Bool) -> Bool? {
        isOpen ? !isLocked : nil
    }

    /// The sign shown while locked, with how to unlock.
    static func tip(shortcut: String) -> String {
        "Locked · click the lock or press \(ShortcutKeys.symbols(shortcut)) to let it shrink"
    }

    static func buttonHelp(isLocked: Bool, shortcut: String) -> String {
        let keys = ShortcutKeys.symbols(shortcut)
        return isLocked
            ? "Unlock the notch (\(keys)): it shrinks again when the pointer leaves"
            : "Lock the notch open (\(keys)): it stays open when the pointer leaves"
    }
}
