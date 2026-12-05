// AgentHooksSetup.swift
// Singularity-specific (PLAN.md §39 D3): install, remove and ask about the
// agent hooks. Launch decides with AgentHooks.launchAction.

import AppKit

extension Notification.Name {
    static let agentHooksChanged = Notification.Name("singularity.agentHooksChanged")
}

@MainActor
enum AgentHooksSetup {
    static func runAtLaunch() {
        // ALWAYS copy the bridge first (Singularity's own folder; harmless):
        do { try BridgeInstaller.install() } catch { AppLogger.error("hooks: bridge install failed: \(error)", category: AppLogger.service) }
        switch AgentHooks.launchAction(consent: AgentHooks.consent, alreadyInstalled: AgentHooks.installedNow) {
        case .install:
            if AgentHooks.consent == .unknown { AgentHooks.consent = .granted }
            installAll()
        case .ask:
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { askOnce() }
        case .nothing:
            AppLogger.info("hooks: off (the user said no)", category: AppLogger.service)
        }
    }

    /// Add hooks for each agent that is installed on this Mac. Each agent
    /// on its own: one failure does not stop the others.
    static func installAll() {
        do {
            if FileManager.default.fileExists(atPath: "\(NSHomeDirectory())/.claude") {
                if try ClaudeHookInstaller.install() {
                    AppLogger.info("hooks: Claude Code hooks installed/updated", category: AppLogger.service)
                }
            }
        } catch {
            AppLogger.error("hooks: Claude Code install failed: \(error)", category: AppLogger.service)
        }

        do {
            if try CodexHookInstaller.installIfPresent() {
                AppLogger.info("hooks: Codex hooks installed/updated", category: AppLogger.service)
            }
        } catch {
            AppLogger.error("hooks: Codex install failed: \(error)", category: AppLogger.service)
        }

        do {
            if try OpenCodeHookInstaller.installIfPresent() {
                AppLogger.info("hooks: OpenCode plugin installed/updated", category: AppLogger.service)
            }
        } catch {
            AppLogger.error("hooks: OpenCode install failed: \(error)", category: AppLogger.service)
        }

        do {
            if try OpenClawHookInstaller.installIfPresent() {
                AppLogger.info("hooks: OpenClaw hook installed/updated", category: AppLogger.service)
            }
        } catch {
            AppLogger.error("hooks: OpenClaw install failed: \(error)", category: AppLogger.service)
        }

        do {
            if FileManager.default.fileExists(atPath: "\(NSHomeDirectory())/.hermes") {
                try HermesPluginInstaller.install()
                try HermesConfigEditor.ensurePluginEnabled(pluginName: HermesPluginInstaller.pluginName)
            }
        } catch {
            AppLogger.error("hooks: Hermes install failed: \(error)", category: AppLogger.service)
        }

        NotificationCenter.default.post(name: .agentHooksChanged, object: nil)
    }

    /// Remove every Singularity hook and plugin. Each agent on its own.
    static func removeAll() {
        do {
            if FileManager.default.fileExists(atPath: ClaudeHookInstaller.defaultSettingsPath) {
                try ClaudeHookInstaller.uninstall()
            }
        } catch {
            AppLogger.error("hooks: Claude Code remove failed: \(error)", category: AppLogger.service)
        }

        do {
            try CodexHookInstaller.uninstall()
        } catch {
            AppLogger.error("hooks: Codex remove failed: \(error)", category: AppLogger.service)
        }

        do {
            try OpenCodeHookInstaller.uninstall()
        } catch {
            AppLogger.error("hooks: OpenCode remove failed: \(error)", category: AppLogger.service)
        }

        do {
            try OpenClawHookInstaller.uninstall()
        } catch {
            AppLogger.error("hooks: OpenClaw remove failed: \(error)", category: AppLogger.service)
        }

        do {
            if FileManager.default.fileExists(atPath: AgentHooks.hermesPluginDirectory) {
                try FileManager.default.removeItem(atPath: AgentHooks.hermesPluginDirectory)
            }
        } catch {
            AppLogger.error("hooks: Hermes remove failed: \(error)", category: AppLogger.service)
        }

        AppLogger.info("hooks: removed", category: AppLogger.service)
        NotificationCenter.default.post(name: .agentHooksChanged, object: nil)
    }

    /// Ask once (first launch with no hooks yet).
    static func askOnce() {
        if AgentHooks.consent != .unknown { return }
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Show your coding agents in the notch?"
        alert.informativeText = "Singularity can show the permission requests and questions of your coding agents (Claude Code, Codex, OpenCode, OpenClaw and Hermes). To do this, Singularity adds a small hook to the settings of each agent that is installed on this Mac. You can remove the hooks at any time in Settings → Agents."
        alert.addButton(withTitle: "Add Hooks")
        alert.addButton(withTitle: "Not Now")
        if alert.runModal() == .alertFirstButtonReturn {
            AgentHooks.consent = .granted
            installAll()
        } else {
            AgentHooks.consent = .declined
            NotificationCenter.default.post(name: .agentHooksChanged, object: nil)
        }
    }
}
