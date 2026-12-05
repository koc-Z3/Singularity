import Foundation

public enum HermesConfigError: Error {
    case configNotReadable(path: String, underlying: Error)
    case writeFailed(path: String, underlying: Error)
}

public enum HermesConfigEditor {
    public static func ensurePluginEnabled(pluginName: String) throws {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let hermesDir = "\(home)/.hermes"
        let configPath = "\(hermesDir)/config.yaml"
        let backupPath = "\(hermesDir)/config.yaml.bak"

        if !fm.fileExists(atPath: hermesDir) {
            try fm.createDirectory(atPath: hermesDir, withIntermediateDirectories: true)
        }

        if !fm.fileExists(atPath: configPath) {
            try "plugins:\n  enabled:\n    - \(pluginName)\n".write(toFile: configPath, atomically: true, encoding: .utf8)
            return
        }

        let original: String
        do {
            original = try String(contentsOfFile: configPath, encoding: .utf8)
        } catch {
            throw HermesConfigError.configNotReadable(path: configPath, underlying: error)
        }

        guard let updated = insertPlugin(pluginName: pluginName, into: original) else {
            try? fm.removeItem(atPath: backupPath)
            try fm.moveItem(atPath: configPath, toPath: backupPath)
            try "plugins:\n  enabled:\n    - \(pluginName)\n".write(toFile: configPath, atomically: true, encoding: .utf8)
            return
        }

        if updated == original { return }

        if !fm.fileExists(atPath: backupPath) {
            try? fm.copyItem(atPath: configPath, toPath: backupPath)
        }

        do {
            try updated.write(toFile: configPath, atomically: true, encoding: .utf8)
        } catch {
            throw HermesConfigError.writeFailed(path: configPath, underlying: error)
        }
    }

    /// Add `pluginName` to the top-level `plugins.enabled` list, editing the
    /// text in place so the rest of the file (comments, order) survives.
    /// Handles block lists, inline lists (`enabled: []`, which Hermes
    /// itself writes for empty lists) and an inline value on `plugins:`
    /// (`{}`, `null`). Returns the input unchanged when already enabled.
    static func insertPlugin(pluginName: String, into yaml: String) -> String? {
        var lines = yaml.components(separatedBy: "\n")

        func indentOf(_ line: String) -> String { String(line.prefix(while: { $0 == " " || $0 == "\t" })) }
        func content(_ line: String) -> Substring { line.drop(while: { $0 == " " || $0 == "\t" }) }
        func isBlankOrComment(_ line: String) -> Bool {
            let c = content(line)
            return c.isEmpty || c.hasPrefix("#")
        }
        /// Text after `key:` with any trailing comment removed.
        func inlineValue(_ line: String, key: String) -> String {
            var v = String(content(line).dropFirst(key.count + 1))
            if let hash = v.range(of: " #") { v = String(v[..<hash.lowerBound]) }
            return v.trimmingCharacters(in: .whitespaces)
        }
        func unquote(_ s: String) -> String {
            s.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
        }

        // Only a top-level key counts: a `plugins:` nested under another
        // section is not Hermes's plugin list.
        guard let pluginsIdx = lines.firstIndex(where: { indentOf($0).isEmpty && content($0).hasPrefix("plugins:") }) else {
            if let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
            if !lines.isEmpty { lines.append("") }
            lines += ["plugins:", "  enabled:", "    - \(pluginName)", ""]
            return lines.joined(separator: "\n")
        }

        // `plugins: {}` / `plugins: null`: an inline value can't take a
        // nested block, so it becomes a block mapping.
        if !inlineValue(lines[pluginsIdx], key: "plugins").isEmpty {
            lines[pluginsIdx] = "plugins:"
            lines.insert(contentsOf: ["  enabled:", "    - \(pluginName)"], at: pluginsIdx + 1)
            return lines.joined(separator: "\n")
        }

        // Find `enabled:` among the direct children of `plugins:`.
        var enabledIdx: Int?
        var childIndent = "  "
        var i = pluginsIdx + 1
        while i < lines.count {
            let line = lines[i]
            if isBlankOrComment(line) { i += 1; continue }
            let indent = indentOf(line)
            if indent.isEmpty { break }
            childIndent = indent
            if content(line).hasPrefix("enabled:") { enabledIdx = i; break }
            i += 1
        }

        guard let enabledIdx else {
            lines.insert(contentsOf: ["\(childIndent)enabled:", "\(childIndent)  - \(pluginName)"], at: pluginsIdx + 1)
            return lines.joined(separator: "\n")
        }

        let enabledIndent = indentOf(lines[enabledIdx])
        let value = inlineValue(lines[enabledIdx], key: "enabled")
        if value.hasPrefix("[") && value.hasSuffix("]") {
            // Inline list: add to it in the same style.
            let items = value.dropFirst().dropLast()
                .split(separator: ",").map { unquote(String($0)) }.filter { !$0.isEmpty }
            if items.contains(pluginName) { return yaml }
            lines[enabledIdx] = "\(enabledIndent)enabled: [\((items + [pluginName]).joined(separator: ", "))]"
            return lines.joined(separator: "\n")
        }
        if !value.isEmpty {
            // `enabled: null` / `~` / a scalar: replace with a block list.
            let existing = ["null", "~"].contains(value) ? [] : [unquote(value)]
            if existing.contains(pluginName) { return yaml }
            lines[enabledIdx] = "\(enabledIndent)enabled:"
            lines.insert(contentsOf: (existing + [pluginName]).map { "\(enabledIndent)  - \($0)" }, at: enabledIdx + 1)
            return lines.joined(separator: "\n")
        }

        // Block list: look for the plugin among its items.
        var itemIndent = enabledIndent + "  "
        var j = enabledIdx + 1
        while j < lines.count {
            let line = lines[j]
            if isBlankOrComment(line) { j += 1; continue }
            let indent = indentOf(line)
            let c = content(line)
            // Items may sit at the key's own indent ("enabled:\n- x").
            guard indent.count > enabledIndent.count || (indent == enabledIndent && c.hasPrefix("- ")) else { break }
            guard c.hasPrefix("- ") else { break }
            itemIndent = indent
            var item = String(c.dropFirst(2))
            if let hash = item.range(of: " #") { item = String(item[..<hash.lowerBound]) }
            if unquote(item) == pluginName { return yaml }
            j += 1
        }
        lines.insert("\(itemIndent)- \(pluginName)", at: enabledIdx + 1)
        return lines.joined(separator: "\n")
    }
}

/// Hermes approvals answered in the notch (PLAN.md §14): Hermes's
/// `security.approval.transport` names the plugin's "singularity" transport,
/// with `transport_fallback: builtin` so Hermes still asks in its own
/// window when Singularity isn't running. Set through `hermes config`, never
/// by editing Hermes's YAML here. Calls block: run them off the main thread.
enum HermesApprovalTransport {
    static let name = "singularity"

    /// nil when Hermes isn't installed or its config can't be read.
    static func isOn(hermes: String?) -> Bool? {
        guard let hermes, let value = run(hermes, ["config", "get", "security.approval.transport"]) else { return nil }
        return value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == name
    }

    /// Returns false when a `hermes config set` failed.
    static func set(_ on: Bool, hermes: String) -> Bool {
        if on {
            return run(hermes, ["config", "set", "security.approval.transport_fallback", "builtin"]) != nil
                && run(hermes, ["config", "set", "security.approval.transport", name]) != nil
        }
        return run(hermes, ["config", "set", "security.approval.transport", "builtin"]) != nil
    }

    /// stdout, or nil if the command failed.
    private static func run(_ executable: String, _ arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8) ?? ""
    }
}
