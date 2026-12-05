// BrowserBookmarks.swift
// Singularity-specific: the bookmarks bar under the notch browser's toolbar
// (PLAN.md §15) — chips with favicons, folders as menus, a » menu with
// everything, right-click Rename / Delete, drag to reorder; the address
// field's star; and the Import Bookmarks window. Data: Bookmarks.swift.

import AppKit
import SwiftUI
import WebKit

/// Dialogs sit above the notch panel (window layer 27).
private let aboveNotchLevel = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)

@MainActor
final class BookmarksModel: ObservableObject {
    static let shared = BookmarksModel()
    private let store = BookmarkStore.shared
    @Published private(set) var items: [Bookmark] = []
    private var fetchingFavicons: Set<UUID> = []

    private init() { items = store.items }

    func contains(_ url: URL?) -> Bool { url.map { store.contains(url: $0.absoluteString) } ?? false }

    /// The star: add the page, or remove it when it's already saved.
    func toggle(url: URL?, title: String?, webView: WKWebView?) {
        guard let url, url.scheme == "http" || url.scheme == "https" else { return }
        if store.contains(url: url.absoluteString) {
            store.remove(url: url.absoluteString)
        } else {
            let name = (title?.isEmpty == false ? title! : url.host) ?? url.absoluteString
            let bookmark = store.add(title: name, url: url.absoluteString, favicon: nil)
            fetchFavicon(for: bookmark, pageIconURL: nil, webView: webView)
        }
        items = store.items
    }

    func remove(_ id: UUID) { store.remove(id: id); items = store.items }
    func rename(_ id: UUID, to title: String) { store.rename(id: id, to: title); items = store.items }
    func move(_ id: UUID, to index: Int) { store.move(id: id, to: index); items = store.items }
    func importItems(_ imported: [Bookmark]) { store.importItems(imported); items = store.items }

    /// Bookmarks without an icon (imported ones) get theirs once per launch.
    func fetchMissingFavicons() {
        for bookmark in items.flatMap({ $0.isFolder ? ($0.children ?? []) : [$0] }) where bookmark.favicon == nil {
            fetchFavicon(for: bookmark, pageIconURL: nil, webView: nil)
        }
    }

    /// The page's own <link rel=icon> when the bookmark was just added from
    /// it, else the site's /favicon.ico. Kept only if it decodes as an image.
    private func fetchFavicon(for bookmark: Bookmark, pageIconURL: URL?, webView: WKWebView?) {
        guard let urlString = bookmark.url, let pageURL = URL(string: urlString),
              !fetchingFavicons.contains(bookmark.id) else { return }
        fetchingFavicons.insert(bookmark.id)
        Task {
            var candidates: [URL] = []
            if let webView, let href = try? await webView.evaluateJavaScript(
                "(document.querySelector(\"link[rel~='icon']\")||{}).href||''") as? String,
               let iconURL = URL(string: href), !href.isEmpty {
                candidates.append(iconURL)
            }
            if let host = pageURL.host, let scheme = pageURL.scheme,
               let fallback = URL(string: "\(scheme)://\(host)/favicon.ico") {
                candidates.append(fallback)
            }
            for candidate in candidates {
                var request = URLRequest(url: candidate, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 8)
                request.setValue("image/*", forHTTPHeaderField: "Accept")
                guard let (data, _) = try? await URLSession.shared.data(for: request),
                      data.count < 512_000, NSImage(data: data) != nil else { continue }
                store.setFavicon(id: bookmark.id, data)
                items = store.items
                break
            }
        }
    }
}

/// The row under the browser toolbar.
struct BookmarksBar: View {
    let tabId: UUID
    @ObservedObject private var model = BookmarksModel.shared

    var body: some View {
        if model.items.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "star")
                    .font(.system(size: 9))
                Text("Click the star in the address bar to bookmark a page, or import bookmarks in Settings → Browser.")
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(.system(size: 10))
            .foregroundStyle(.white.opacity(0.35))
            .frame(height: 20)
        } else {
            HStack(spacing: 2) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                            chip(item)
                                .draggable(item.id.uuidString)
                                .dropDestination(for: String.self) { ids, _ in
                                    guard let id = ids.first.flatMap(UUID.init(uuidString:)) else { return false }
                                    model.move(id, to: index)
                                    return true
                                }
                        }
                    }
                }
                Menu {
                    ForEach(model.items) { item in menuEntry(item) }
                } label: {
                    Image(systemName: "chevron.right.2")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("All bookmarks")
                .accessibilityLabel("All bookmarks")
            }
            .frame(height: 20)
            .onAppear { model.fetchMissingFavicons() }
        }
    }

    @ViewBuilder
    private func chip(_ item: Bookmark) -> some View {
        if item.isFolder {
            Menu {
                ForEach(item.children ?? []) { child in menuEntry(child) }
            } label: {
                chipLabel(item)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .contextMenu { contextItems(item) }
            .accessibilityLabel("Folder \(item.title)")
        } else {
            Button { open(item) } label: { chipLabel(item) }
                .buttonStyle(BookmarkChipStyle())
                .help(item.url ?? item.title)
                .contextMenu { contextItems(item) }
                .accessibilityLabel(item.title)
        }
    }

    private func chipLabel(_ item: Bookmark) -> some View {
        HStack(spacing: 4) {
            icon(item)
                .frame(width: 12, height: 12)
            Text(item.title)
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 120, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func icon(_ item: Bookmark) -> some View {
        if item.isFolder {
            Image(systemName: "folder").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.6))
        } else if let data = item.favicon, let image = NSImage(data: data) {
            Image(nsImage: image).resizable().interpolation(.high)
        } else {
            Image(systemName: "globe").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.5))
        }
    }

    @ViewBuilder
    private func menuEntry(_ item: Bookmark) -> some View {
        if item.isFolder {
            Menu(item.title) {
                ForEach(item.children ?? []) { child in
                    Button(child.title) { open(child) }
                }
            }
        } else {
            Button(item.title) { open(item) }
        }
    }

    @ViewBuilder
    private func contextItems(_ item: Bookmark) -> some View {
        if !item.isFolder {
            Button("Open in New Tab") { open(item, newTab: true) }
        }
        Button("Rename…") { rename(item) }
        Button("Delete", role: .destructive) { model.remove(item.id) }
    }

    /// ⌘-click opens in a new tab, as in other browsers.
    private func open(_ item: Bookmark, newTab: Bool? = nil) {
        guard let string = item.url, let url = URL(string: string) else { return }
        if newTab ?? NSEvent.modifierFlags.contains(.command) {
            SessionStore.shared.createBrowserTab(url: url)
        } else {
            BrowserManager.shared.existingWebView(for: tabId)?.load(URLRequest(url: url))
        }
    }

    private func rename(_ item: Bookmark) {
        let alert = NSAlert()
        alert.messageText = "Rename bookmark"
        let field = NSTextField(string: item.title)
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        alert.accessoryView = field
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        alert.window.level = aboveNotchLevel
        alert.window.initialFirstResponder = field
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            model.rename(item.id, to: field.stringValue)
        }
    }
}

