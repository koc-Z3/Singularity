// AppLogger.swift
// Vendored from speaktype (MIT, https://github.com/karansinghgit/speaktype)
// Original copyright retained per MIT terms.
//
// Modification for Singularity:
//   - Subsystem identifier changed from com.2048labs.speaktype to io.github.koc-z3.singularity
//     so logs surface under Singularity's bundle identifier in Console.app.

import Foundation
import OSLog

/// Unified logging for Singularity.
/// Category layout follows speaktype's; the audio/transcription/models
/// categories went away with voice input.
enum AppLogger {
    static let app = Logger(subsystem: subsystem, category: "App")
    static let clipboard = Logger(subsystem: subsystem, category: "Clipboard")
    static let hotkeys = Logger(subsystem: subsystem, category: "Hotkeys")
    static let ui = Logger(subsystem: subsystem, category: "UI")
    static let service = Logger(subsystem: subsystem, category: "Service")
    static let history = Logger(subsystem: subsystem, category: "History")
    static let permissions = Logger(subsystem: subsystem, category: "Permissions")

    private static let subsystem = "io.github.koc-z3.singularity"
}

// Interpolations are logged with public privacy on purpose: default
// (private) redaction makes `log show` useless for diagnosing this
// local single-user dev app.
extension AppLogger {
    static func info(_ message: String, category: Logger = AppLogger.service) {
        category.info("ℹ️ \(message, privacy: .public)")
    }

    /// Notice-level: unlike info/debug, these persist to the log store
    /// (`log show`) — use for state transitions worth diagnosing later.
    static func notice(_ message: String, category: Logger = AppLogger.service) {
        category.notice("ℹ️ \(message, privacy: .public)")
    }

    static let tracePath = "\(NSHomeDirectory())/.singularity-app/app.log"
    private static let traceQueue = DispatchQueue(label: "io.github.koc-z3.singularitylogger.trace")

    /// Notice-level plus a mirrored line in ~/.singularity-app/app.log:
    /// `log show` proved unreliable for this ad-hoc-signed dev app, and
    /// headless tests need a greppable record of state transitions.
    static func trace(_ message: String, category: Logger = AppLogger.service) {
        notice(message, category: category)
        traceQueue.async {
            let line = "[\(ISO8601DateFormatter().string(from: Date()))] \(message)\n"
            guard let data = line.data(using: .utf8) else { return }
            let url = URL(fileURLWithPath: tracePath)
            try? FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if !FileManager.default.fileExists(atPath: tracePath) {
                FileManager.default.createFile(atPath: tracePath, contents: nil)
            }
            if let handle = try? FileHandle(forWritingTo: url) {
                handle.seekToEndOfFile()
                handle.write(data)
                try? handle.close()
            }
        }
    }

    static func debug(_ message: String, category: Logger = AppLogger.service) {
        category.debug("🔍 \(message, privacy: .public)")
    }

    static func error(_ message: String, error: Error? = nil, category: Logger = AppLogger.service) {
        if let error {
            category.error("❌ \(message, privacy: .public): \(error.localizedDescription, privacy: .public)")
        } else {
            category.error("❌ \(message, privacy: .public)")
        }
    }

    static func warning(_ message: String, category: Logger = AppLogger.service) {
        category.warning("⚠️ \(message, privacy: .public)")
    }

    static func success(_ message: String, category: Logger = AppLogger.service) {
        category.info("✅ \(message, privacy: .public)")
    }
}