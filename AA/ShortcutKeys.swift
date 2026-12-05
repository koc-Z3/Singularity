// ShortcutKeys.swift
// Singularity-specific: the one key table for configurable shortcuts, shared
// by the recorder in Settings and the global hotkey parser in AppDelegate
// so a recorded shortcut is always one the parser can match.
// Foundation-only so SingularityHooksTest can cover it.

import Foundation

enum ShortcutKeys {
    /// ANSI-US virtual keycodes (Carbon HIToolbox kVK_* values).
    static let codes: [String: Int64] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7,
        "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15,
        "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22,
        "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29,
        "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36,
        "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43,
        "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49,
        "`": 50, "delete": 51, "escape": 53,
        "left": 123, "right": 124, "down": 125, "up": 126,
    ]

    private static let names: [Int64: String] = Dictionary(uniqueKeysWithValues: codes.map { ($1, $0) })

    static let escapeKeyCode: Int64 = 53

    static func name(forKeyCode code: Int64) -> String? { names[code] }

    /// The settings string ("ctrl+shift+o") for a key press, or nil when it
    /// can't be a global shortcut: an unknown key, or no ⌃/⌘/⌥ — a bare
    /// key (or shift+key) would swallow ordinary typing in every app.
    static func shortcutString(keyCode: Int64, control: Bool, command: Bool, option: Bool, shift: Bool) -> String? {
        guard control || command || option, let key = name(forKeyCode: keyCode) else { return nil }
        var parts: [String] = []
        if control { parts.append("ctrl") }
        if command { parts.append("cmd") }
        if option { parts.append("alt") }
        if shift { parts.append("shift") }
        parts.append(key)
        return parts.joined(separator: "+")
    }

    /// "cmd+shift+o" → "⌘⇧O", for badges and tips.
    static func symbols(_ raw: String) -> String {
        let parts = raw.split(separator: "+").map(String.init)
        var result = ""
        for p in parts {
            switch p {
            case "ctrl":  result += "⌃"
            case "cmd":   result += "⌘"
            case "alt":   result += "⌥"
            case "shift": result += "⇧"
            case "return": result += "⏎"
            case "tab":   result += "⇥"
            case "space": result += "␣"
            case "delete": result += "⌫"
            case "escape": result += "⎋"
            case "up":    result += "↑"
            case "down":  result += "↓"
            case "left":  result += "←"
            case "right": result += "→"
            default:      result += p.uppercased()
            }
        }
        return result
    }
}
