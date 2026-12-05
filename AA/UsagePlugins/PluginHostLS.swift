// PluginHostLS.swift
// Singularity AI usage (PLAN.md §31, run N6): language-server discovery, ported
// from OpenUsage 0.6.28 (MIT) plugin_engine/host_api.rs (inject_ls + ls_*).

import Foundation

enum PluginHostLS {
    // MARK: - Options / result (JSON shapes)

    private struct Opts: Decodable {
        let processName: String
        let markers: [String]
        let csrfFlag: String
        let portFlag: String?
        let extraFlags: [String]?
    }

    private struct Result: Encodable {
        let pid: Int
        let csrf: String
        let ports: [Int]
        let extra: [String: String]
        let extensionPort: Int?
    }

    // MARK: - discoverRaw

    static func discoverRaw(
        _ json: String,
        pluginId: String,
        psOutput: String? = nil,
        lsof: ((Int) -> String?)? = nil
    ) throws -> String {
        let opts: Opts
        do {
            guard let data = json.data(using: .utf8) else {
                throw PluginHostNetError(message: "invalid discover opts: data is not UTF-8")
            }
            opts = try JSONDecoder().decode(Opts.self, from: data)
        } catch let e as PluginHostNetError {
            throw e
        } catch {
            throw PluginHostNetError(message: "invalid discover opts: \(error)")
        }

        let psText: String
        if let psOutput = psOutput {
            psText = psOutput
        } else {
            guard let real = Self.realPsOutput() else {
                return "null"
            }
            psText = real
        }

        let processNameLower = opts.processName.lowercased()
        let markersLower: [String] = opts.markers
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }

        var candidates: [(rank: Int, pid: Int, command: String)] = []
        for (index, rawLine) in psText.components(separatedBy: .newlines).enumerated() {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            let parts = trimmed.split(maxSplits: 1, omittingEmptySubsequences: true) { $0.isWhitespace }
            if parts.count < 2 { continue }
            let pidStr = String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
            let command = String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let pid = Int(pidStr) else { continue }
            if !Self.commandMatchesProcess(command, processNameLower) { continue }
            guard let rank = Self.markerRank(command, markersLower) else { continue }
            candidates.append((rank: rank, pid: pid, command: command))
            _ = index
        }

        if candidates.isEmpty {
            return "null"
        }

        let lsofFn: ((Int) -> String?)? = lsof ?? Self.realLsof

        let sorted = candidates.enumerated().sorted { a, b in
            if a.element.rank != b.element.rank { return a.element.rank < b.element.rank }
            return a.offset < b.offset
        }

        for entry in sorted {
            let processPid = entry.element.pid
            let command = entry.element.command

            let csrf: String
            let csrfFlag = opts.csrfFlag
            if csrfFlag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                csrf = ""
            } else {
                guard let c = Self.extractFlag(command, csrfFlag) else {
                    continue
                }
                csrf = c
            }

            let extensionPort: Int?
            if let flag = opts.portFlag {
                extensionPort = Self.extractFlag(command, flag).flatMap { Int($0) }
            } else {
                extensionPort = nil
            }

            var extra: [String: String] = [:]
            if let flags = opts.extraFlags {
                for flag in flags {
                    if let val = Self.extractFlag(command, flag) {
                        let key = Self.trimLeadingDashes(flag)
                        extra[key] = val
                    }
                }
            }

            let ports: [Int]
            if let lsofFn = lsofFn {
                if let output = lsofFn(processPid) {
                    ports = Self.parseListeningPorts(output)
                } else {
                    ports = []
                }
            } else {
                ports = []
            }

            if ports.isEmpty && extensionPort == nil {
                continue
            }

            let result = Result(
                pid: processPid,
                csrf: csrf,
                ports: ports,
                extra: extra,
                extensionPort: extensionPort
            )

