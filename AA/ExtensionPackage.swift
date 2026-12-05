// ExtensionPackage.swift
// Singularity-specific: the on-disk side of browser extensions (PLAN.md §8).
// - CRX: a Chrome Web Store package is a ZIP behind a short header; strip
//   it so WebKit can load the extension like any other.
// - ExtensionLibrary: installs an extension from a folder, .zip or .crx
//   into ~/.singularity-app/extensions/<id>/ and keeps the list (name, on/off) in
//   index.json there. Loading into WebKit happens in BrowserExtensions.swift.
// - ChromeExtensionScanner (PLAN.md §9): finds the extensions installed in
//   Chrome, Brave and other Chromium browsers, for the import picker.
// Foundation-only so SingularityHooksTest can cover it.

import Foundation

enum CRX {
    /// The ZIP inside a .crx (CRX2 or CRX3), or nil if `data` isn't one.
    static func zipData(from data: Data) -> Data? {
        let bytes = [UInt8](data)
        guard bytes.count >= 12, bytes[0] == 0x43, bytes[1] == 0x72, bytes[2] == 0x32, bytes[3] == 0x34 else {
            return nil  // "Cr24"
        }
        func le32(_ offset: Int) -> Int {
            Int(bytes[offset]) | Int(bytes[offset + 1]) << 8 | Int(bytes[offset + 2]) << 16 | Int(bytes[offset + 3]) << 24
        }
        let start: Int
        switch le32(4) {
        case 3:
            start = 12 + le32(8)                       // header size
        case 2:
            guard bytes.count >= 16 else { return nil }
            start = 16 + le32(8) + le32(12)            // public key + signature
        default:
            return nil
        }
        guard start + 4 <= bytes.count,
              bytes[start] == 0x50, bytes[start + 1] == 0x4B else { return nil }  // "PK"
        return data.subdata(in: data.startIndex + start ..< data.endIndex)
    }
}

struct InstalledExtension: Codable, Equatable, Identifiable {
    let id: String
    var name: String
    var version: String?
    var enabled: Bool
    /// Requested permissions were shown to the user and allowed at install.
    var permissionsGranted: Bool
    /// Shown on the browser toolbar. nil (saved before pinning existed)
    /// counts as pinned, so those extensions keep their toolbar button.
    var pinned: Bool? = nil
    /// The Chrome extension id it was imported from, so a re-import skips it.
    var sourceId: String? = nil

    var isPinned: Bool { pinned ?? true }
}

/// Reading an unpacked extension's manifest.json.
enum ExtensionManifest {
    static func read(_ folder: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("manifest.json")) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// The manifest name, with a `__MSG_key__` name looked up in
    /// _locales/<default_locale>/messages.json (keys ignore case).
    static func displayName(_ manifest: [String: Any], folder: URL) -> String? {
        guard let name = manifest["name"] as? String, !name.isEmpty else { return nil }
        guard name.hasPrefix("__MSG_"), name.hasSuffix("__"), name.count > 8 else { return name }
        let key = String(name.dropFirst(6).dropLast(2)).lowercased()
        let localesDir = folder.appendingPathComponent("_locales")
        var locales = [manifest["default_locale"] as? String, "en", "en_US"].compactMap { $0 }
        locales += ((try? FileManager.default.contentsOfDirectory(atPath: localesDir.path)) ?? []).sorted()
        for locale in locales {
            let url = localesDir.appendingPathComponent(locale).appendingPathComponent("messages.json")
            guard let data = try? Data(contentsOf: url),
                  let messages = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
            for (k, v) in messages where k.lowercased() == key {
                if let message = (v as? [String: Any])?["message"] as? String, !message.isEmpty { return message }
            }
        }
        return nil
    }

