// BrowserExtensions.swift
// Singularity-specific: browser extensions for the notch's browser tabs
// (PLAN.md §8), on WebKit's WKWebExtension API (macOS 15.4+). Extensions
// come from ExtensionLibrary (folder / .zip / .crx). The notch's browser
// tabs are presented to extensions as one window; permission requests
// get an Allow / Don't Allow dialog; action buttons sit in the browser
// toolbar and open their popups. Not supported: native messaging.
// §9: a Chrome-style puzzle-piece menu (run, pin, on/off) and importing
// extensions already installed in Chrome, Brave and other Chromium browsers.

import AppKit
import Combine
import SwiftUI
import WebKit

/// Dialogs must sit above the notch panel (window layer 27), or they open
/// hidden behind it.
private let aboveNotchLevel = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)

@available(macOS 15.4, *)
@MainActor
final class ExtensionTabAdapter: NSObject, WKWebExtensionTab {
    let tabId: UUID
    init(tabId: UUID) { self.tabId = tabId }

    private var webView: WKWebView? { BrowserManager.shared.existingWebView(for: tabId) }
    private var session: TerminalSession? { SessionStore.shared.sessions.first { $0.id == tabId } }

    func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        BrowserExtensionHost.shared.window
    }
    func indexInWindow(for context: WKWebExtensionContext) -> Int {
        BrowserExtensionHost.shared.browserTabIds.firstIndex(of: tabId) ?? 0
    }
    func webView(for context: WKWebExtensionContext) -> WKWebView? { webView }
    func title(for context: WKWebExtensionContext) -> String? { webView?.title ?? session?.projectName }
    func url(for context: WKWebExtensionContext) -> URL? {
        webView?.url ?? session?.url.flatMap(URL.init(string:))
    }
    func isSelected(for context: WKWebExtensionContext) -> Bool { SessionStore.shared.activeSessionId == tabId }
    func isLoadingComplete(for context: WKWebExtensionContext) -> Bool { !(webView?.isLoading ?? false) }

    func activate(for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        SessionStore.shared.selectSession(tabId)
        completionHandler(nil)
    }
    func close(for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        SessionStore.shared.closeSession(tabId)
        completionHandler(nil)
    }
    func loadURL(_ url: URL, for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        webView?.load(URLRequest(url: url))
        completionHandler(nil)
    }
    func reload(fromOrigin: Bool, for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        if fromOrigin { webView?.reloadFromOrigin() } else { webView?.reload() }
        completionHandler(nil)
    }
    func goBack(for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        webView?.goBack()
        completionHandler(nil)
    }
    func goForward(for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        webView?.goForward()
        completionHandler(nil)
    }
}

/// The notch, seen by extensions as their one browser window.
@available(macOS 15.4, *)
@MainActor
final class ExtensionWindowAdapter: NSObject, WKWebExtensionWindow {
    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] {
        BrowserExtensionHost.shared.browserTabIds.map { BrowserExtensionHost.shared.tab(for: $0) }
    }
    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? {
        guard let id = SessionStore.shared.activeSessionId,
              BrowserExtensionHost.shared.browserTabIds.contains(id) else { return nil }
        return BrowserExtensionHost.shared.tab(for: id)
    }
    func windowType(for context: WKWebExtensionContext) -> WKWebExtension.WindowType { .normal }
    func windowState(for context: WKWebExtensionContext) -> WKWebExtension.WindowState { .normal }
    func isPrivate(for context: WKWebExtensionContext) -> Bool { false }
    func screenFrame(for context: WKWebExtensionContext) -> CGRect { NSScreen.main?.frame ?? .zero }
    func frame(for context: WKWebExtensionContext) -> CGRect { NSScreen.main?.frame ?? .zero }
    func focus(for context: WKWebExtensionContext, completionHandler: @escaping (Error?) -> Void) {
        NotificationCenter.default.post(name: .openNotchRequested, object: nil)
        completionHandler(nil)
    }
}

@available(macOS 15.4, *)
@MainActor
final class BrowserExtensionHost: NSObject, ObservableObject, WKWebExtensionControllerDelegate {
    static let shared = BrowserExtensionHost()

    let controller = WKWebExtensionController()
    let window = ExtensionWindowAdapter()
    private let library = ExtensionLibrary.shared

