// Bookmarks.swift
// Singularity-specific: the notch browser's bookmarks (PLAN.md §15) — the
// saved list in ~/.singularity-app/bookmarks.json and importing the bookmarks bar
// from Chrome, Brave and other Chromium browsers. UI: BrowserBookmarks.swift.
// Foundation-only so SingularityHooksTest can cover it.

import Foundation

/// One bookmark or a folder of bookmarks (folders are one level deep).
struct Bookmark: Codable, Equatable, Identifiable {
    var id = UUID()
    var title: String
    var url: String?
    var children: [Bookmark]?
    var favicon: Data? = nil
    var isFolder: Bool { children != nil }
}

/// Bookmarks persisted as JSON at `~/.singularity-app/bookmarks.json`.
final class BookmarkStore {
    static let shared = BookmarkStore()

    static var defaultFileURL: URL {
        URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent(".singularity-app", isDirectory: true)
            .appendingPathComponent("bookmarks.json")
    }

    let fileURL: URL
    private(set) var items: [Bookmark] = []

    init(fileURL: URL = BookmarkStore.defaultFileURL) {
        self.fileURL = fileURL
        load()
    }

    func contains(url: String) -> Bool {
        let target = Self.normalized(url)
        return Self.leaves(items).contains { bookmark in
            guard let url = bookmark.url else { return false }
            return Self.normalized(url) == target
        }
    }

    @discardableResult
    func add(title: String, url: String, favicon: Data?) -> Bookmark {
        let target = Self.normalized(url)
        if let existing = Self.leaves(items).first(where: {
            guard let url = $0.url else { return false }
            return Self.normalized(url) == target
        }) {
            return existing
        }
        let bookmark = Bookmark(title: title, url: url, favicon: favicon)
        items.append(bookmark)
        save()
        return bookmark
    }

    func remove(id: UUID) {
        var changed = false
        func filter(_ list: [Bookmark]) -> [Bookmark] {
            var result: [Bookmark] = []
            for bookmark in list {
                if bookmark.id == id {
                    changed = true
                    continue
                }
                var copy = bookmark
                if let children = bookmark.children {
                    copy.children = filter(children)
                }
                result.append(copy)
            }
            return result
        }
        let updated = filter(items)
        if changed {
            items = updated
            save()
        }
    }

    func remove(url: String) {
        let target = Self.normalized(url)
        var changed = false
        func filter(_ list: [Bookmark]) -> [Bookmark] {
            var result: [Bookmark] = []
            for bookmark in list {
                if let url = bookmark.url, Self.normalized(url) == target {
                    changed = true
                    continue
                }
                var copy = bookmark
                if let children = bookmark.children {
                    copy.children = filter(children)
                }
                result.append(copy)
            }
            return result
        }
        let updated = filter(items)
        if changed {
            items = updated
            save()
        }
    }

    func rename(id: UUID, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var changed = false
        func rename(_ list: [Bookmark]) -> [Bookmark] {
            list.map { bookmark in
                var copy = bookmark
                if copy.id == id {
                    copy.title = trimmed
                    changed = true
                }
                if let children = copy.children {
                    copy.children = rename(children)
                }
                return copy
            }
        }
        let updated = rename(items)
        if changed {
            items = updated
            save()
        }
    }

    /// Favicon fetched after the bookmark was added (or for imported ones).
    func setFavicon(id: UUID, _ data: Data?) {
        func update(_ list: [Bookmark]) -> [Bookmark] {
            list.map { bookmark in
                var copy = bookmark
                if copy.id == id { copy.favicon = data }
                if let children = copy.children { copy.children = update(children) }
                return copy
            }
        }
        items = update(items)
        save()
    }

    func move(id: UUID, to index: Int) {
        guard let from = items.firstIndex(where: { $0.id == id }) else { return }
        let clamped = min(max(index, 0), max(items.count - 1, 0))
        guard from != clamped else { return }
        let bookmark = items.remove(at: from)
        items.insert(bookmark, at: clamped)
        save()
    }

    func importItems(_ imported: [Bookmark]) {
        var seen = Set(Self.leaves(items).compactMap { $0.url.map(Self.normalized) })
        var changed = false

        func freshChild(_ bookmark: Bookmark) -> Bookmark? {
            guard let url = bookmark.url else { return nil }
            let target = Self.normalized(url)
            guard !seen.contains(target) else { return nil }
            seen.insert(target)
            return Bookmark(title: bookmark.title, url: url, favicon: bookmark.favicon)
        }

        for incoming in imported {
            if incoming.isFolder {
                let children = (incoming.children ?? []).compactMap(freshChild)
                guard !children.isEmpty else { continue }
                if let index = items.firstIndex(where: { $0.isFolder && $0.title == incoming.title }) {
                    items[index].children = (items[index].children ?? []) + children
                } else {
                    items.append(Bookmark(title: incoming.title, url: nil, children: children))
                }
                changed = true
            } else if let bookmark = freshChild(incoming) {
                items.append(bookmark)
                changed = true
            }
        }
        if changed {
            save()
        }
    }

