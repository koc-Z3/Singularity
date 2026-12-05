// UsagePluginStore.swift
// Singularity AI usage (PLAN.md §30): loads the OpenUsage 0.6.28 plugins
// bundled with the app, keeps which are on and their order (imported once
// from OpenUsage's own settings when it is installed), runs each enabled
// plugin's probe in the background every 5 minutes, and publishes the
// results for the top-bar item, its dropdown and Settings.

import AppKit
import Combine
import Foundation
import SwiftUI

@MainActor
final class UsagePluginStore: ObservableObject {
    static let shared = UsagePluginStore()

    @Published private(set) var plugins: [LoadedPlugin] = []
    @Published private(set) var settings = UsagePluginSettings(order: [], disabled: [])
    @Published private(set) var outputs: [String: PluginOutput] = [:]
    @Published private(set) var running: Set<String> = []
    @Published private(set) var updated: [String: Date] = [:]
    @Published private(set) var nextPoll: Date?
    /// The on/off list came from OpenUsage's settings (shown in Settings).
    @Published private(set) var importedFromOpenUsage = false

    static let pollInterval: TimeInterval = 5 * 60
    /// The version the plugins see as `ctx.app.version` (they were written for it).
    nonisolated static let pluginAppVersion = "0.6.28"
    private static let settingsKey = "usagePlugins"
    private static let importedKey = "usagePluginsImportedFromOpenUsage"

    private var timer: Timer?
    private var icons: [String: NSImage] = [:]

    private init() {
        let root = Bundle.main.resourceURL?.appendingPathComponent("plugins")
        plugins = root.map(PluginModel.loadPlugins(in:))?.filter { $0.manifest.id != "mock" } ?? []
        importedFromOpenUsage = UserDefaults.standard.bool(forKey: Self.importedKey)
        settings = loadSettings().normalized(knownIds: plugins.map(\.manifest.id))
    }

    // MARK: - Settings

    private func loadSettings() -> UsagePluginSettings {
        if let text = UserDefaults.standard.string(forKey: Self.settingsKey),
           let saved = try? JSONDecoder().decode(UsagePluginSettings.self, from: Data(text.utf8)) {
            return saved
        }
        // First run: take OpenUsage's list if it is installed and set up.
        let path = "\(NSHomeDirectory())/Library/Application Support/com.sunstory.openusage/settings.json"
        if let data = FileManager.default.contents(atPath: path),
           let theirs = UsagePluginSettings.fromOpenUsageSettings(data) {
            UserDefaults.standard.set(true, forKey: Self.importedKey)
            importedFromOpenUsage = true
            AppLogger.info("usage: plugin list imported from OpenUsage")
            save(theirs)
            return theirs
        }
        return UsagePluginSettings(order: [], disabled: [])
    }

    private func save(_ next: UsagePluginSettings) {
        if let data = try? JSONEncoder().encode(next), let text = String(data: data, encoding: .utf8) {
            UserDefaults.standard.set(text, forKey: Self.settingsKey)
        }
    }

    private func apply(_ next: UsagePluginSettings) {
        settings = next.normalized(knownIds: plugins.map(\.manifest.id))
        save(settings)
    }

    func isEnabled(_ id: String) -> Bool { !settings.disabled.contains(id) }

    func setEnabled(_ id: String, _ on: Bool) {
        var next = settings
        next.disabled.removeAll { $0 == id }
        if !on { next.disabled.append(id) }
        apply(next)
        if on, timer != nil { refresh(ids: [id]) }
        if !on { outputs[id] = nil }
    }

    /// Move a plugin up (-1) or down (+1) in the order.
    func move(_ id: String, by offset: Int) {
        var next = settings
        guard let index = next.order.firstIndex(of: id) else { return }
        let target = min(max(index + offset, 0), next.order.count - 1)
        guard target != index else { return }
        next.order.remove(at: index)
        next.order.insert(id, at: target)
        apply(next)
    }

    var enabledPlugins: [LoadedPlugin] {
        settings.enabledInOrder.compactMap { id in plugins.first { $0.manifest.id == id } }
    }

    var orderedPlugins: [LoadedPlugin] {
        settings.order.compactMap { id in plugins.first { $0.manifest.id == id } }
    }

    func plugin(_ id: String) -> LoadedPlugin? { plugins.first { $0.manifest.id == id } }

    // MARK: - Probing

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.refresh() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        refresh()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        nextPoll = nil
    }

    /// Probe the enabled plugins (or just `ids`), each on its own thread.
    func refresh(ids: [String]? = nil) {
        let targets = enabledPlugins.filter { ids == nil || ids!.contains($0.manifest.id) }
            .filter { !running.contains($0.manifest.id) }
        nextPoll = timer?.fireDate
        guard !targets.isEmpty,
              let hostJS = Bundle.main.resourceURL?.appendingPathComponent("host-js") else { return }
        let dataDir = Self.appDataDir
        let costLines = Settings.bool(.usageCostLines)
        for plugin in targets {
            let id = plugin.manifest.id
            running.insert(id)
            DispatchQueue.global(qos: .utility).async {
                let output = PluginRuntime.runProbe(plugin, appDataDir: dataDir,
                                                    appVersion: Self.pluginAppVersion, hostJSDirectory: hostJS,
                                                    costLines: costLines)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self.running.remove(id)
                        guard self.isEnabled(id) else { return }
                        self.outputs[id] = output
                        self.updated[id] = Date()
                    }
                }
            }
        }
    }

    /// ~/Library/Application Support/Singularity/usage — plugins keep their
    /// own data under plugins_data/<id> there.
    nonisolated static var appDataDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: "\(NSHomeDirectory())/Library/Application Support")
        let dir = base.appendingPathComponent("Singularity/usage", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - Look

    /// The plugin's icon as a template image (tint it in the view).
    func icon(_ id: String) -> NSImage? {
        if let cached = icons[id] { return cached }
        guard let svg = plugin(id)?.iconSVG, let image = NSImage(data: Data(svg.utf8)) else { return nil }
        image.isTemplate = true
        icons[id] = image
        return image
    }

    func brandColor(_ id: String) -> Color {
        guard let hex = plugin(id)?.manifest.brandColor else { return .white }
        return Color(hex: hex) ?? .white
    }
}

extension Color {
    /// "#RRGGBB" → Color; nil for anything else.
    init?(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        self.init(red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }
}