    @Published private(set) var installed: [InstalledExtension] = []
    @Published private(set) var problems: [String: String] = [:]
    /// Bumped when an extension's toolbar action changes (icon, badge).
    @Published private(set) var actionsVersion = 0
    /// The extension popup on screen, drawn by BrowserTabView as a dropdown
    /// inside the notch (§47): WebKit's own NSPopover, shown from the notch's
    /// non-activating panel, closed itself straight away.
    @Published private(set) var popup: ExtensionPopup?

    private var contexts: [String: WKWebExtensionContext] = [:]
    private var tabs: [UUID: ExtensionTabAdapter] = [:]
    private var started = false

    override init() {
        super.init()
        controller.delegate = self
        installed = library.extensions
    }

    var browserTabIds: [UUID] {
        SessionStore.shared.sessions.filter { $0.kind == .browser }.map(\.id)
    }

    func tab(for id: UUID) -> ExtensionTabAdapter {
        if let existing = tabs[id] { return existing }
        let adapter = ExtensionTabAdapter(tabId: id)
        tabs[id] = adapter
        return adapter
    }

    /// Load every enabled extension once (at launch, when browser tabs are on).
    func start() async {
        guard !started else { return }
        started = true
        for entry in library.extensions where entry.enabled {
            await load(entry)
        }
    }

    private func load(_ entry: InstalledExtension) async {
        do {
            // Chrome pieces WebKit lacks, in place before the background starts (§47).
            do { try ExtensionCompat.prepare(folder: library.folder(for: entry.id)) } catch {
                AppLogger.trace("extensions: \(entry.name): compatibility script not added: \(error.localizedDescription)")
            }
            let webExtension = try await WKWebExtension(resourceBaseURL: library.folder(for: entry.id))
            let context = WKWebExtensionContext(for: webExtension)
            if entry.permissionsGranted { grantRequested(context) }
            try controller.load(context)
            contexts[entry.id] = context
            watchErrors(entry.name, context)
            problems[entry.id] = nil
            for id in browserTabIds where BrowserManager.shared.existingWebView(for: id) != nil {
                controller.didOpenTab(tab(for: id))
            }
            actionsVersion += 1
        } catch {
            problems[entry.id] = error.localizedDescription
            AppLogger.trace("extensions: \(entry.name) failed to load: \(error.localizedDescription)")
        }
    }

