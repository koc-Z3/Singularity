// AgentHooks.swift
// Singularity-specific (PLAN.md §39 D3): the user's consent for agent hooks,
// and whether Singularity's hooks are already in an agent's config.
// Foundation only: also compiled into SingularityHooksTest.

import Foundation

enum AgentHookConsent: String {
    case unknown, granted, declined
}

enum AgentHookLaunchAction: Equatable {
    case install, ask, nothing
}

enum AgentHooks {
    static let consentKey = "agentHooksConsent"

    /// nil or an unknown value → .unknown.
    static func consent(from raw: String?) -> AgentHookConsent {
        raw.flatMap(AgentHookConsent.init(rawValue:)) ?? .unknown
    }

    static var consent: AgentHookConsent {
        get { consent(from: UserDefaults.standard.string(forKey: consentKey)) }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: consentKey) }
    }

    /// What to do at launch. Users of older builds already have the hooks:
    /// keep them (no question). Nobody asked yet and no hooks → ask once.
    static func launchAction(consent: AgentHookConsent, alreadyInstalled: Bool) -> AgentHookLaunchAction {
        switch consent {
        case .granted: return .install
        case .declined: return .nothing
        case .unknown: return alreadyInstalled ? .install : .ask
        }
    }

    /// True when one of `configFiles` contains Singularity's bridge marker
    /// (JSONHookInstaller.commandMarker), or one of `ownedPaths` exists
    /// (a plugin file or folder that only Singularity writes).
    static func isInstalled(configFiles: [String], ownedPaths: [String]) -> Bool {
        let fm = FileManager.default
        if ownedPaths.contains(where: { fm.fileExists(atPath: $0) }) { return true }
        return configFiles.contains { path in
            guard let data = fm.contents(atPath: path), let text = String(data: data, encoding: .utf8) else { return false }
            return text.contains(JSONHookInstaller.commandMarker)
        }
    }

    static var hermesPluginDirectory: String { "\(NSHomeDirectory())/.hermes/plugins/singularity" }

    /// This Mac's agent config files and Singularity-owned plugin paths.
    static var installedNow: Bool {
        isInstalled(
            configFiles: [ClaudeHookInstaller.defaultSettingsPath, CodexHookInstaller.defaultSettingsPath],
            ownedPaths: [OpenCodeHookInstaller.defaultPluginPath, OpenClawHookInstaller.defaultHookDirectory, hermesPluginDirectory]
        )
    }
}
