// NowPlaying.swift
// Singularity-specific: now-playing state for the top bar (PLAN.md §10).
// - NowPlayingInfo: the track, its position and how to advance that
//   position while it plays.
// - NowPlayingStream: folds one line of `mediaremote-adapter.pl stream`
//   output into the current state.
// - NowPlayingAppleScript: the Music / Spotify fallback.
// Foundation-only so SingularityHooksTest can cover it.

import Foundation

struct NowPlayingInfo: Equatable {
    var bundleId = ""        // payload parentApplicationBundleIdentifier ?? bundleIdentifier
    var title = ""
    var artist = ""
    var album = ""
    var duration: Double = 0 // seconds
    var elapsed: Double = 0  // seconds, at `timestamp`
    var timestamp: Date? = nil
    var isPlaying = false    // payload "playing"
    var artwork: Data? = nil // payload "artworkData", base64

    /// elapsed + (now - timestamp) while playing, clamped to 0...duration when duration > 0.
    func elapsed(at now: Date) -> Double {
        var value = elapsed
        if isPlaying, let timestamp {
            value += now.timeIntervalSince(timestamp)
        }
        if duration > 0 {
            value = min(max(value, 0), duration)
        }
        return value
    }
}

enum NowPlayingStream {
    /// Apply one line of `mediaremote-adapter.pl stream` output.
    static func apply(_ line: Data, to current: NowPlayingInfo?) -> NowPlayingInfo? {
        guard let object = try? JSONSerialization.jsonObject(with: line),
              let root = object as? [String: Any] else {
            return current
        }

        if let type = root["type"] {
            guard let typeString = type as? String, typeString == "data" else { return current }
        }

        guard let payload = root["payload"] as? [String: Any], !payload.isEmpty else {
            return nil
        }

        let isDiff = (root["diff"] as? Bool) ?? false
        var info = (isDiff ? current : nil) ?? NowPlayingInfo()

        func stringValue(_ key: String) -> String? {
            guard let value = payload[key] else { return nil }
            if value is NSNull { return "" }
            return value as? String
        }

        func doubleValue(_ key: String) -> Double? {
            guard let value = payload[key] else { return nil }
            if value is NSNull { return 0 }
            // JSON true/false are NSNumbers too; `is Bool` also matches the
            // numbers 0 and 1, so check for a real CFBoolean instead.
            guard let number = value as? NSNumber,
                  CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
            return number.doubleValue
        }

        func boolValue(_ key: String) -> Bool? {
            guard let value = payload[key] else { return nil }
            if value is NSNull { return false }
            return value as? Bool
        }

        if let value = stringValue("title") { info.title = value }
        if let value = stringValue("artist") { info.artist = value }
        if let value = stringValue("album") { info.album = value }
        if let value = doubleValue("duration") { info.duration = value }
        if let value = doubleValue("elapsedTime") { info.elapsed = value }
        if let value = boolValue("playing") { info.isPlaying = value }

        if let value = payload["timestamp"] {
            if value is NSNull {
                info.timestamp = nil
            } else if let string = value as? String {
                info.timestamp = ISO8601DateFormatter().date(from: string)
            }
        }

        if let value = payload["artworkData"] {
            if value is NSNull {
                info.artwork = nil
            } else if let string = value as? String {
                info.artwork = Data(base64Encoded: string)
            } else {
                info.artwork = nil
            }
        }

        if let parent = payload["parentApplicationBundleIdentifier"] as? String, !parent.isEmpty {
            info.bundleId = parent
        } else if let bundle = payload["bundleIdentifier"] as? String, !bundle.isEmpty {
            info.bundleId = bundle
        }

        return info.title.isEmpty ? nil : info
    }
}

extension NowPlayingStream {
    /// `mediaremote-adapter.pl get --bundle-id=<id>` prints a list with one
    /// payload per matching player (PLAN.md §16). Players without a title
    /// are dropped; an empty bundle id falls back to `bundleId`.
    static func players(fromGetOutput data: Data, bundleId: String) -> [NowPlayingInfo] {
        guard let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return [] }
        return list.compactMap { payload in
            let wrapped: [String: Any] = ["type": "data", "diff": false, "payload": payload]
            guard let line = try? JSONSerialization.data(withJSONObject: wrapped),
                  var info = apply(line, to: nil) else { return nil }
            if info.bundleId.isEmpty { info.bundleId = bundleId }
            return info
        }
    }
}

enum MediaApp: String, CaseIterable {
    case music = "com.apple.Music"
    case spotify = "com.spotify.client"

    var scriptName: String {
        switch self {
        case .music: return "Music"
        case .spotify: return "Spotify"
        }
    }
}

enum NowPlayingAppleScript {
    static func source(for app: MediaApp) -> String {
        """
        tell application "\(app.scriptName)"
            try
                if player state is stopped then return "stopped"
                return (player state as text) & "|||" & (name of current track as text) & "|||" & (artist of current track as text) & "|||" & (album of current track as text) & "|||" & (duration of current track as text) & "|||" & (player position as text)
            on error
                return "stopped"
            end try
        end tell
        """
    }

    static func parse(_ output: String, app: MediaApp) -> NowPlayingInfo? {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "stopped" { return nil }

        let parts = trimmed.components(separatedBy: "|||")
        guard parts.count == 6 else { return nil }

        let state = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        let isPlaying: Bool
        switch state {
        case "playing": isPlaying = true
        case "paused": isPlaying = false
        default: return nil
        }

        func number(_ text: String) -> Double? {
            Double(text.replacingOccurrences(of: ",", with: "."))
        }

        guard let duration = number(parts[4]), let elapsed = number(parts[5]) else { return nil }

        var info = NowPlayingInfo()
        info.bundleId = app.rawValue
        info.title = parts[1]
        info.artist = parts[2]
        info.album = parts[3]
        info.duration = app == .spotify ? duration / 1000 : duration
        info.elapsed = elapsed
        info.timestamp = Date()
        info.isPlaying = isPlaying
        return info
    }

    static func command(_ verb: String, for app: MediaApp) -> String {
        "tell application \"\(app.scriptName)\" to \(verb)"
    }
}
