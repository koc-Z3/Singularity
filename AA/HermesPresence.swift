// HermesPresence.swift
// Singularity-specific: pre-PTY spawn presence check for the Hermes Agent CLI.
// Runs `which hermes` once at app launch and resolves the executable path.
// Logs result to ~/.singularity-app/app.log (AppLogger.trace) so the user can verify from outside.

import Foundation

public enum HermesPresenceState: Equatable {
    case found(path: String)
    case notFound(hasHermesDir: Bool)
}

public enum HermesPresence {
    public static let homeDirectoryPath: String = NSHomeDirectory()
    public static let hermesDirPath: String = "\(homeDirectoryPath)/.hermes"

    private static let resolvedPathKey = "io.github.koc-z3.singularity.hermes.resolvedPath"

    public static var cachedExecutablePath: String? {
        get { UserDefaults.standard.string(forKey: resolvedPathKey) }
        set {
            if let newValue, !newValue.isEmpty {
                UserDefaults.standard.set(newValue, forKey: resolvedPathKey)
            } else {
                UserDefaults.standard.removeObject(forKey: resolvedPathKey)
            }
        }
    }

    public static func findExecutable() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["which", "hermes"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
        } catch {
            log("`which hermes` failed to launch: \(error)")
            return nil
        }

        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            return nil
        }

        let rawData = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let raw = String(data: rawData, encoding: .utf8) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let firstLine = trimmed.components(separatedBy: "\n").first ?? ""
        let normalized = (firstLine as NSString).expandingTildeInPath
        guard FileManager.default.isExecutableFile(atPath: normalized) else {
            log("`which hermes` returned '\(firstLine)' but file is not executable")
            return nil
        }
        return normalized
    }

    public static func check() -> HermesPresenceState {
        if let path = findExecutable() {
            cachedExecutablePath = path
            log("Hermes presence OK: \(path)")
            return .found(path: path)
        }
        cachedExecutablePath = nil
        let hasDir = FileManager.default.fileExists(atPath: hermesDirPath)
        log("Hermes presence MISSING (hermesDir exists: \(hasDir))")
        return .notFound(hasHermesDir: hasDir)
    }

    private static func log(_ message: String) {
        AppLogger.trace("HermesPresence: \(message)")
    }
}