    /// The manifest icon closest to `size` px (at least `size` when there is one).
    static func iconURL(_ manifest: [String: Any], folder: URL, size: Int = 32) -> URL? {
        var icons = manifest["icons"] as? [String: String] ?? [:]
        if icons.isEmpty {
            let action = (manifest["action"] ?? manifest["browser_action"]) as? [String: Any]
            if let all = action?["default_icon"] as? [String: String] { icons = all }
            else if let one = action?["default_icon"] as? String { icons = ["16": one] }
        }
        let sized = icons.compactMap { k, v in Int(k).map { (size: $0, path: v) } }
        let pick = sized.filter { $0.size >= size }.min { $0.size < $1.size }
            ?? sized.max { $0.size < $1.size }
        guard let path = pick?.path else { return nil }
        let url = folder.appendingPathComponent(path.hasPrefix("/") ? String(path.dropFirst()) : path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}

enum ExtensionLibraryError: LocalizedError {
    case unsupportedFile
    case noManifest
    case unpackFailed

    var errorDescription: String? {
        switch self {
        case .unsupportedFile: return "Choose an extension folder, a .zip or a .crx file."
        case .noManifest: return "No manifest.json found — this doesn't look like a browser extension."
        case .unpackFailed: return "The file couldn't be unpacked."
        }
    }
}

final class ExtensionLibrary {
    static let shared = ExtensionLibrary()

    let directory: URL
    private(set) var extensions: [InstalledExtension] = []

    init(directory: URL = URL(fileURLWithPath: "\(NSHomeDirectory())/.singularity-app/extensions")) {
        self.directory = directory
        extensions = (try? JSONDecoder().decode([InstalledExtension].self,
                                                from: Data(contentsOf: indexURL))) ?? []
    }

    private var indexURL: URL { directory.appendingPathComponent("index.json") }

    func folder(for id: String) -> URL { directory.appendingPathComponent(id, isDirectory: true) }

    /// Copy or unpack `source` into the library. The extension starts
    /// disabled until the caller has shown its permissions and saved.
    func install(from source: URL, sourceId: String? = nil) throws -> InstalledExtension {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let id = UUID().uuidString
        let target = folder(for: id)
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: source.path, isDirectory: &isDirectory) else { throw ExtensionLibraryError.unsupportedFile }

        if isDirectory.boolValue {
            try fm.copyItem(at: source, to: target)
        } else {
            let ext = source.pathExtension.lowercased()
            guard ext == "zip" || ext == "crx" else { throw ExtensionLibraryError.unsupportedFile }
            var zip = source
            var temporaryZip: URL?
            if ext == "crx" {
                guard let data = try? Data(contentsOf: source), let zipped = CRX.zipData(from: data) else {
                    throw ExtensionLibraryError.unpackFailed
                }
                let tmp = fm.temporaryDirectory.appendingPathComponent("\(id).zip")
                try zipped.write(to: tmp)
                zip = tmp
                temporaryZip = tmp
            }
            defer { if let temporaryZip { try? fm.removeItem(at: temporaryZip) } }
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
            let ditto = Process()
            ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            ditto.arguments = ["-x", "-k", zip.path, target.path]
            ditto.standardOutput = Pipe()
            ditto.standardError = Pipe()
            try ditto.run()
            ditto.waitUntilExit()
            guard ditto.terminationStatus == 0 else {
                try? fm.removeItem(at: target)
                throw ExtensionLibraryError.unpackFailed
            }
        }

        // Many ZIPs wrap everything in one top-level folder: lift it.
        if !fm.fileExists(atPath: target.appendingPathComponent("manifest.json").path) {
            let entries = (try? fm.contentsOfDirectory(at: target, includingPropertiesForKeys: nil))?
                .filter { !$0.lastPathComponent.hasPrefix(".") && $0.lastPathComponent != "__MACOSX" } ?? []
            if entries.count == 1, fm.fileExists(atPath: entries[0].appendingPathComponent("manifest.json").path) {
                let inner = entries[0]
                for item in try fm.contentsOfDirectory(at: inner, includingPropertiesForKeys: nil) {
                    try fm.moveItem(at: item, to: target.appendingPathComponent(item.lastPathComponent))
                }
                try? fm.removeItem(at: inner)
            }
        }
        guard let manifest = ExtensionManifest.read(target) else {
            try? fm.removeItem(at: target)
            throw ExtensionLibraryError.noManifest
        }
        let name = ExtensionManifest.displayName(manifest, folder: target) ?? source.deletingPathExtension().lastPathComponent
        // New ones start unpinned (in the puzzle menu only), as in Chrome.
        let installed = InstalledExtension(id: id, name: name, version: manifest["version"] as? String,
                                           enabled: false, permissionsGranted: false,
                                           pinned: false, sourceId: sourceId)
        extensions.append(installed)
        try save()
        return installed
    }

    func iconURL(for id: String) -> URL? {
        let folder = folder(for: id)
        return ExtensionManifest.read(folder).flatMap { ExtensionManifest.iconURL($0, folder: folder) }
    }

    func update(_ updated: InstalledExtension) throws {
        guard let index = extensions.firstIndex(where: { $0.id == updated.id }) else { return }
        extensions[index] = updated
        try save()
    }

    func remove(_ id: String) throws {
        extensions.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: folder(for: id))
        try save()
    }

    private func save() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(extensions)
        try data.write(to: indexURL, options: .atomic)
    }
}

