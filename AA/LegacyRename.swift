// LegacyRename.swift
// Singularity-specific (PLAN.md §43): the app was called AskAgent before
// 2026-12-05. Once, at launch, before anything reads the data folder or the
// settings, this moves an AskAgent install over: the data folder, the AI
// usage folder, the settings, and the agent hooks and plugins that still
// call the old bridge. Foundation-only: also compiled into SingularityHooksTest.

import Foundation

/// The names the app used before the rebrand. Only this file and the
/// installers' legacy checks use them.
enum LegacyNames {
    static let dataFolder = ".askagent"
    static let usageFolder = "AskAgent"
    static let defaultsDomain = "com.askagent.app"
    static let keychainService = "com.askagent.app"
    static let openCodePluginFile = "askagent.js"
    static let openClawHookFolder = "askagent-openclaw"
    static let hermesPlugin = "askagent"
}

enum LegacyRename {
    static let doneKey = "legacyRenameDone"

    struct Report: Equatable {
        var movedDataFolder = false
        var movedUsageFolder = false
        var copiedSettings = 0
        var cleanedIntegrations = 0
    }

    /// Runs once per Mac (a key in the new settings). `oldDefaults` is the
    /// old app's settings domain, nil when there is none.
    @discardableResult
    static func run(
        home: String = NSHomeDirectory(),
        defaults: UserDefaults = .standard,
        newDomain: String? = Bundle.main.bundleIdentifier,
        oldDefaults: [String: Any]? = UserDefaults.standard.persistentDomain(forName: LegacyNames.defaultsDomain)
    ) -> Report? {
        guard !defaults.bool(forKey: doneKey) else { return nil }
        var report = Report()
        report.movedDataFolder = moveDataFolder(home: home)
        report.movedUsageFolder = moveFolder(
            from: "\(home)/Library/Application Support/\(LegacyNames.usageFolder)",
            to: "\(home)/Library/Application Support/Singularity"
        )
        let existing = newDomain.flatMap { defaults.persistentDomain(forName: $0) } ?? [:]
        report.copiedSettings = copySettings(oldDefaults ?? [:], existing: existing, into: defaults)
        report.cleanedIntegrations = removeOldIntegrations(home: home)
        defaults.set(true, forKey: doneKey)
        return report
    }

    /// `~/.askagent` → `~/.singularity-app`, without the old socket and the
    /// old bridge (the app copies the new bridge at launch).
    static func moveDataFolder(home: String) -> Bool {
        let old = "\(home)/\(LegacyNames.dataFolder)"
        for leftover in ["agent.sock", "bin/askagent-bridge", "bin/askagent-statusline"] {
            try? FileManager.default.removeItem(atPath: "\(old)/\(leftover)")
        }
        return moveFolder(from: old, to: "\(home)/.singularity-app")
    }

    /// Moves `old` to `new` only when `new` does not exist yet, so nothing
    /// written by Singularity is ever overwritten.
    static func moveFolder(from old: String, to new: String) -> Bool {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: old, isDirectory: &isDirectory), isDirectory.boolValue,
              !fm.fileExists(atPath: new) else { return false }
        do {
            try fm.createDirectory(
                atPath: (new as NSString).deletingLastPathComponent,
                withIntermediateDirectories: true
            )
            try fm.moveItem(atPath: old, toPath: new)
            return true
        } catch {
            return false
        }
    }

    /// Copies each old setting the new settings domain (`existing`) doesn't
    /// have yet. Registered defaults don't count: the user's choice wins.
    static func copySettings(_ old: [String: Any], existing: [String: Any], into defaults: UserDefaults) -> Int {
        var copied = 0
        for (key, value) in old where existing[key] == nil && key != doneKey {
            defaults.set(value, forKey: key)
            copied += 1
        }
        return copied
    }

    /// Removes hooks and plugins that call the old bridge. The new ones are
    /// written by AgentHooksSetup right after, if the user said yes to hooks.
    static func removeOldIntegrations(home: String) -> Int {
        var cleaned = 0
        for path in ["\(home)/.claude/settings.json", "\(home)/.codex/hooks.json"]
        where FileManager.default.fileExists(atPath: path) {
            if (try? JSONHookInstaller.uninstall(
                settingsPath: path, markers: [JSONHookInstaller.legacyCommandMarker]
            )) == true { cleaned += 1 }
        }
        if (try? OpenCodeHookInstaller.uninstall(
            pluginPath: "\(home)/.config/opencode/plugins/\(LegacyNames.openCodePluginFile)",
            configPath: "\(home)/.config/opencode/opencode.json"
        )) == true { cleaned += 1 }
        if (try? OpenClawHookInstaller.uninstall(
            hookDirectory: "\(home)/.openclaw/hooks/\(LegacyNames.openClawHookFolder)",
            configPath: "\(home)/.openclaw/openclaw.json"
        )) == true { cleaned += 1 }
        if (try? AppDataCleanup.removeOwnStatusLine(settingsPath: "\(home)/.claude/settings.json")) == true {
            cleaned += 1
        }
        if renameHermes(home: home) { cleaned += 1 }
        return cleaned
    }

    /// Hermes: delete the old plugin folder; in `~/.hermes/config.yaml`
    /// rename the plugin list item and the approval transport.
    static func renameHermes(home: String) -> Bool {
        var changed = false
        let oldPlugin = "\(home)/.hermes/plugins/\(LegacyNames.hermesPlugin)"
        if FileManager.default.fileExists(atPath: oldPlugin) {
            try? FileManager.default.removeItem(atPath: oldPlugin)
            changed = true
        }
        let configPath = "\(home)/.hermes/config.yaml"
        if let yaml = try? String(contentsOfFile: configPath, encoding: .utf8) {
            let renamed = renamedHermesConfig(yaml)
            if renamed != yaml, (try? renamed.write(toFile: configPath, atomically: true, encoding: .utf8)) != nil {
                changed = true
            }
        }
        return changed
    }

    /// Renames `- askagent` list items, `askagent` inside an inline
    /// `enabled: [...]` list, and `transport: askagent`. Nothing else.
    static func renamedHermesConfig(_ yaml: String) -> String {
        let old = LegacyNames.hermesPlugin
        let lines = yaml.components(separatedBy: "\n").map { line -> String in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let indent = String(line.prefix(while: { $0 == " " || $0 == "\t" }))
            let bare = { (s: String) in s.trimmingCharacters(in: CharacterSet(charactersIn: "\"' ")) }
            if trimmed.hasPrefix("- "), bare(String(trimmed.dropFirst(2))) == old {
                return "\(indent)- singularity"
            }
            if trimmed.hasPrefix("transport:"), bare(String(trimmed.dropFirst("transport:".count))) == old {
                return "\(indent)transport: singularity"
            }
            if trimmed.hasPrefix("enabled:"), line.contains(old), let open = line.firstIndex(of: "["), let close = line.lastIndex(of: "]"), open < close {
                let items = line[line.index(after: open)..<close].split(separator: ",").map { item -> String in
                    bare(String(item)) == old ? "singularity" : item.trimmingCharacters(in: .whitespaces)
                }
                return String(line[...open]) + items.joined(separator: ", ") + String(line[close...])
            }
            return line
        }
        return lines.joined(separator: "\n")
    }
}