            let portsJson = "[" + result.ports.map(String.init).joined(separator: ",") + "]"
            let extraData = (try? JSONSerialization.data(withJSONObject: result.extra, options: .fragmentsAllowed)) ?? Data()
            let extraJson = String(data: extraData, encoding: .utf8) ?? "{}"
            let csrfJson = Self.jsonString(result.csrf)
            let extensionPortJson = result.extensionPort.map(String.init) ?? "null"
            return "{\"pid\":\(result.pid),\"csrf\":\(csrfJson),\"ports\":\(portsJson),\"extra\":\(extraJson),\"extensionPort\":\(extensionPortJson)}"

        }

        return "null"
    }

    // MARK: - real process helpers

    private static func realPsOutput() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-ax", "-o", "pid=,command="]
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        do {
            try process.run()
            // Read before waiting: a long process list fills the pipe otherwise.
            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return nil
        }
    }

    /// `lsof -nP -iTCP -sTCP:LISTEN -a -p <pid>` from /usr/sbin or /usr/bin, as
    /// upstream; nil when lsof is missing or fails.
    private static func realLsof(_ pid: Int) -> String? {
        guard let path = ["/usr/sbin/lsof", "/usr/bin/lsof"].first(where: { FileManager.default.fileExists(atPath: $0) }) else {
            return nil
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["-nP", "-iTCP", "-sTCP:LISTEN", "-a", "-p", String(pid)]
        let outPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }

    private static func jsonString(_ s: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: s, options: .fragmentsAllowed)) ?? Data()
        return String(data: data, encoding: .utf8) ?? "\"\""
    }

    private static func trimLeadingDashes(_ s: String) -> String {
        var result = s
        while result.hasPrefix("-") { result.removeFirst() }
        return result
    }

    // MARK: - variants

    static func discover(
        _ json: String,
        pluginId: String,
        psOutput: String? = nil,
        lsof: ((Int) -> String?)? = nil
    ) throws -> String {
        try discoverRaw(json, pluginId: pluginId, psOutput: psOutput, lsof: lsof)
    }

    // MARK: - helpers

    static func extractFlag(_ command: String, _ flag: String) -> String? {
        let parts = command.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let flagEq = "\(flag)="
        for (i, part) in parts.enumerated() {
            if part == flag {
                if i + 1 < parts.count {
                    return parts[i + 1]
                }
            } else if part.hasPrefix(flagEq) {
                return String(part.dropFirst(flagEq.count))
            }
        }
        return nil
    }

    static func markerRank(_ command: String, _ markersLower: [String]) -> Int? {
        if markersLower.isEmpty {
            return 0
        }
        let ideName = extractFlag(command, "--ide_name").map { $0.lowercased() }
        let appData = extractFlag(command, "--app_data_dir").map { $0.lowercased() }
        if ideName != nil || appData != nil {
            let any = markersLower.contains { m in
                (ideName == m) || (appData == m)
            }
            return any ? 0 : nil
        }
        let commandLower = command.lowercased()
        let any = markersLower.contains { m in commandLower.contains("/\(m)/") }
        return any ? 1 : nil
    }

    static func argv0(_ command: String) -> String {
        let trimmed = String(command.drop(while: { $0.isWhitespace }))
        guard let first = trimmed.first, first == "\"" || first == "'" else {
            return String(trimmed.split(whereSeparator: { $0.isWhitespace }).first ?? Substring(""))
        }
        let rest = trimmed.dropFirst()
        if let end = rest.firstIndex(of: first) {
            return String(rest[..<end])
        }
        return String(trimmed.split(whereSeparator: { $0.isWhitespace }).first ?? Substring(""))
    }

    static func commandMatchesProcess(_ command: String, _ processNameLower: String) -> Bool {
        if processNameLower.isEmpty { return false }
        let argv0 = Self.argv0(command)
        let exeName: String = {
            let url = URL(fileURLWithPath: argv0)
            let name = url.lastPathComponent
            return name.lowercased()
        }()
        if exeName == processNameLower { return true }
        if processNameLower.count >= 8 {
            if exeName.hasPrefix("\(processNameLower)_") { return true }
            if command.lowercased().contains(processNameLower) { return true }
            return false
        } else {
            let commandLower = command.lowercased()
            if commandLower.hasSuffix("/\(processNameLower)") { return true }
            if commandLower.contains("/\(processNameLower) ") { return true }
            if commandLower.contains("/\(processNameLower)\t") { return true }
            return false
        }
    }

    static func parseListeningPorts(_ output: String) -> [Int] {
        var ports = Set<Int>()
        for line in output.components(separatedBy: .newlines) {
            if !line.contains("LISTEN") { continue }
            for token in line.split(whereSeparator: { $0.isWhitespace }).reversed() {
                if let colonPos = token.lastIndex(of: ":") {
                    let portStr = token[token.index(after: colonPos)...]
                    if let port = Int(portStr), port > 0 && port < 65536 {
                        ports.insert(port)
                        break
                    }
                }
            }
        }
        return ports.sorted()
    }

    // MARK: - aliases (Rust-ish / camelCase)

    static func lsExtractFlag(_ command: String, _ flag: String) -> String? { extractFlag(command, flag) }
    static func lsMarkerRank(_ command: String, _ markersLower: [String]) -> Int? { markerRank(command, markersLower) }
    static func lsArgv0(_ command: String) -> String { argv0(command) }
    static func lsCommandMatchesProcess(_ command: String, _ processNameLower: String) -> Bool { commandMatchesProcess(command, processNameLower) }
    static func lsParseListeningPorts(_ output: String) -> [Int] { parseListeningPorts(output) }

    static func ls_extract_flag(_ command: String, _ flag: String) -> String? { extractFlag(command, flag) }
    static func ls_marker_rank(_ command: String, _ markersLower: [String]) -> Int? { markerRank(command, markersLower) }
    static func ls_argv0(_ command: String) -> String { argv0(command) }
    static func ls_command_matches_process(_ command: String, _ processNameLower: String) -> Bool { commandMatchesProcess(command, processNameLower) }
    static func ls_parse_listening_ports(_ output: String) -> [Int] { parseListeningPorts(output) }
}
