// PluginModel.swift
// Singularity-specific: OpenUsage v0.6.28 plugin manifest + output parsing (PLAN.md §30 Run N1).
// Ports manifest.rs and runtime.rs (parse lines / error output) so plugins can be loaded
// and probe results validated the same way OpenUsage does.

import Foundation

struct PluginLink: Equatable, Codable {
    var label: String
    var url: String
}

struct ManifestLine: Equatable, Codable {
    var type: String
    var label: String
    var scope: String
    var primaryOrder: Int?
    var period: String?
}

struct PluginManifest: Equatable, Codable {
    var schemaVersion: Int
    var id: String
    var name: String
    var version: String
    var entry: String
    var icon: String
    var brandColor: String?
    var lines: [ManifestLine]
    var links: [PluginLink]?

    enum CodingKeys: String, CodingKey {
        case schemaVersion, id, name, version, entry, icon, brandColor, lines, links
    }
}

struct LoadedPlugin: Equatable {
    var manifest: PluginManifest
    var entryScript: String
    var iconSVG: String?   // raw SVG text if the icon file is .svg; nil otherwise
    var directory: URL
}

struct BarChartPoint: Equatable {
    var label: String
    var value: Double
    var valueLabel: String?
}

enum ProgressFormatKind: Equatable {
    case percent
    case dollars
    case count(suffix: String)
}

enum MetricLine: Equatable {
    case text(label: String, value: String, color: String?, subtitle: String?)
    case progress(label: String, used: Double, limit: Double, format: ProgressFormatKind, resetsAt: String?, periodDurationMs: Int?, color: String?)
    case badge(label: String, text: String, color: String?, subtitle: String?)
    case barChart(label: String, points: [BarChartPoint], note: String?, color: String?)
}

struct PluginOutput: Equatable {
    var providerId: String
    var displayName: String
    var plan: String?
    var lines: [MetricLine]
}

enum PluginModelError: Error, CustomStringConvertible {
    case message(String)
    var description: String {
        switch self { case .message(let m): return m }
    }
}

