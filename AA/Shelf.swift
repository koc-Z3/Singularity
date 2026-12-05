// Shelf.swift
// Singularity-specific: the file shelf (PLAN.md §12) — files dropped onto the
// notch stay there until they are dragged out again. Persisted as JSON in
// ~/.singularity-app/shelf.json, each item carrying a URL bookmark so a file that
// is moved or renamed is still found. UI (drop target, shelf row) is
// Claude's; Foundation-only so SingularityHooksTest can cover it.

import Foundation

/// One file kept on the shelf.
struct ShelfItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var path: String
    var bookmark: Data?      // URL.bookmarkData() so a moved/renamed file is still found
    var addedAt: Date
    var name: String { (path as NSString).lastPathComponent }
}

/// The shelf, persisted as JSON at `~/.singularity-app/shelf.json`.
final class ShelfStore {
    static let shared = ShelfStore()

    static var defaultFileURL: URL {
        URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent(".singularity-app", isDirectory: true)
            .appendingPathComponent("shelf.json")
    }

    let fileURL: URL
    private(set) var items: [ShelfItem] = []

    init(fileURL: URL = ShelfStore.defaultFileURL) {
        self.fileURL = fileURL
        load()
    }

    /// Adds file URLs (directories too); skips paths already on the shelf;
    /// caps the shelf at 30 by dropping the oldest. Saves.
    func add(_ urls: [URL], now: Date) {
        for url in urls where url.isFileURL {
            let path = url.standardizedFileURL.path
            guard !items.contains(where: { $0.path == path }) else { continue }
            let bookmark = try? url.bookmarkData()
            items.append(ShelfItem(path: path, bookmark: bookmark, addedAt: now))
        }
        if items.count > 30 {
            items.removeFirst(items.count - 30)
        }
        save()
    }

    func remove(id: UUID) {
        items.removeAll { $0.id == id }
        save()
    }

    func clear() {
        items = []
        save()
    }

    /// Re-resolves bookmarks (updates `path` if the file moved) and drops
    /// items whose file no longer exists. Saves when anything changed.
    /// Returns the number of items removed.
    @discardableResult func refresh() -> Int {
        var kept: [ShelfItem] = []
        var changed = false
        var removed = 0
        for item in items {
            var updated = item
            var isStale = false
            var resolved: URL?
            if let data = item.bookmark {
                resolved = try? URL(resolvingBookmarkData: data,
                                    options: .withoutUI,
                                    relativeTo: nil,
                                    bookmarkDataIsStale: &isStale)
            }
            // A bookmark can resolve to a file that is gone, or to its copy in
            // the Trash: neither belongs on the shelf.
            if let resolved, resolved.isFileURL,
               FileManager.default.fileExists(atPath: resolved.path),
               !resolved.path.contains("/.Trash/") {
                let resolvedPath = resolved.standardizedFileURL.path
                if resolvedPath != updated.path {
                    updated.path = resolvedPath
                    changed = true
                }
                if isStale, let fresh = try? resolved.bookmarkData() {
                    updated.bookmark = fresh
                    changed = true
                }
                kept.append(updated)
            } else if item.bookmark == nil, FileManager.default.fileExists(atPath: item.path) {
                kept.append(updated)
            } else {
                removed += 1
                changed = true
            }
        }
        if changed {
            items = kept
            save()
        }
        return removed
    }

    /// Single-quoted for a POSIX shell: a'b → 'a'\''b'.
    static func shellQuoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([ShelfItem].self, from: data) else {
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
