// AppDataCleanup.swift
// Singularity-specific: housekeeping for ~/.singularity-app. Tab logs are written
// for every notch terminal tab but never read back, so a tab's log goes
// when the tab is closed and, at launch, logs of tabs that no longer
// exist are removed. Leftovers of the removed voice input go once.
// Foundation-only so SingularityHooksTest can cover it.

import Foundation

enum AppDataCleanup {
    static var dataDir: String { "\(NSHomeDirectory())/.singularity-app" }
    static var sessionsDir: String { "\(dataDir)/sessions" }

    static func logPath(for tabId: UUID, in dir: String = sessionsDir) -> String {
        "\(dir)/\(tabId.uuidString).log"
    }

    /// Log files in `fileNames` that belong to no open tab. Only names of
    /// the form "<UUID>.log" count; anything else in the folder is left.
    static func orphanLogs(fileNames: [String], openTabIds: Set<UUID>) -> [String] {
        fileNames.filter { name in
            guard name.hasSuffix(".log"), let id = UUID(uuidString: String(name.dropLast(4))) else { return false }
            return !openTabIds.contains(id)
        }
    }

    /// Delete orphaned tab logs. Returns how many were removed.
    @discardableResult
    static func pruneOrphanLogs(openTabIds: Set<UUID>, in dir: String = sessionsDir) -> Int {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
        var removed = 0
        for name in orphanLogs(fileNames: names, openTabIds: openTabIds) {
            if (try? FileManager.default.removeItem(atPath: "\(dir)/\(name)")) != nil { removed += 1 }
        }
        return removed
    }

    /// Items the removed voice input (2026-11-17) left behind.
    static func voiceLeftovers(in dir: String = dataDir) -> [String] {
        ["\(dir)/stt-venv", "\(dir)/stt-debug.log"]
    }

    /// Items the removed usage meters (2026-11-25) left behind.
    static func usageLeftovers(in dir: String = dataDir) -> [String] {
        ["\(dir)/bin/singularity-statusline", "\(dir)/rate-limits.json"]
    }

    @discardableResult
    static func removeUsageLeftovers(in dir: String = dataDir) -> Int {
        var removed = 0
        for path in usageLeftovers(in: dir) where FileManager.default.fileExists(atPath: path) {
            if (try? FileManager.default.removeItem(atPath: path)) != nil { removed += 1 }
        }
        return removed
    }

    /// Remove Claude Code's statusLine only if it is Singularity's own (its
    /// command runs singularity-statusline). Any other statusLine, and every
    /// other setting, is left as it is. Returns true when the file changed.
    @discardableResult
    static func removeOwnStatusLine(settingsPath: String) throws -> Bool {
        let url = URL(fileURLWithPath: settingsPath)
        guard let data = try? Data(contentsOf: url), !data.isEmpty,
              var root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let statusLine = root["statusLine"] as? [String: Any],
              let command = statusLine["command"] as? String,
              command.contains("singularity-statusline") || command.contains("askagent-statusline") else { return false }
        root.removeValue(forKey: "statusLine")
        try ConfigJSON.write(try ConfigJSON.data(root), to: url)
        return true
    }

    @discardableResult
    static func removeVoiceLeftovers(in dir: String = dataDir) -> Int {
        var removed = 0
        for path in voiceLeftovers(in: dir) where FileManager.default.fileExists(atPath: path) {
            if (try? FileManager.default.removeItem(atPath: path)) != nil { removed += 1 }
        }
        return removed
    }
}
