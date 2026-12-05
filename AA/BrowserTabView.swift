// BrowserTabView.swift
// Singularity-specific: a browser tab in the notch (PLAN.md §7b), built on
// macOS's own WebKit (WKWebView) — nothing to download. One WKWebView per
// browser tab, cached like terminals so switching tabs keeps the page;
// freed when the tab closes.

import SwiftUI
import WebKit

/// Live state of one browser tab, for its toolbar.
@MainActor
final class BrowserTabModel: ObservableObject {
    @Published var url: URL?
    @Published var title: String?
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var isLoading = false
    /// Page zoom (§25), 1 = 100 %.
    @Published var zoom: Double = 1
}

/// Dark pages for sites with no dark theme of their own (Google search,
/// most of the web). Runs in every page: when the page sees dark mode
/// (the tab's appearance, i.e. Settings → Browser → Appearance) and its
/// background is still light, it inverts the page and flips images and
/// video back. Pages with their own dark theme are left alone, and it
/// follows appearance changes live through the media query.
private let forceDarkScript = #"""
(() => {
  const id = "singularity-force-dark";
  const dark = matchMedia("(prefers-color-scheme: dark)");
  function rgb(el) {
    if (!el) return null;
    const m = getComputedStyle(el).backgroundColor.match(/[\d.]+/g);
    if (!m || (m.length === 4 && +m[3] === 0)) return null;
    return m.slice(0, 3).map(Number);
  }
  function pageIsLight() {
    const c = rgb(document.body) || rgb(document.documentElement) || [255, 255, 255];
    return (0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]) / 255 > 0.5;
  }
  function apply() {
    const existing = document.getElementById(id);
    if (existing) existing.remove();
    if (!dark.matches || !pageIsLight()) return;
    const style = document.createElement("style");
    style.id = id;
    style.textContent =
      "html { filter: invert(0.92) hue-rotate(180deg) !important; background: #fff !important; }" +
      "img, video, picture, canvas, embed, object, [style*='background-image'] { filter: invert(1) hue-rotate(180deg) !important; }";
    (document.head || document.documentElement).appendChild(style);
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", apply); else apply();
  addEventListener("load", apply);
  dark.addEventListener("change", apply);
})();
"""#

/// Sites decide what to serve from the User-Agent. A bare WKWebView doesn't
/// say "Safari", and Google answers it with its old basic-HTML pages; adding
/// the installed Safari's version gets the same pages Safari gets.
private let safariUserAgentSuffix: String = {
    let version = (Bundle(path: "/Applications/Safari.app")?.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "18.0"
    return "Version/\(version) Safari/605.1.15"
}()

@MainActor
final class BrowserManager {
    static let shared = BrowserManager()

    private var webViews: [UUID: WKWebView] = [:]
    private var models: [UUID: BrowserTabModel] = [:]
    private var observations: [UUID: [NSKeyValueObservation]] = [:]
    private var systemAppearanceObservation: NSKeyValueObservation?

    // MARK: - Media in a tab (PLAN.md §42)

    private var mediaTimer: Timer?
    private var mediaTabId: UUID?
    private var artworkCache: [URL: Data] = [:]

    /// Starts once a browser tab exists; checks the tabs once a second.
    private func startMediaWatch() {
        guard mediaTimer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.checkMedia() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        mediaTimer = timer
    }

    private func checkMedia() {
        guard !webViews.isEmpty else {
            mediaTimer?.invalidate(); mediaTimer = nil; mediaTabId = nil
            NowPlayingMonitor.shared.setBrowserMedia(nil)
            return
        }
        let entries = Array(webViews)
        var states: [(UUID, WKWebView, WKMediaPlaybackState)] = []
        let group = DispatchGroup()
        for (id, webView) in entries {
            group.enter()
            webView.requestMediaPlaybackState { state in
                states.append((id, webView, state))
                group.leave()
            }
        }
        group.notify(queue: .main) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                let chosen = states.first { $0.2 == .playing } ?? states.first { $0.2 == .paused }
                guard let (id, webView, _) = chosen else {
                    self.mediaTabId = nil
                    NowPlayingMonitor.shared.setBrowserMedia(nil)
                    return
                }
                webView.evaluateJavaScript(BrowserMedia.pageScript) { result, _ in
                    MainActor.assumeIsolated {
                        guard let json = result as? String, var info = BrowserMedia.parse(json: json) else {
                            self.mediaTabId = nil
                            NowPlayingMonitor.shared.setBrowserMedia(nil)
                            return
                        }
                        self.mediaTabId = id
                        if let url = BrowserMedia.artworkURL(json: json) {
                            if let data = self.artworkCache[url] {
                                info.artwork = data
                            } else {
                                URLSession.shared.dataTask(with: url) { data, _, _ in
                                    guard let data else { return }
                                    DispatchQueue.main.async { MainActor.assumeIsolated { self.artworkCache[url] = data } }
                                }.resume()
                            }
                        }
                        NowPlayingMonitor.shared.setBrowserMedia(info)
                    }
                }
            }
        }
    }

    /// Play/pause in the tab whose media the media item shows.
    func toggleMedia() {
        guard let id = mediaTabId, let webView = webViews[id] else { return }
        webView.evaluateJavaScript(BrowserMedia.toggleScript) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.checkMedia() }
        }
    }

    init() {
        // "System" follows macOS's own light/dark setting live. The notch
        // window itself is always dark, so web views can't just inherit.
        systemAppearanceObservation = NSApp.observe(\.effectiveAppearance) { _, _ in
            MainActor.assumeIsolated { BrowserManager.shared.applyAppearance() }
        }
    }

    /// Settings → Browser → Appearance. Sites that offer a dark theme
    /// (prefers-color-scheme) switch to it; others stay as they are.
    private var pageAppearance: NSAppearance? {
        switch Settings.string(.browserAppearance) {
        case "light": return NSAppearance(named: .aqua)
        case "dark": return NSAppearance(named: .darkAqua)
        default:
            let systemIsDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSAppearance(named: systemIsDark ? .darkAqua : .aqua)
        }
    }

    func applyAppearance() {
        let appearance = pageAppearance
        for webView in webViews.values { webView.appearance = appearance }
    }

    func model(for id: UUID) -> BrowserTabModel {
        if let model = models[id] { return model }
        let model = BrowserTabModel()
        models[id] = model
        return model
    }

    func webView(for id: UUID, initialURL: URL) -> WKWebView {
        if let existing = webViews[id] { return existing }
        let configuration = WKWebViewConfiguration()
        configuration.applicationNameForUserAgent = safariUserAgentSuffix
        configuration.userContentController.addUserScript(
            WKUserScript(source: forceDarkScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        )
        if #available(macOS 15.4, *) {
            // Extensions apply only to web views created with the controller.
            configuration.webExtensionController = BrowserExtensionHost.shared.controller
        }
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.appearance = pageAppearance
        let model = model(for: id)
        observations[id] = [
            webView.observe(\.url, options: [.initial, .new]) { view, _ in
                MainActor.assumeIsolated {
                    // §25: a new site opens at the zoom remembered for it.
                    if view.url?.host != model.url?.host || model.url == nil {
                        let level = BrowserZoomStore.shared.level(forHost: view.url?.host)
                        if abs(view.pageZoom - level) > 0.001 { view.pageZoom = level }
                        model.zoom = level
                    }
                    model.url = view.url
                    SessionStore.shared.updateBrowserPage(id, url: view.url?.absoluteString, title: view.title)
                    if #available(macOS 15.4, *) { BrowserExtensionHost.shared.didChange(id) }
                }
            },
            webView.observe(\.title, options: [.new]) { view, _ in
                MainActor.assumeIsolated {
                    model.title = view.title
                    SessionStore.shared.updateBrowserPage(id, url: view.url?.absoluteString, title: view.title)
                    if #available(macOS 15.4, *) { BrowserExtensionHost.shared.didChange(id) }
                }
            },
            webView.observe(\.canGoBack, options: [.initial, .new]) { view, _ in
                MainActor.assumeIsolated { model.canGoBack = view.canGoBack }
            },
            webView.observe(\.canGoForward, options: [.initial, .new]) { view, _ in
                MainActor.assumeIsolated { model.canGoForward = view.canGoForward }
            },
            webView.observe(\.isLoading, options: [.initial, .new]) { view, _ in
                MainActor.assumeIsolated { model.isLoading = view.isLoading }
            },
        ]
        webViews[id] = webView
        webView.load(URLRequest(url: initialURL))
        if #available(macOS 15.4, *) { BrowserExtensionHost.shared.didOpen(id) }
        startMediaWatch()
        return webView
    }

    func existingWebView(for id: UUID) -> WKWebView? { webViews[id] }

    /// Set the zoom for this tab's site (§25), remembered for the site and
    /// applied to every open tab showing it.
    func setZoom(_ level: Double, for id: UUID) {
        guard let host = webViews[id]?.url?.host else { return }
        BrowserZoomStore.shared.set(level, forHost: host)
        for (tabId, view) in webViews where view.url?.host?.lowercased() == host.lowercased() {
            view.pageZoom = level
            models[tabId]?.zoom = level
        }
    }

    func destroy(_ id: UUID) {
        if #available(macOS 15.4, *), webViews[id] != nil { BrowserExtensionHost.shared.didClose(id) }
        observations.removeValue(forKey: id)?.forEach { $0.invalidate() }
        if let webView = webViews.removeValue(forKey: id) {
            webView.stopLoading()
            webView.removeFromSuperview()
        }
        if mediaTabId == id { mediaTabId = nil; NowPlayingMonitor.shared.setBrowserMedia(nil) }
        models.removeValue(forKey: id)
    }
}

struct BrowserTabView: View {
    let session: TerminalSession
    @ObservedObject private var model: BrowserTabModel
    @State private var address = ""
    @FocusState private var addressFocused: Bool
    @State private var extensionsMenuOpen = false
    /// §26: width of the ☆ / % buttons inside the address field.
    @State private var addressButtonsWidth: CGFloat = 21
    /// §25: the − / + / Reset control under the zoom pill.
    @State private var zoomMenuOpen = false
    @State private var zoomMenuAutoClose: DispatchWorkItem?
    @AppStorage(SettingsKey.browserBookmarksBar.rawValue)
    private var showBookmarksBar = Settings.Defaults.browserBookmarksBar

    init(session: TerminalSession) {
        self.session = session
        self.model = BrowserManager.shared.model(for: session.id)
    }

    private var initialURL: URL {
        session.url.flatMap(URL.init(string:)) ?? BrowserAddress.startPage
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                toolbarButton("chevron.left", label: "Back", enabled: model.canGoBack) {
                    BrowserManager.shared.existingWebView(for: session.id)?.goBack()
                }
                toolbarButton("chevron.right", label: "Forward", enabled: model.canGoForward) {
                    BrowserManager.shared.existingWebView(for: session.id)?.goForward()
                }
                toolbarButton(model.isLoading ? "xmark" : "arrow.clockwise",
                              label: model.isLoading ? "Stop" : "Reload", enabled: true) {
                    let webView = BrowserManager.shared.existingWebView(for: session.id)
                    if model.isLoading { webView?.stopLoading() } else { webView?.reload() }
                }
                TextField("Search Google or type a URL", text: $address)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.9))
                    // §26: a URL too long to fit fades to half transparent
                    // over its last 40 pt instead of running under the buttons;
                    // no fade while typing.
                    .mask {
                        HStack(spacing: 0) {
                            Rectangle()
                            if !addressFocused {
                                LinearGradient(colors: [.black, .black.opacity(0.5)],
                                               startPoint: .leading, endPoint: .trailing)
                                    .frame(width: 40)
                            }
                        }
                    }
                    .padding(.leading, 8)
                    // Room for the ☆ and the % button, measured (§26).
                    .padding(.trailing, addressButtonsWidth + 6)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
                    .overlay(alignment: .trailing) {
                        HStack(spacing: 2) {
                            if !BrowserZoom.isDefault(model.zoom) {
                                Button { toggleZoomMenu() } label: {
                                    Text(BrowserZoom.label(model.zoom))
                                        .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(.white.opacity(0.85))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(Capsule().fill(Color.white.opacity(0.14)))
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .help("Zoom")
                                .accessibilityLabel("Zoom \(BrowserZoom.label(model.zoom))")
                            }
                            BookmarkStar(tabId: session.id, tab: model)
                        }
                        .padding(.trailing, 3)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { addressButtonsWidth = $0 }
                    }
                    .focused($addressFocused)
                    .onSubmit(go)
                    .accessibilityLabel("Address")
                if #available(macOS 15.4, *) {
                    ExtensionToolbarButtons(tabId: session.id, menuOpen: $extensionsMenuOpen)
                }
            }
            if showBookmarksBar {
                BookmarksBar(tabId: session.id)
                    .padding(.top, -2)
            }
            BrowserWebView(sessionId: session.id, initialURL: initialURL)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .overlay(alignment: .topTrailing) {
            if #available(macOS 15.4, *), extensionsMenuOpen {
                ZStack(alignment: .topTrailing) {
                    // Click anywhere else to close, as in Chrome.
                    Color.black.opacity(0.001)
                        .onTapGesture { extensionsMenuOpen = false }
                        .accessibilityHidden(true)
                    ExtensionsMenu(tabId: session.id, close: { extensionsMenuOpen = false })
                        .padding(.top, 30)
                        .onExitCommand { extensionsMenuOpen = false }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: extensionsMenuOpen)
        .overlay(alignment: .topTrailing) {
            if #available(macOS 15.4, *) { ExtensionPopupOverlay(tabId: session.id) }
        }
        .overlay(alignment: .top) {
            if zoomMenuOpen { zoomMenu.padding(.top, 30) }
        }
        // ⌘= / ⌘- / ⌘0 while this tab shows (§25).
        .background {
            Group {
                Button("Zoom In") { zoom(BrowserZoom.zoomIn(from: model.zoom)) }
                    .keyboardShortcut("=", modifiers: .command)
                Button("Zoom In") { zoom(BrowserZoom.zoomIn(from: model.zoom)) }
                    .keyboardShortcut("+", modifiers: .command)
                Button("Zoom Out") { zoom(BrowserZoom.zoomOut(from: model.zoom)) }
                    .keyboardShortcut("-", modifiers: .command)
                Button("Actual Size") { zoom(1) }
                    .keyboardShortcut("0", modifiers: .command)
            }
            .opacity(0)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
        }
        .onAppear {
            address = (model.url ?? initialURL).absoluteString
            if #available(macOS 15.4, *) { BrowserExtensionHost.shared.didActivate(session.id) }
        }
        .onChange(of: model.url) { _, url in
            if !addressFocused { address = url?.absoluteString ?? "" }
        }
    }

    private var zoomMenu: some View {
        HStack(spacing: 10) {
            zoomButton("minus", label: "Zoom out") { zoom(BrowserZoom.zoomOut(from: model.zoom)) }
            Text(BrowserZoom.label(model.zoom))
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 44)
            zoomButton("plus", label: "Zoom in") { zoom(BrowserZoom.zoomIn(from: model.zoom)) }
            Button("Reset") { zoom(1) }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.white.opacity(0.12)))
                .accessibilityLabel("Reset zoom")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.12)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.1), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 10, y: 3)
        .fixedSize()
        .onHover { inside in
            // Stays while the pointer is on it; closes 2.5 s after it leaves.
            if inside { zoomMenuAutoClose?.cancel() } else { scheduleZoomMenuClose() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Zoom controls")
    }

    private func zoomButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.white.opacity(0.1)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private func toggleZoomMenu() {
        zoomMenuOpen.toggle()
        if zoomMenuOpen { scheduleZoomMenuClose() }
    }

    /// Change the zoom and show the control briefly, like Chrome's bubble.
    private func zoom(_ level: Double) {
        BrowserManager.shared.setZoom(level, for: session.id)
        zoomMenuOpen = true
        scheduleZoomMenuClose()
    }

    private func scheduleZoomMenuClose() {
        zoomMenuAutoClose?.cancel()
        let item = DispatchWorkItem { zoomMenuOpen = false }
        zoomMenuAutoClose = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: item)
    }

    private func go() {
        guard let url = BrowserAddress.resolve(address) else { return }
        BrowserManager.shared.existingWebView(for: session.id)?.load(URLRequest(url: url))
        addressFocused = false
    }

    private func toolbarButton(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(enabled ? 0.8 : 0.25))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Hosts the tab's cached WKWebView, swapping it in when the tab changes.
private struct BrowserWebView: NSViewRepresentable {
    let sessionId: UUID
    let initialURL: URL

    func makeNSView(context: Context) -> NSView {
        let container = NSView(frame: .zero)
        attach(to: container)
        return container
    }

    func updateNSView(_ container: NSView, context: Context) {
        attach(to: container)
    }

    private func attach(to container: NSView) {
        let webView = BrowserManager.shared.webView(for: sessionId, initialURL: initialURL)
        guard webView.superview !== container else { return }
        container.subviews.forEach { $0.removeFromSuperview() }
        webView.frame = container.bounds
        webView.autoresizingMask = [.width, .height]
        container.addSubview(webView)
    }
}
