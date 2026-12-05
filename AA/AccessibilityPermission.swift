// AccessibilityPermission.swift
// Singularity-specific (PLAN.md §39 D8): checks the Accessibility permission,
// asks the system once, and polls until the user gives it, then calls
// back so the shortcut starts without a relaunch.

import AppKit
import ApplicationServices

extension Notification.Name {
    static let accessibilityPermissionChanged = Notification.Name("singularity.accessibilityPermissionChanged")
}

@MainActor
final class AccessibilityPermission {
    static let shared = AccessibilityPermission()

    private(set) var isTrusted = AXIsProcessTrusted()
    private var timer: Timer?
    private var onGranted: (() -> Void)?

    private init() {}

    /// At launch. Trusted → nothing. Not trusted → ask the system once
    /// (first launch only), then check every pollInterval until trusted.
    func start(onGranted: @escaping () -> Void) {
        self.onGranted = onGranted
        isTrusted = AXIsProcessTrusted()
        guard !isTrusted else { return }
        let prompted = UserDefaults.standard.bool(forKey: AccessibilityPolicy.promptedKey)
        if AccessibilityPolicy.shouldPrompt(trusted: isTrusted, alreadyPrompted: prompted) {
            UserDefaults.standard.set(true, forKey: AccessibilityPolicy.promptedKey)
            // The system dialog, which also adds Singularity to the Accessibility list.
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            AppLogger.info("accessibility: not trusted — asked the system to prompt", category: AppLogger.service)
        } else {
            AppLogger.info("accessibility: not trusted — waiting for the permission", category: AppLogger.service)
        }
        startPolling()
    }

    /// The Settings button.
    func openSystemSettings() {
        if let url = URL(string: AccessibilityPolicy.settingsURL) { NSWorkspace.shared.open(url) }
        startPolling()
    }

    private func startPolling() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: AccessibilityPolicy.pollInterval, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.check() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func check() {
        let now = AXIsProcessTrusted()
        guard now != isTrusted else { return }
        isTrusted = now
        NotificationCenter.default.post(name: .accessibilityPermissionChanged, object: nil)
        if now {
            timer?.invalidate()
            timer = nil
            AppLogger.info("accessibility: granted — starting the shortcut", category: AppLogger.service)
            onGranted?()
        }
    }
}