    static func normalized(_ url: String) -> String {
        var text = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if let hash = text.firstIndex(of: "#") {
            text = String(text[..<hash])
        }
        if text.hasSuffix("/") {
            text.removeLast()
        }
        if let components = URLComponents(string: text),
           let scheme = components.scheme, let host = components.host {
            var result = scheme.lowercased() + "://" + host.lowercased()
            if let port = components.port { result += ":\(port)" }
            result += components.path
            if let query = components.query { result += "?" + query }
            return result
        }
        if let range = text.range(of: "://") {
            let scheme = text[..<range.lowerBound].lowercased()
            let rest = String(text[range.upperBound...])
            let parts = rest.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
            guard let host = parts.first else { return scheme + "://" + rest }
            var result = host.lowercased()
            if parts.count > 1 { result += "/" + parts[1] }
            return scheme + "://" + result
        }
        return text
    }

    private static func leaves(_ list: [Bookmark]) -> [Bookmark] {
        var result: [Bookmark] = []
        for bookmark in list {
            if let children = bookmark.children {
                result.append(contentsOf: leaves(children))
            } else {
                result.append(bookmark)
            }
        }
        return result
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([Bookmark].self, from: data) else {
            items = []
            return
        }
        items = decoded
    }

    private func save() {
        let manager = FileManager.default
        try? manager.createDirectory(at: fileURL.deletingLastPathComponent(),
                                     withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}

/// Reads Chrome's/Brave's `Bookmarks` files.
enum ChromeBookmarksImport {
    /// Chrome's `Bookmarks` JSON → its bookmarks bar.
    static func parse(_ data: Data) -> [Bookmark] {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let roots = json["roots"] as? [String: Any],
              let bar = roots["bookmark_bar"] as? [String: Any],
              let children = bar["children"] as? [[String: Any]] else {
            return []
        }
        var result: [Bookmark] = []
        for node in children {
            switch node["type"] as? String {
            case "url":
                if let bookmark = bookmark(from: node) { result.append(bookmark) }
            case "folder":
                let urls = urls(in: node["children"] as? [[String: Any]] ?? [])
                guard !urls.isEmpty else { continue }
                let name = (node["name"] as? String) ?? ""
                result.append(Bookmark(title: name.isEmpty ? "Bookmarks" : name,
                                       url: nil, children: urls))
            default:
                continue
            }
        }
        return result
    }

    /// Every `<browser root>/<profile>/Bookmarks` file that exists.
    static func files(appSupport: URL = ChromeExtensionScanner.defaultAppSupport) -> [(label: String, url: URL)] {
        let manager = FileManager.default
        var result: [(label: String, url: URL)] = []
        for browser in ChromeExtensionScanner.browsers {
            let root = appSupport.appendingPathComponent(browser.path, isDirectory: true)
            guard let entries = try? manager.contentsOfDirectory(atPath: root.path) else { continue }
            let names = ChromeExtensionScanner.profileNames(root)
            let withBookmarks = entries.sorted().filter {
                manager.fileExists(atPath: root.appendingPathComponent($0)
                    .appendingPathComponent("Bookmarks").path)
            }
            for profile in withBookmarks {
                let label = withBookmarks.count > 1
                    ? "\(browser.name): \(names[profile] ?? profile)"
                    : browser.name
                let url = root.appendingPathComponent(profile).appendingPathComponent("Bookmarks")
                result.append((label: label, url: url))
            }
        }
        return result
    }

    private static func bookmark(from node: [String: Any]) -> Bookmark? {
        guard let raw = node["url"] as? String,
              let components = URLComponents(string: raw),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return nil
        }
        let name = (node["name"] as? String) ?? ""
        let title = name.isEmpty ? (components.host ?? raw) : name
        return Bookmark(title: title, url: raw)
    }

    private static func urls(in nodes: [[String: Any]]) -> [Bookmark] {
        var result: [Bookmark] = []
        for node in nodes {
            switch node["type"] as? String {
            case "url":
                if let bookmark = bookmark(from: node) { result.append(bookmark) }
            case "folder":
                result.append(contentsOf: urls(in: node["children"] as? [[String: Any]] ?? []))
            default:
                continue
            }
        }
        return result
    }
}
