// BridgeInstaller.swift
// Singularity-specific: copies the embedded `singularity-bridge` executable to
// the stable path ~/.singularity-app/bin/singularity-bridge on launch, so hook
// configs keep working when the .app bundle moves (HOOKS_DETAILED_PLAN
// §2.3). Pattern from ping-island's embed script (Apache-2.0).

import Foundation

enum BridgeInstallerError: Error {
    case bundledBinaryMissing
}

enum BridgeInstaller {
    static func install() throws {
        guard let bundled = Bundle.main.url(forResource: "singularity-bridge", withExtension: nil) else {
            throw BridgeInstallerError.bundledBinaryMissing
        }

        let destination = URL(fileURLWithPath: BridgePaths.installedBridgePath)
        if try installAtomically(from: bundled, to: destination) {
            AppLogger.success(
                "singularity-bridge installed at \(destination.path)",
                category: AppLogger.service
            )
        }
    }

    /// Agents run the installed bridge from their hooks at any moment, so
    /// it is never deleted-then-copied (a hook in that gap fails with "not
    /// found", one mid-copy runs a half-written binary). The new copy is
    /// written beside it, made executable, then renamed over it in one
    /// step; hooks already running keep the old file. Returns false when
    /// the installed copy is already current.
    @discardableResult
    static func installAtomically(from source: URL, to destination: URL) throws -> Bool {
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.contentsEqual(atPath: source.path, andPath: destination.path) {
            return false
        }
        let staging = destination.deletingLastPathComponent()
            .appendingPathComponent(".\(destination.lastPathComponent).\(UUID().uuidString).tmp")
        try fm.copyItem(at: source, to: staging)
        chmod(staging.path, 0o755)
        guard rename(staging.path, destination.path) == 0 else {
            let err = errno
            try? fm.removeItem(at: staging)
            throw POSIXError(POSIXErrorCode(rawValue: err) ?? .EIO)
        }
        return true
    }
}