    /// Parse-time and runtime errors go to the app log (§47), the only place
    /// to see why an extension does nothing.
    private func watchErrors(_ name: String, _ context: WKWebExtensionContext) {
        let log = { (errors: [Error]) in
            for error in errors { AppLogger.trace("extensions: \(name): \(error.localizedDescription)") }
        }
        log(context.errors)
        var seen = context.errors.count
        errorObservers[ObjectIdentifier(context)] = NotificationCenter.default.addObserver(
            forName: WKWebExtensionContext.errorsDidUpdateNotification, object: context, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                let errors = context.errors
                log(Array(errors.dropFirst(min(seen, errors.count))))
                seen = errors.count
            }
        }
    }
    private var errorObservers: [ObjectIdentifier: NSObjectProtocol] = [:]

    private func unload(_ id: String) {
        guard let context = contexts.removeValue(forKey: id) else { return }
        if let observer = errorObservers.removeValue(forKey: ObjectIdentifier(context)) {
            NotificationCenter.default.removeObserver(observer)
        }
        if popup?.extensionId == id { closePopup() }
        try? controller.unload(context)
        actionsVersion += 1
    }

    private func grantRequested(_ context: WKWebExtensionContext) {
        for permission in context.webExtension.requestedPermissions {
            context.setPermissionStatus(.grantedExplicitly, for: permission)
        }
        for pattern in context.webExtension.requestedPermissionMatchPatterns {
            context.setPermissionStatus(.grantedExplicitly, for: pattern)
        }
    }

    // MARK: Library actions (Settings → Browser → Extensions)

    /// The notch collapses first and the panel opens without blocking: a
    /// modal panel run from the button inside the open notch froze the app
    /// (the notch could close under it, tearing down the very view whose
    /// button action was still running).
    func addExtension() {
        NotificationCenter.default.post(name: .closeNotchRequested, object: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            let panel = NSOpenPanel()
            panel.title = "Add a browser extension"
            panel.message = "Choose an extension folder (with manifest.json), a .zip or a .crx file."
            panel.prompt = "Add"
            panel.canChooseDirectories = true
            panel.canChooseFiles = true
            panel.allowsMultipleSelection = false
            panel.allowedContentTypes = [.zip, .folder, .init(filenameExtension: "crx") ?? .data]
            panel.level = .floating
            NSApp.activate()
            panel.begin { response in
                guard response == .OK, let url = panel.url else { return }
                MainActor.assumeIsolated { self?.install(from: url) }
            }
        }
    }

    func install(from url: URL) {
        Task {
            do {
                var entry = try library.install(from: url)
                let webExtension = try await WKWebExtension(resourceBaseURL: library.folder(for: entry.id))
                guard confirmInstall(name: entry.name, extension: webExtension) else {
                    try? library.remove(entry.id)
                    installed = library.extensions
                    return
                }
                entry.enabled = true
                entry.permissionsGranted = true
                try library.update(entry)
                installed = library.extensions
                await load(entry)
            } catch {
                showProblem("Couldn't add the extension", detail: error.localizedDescription)
                installed = library.extensions
            }
        }
    }

    func setEnabled(_ id: String, _ enabled: Bool) {
        guard var entry = library.extensions.first(where: { $0.id == id }) else { return }
        entry.enabled = enabled
        try? library.update(entry)
        installed = library.extensions
        if enabled { Task { await load(entry) } } else { unload(id) }
    }

    func setPinned(_ id: String, _ pinned: Bool) {
        guard var entry = library.extensions.first(where: { $0.id == id }) else { return }
        entry.pinned = pinned
        try? library.update(entry)
        installed = library.extensions
    }

    /// The extension's icon: from WebKit once loaded, else from its files.
    func icon(for id: String, tabId: UUID?) -> NSImage? {
        if let tabId, let image = contexts[id]?.action(for: tab(for: tabId))?.icon(for: CGSize(width: 16, height: 16)) {
            return image
        }
        if let cached = fileIcons[id] { return cached }
        let image = library.iconURL(for: id).flatMap(NSImage.init(contentsOf:))
        fileIcons[id] = image
        return image
    }
    private var fileIcons: [String: NSImage] = [:]

    /// Puzzle menu → Manage extensions: Settings on the Browser page.
    func openManageExtensions() {
        NotificationCenter.default.post(name: .openBrowserSettingsRequested, object: nil)
    }

    // MARK: Import from Chrome / Brave (§9)

    private var importWindow: NSPanel?

    /// Close the notch, scan the other browsers, show the picker.
    func importFromBrowsers() {
        NotificationCenter.default.post(name: .closeNotchRequested, object: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.showImportPicker()
        }
    }

    private func showImportPicker() {
        importWindow?.close()
        let skip = Set(library.extensions.compactMap(\.sourceId))
        let candidates = ChromeExtensionScanner.scan(skipping: skip)
        AppLogger.trace("extensions: import picker, \(candidates.count) found in other browsers")
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 460, height: 520),
                            styleMask: [.titled, .closable, .resizable],
                            backing: .buffered, defer: false)
        panel.title = "Import Extensions"
        panel.isReleasedWhenClosed = false
        // Singularity is rarely the active app; a panel's default would hide it.
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.contentView = NSHostingView(rootView: ExtensionImportPicker(
            candidates: candidates,
            onImport: { [weak self] chosen in
                self?.importWindow?.close()
                self?.importWindow = nil
                self?.importChosen(chosen)
            },
            onCancel: { [weak self] in
                self?.importWindow?.close()
                self?.importWindow = nil
            }))
        panel.center()
        importWindow = panel
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    /// Ticking them in the picker was the consent: enabled, permissions granted.
    private func importChosen(_ chosen: [ImportCandidate]) {
        Task {
            var failed: [String] = []
            for candidate in chosen {
                do {
                    var entry = try library.install(from: candidate.folder, sourceId: candidate.id)
                    entry.enabled = true
                    entry.permissionsGranted = true
                    try library.update(entry)
                    installed = library.extensions
                    await load(entry)
                    if let problem = problems[entry.id] { failed.append("\(candidate.name): \(problem)") }
                } catch {
                    failed.append("\(candidate.name): \(error.localizedDescription)")
                }
                await Task.yield()
            }
            installed = library.extensions
            if !failed.isEmpty {
                showProblem("Some extensions didn't load", detail: failed.joined(separator: "\n"))
            }
        }
    }

    func remove(_ id: String) {
        unload(id)
        fileIcons[id] = nil
        try? library.remove(id)
        problems[id] = nil
        installed = library.extensions
    }

    /// Enabled, loaded, pinned extensions with a toolbar action for this tab.
    func actions(for tabId: UUID) -> [(id: String, action: WKWebExtension.Action)] {
        _ = actionsVersion
        return installed.compactMap { entry in
            guard entry.enabled, entry.isPinned, let context = contexts[entry.id],
                  let action = context.action(for: tab(for: tabId)) else { return nil }
            return (entry.id, action)
        }
    }

    func isLoaded(_ id: String) -> Bool { contexts[id] != nil }

    func performAction(_ id: String, tabId: UUID) {
        // A second click on the same button closes its popup, as in Chrome.
        if let open = popup, open.extensionId == id {
            closePopup()
            return
        }
        closePopup()
        contexts[id]?.performAction(for: tab(for: tabId))
    }

    func closePopup() {
        guard let open = popup else { return }
        popup = nil
        open.action.closePopup()
    }

    // MARK: Tab lifecycle (from BrowserManager / BrowserTabView)

    func didOpen(_ id: UUID) { controller.didOpenTab(tab(for: id)) }

    func didClose(_ id: UUID) {
        guard let adapter = tabs.removeValue(forKey: id) else { return }
        controller.didCloseTab(adapter, windowIsClosing: false)
    }

    func didActivate(_ id: UUID) {
        controller.didActivateTab(tab(for: id), previousActiveTab: nil)
    }

    func didChange(_ id: UUID) {
        guard tabs[id] != nil else { return }
        controller.didChangeTabProperties([.URL, .title, .loading], for: tab(for: id))
    }

    // MARK: Dialogs

    private func confirmInstall(name: String, extension webExtension: WKWebExtension) -> Bool {
        var lines = webExtension.requestedPermissions.map { "• \($0.rawValue)" }.sorted()
        let sites = webExtension.requestedPermissionMatchPatterns.map(\.description).sorted()
        if !sites.isEmpty { lines.append("• access to: \(sites.joined(separator: ", "))") }
        let alert = NSAlert()
        alert.messageText = "Add “\(name)”?"
        alert.informativeText = lines.isEmpty
            ? "It asks for no special permissions."
            : "It will be able to:\n" + lines.joined(separator: "\n")
        alert.addButton(withTitle: "Add Extension")
        alert.addButton(withTitle: "Cancel")
        alert.window.level = .floating
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func allow(_ what: String, for context: WKWebExtensionContext) -> Bool {
        let alert = NSAlert()
        alert.messageText = "“\(context.webExtension.displayName ?? "An extension")” wants \(what)"
        alert.addButton(withTitle: "Allow")
        alert.addButton(withTitle: "Don't Allow")
        alert.window.level = aboveNotchLevel
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func showProblem(_ title: String, detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.window.level = aboveNotchLevel
        NSApp.activate()
        alert.runModal()
    }

    // MARK: WKWebExtensionControllerDelegate

    func webExtensionController(_ controller: WKWebExtensionController,
                                openWindowsFor extensionContext: WKWebExtensionContext) -> [any WKWebExtensionWindow] {
        [window]
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                focusedWindowFor extensionContext: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        window
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                openNewTabUsing configuration: WKWebExtension.TabConfiguration,
                                for extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping ((any WKWebExtensionTab)?, (any Error)?) -> Void) {
        let id = SessionStore.shared.createBrowserTab(url: configuration.url)
        completionHandler(tab(for: id), nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                openOptionsPageFor extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping ((any Error)?) -> Void) {
        if let url = extensionContext.optionsPageURL {
            _ = SessionStore.shared.createBrowserTab(url: url)
        }
        completionHandler(nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                promptForPermissions permissions: Set<WKWebExtension.Permission>,
                                in tab: (any WKWebExtensionTab)?,
                                for extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping (Set<WKWebExtension.Permission>, Date?) -> Void) {
        let list = permissions.map(\.rawValue).sorted().joined(separator: ", ")
        completionHandler(allow("these permissions: \(list)", for: extensionContext) ? permissions : [], nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                promptForPermissionToAccess urls: Set<URL>,
                                in tab: (any WKWebExtensionTab)?,
                                for extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping (Set<URL>, Date?) -> Void) {
        let hosts = urls.compactMap(\.host).sorted().joined(separator: ", ")
        completionHandler(allow("access to \(hosts)", for: extensionContext) ? urls : [], nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                promptForPermissionMatchPatterns matchPatterns: Set<WKWebExtension.MatchPattern>,
                                in tab: (any WKWebExtensionTab)?,
                                for extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping (Set<WKWebExtension.MatchPattern>, Date?) -> Void) {
        let list = matchPatterns.map(\.description).sorted().joined(separator: ", ")
        completionHandler(allow("access to \(list)", for: extensionContext) ? matchPatterns : [], nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                didUpdate action: WKWebExtension.Action,
                                forExtensionContext context: WKWebExtensionContext) {
        actionsVersion += 1
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                presentActionPopup action: WKWebExtension.Action,
                                for context: WKWebExtensionContext,
                                completionHandler: @escaping ((any Error)?) -> Void) {
        guard action.presentsPopup, let webView = action.popupWebView,
              let tabId = SessionStore.shared.activeSessionId,
              let id = contexts.first(where: { $0.value === context })?.key else {
            completionHandler(nil)
            return
        }
        if let open = popup, open.webView !== webView { closePopup() }
        popup = ExtensionPopup(extensionId: id, tabId: tabId, action: action, webView: webView)
        completionHandler(nil)
    }
}

/// An extension's popup page, open under the toolbar.
@available(macOS 15.4, *)
struct ExtensionPopup {
    let extensionId: String
    let tabId: UUID
    let action: WKWebExtension.Action
    let webView: WKWebView
}

/// An extension's popup as a dropdown under the toolbar (§47); a click
/// outside it or Esc closes it, as in Chrome.
@available(macOS 15.4, *)
struct ExtensionPopupOverlay: View {
    let tabId: UUID
    @ObservedObject private var host = BrowserExtensionHost.shared

    var body: some View {
        if let popup = host.popup, popup.tabId == tabId {
            GeometryReader { geo in
                ZStack(alignment: .topTrailing) {
                    Color.black.opacity(0.001)
                        .onTapGesture { host.closePopup() }
                        .accessibilityHidden(true)
                    ExtensionPopupDropdown(popup: popup,
                                           maxSize: CGSize(width: geo.size.width - 8, height: geo.size.height - 34))
                        .padding(.top, 30)
                        .onExitCommand { host.closePopup() }
                }
            }
            .transition(.opacity)
        }
    }
}

/// The popup page as a dropdown under the toolbar's right end (§47), sized
/// to the page as Chrome does (25×25 up to 800×600, and never past the tab).
@available(macOS 15.4, *)
struct ExtensionPopupDropdown: View {
    let popup: ExtensionPopup
    let maxSize: CGSize
    @State private var size = CGSize(width: 320, height: 200)
    private let tick = Timer.publish(every: 0.15, on: .main, in: .common).autoconnect()

    var body: some View {
        PopupWebViewHost(webView: popup.webView)
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.12), lineWidth: 1))
            .shadow(color: .black.opacity(0.5), radius: 12, y: 4)
            .onReceive(tick) { _ in measure() }
            .onAppear(perform: measure)
    }

    /// WebKit sizes an action's popup web view to its page; its intrinsic
    /// size follows the page as it changes.
    private func measure() {
        let fit = popup.webView.intrinsicContentSize
        guard fit.width > 0, fit.height > 0 else { return }
        let next = CGSize(width: min(max(fit.width, 25), min(800, maxSize.width)),
                          height: min(max(fit.height, 25), min(600, maxSize.height)))
        if abs(next.width - size.width) > 0.5 || abs(next.height - size.height) > 0.5 { size = next }
    }
}

@available(macOS 15.4, *)
private struct PopupWebViewHost: NSViewRepresentable {
    let webView: WKWebView
    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        attach(to: container)
        return container
    }
    func updateNSView(_ container: NSView, context: Context) {
        if webView.superview !== container { attach(to: container) }
    }
    private func attach(to container: NSView) {
        container.subviews.forEach { $0.removeFromSuperview() }
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = true
        webView.autoresizingMask = [.width, .height]
        webView.frame = container.bounds
        container.addSubview(webView)
    }
}

/// Toolbar buttons for the enabled extensions on one browser tab.
@available(macOS 15.4, *)
struct ExtensionToolbarButtons: View {
    let tabId: UUID
    /// The puzzle menu is drawn by BrowserTabView inside the notch: a
    /// system popover from the notch's non-activating panel closed itself
    /// about half a second after opening.
    @Binding var menuOpen: Bool
    @ObservedObject private var host = BrowserExtensionHost.shared

    var body: some View {
        pinnedButtons
        Button { menuOpen.toggle() } label: {
            Image(systemName: "puzzlepiece.extension")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(menuOpen ? 0.9 : 0.6))
                .frame(width: 22, height: 22)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(menuOpen ? 0.12 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Extensions")
        .accessibilityLabel("Extensions")
    }

    @ViewBuilder private var pinnedButtons: some View {
        ForEach(host.actions(for: tabId), id: \.id) { item in
            Button {
                host.performAction(item.id, tabId: tabId)
            } label: {
                ZStack(alignment: .topTrailing) {
                    Group {
                        if let icon = item.action.icon(for: CGSize(width: 16, height: 16)) {
                            Image(nsImage: icon).resizable().frame(width: 14, height: 14)
                        } else {
                            Image(systemName: "puzzlepiece.extension").font(.system(size: 11))
                        }
                    }
                    .frame(width: 22, height: 22)
                    if !item.action.badgeText.isEmpty {
                        Text(item.action.badgeText)
                            .font(.system(size: 7, weight: .bold))
                            .padding(.horizontal, 2)
                            .background(Capsule().fill(Color.red))
                            .foregroundStyle(.white)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(item.action.isEnabled ? 1 : 0.4)
            .help(item.action.label)
            .accessibilityLabel(item.action.label)
        }
    }
}

/// The puzzle-piece menu: every extension, with run, pin and on/off.
@available(macOS 15.4, *)
struct ExtensionsMenu: View {
    let tabId: UUID
    let close: () -> Void
    @ObservedObject private var host = BrowserExtensionHost.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Extensions")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 8)
            if host.installed.isEmpty {
                Text("No extensions yet. Import them from Chrome or Brave, or add one from a folder, .zip or .crx.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.bottom, 8)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(host.installed) { entry in row(entry) }
                    }
                }
                .frame(maxHeight: 300)
            }
            Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1).padding(.vertical, 4)
            menuButton("Import from Chrome/Brave…", symbol: "square.and.arrow.down") { host.importFromBrowsers() }
            menuButton("Add extension…", symbol: "plus") { host.addExtension() }
            menuButton("Manage extensions", symbol: "gearshape") { host.openManageExtensions() }
                .padding(.bottom, 6)
        }
        .frame(width: 290)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.12)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.1), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 12, y: 4)
        .environment(\.colorScheme, .dark)
    }

    private func row(_ entry: InstalledExtension) -> some View {
        HStack(spacing: 8) {
            Button {
                guard entry.enabled, host.isLoaded(entry.id) else { return }
                close()
                // Let the menu close before the extension's own popup opens.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    host.performAction(entry.id, tabId: tabId)
                }
            } label: {
                HStack(spacing: 8) {
                    Group {
                        if let icon = host.icon(for: entry.id, tabId: tabId) {
                            Image(nsImage: icon).resizable().interpolation(.high)
                        } else {
                            Image(systemName: "puzzlepiece.extension").font(.system(size: 11))
                        }
                    }
                    .frame(width: 16, height: 16)
                    .opacity(entry.enabled ? 1 : 0.4)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.name)
                            .font(.system(size: 12))
                            .lineLimit(1)
                            .foregroundStyle(.white.opacity(entry.enabled ? 0.9 : 0.45))
                        if let problem = host.problems[entry.id] {
                            Text(problem).font(.system(size: 9)).foregroundStyle(.red.opacity(0.85)).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(entry.name)")
            Button { host.setPinned(entry.id, !entry.isPinned) } label: {
                Image(systemName: entry.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(entry.isPinned ? 0.9 : 0.4))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(entry.isPinned ? "Unpin from toolbar" : "Pin to toolbar")
            .accessibilityLabel(entry.isPinned ? "Unpin \(entry.name)" : "Pin \(entry.name)")
            Toggle("", isOn: Binding(get: { entry.enabled }, set: { host.setEnabled(entry.id, $0) }))
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .accessibilityLabel("Enable \(entry.name)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 5)
    }

    private func menuButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            close()
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol).frame(width: 16)
                Text(title)
                Spacer()
            }
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.8))
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