private struct BookmarkChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 5)
                .fill(Color.white.opacity(configuration.isPressed ? 0.14 : 0)))
            .modifier(HoverFill())
    }
}

private struct HoverFill: ViewModifier {
    @State private var hovering = false
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(hovering ? 0.08 : 0)))
            .onHover { hovering = $0 }
    }
}

/// The star inside the address field.
struct BookmarkStar: View {
    let tabId: UUID
    @ObservedObject var tab: BrowserTabModel
    @ObservedObject private var model = BookmarksModel.shared

    var body: some View {
        let saved = model.contains(tab.url)
        Button {
            // The web view's own title: the model's copy only updates on change.
            let webView = BrowserManager.shared.existingWebView(for: tabId)
            model.toggle(url: webView?.url ?? tab.url, title: webView?.title ?? tab.title, webView: webView)
        } label: {
            Image(systemName: saved ? "star.fill" : "star")
                .font(.system(size: 10.5))
                .foregroundStyle(saved ? Color.yellow : .white.opacity(0.5))
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(saved ? "Remove bookmark" : "Bookmark this page")
        .accessibilityLabel(saved ? "Remove bookmark" : "Bookmark this page")
    }
}

// MARK: - Import (Settings → Browser)

@MainActor
enum BookmarkImporter {
    private static var window: NSPanel?

    /// Close the notch, then show the profiles that have bookmarks.
    static func show() {
        NotificationCenter.default.post(name: .closeNotchRequested, object: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            let sources = ChromeBookmarksImport.files().compactMap { file -> ImportSource? in
                let items = ChromeBookmarksImport.parse((try? Data(contentsOf: file.url)) ?? Data())
                return items.isEmpty ? nil : ImportSource(label: file.label, items: items)
            }
            window?.close()
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 440),
                                styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            panel.title = "Import Bookmarks"
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            panel.level = .floating
            panel.contentView = NSHostingView(rootView: BookmarkImportPicker(
                sources: sources,
                onImport: { chosen in
                    for source in chosen { BookmarksModel.shared.importItems(source.items) }
                    BookmarksModel.shared.fetchMissingFavicons()
                    window?.close(); window = nil
                },
                onCancel: { window?.close(); window = nil }))
            panel.center()
            window = panel
            NSApp.activate()
            panel.makeKeyAndOrderFront(nil)
        }
    }
}

struct ImportSource: Identifiable {
    let id = UUID()
    let label: String
    let items: [Bookmark]
    var count: Int { items.reduce(0) { $0 + ($1.isFolder ? ($1.children?.count ?? 0) : 1) } }
}

struct BookmarkImportPicker: View {
    let sources: [ImportSource]
    let onImport: ([ImportSource]) -> Void
    let onCancel: () -> Void
    @State private var chosen: Set<UUID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Import the bookmarks bar from other browsers")
                .font(.system(size: 14, weight: .semibold))
            Text("Pick the browser profiles to copy from. Bookmarks you already have are skipped; folders with the same name are merged.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if sources.isEmpty {
                Spacer()
                Text("No bookmarks found in Chrome, Brave or other Chromium browsers.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                List(sources) { source in
                    Toggle(isOn: Binding(
                        get: { chosen.contains(source.id) },
                        set: { if $0 { chosen.insert(source.id) } else { chosen.remove(source.id) } })) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(source.label).font(.system(size: 12))
                            Text("\(source.count) bookmark\(source.count == 1 ? "" : "s")")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityLabel(source.label)
                }
                .listStyle(.bordered)
            }
            HStack {
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                Button("Import") { onImport(sources.filter { chosen.contains($0.id) }) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(chosen.isEmpty)
            }
        }
        .padding(16)
        .frame(minWidth: 380, minHeight: 380)
    }
}