enum PluginModel {
    private static let iso8601Fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let iso8601Basic: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parseManifest(_ data: Data) -> Result<PluginManifest, PluginModelError> {
        do {
            let decoder = JSONDecoder()
            var manifest = try decoder.decode(PluginManifest.self, from: data)
            let rawLinks = manifest.links ?? []
            manifest.links = sanitizeLinks(pluginId: manifest.id, links: rawLinks)
            if manifest.entry.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return .failure(.message("plugin entry field cannot be empty"))
            }
            if manifest.entry.hasPrefix("/") {
                return .failure(.message("plugin entry must be a relative path"))
            }
            return .success(manifest)
        } catch {
            return .failure(.message("manifest parse failed: \(error.localizedDescription)"))
        }
    }

    private static func sanitizeLinks(pluginId: String, links: [PluginLink]) -> [PluginLink] {
        var out: [PluginLink] = []
        for link in links {
            let label = link.label.trimmingCharacters(in: .whitespacesAndNewlines)
            let url = link.url.trimmingCharacters(in: .whitespacesAndNewlines)
            if label.isEmpty || url.isEmpty {
                continue
            }
            if !url.hasPrefix("https://") && !url.hasPrefix("http://") {
                continue
            }
            out.append(PluginLink(label: label, url: url))
        }
        return out
    }

    static func loadPlugin(at directory: URL) -> Result<LoadedPlugin, PluginModelError> {
        let fm = FileManager.default
        let manifestPath = directory.appendingPathComponent("plugin.json")
        guard fm.fileExists(atPath: manifestPath.path) else {
            return .failure(.message("plugin.json not found"))
        }
        let data: Data
        do { data = try Data(contentsOf: manifestPath) } catch {
            return .failure(.message("cannot read plugin.json: \(error.localizedDescription)"))
        }
        let manifest: PluginManifest
        switch parseManifest(data) {
        case .success(let m): manifest = m
        case .failure(let e): return .failure(e)
        }
        let entryPath = directory.appendingPathComponent(manifest.entry).standardizedFileURL
        let canonicalDir = directory.standardizedFileURL
        if !entryPath.path.hasPrefix(canonicalDir.path) {
            return .failure(.message("plugin entry must remain within plugin directory"))
        }
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: entryPath.path, isDirectory: &isDir), !isDir.boolValue else {
            return .failure(.message("plugin entry must be a file"))
        }
        let entryScript: String
        do { entryScript = try String(contentsOf: entryPath, encoding: .utf8) } catch {
            return .failure(.message("cannot read entry: \(error.localizedDescription)"))
        }
        let iconPath = directory.appendingPathComponent(manifest.icon)
        var iconSVG: String? = nil
        if fm.fileExists(atPath: iconPath.path) {
            iconSVG = try? String(contentsOf: iconPath, encoding: .utf8)
        }
        return .success(LoadedPlugin(manifest: manifest, entryScript: entryScript, iconSVG: iconSVG, directory: directory))
    }

    static func loadPlugins(in root: URL) -> [LoadedPlugin] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
            return []
        }
        var plugins: [LoadedPlugin] = []
        for entry in entries {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: entry.path, isDirectory: &isDir), isDir.boolValue {
                let manifestPath = entry.appendingPathComponent("plugin.json")
                if fm.fileExists(atPath: manifestPath.path) {
                    if case .success(let p) = loadPlugin(at: entry) {
                        plugins.append(p)
                    }
                }
            }
        }
        plugins.sort { $0.manifest.id < $1.manifest.id }
        return plugins
    }

    static func errorOutput(_ plugin: LoadedPlugin, message: String) -> PluginOutput {
        return PluginOutput(providerId: plugin.manifest.id, displayName: plugin.manifest.name, plan: nil, lines: [errorLine(message)])
    }

    private static func errorLine(_ message: String) -> MetricLine {
        return .badge(label: "Error", text: message, color: "#ef4444", subtitle: nil)
    }

    private static func isValidISO8601(_ s: String) -> Bool {
        if iso8601Fractional.date(from: s) != nil { return true }
        if iso8601Basic.date(from: s) != nil { return true }
        // Try with Z appended if missing TZ
        if s.contains("T") && !s.hasSuffix("Z") && !s.contains("+") {
            // crude check: if last part has no + or - after T
            let parts = s.split(separator: "T", maxSplits: 1)
            if parts.count == 2 {
                let tail = String(parts[1])
                if !tail.contains("+") && !tail.contains("-") {
                    let withZ = s + "Z"
                    if iso8601Basic.date(from: withZ) != nil { return true }
                }
            }
        }
        return false
    }

    static func parseResult(_ value: Any?, plugin: LoadedPlugin) -> PluginOutput {
        guard let dict = value as? [String: Any] else {
            return errorOutput(plugin, message: "probe() returned non-object")
        }
        let plan = (dict["plan"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let planOut = (plan?.isEmpty == false) ? plan : nil
        guard dict["lines"] != nil else {
            return PluginOutput(providerId: plugin.manifest.id, displayName: plugin.manifest.name, plan: planOut, lines: [errorLine("missing lines")])
        }
        guard let linesArr = dict["lines"] as? [Any] else {
            return PluginOutput(providerId: plugin.manifest.id, displayName: plugin.manifest.name, plan: planOut, lines: [errorLine("missing lines")])
        }
        if linesArr.isEmpty {
            return PluginOutput(providerId: plugin.manifest.id, displayName: plugin.manifest.name, plan: planOut, lines: [errorLine("no lines returned")])
        }
        var out: [MetricLine] = []
        for (idx, item) in linesArr.enumerated() {
            guard let line = item as? [String: Any] else {
                out.append(errorLine("unknown line type at index \(idx): (not object)"))
                continue
            }
            let lineType = (line["type"] as? String) ?? ""
            let label = (line["label"] as? String) ?? ""
            let color = line["color"] as? String
            if lineType == "text" {
                let valueStr = (line["value"] as? String) ?? ""
                let subtitle = line["subtitle"] as? String
                out.append(.text(label: label, value: valueStr, color: color, subtitle: subtitle))
            } else if lineType == "badge" {
                let textStr = (line["text"] as? String) ?? ""
                let subtitle = line["subtitle"] as? String
                out.append(.badge(label: label, text: textStr, color: color, subtitle: subtitle))
            } else if lineType == "progress" {
                // used
                guard let usedNum = line["used"] as? Double ?? (line["used"] as? NSNumber)?.doubleValue else {
                    out.append(errorLine("progress line at index \(idx) missing used"))
                    continue
                }
                guard let limitNum = line["limit"] as? Double ?? (line["limit"] as? NSNumber)?.doubleValue else {
                    out.append(errorLine("progress line at index \(idx) missing limit"))
                    continue
                }
                if !usedNum.isFinite || usedNum < 0 {
                    out.append(errorLine("progress line at index \(idx) invalid used: \(usedNum)"))
                    continue
                }
                if !limitNum.isFinite || limitNum <= 0 {
                    out.append(errorLine("progress line at index \(idx) invalid limit: \(limitNum)"))
                    continue
                }
                guard let fmtObj = line["format"] as? [String: Any] else {
                    out.append(errorLine("progress line at index \(idx) missing format"))
                    continue
                }
                let kind = (fmtObj["kind"] as? String) ?? ""
                let format: ProgressFormatKind
                if kind == "percent" {
                    if limitNum != 100.0 {
                        out.append(errorLine("progress line at index \(idx): percent format requires limit=100 (got \(Int(limitNum)))"))
                        continue
                    }
                    format = .percent
                } else if kind == "dollars" {
                    format = .dollars
                } else if kind == "count" {
                    let suffix = ((fmtObj["suffix"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if suffix.isEmpty {
                        out.append(errorLine("progress line at index \(idx): count format suffix must be non-empty"))
                        continue
                    }
                    format = .count(suffix: suffix)
                } else {
                    out.append(errorLine("progress line at index \(idx) invalid format.kind: \(kind)"))
                    continue
                }
                // resetsAt
                var resetsAtOut: String? = nil
                if let resetsAny = line["resetsAt"], !(resetsAny is NSNull) {
                    if let rs = resetsAny as? String {
                        let trimmed = rs.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            if isValidISO8601(trimmed) {
                                resetsAtOut = trimmed
                            } else {
                                // try append Z if missing tz
                                if trimmed.contains("T") && !trimmed.hasSuffix("Z") && !trimmed.contains("+") && !trimmed.contains("-") {
                                    let withZ = trimmed + "Z"
                                    if isValidISO8601(withZ) { resetsAtOut = withZ }
                                }
                            }
                        }
                    }
                }
                // periodDurationMs
                var periodMs: Int? = nil
                if let pms = line["periodDurationMs"], !(pms is NSNull) {
                    if let n = (pms as? NSNumber)?.intValue, n > 0 {
                        periodMs = n
                    }
                }
                out.append(.progress(label: label, used: usedNum, limit: limitNum, format: format, resetsAt: resetsAtOut, periodDurationMs: periodMs, color: color))
            } else if lineType == "barChart" {
                guard let pointsAny = line["points"] as? [Any] else {
                    out.append(errorLine("barChart line at index \(idx) missing points"))
                    continue
                }
                let total = pointsAny.count
                let scanCount = min(total, 366)
                var points: [BarChartPoint] = []
                for (pi, pitem) in pointsAny.prefix(scanCount).enumerated() {
                    guard let pobj = pitem as? [String: Any] else {
                        out.append(errorLine("barChart line at index \(idx) has invalid point at index \(pi)"))
                        continue
                    }
                    let plabel = ((pobj["label"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if plabel.isEmpty {
                        out.append(errorLine("barChart line at index \(idx) has empty point label at index \(pi)"))
                        continue
                    }
                    guard let vnum = (pobj["value"] as? Double ?? (pobj["value"] as? NSNumber)?.doubleValue), vnum.isFinite, vnum >= 0 else {
                        out.append(errorLine("barChart line at index \(idx) point \(pi) invalid value"))
                        continue
                    }
                    var vlabel: String? = nil
                    if let vlAny = pobj["valueLabel"], !(vlAny is NSNull) {
                        if let vls = vlAny as? String {
                            let t = vls.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !t.isEmpty { vlabel = t }
                        }
                    }
                    points.append(BarChartPoint(label: plabel, value: vnum, valueLabel: vlabel))
                }
                if points.isEmpty {
                    out.append(errorLine("barChart line at index \(idx) has no valid points"))
                    continue
                }
                var note: String? = nil
                if let noteAny = line["note"], !(noteAny is NSNull) {
                    if let ns = noteAny as? String {
                        let t = ns.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !t.isEmpty { note = t }
                    }
                }
                out.append(.barChart(label: label, points: points, note: note, color: color))
            } else {
                out.append(errorLine("unknown line type at index \(idx): \(lineType)"))
            }
        }
        if out.isEmpty {
            return PluginOutput(providerId: plugin.manifest.id, displayName: plugin.manifest.name, plan: planOut, lines: [errorLine("no lines returned")])
        }
        return PluginOutput(providerId: plugin.manifest.id, displayName: plugin.manifest.name, plan: planOut, lines: out)
    }
}