/// The "Import Extensions" window: what Chrome/Brave have, with checkboxes.
@available(macOS 15.4, *)
struct ExtensionImportPicker: View {
    let candidates: [ImportCandidate]
    let onImport: ([ImportCandidate]) -> Void
    let onCancel: () -> Void
    @State private var chosen: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Import extensions from other browsers")
                .font(.system(size: 14, weight: .semibold))
            Text("Found in Chrome, Brave and other Chromium browsers on this Mac. Imported extensions get the permissions they ask for. Their data — logins, settings, wallets — stays in the other browser. Some use Chrome-only features and won't work here.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if candidates.isEmpty {
                Spacer()
                Text("No extensions to import — none found, or all are imported already.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                Toggle("Select all", isOn: Binding(
                    get: { chosen.count == candidates.count },
                    set: { chosen = $0 ? Set(candidates.map(\.id)) : [] }))
                    .font(.system(size: 11))
                List(candidates) { candidate in
                    Toggle(isOn: Binding(
                        get: { chosen.contains(candidate.id) },
                        set: { if $0 { chosen.insert(candidate.id) } else { chosen.remove(candidate.id) } })) {
                        HStack(spacing: 8) {
                            Group {
                                if let url = candidate.iconURL, let image = NSImage(contentsOf: url) {
                                    Image(nsImage: image).resizable().interpolation(.high)
                                } else {
                                    Image(systemName: "puzzlepiece.extension")
                                }
                            }
                            .frame(width: 18, height: 18)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(candidate.name + (candidate.version.map { "  \($0)" } ?? ""))
                                    .font(.system(size: 12))
                                    .lineLimit(1)
                                Text(candidate.sources.joined(separator: ", "))
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .accessibilityLabel(candidate.name)
                }
                .listStyle(.bordered)
            }
            HStack {
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                Button(chosen.isEmpty ? "Import" : "Import \(chosen.count)") {
                    onImport(candidates.filter { chosen.contains($0.id) })
                }
                .keyboardShortcut(.defaultAction)
                .disabled(chosen.isEmpty)
            }
        }
        .padding(16)
        .frame(minWidth: 420, minHeight: 420)
    }
}