/// One extension found in another browser, for the import picker.
struct ImportCandidate: Identifiable, Equatable {
    /// The Chrome extension id (same in every profile and browser).
    let id: String
    let name: String
    let version: String?
    /// The newest unpacked version folder found.
    let folder: URL
    /// Where it was found, e.g. ["Chrome: Work", "Brave"].
    var sources: [String]
    let iconURL: URL?
}

/// Finds the extensions installed in Chromium browsers. They are kept
/// unpacked at <app support>/<browser>/<profile>/Extensions/<id>/<version>/.
enum ChromeExtensionScanner {
    static let browsers: [(name: String, path: String)] = [
        ("Chrome", "Google/Chrome"), ("Chrome Beta", "Google/Chrome Beta"),
        ("Chrome Canary", "Google/Chrome Canary"), ("Brave", "BraveSoftware/Brave-Browser"),
        ("Edge", "Microsoft Edge"), ("Vivaldi", "Vivaldi"), ("Arc", "Arc/User Data"),
        ("Chromium", "Chromium"),
    ]

    static var defaultAppSupport: URL {
        URL(fileURLWithPath: "\(NSHomeDirectory())/Library/Application Support")
    }

    /// Everything installed, newest version of each, minus `skipping` ids.
    static func scan(appSupport: URL = defaultAppSupport, skipping: Set<String> = []) -> [ImportCandidate] {
        let fm = FileManager.default
        var found: [String: ImportCandidate] = [:]
        var order: [String] = []
        for browser in browsers {
            let root = appSupport.appendingPathComponent(browser.path, isDirectory: true)
            guard let profiles = try? fm.contentsOfDirectory(atPath: root.path) else { continue }
            let names = profileNames(root)
            let withExtensions = profiles.sorted().filter {
                fm.fileExists(atPath: root.appendingPathComponent($0).appendingPathComponent("Extensions").path)
            }
            for profile in withExtensions {
                let extensionsDir = root.appendingPathComponent(profile).appendingPathComponent("Extensions")
                guard let ids = try? fm.contentsOfDirectory(atPath: extensionsDir.path) else { continue }
                let label = withExtensions.count > 1 ? "\(browser.name): \(names[profile] ?? profile)" : browser.name
                for id in ids.sorted() where isExtensionId(id) && !skipping.contains(id) {
                    let idDir = extensionsDir.appendingPathComponent(id)
                    let versions = ((try? fm.contentsOfDirectory(atPath: idDir.path)) ?? [])
                        .filter { fm.fileExists(atPath: idDir.appendingPathComponent($0).appendingPathComponent("manifest.json").path) }
                    guard let newest = versions.max(by: versionLess) else { continue }
                    let folder = idDir.appendingPathComponent(newest, isDirectory: true)
                    guard let manifest = ExtensionManifest.read(folder) else { continue }
                    let version = manifest["version"] as? String
                    if var existing = found[id] {
                        if !existing.sources.contains(label) { existing.sources.append(label) }
                        if let v = version, let old = existing.version, versionLess(old, v) {
                            existing = ImportCandidate(id: id, name: existing.name, version: v, folder: folder,
                                                       sources: existing.sources,
                                                       iconURL: ExtensionManifest.iconURL(manifest, folder: folder))
                        }
                        found[id] = existing
                    } else {
                        found[id] = ImportCandidate(
                            id: id, name: ExtensionManifest.displayName(manifest, folder: folder) ?? id,
                            version: version, folder: folder, sources: [label],
                            iconURL: ExtensionManifest.iconURL(manifest, folder: folder))
                        order.append(id)
                    }
                }
            }
        }
        return order.compactMap { found[$0] }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Chrome extension ids are 32 letters a–p.
    static func isExtensionId(_ s: String) -> Bool {
        s.count == 32 && s.allSatisfy { ("a"..."p").contains($0) }
    }

    /// Version folders look like "1.2.3_0": compare the numbers in order.
    static func versionLess(_ a: String, _ b: String) -> Bool {
        func parts(_ s: String) -> [Int] {
            s.split(whereSeparator: { $0 == "." || $0 == "_" }).map { Int($0) ?? 0 }
        }
        let x = parts(a), y = parts(b)
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l < r }
        }
        return false
    }

    /// Profile folder → the name the user gave it, from "Local State".
    static func profileNames(_ browserRoot: URL) -> [String: String] {
        guard let data = try? Data(contentsOf: browserRoot.appendingPathComponent("Local State")),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let cache = (json["profile"] as? [String: Any])?["info_cache"] as? [String: Any] else { return [:] }
        var names: [String: String] = [:]
        for (folder, info) in cache {
            if let name = (info as? [String: Any])?["name"] as? String, !name.isEmpty { names[folder] = name }
        }
        return names
    }
}
