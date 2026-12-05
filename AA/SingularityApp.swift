import SwiftUI

@main
struct SingularityApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    init() {
        // PLAN.md §43: move an AskAgent install over before anything reads
        // the data folder or the settings. Runs once.
        guard let report = LegacyRename.run() else { return }
        for account in [KeychainStore.anthropicAPIKeyAccount, KeychainStore.openAIAPIKeyAccount]
        where !KeychainStore.exists(account) {
            if let value = KeychainStore.read(account, service: LegacyNames.keychainService) {
                KeychainStore.write(account, value: value)
            }
        }
        AppLogger.trace("rename: moved data folder \(report.movedDataFolder), usage folder \(report.movedUsageFolder), \(report.copiedSettings) setting(s), \(report.cleanedIntegrations) old integration(s) removed")
    }

    var body: some Scene {
        MenuBarExtra("Singularity", systemImage: "bubble.left.and.bubble.right") {
            Button("Open Notch") {
                NotificationCenter.default.post(name: .openNotchRequested, object: nil)
            }
            .keyboardShortcut("o")
            Button("Send test line to active tab") {
                do {
                    try HermesSession.shared.send(text: "echo hello from Singularity menu bar")
                } catch {
                    NSLog("Test send failed: \(error)")
                }
            }
            .keyboardShortcut("t")
            Divider()
            Button("Quit Singularity") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        }
    }
}