/// Settings → Browser → Extensions.
@available(macOS 15.4, *)
struct ExtensionSettingsList: View {
    @ObservedObject private var host = BrowserExtensionHost.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Extensions")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Button("Import from Chrome/Brave…") { host.importFromBrowsers() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
                Button("Add Extension…") { host.addExtension() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
            }
            Text("Import the ones installed in Chrome, Brave and other Chromium browsers, or add one from a folder with manifest.json, a .zip, or a .crx. Pinned ones get a toolbar button; the rest are in the puzzle-piece menu. Extensions that use Chrome-only features won't work.")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.4))
                .fixedSize(horizontal: false, vertical: true)
            if host.installed.isEmpty {
                Text("No extensions added.")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.35))
            }
            ForEach(host.installed) { entry in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.name + (entry.version.map { " \($0)" } ?? ""))
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.85))
                        if let problem = host.problems[entry.id] {
                            Text(problem)
                                .font(.system(size: 9))
                                .foregroundStyle(.red.opacity(0.85))
                                .lineLimit(2)
                        }
                    }
                    Spacer()
                    Button { host.setPinned(entry.id, !entry.isPinned) } label: {
                        Image(systemName: entry.isPinned ? "pin.fill" : "pin")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(entry.isPinned ? 0.85 : 0.4))
                    }
                    .buttonStyle(.plain)
                    .help(entry.isPinned ? "Unpin from toolbar" : "Pin to toolbar")
                    .accessibilityLabel(entry.isPinned ? "Unpin \(entry.name)" : "Pin \(entry.name)")
                    Toggle("", isOn: Binding(
                        get: { entry.enabled },
                        set: { host.setEnabled(entry.id, $0) }
                    ))
                    .labelsHidden()
                    .accessibilityLabel("Enable \(entry.name)")
                    Button("Remove") { host.remove(entry.id) }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.red.opacity(0.85))
                        .accessibilityLabel("Remove \(entry.name)")
                }
            }
        }
    }
}
