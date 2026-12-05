// PluginHostCcusage.swift
// Singularity AI usage (PLAN.md §31, run N5): ccusage host, ported from
// OpenUsage 0.6.28 (MIT) plugin_engine/host_api.rs CCUSAGE_* through
// inject_ccusage. Runs the ccusage npm tool to read local Claude/Codex
// session logs and price them; never throws from queryRaw, returns the
// same JSON status envelope as Rust.

import Foundation
import Darwin

enum CcusageProvider: Hashable {
    case claude
    case codex
}

enum CcusageRunnerKind: Hashable, CaseIterable {
    case bunx
    case pnpmDlx
    case yarnDlx
    case npmExec
    case npx

    static func ordered() -> [CcusageRunnerKind] { [.bunx, .pnpmDlx, .yarnDlx, .npmExec, .npx] }

    var label: String {
        switch self {
        case .bunx: return "bunx"
        case .pnpmDlx: return "pnpm dlx"
        case .yarnDlx: return "yarn dlx"
        case .npmExec: return "npm exec"
        case .npx: return "npx"
        }
    }
}

enum CcusageCommandFlavor {
    case current
    case legacy
}

enum CcusageRunnerResult: Equatable {
    case success(String)
    case failed
    case timedOut
}

struct CcusageQueryOpts {
    var provider: String?
    var since: String?
    var until: String?
    var homePath: String?
    var claudePath: String?

    static func from(json: String) -> CcusageQueryOpts {
        guard let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return CcusageQueryOpts()
        }
        func str(_ key: String) -> String? { obj[key] as? String }
        return CcusageQueryOpts(
            provider: str("provider"),
            since: str("since"),
            until: str("until"),
            homePath: str("homePath"),
            claudePath: str("claudePath")
        )
    }
}

private struct CcusageProviderConfig {
    let commandNamespace: String
    let homeEnvVar: String
}

private final class CcusageActiveProviders {
    static let shared = CcusageActiveProviders()
    private let lock = NSLock()
    private var active = Set<CcusageProvider>()
    func acquire(_ provider: CcusageProvider) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return active.insert(provider).inserted
    }
    func release(_ provider: CcusageProvider) {
        lock.lock(); active.remove(provider); lock.unlock()
    }
}

private struct CcusageQueryGuard {
    let provider: CcusageProvider
    let acquired: Bool
    init?(provider: CcusageProvider) {
        self.provider = provider
        self.acquired = CcusageActiveProviders.shared.acquire(provider)
        if !acquired { return nil }
    }
    func release() { if acquired { CcusageActiveProviders.shared.release(provider) } }
}

enum PluginHostCcusage {
    static let version = "20.0.2"
    static let packageName = "ccusage"
    static let binName = "ccusage"
    static let legacyVersion = "18.0.11"
    static let legacyClaudePackageName = "ccusage"
    static let legacyCodexPackageName = "@ccusage/codex"
    static let legacyCodexBinName = "ccusage-codex"
    static let timeoutSecs: TimeInterval = 15
    static let pollIntervalMs: UInt64 = 100

    // MARK: - Public API

    static func queryRaw(_ json: String, pluginId: String, deadline: Date?) -> String {
        let opts = CcusageQueryOpts.from(json: json)
        let provider = resolveProvider(opts: opts, pluginId: pluginId)
        guard let guard_ = CcusageQueryGuard(provider: provider) else {
            logWarn(pluginId, "ccusage query already running")
            return #"{"status":"runner_failed"}"#
        }
        defer { guard_.release() }
        let runners = collectRunners()
        return runQueryWithRunners(
            runners: runners, opts: opts, provider: provider, pluginId: pluginId, deadline: deadline
        ) { kind, program, opts, provider, pluginId, deadline in
            runWithRunnerDeadline(kind: kind, program: program, opts: opts, provider: provider, pluginId: pluginId, deadline: deadline)
        }
    }

    /// Test seam: explicit runners and timeout, no deadline.
    static func queryRaw(_ json: String, pluginId: String, runners: [(CcusageRunnerKind, String)], timeout: TimeInterval) -> String {
        let opts = CcusageQueryOpts.from(json: json)
        let provider = resolveProvider(opts: opts, pluginId: pluginId)
        guard let guard_ = CcusageQueryGuard(provider: provider) else {
            logWarn(pluginId, "ccusage query already running")
            return #"{"status":"runner_failed"}"#
        }
        defer { guard_.release() }
        return runQueryWithRunners(
            runners: runners, opts: opts, provider: provider, pluginId: pluginId, deadline: nil
        ) { kind, program, opts, provider, pluginId, _ in
            runWithRunnerTimeout(kind: kind, program: program, opts: opts, provider: provider, pluginId: pluginId, flavor: .current, timeout: timeout)
                .failingToLegacy(kind: kind, program: program, opts: opts, provider: provider, pluginId: pluginId, timeout: timeout)
        }
    }

    // MARK: - Helpers exposed for tests

    static func runnerArgs(kind: CcusageRunnerKind, opts: CcusageQueryOpts, provider: CcusageProvider, flavor: CcusageCommandFlavor) -> [String] {
        let packageSpec: String
        switch flavor {
        case .current: packageSpec = "\(packageName)@\(version)"
        case .legacy: packageSpec = legacyPackageSpec(provider: provider)
        }
        let npmExecBin: String
        switch (flavor, provider) {
        case (.current, _): npmExecBin = binName
        case (.legacy, .claude): npmExecBin = binName
        case (.legacy, .codex): npmExecBin = legacyCodexBinName
        }
        var args: [String]
        switch kind {
        case .bunx: args = ["--silent", packageSpec]
        case .pnpmDlx: args = ["-s", "dlx", packageSpec]
        case .yarnDlx: args = ["dlx", "-q", packageSpec]
        case .npmExec: args = ["exec", "--yes", "--package=\(packageSpec)", "--", npmExecBin]
        case .npx: args = ["--yes", packageSpec]
        }
        appendCommonArgs(args: &args, opts: opts, provider: provider, flavor: flavor)
        return args
    }

    static func extractLastJSONValue(_ stdout: String) -> String? {
        let trimmed = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if isValidJSON(trimmed) { return trimmed }
        var starts: [String.Index] = []
        var i = trimmed.startIndex
        while i < trimmed.endIndex {
            let c = trimmed[i]
            if c == "{" || c == "[" { starts.append(i) }
            i = trimmed.index(after: i)
        }
        for start in starts.reversed() {
            let candidate = String(trimmed[start...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if isValidJSON(candidate) { return candidate }
        }
        return nil
    }

    static func normalizeOutput(_ stdout: String) -> String? {
        guard let jsonValue = extractLastJSONValue(stdout),
              let data = jsonValue.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data) else { return nil }
        let normalized: Any
        if let arr = parsed as? [Any] {
            normalized = ["daily": arr]
        } else if let obj = parsed as? [String: Any] {
            guard let daily = obj["daily"], daily is [Any] else { return nil }
            normalized = obj
        } else {
            return nil
        }
        guard JSONSerialization.isValidJSONObject(normalized),
              let out = try? JSONSerialization.data(withJSONObject: normalized),
              let s = String(data: out, encoding: .utf8) else { return nil }
        // Re-serialize to match Rust's serde_json::to_string (compact, stable enough for our checks by parsing)
        return s
    }

    static func pathEntries(home: URL?, existingPath: String?) -> [String] {
        var entries: [String] = []
        if let home = home {
            entries.append(home.appendingPathComponent(".bun/bin").path)
            entries.append(home.appendingPathComponent(".nvm/current/bin").path)
            if let nvmBin = nvmDefaultBinPath(home: home) {
                entries.append(nvmBin.path)
            }
            entries.append(home.appendingPathComponent(".local/bin").path)
        }
        entries.append("/opt/homebrew/bin")
        entries.append("/usr/local/bin")
        if let existingPath = existingPath {
            for part in existingPath.split(separator: ":").map(String.init) {
                entries.append(part)
            }
        }
        var unique: [String] = []
        for e in entries {
            if e.isEmpty { continue }
            if !unique.contains(e) { unique.append(e) }
        }
        return unique
    }

    static func inferProvider(pluginId: String) -> CcusageProvider? {
        parseProvider(pluginId)
    }

    static func resolveProvider(opts: CcusageQueryOpts, pluginId: String) -> CcusageProvider {
        if let p = opts.provider?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty,
           let parsed = parseProvider(p) {
            return parsed
        }
        if let inferred = inferProvider(pluginId: pluginId) { return inferred }
        return .claude
    }

    static func homeOverride(opts: CcusageQueryOpts, provider: CcusageProvider) -> String? {
        if let hp = opts.homePath?.trimmingCharacters(in: .whitespacesAndNewlines), !hp.isEmpty {
            return hp
        }
        if provider == .claude, let cp = opts.claudePath?.trimmingCharacters(in: .whitespacesAndNewlines), !cp.isEmpty {
            return cp
        }
        return nil
    }

    static func runnerCandidates(kind: CcusageRunnerKind, home: URL? = FileManager.default.homeDirectoryForCurrentUser) -> [String] {
        var candidates: [String] = []
        switch kind {
        case .bunx:
            if let home = home { candidates.append(home.appendingPathComponent(".bun/bin/bunx").path) }
            candidates.append(contentsOf: ["/opt/homebrew/bin/bunx", "/usr/local/bin/bunx", "bunx"])
        case .pnpmDlx:
            candidates.append(contentsOf: ["/opt/homebrew/bin/pnpm", "/usr/local/bin/pnpm", "pnpm"])
        case .yarnDlx:
            candidates.append(contentsOf: ["/opt/homebrew/bin/yarn", "/usr/local/bin/yarn", "yarn"])
        case .npmExec:
            candidates.append(contentsOf: ["/opt/homebrew/bin/npm", "/usr/local/bin/npm", "npm"])
        case .npx:
            candidates.append(contentsOf: ["/opt/homebrew/bin/npx", "/usr/local/bin/npx", "npx"])
        }
        var unique: [String] = []
        for c in candidates where !c.isEmpty && !unique.contains(c) { unique.append(c) }
        return unique
    }

    static func collectRunnersWith(_ resolver: (CcusageRunnerKind) -> String?) -> [(CcusageRunnerKind, String)] {
        var runners: [(CcusageRunnerKind, String)] = []
        for kind in CcusageRunnerKind.ordered() {
            if let program = resolver(kind) { runners.append((kind, program)) }
        }
        return runners
    }

    static func enrichedPath(home: URL? = FileManager.default.homeDirectoryForCurrentUser, existingPath: String? = ProcessInfo.processInfo.environment["PATH"]) -> String? {
        let entries = pathEntries(home: home, existingPath: existingPath)
        if entries.isEmpty { return nil }
        return entries.joined(separator: ":")
    }

    static func formatTimeout(_ timeout: TimeInterval) -> String {
        let ms = Int((timeout * 1000).rounded())
        if ms % 1000 == 0 { return "\(ms / 1000)s" }
        if ms < 1000 { return "\(ms)ms" }
        return String(format: "%.3fs", timeout)
    }

    // MARK: - Internal

    private static func parseProvider(_ value: String) -> CcusageProvider? {
        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "claude": return .claude
        case "codex": return .codex
        default: return nil
        }
    }

    private static func providerConfig(_ provider: CcusageProvider) -> CcusageProviderConfig {
        switch provider {
        case .claude: return CcusageProviderConfig(commandNamespace: "claude", homeEnvVar: "CLAUDE_CONFIG_DIR")
        case .codex: return CcusageProviderConfig(commandNamespace: "codex", homeEnvVar: "CODEX_HOME")
        }
    }

    private static func legacyPackageSpec(provider: CcusageProvider) -> String {
        let name = provider == .claude ? legacyClaudePackageName : legacyCodexPackageName
        return "\(name)@\(legacyVersion)"
    }

    private static func appendCommonArgs(args: inout [String], opts: CcusageQueryOpts, provider: CcusageProvider, flavor: CcusageCommandFlavor) {
        let config = providerConfig(provider)
        if flavor == .current { args.append(config.commandNamespace) }
        args.append(contentsOf: ["daily", "--json", "--order", "desc"])
        if let since = opts.since?.trimmingCharacters(in: .whitespacesAndNewlines), !since.isEmpty {
            args.append(contentsOf: ["--since", since])
        }
        if let until = opts.until?.trimmingCharacters(in: .whitespacesAndNewlines), !until.isEmpty {
            args.append(contentsOf: ["--until", until])
        }
    }

    private static func isValidJSON(_ s: String) -> Bool {
        guard let data = s.data(using: .utf8) else { return false }
        return (try? JSONSerialization.jsonObject(with: data)) != nil
    }

    private static func nvmDefaultBinPath(home: URL) -> URL? {
        let aliasPath = home.appendingPathComponent(".nvm/alias/default")
        guard let version = try? String(contentsOf: aliasPath, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines), !version.isEmpty else { return nil }
        let v = version.hasPrefix("v") ? version : "v\(version)"
        return home.appendingPathComponent(".nvm/versions/node").appendingPathComponent(v).appendingPathComponent("bin")
    }

    private static func runnerAvailable(_ candidate: String, enrichedPath: String?) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: candidate.hasPrefix("/") ? candidate : "/usr/bin/env")
        if candidate.hasPrefix("/") {
            process.arguments = ["--version"]
        } else {
            process.arguments = [candidate, "--version"]
        }
        if let enrichedPath { process.environment = mergedEnvironment(PATH: enrichedPath) }
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch { return false }
    }

    private static func resolveRunnerBinary(kind: CcusageRunnerKind) -> String? {
        let path = enrichedPath()
        for candidate in runnerCandidates(kind: kind) {
            if runnerAvailable(candidate, enrichedPath: path) { return candidate }
        }
        return nil
    }

    private static func collectRunners() -> [(CcusageRunnerKind, String)] {
        collectRunnersWith(resolveRunnerBinary)
    }

    private static func mergedEnvironment(PATH: String) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = PATH
        return env
    }

    // MARK: - Runner execution

    private static func runWithRunnerDeadline(kind: CcusageRunnerKind, program: String, opts: CcusageQueryOpts, provider: CcusageProvider, pluginId: String, deadline: Date?) -> CcusageRunnerResult {
        if let deadline, Date() >= deadline {
            logWarn(pluginId, "ccusage skipped: probe timed out")
            return .timedOut
        }
        let currentTimeout = clampedTimeout(timeoutSecs, deadline: deadline)
        guard currentTimeout > 0 else {
            logWarn(pluginId, "ccusage skipped: probe timed out")
            return .timedOut
        }
        let current = runWithRunnerTimeout(kind: kind, program: program, opts: opts, provider: provider, pluginId: pluginId, flavor: .current, timeout: currentTimeout)
        if case .failed = current {
            if let deadline, Date() >= deadline { return .timedOut }
            let legacyTimeout = clampedTimeout(timeoutSecs, deadline: deadline)
            guard legacyTimeout > 0 else {
                logWarn(pluginId, "ccusage legacy fallback skipped: probe timed out")
                return .timedOut
            }
            return runWithRunnerTimeout(kind: kind, program: program, opts: opts, provider: provider, pluginId: pluginId, flavor: .legacy, timeout: legacyTimeout)
        }
        return current
    }

    private static func clampedTimeout(_ timeout: TimeInterval, deadline: Date?) -> TimeInterval {
        guard let deadline else { return timeout }
        let remaining = deadline.timeIntervalSinceNow
        if remaining <= 0 { return 0 }
        return min(timeout, remaining)
    }

    private static func runWithRunnerTimeout(kind: CcusageRunnerKind, program: String, opts: CcusageQueryOpts, provider: CcusageProvider, pluginId: String, flavor: CcusageCommandFlavor, timeout: TimeInterval) -> CcusageRunnerResult {
        let args = runnerArgs(kind: kind, opts: opts, provider: provider, flavor: flavor)
        let enriched = enrichedPath()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: program.hasPrefix("/") ? program : "/usr/bin/env")
        if program.hasPrefix("/") {
            process.arguments = args
        } else {
            process.arguments = [program] + args
        }
        var env = ProcessInfo.processInfo.environment
        if let enriched { env["PATH"] = enriched }
        if let homePath = homeOverride(opts: opts, provider: provider) {
            env[providerConfig(provider).homeEnvVar] = expandPath(homePath)
        }
        process.environment = env
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        logInfo(pluginId, "ccusage query via \(kind.label) \(flavor) \(redact(program))")

        do {
            try process.run()
        } catch {
            logWarn(pluginId, "ccusage spawn failed for \(kind.label): \(error)")
            return .failed
        }

        // Put process in its own group so we can kill descendants on timeout.
        let pid = process.processIdentifier
        _ = setpgid(pid_t(pid), pid_t(pid))

        let stdoutRead = DispatchSemaphore(value: 0)
        let stderrRead = DispatchSemaphore(value: 0)
        var stdoutData = Data()
        var stderrData = Data()
        DispatchQueue.global(qos: .utility).async {
            stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            stdoutRead.signal()
        }
        DispatchQueue.global(qos: .utility).async {
            stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            stderrRead.signal()
        }

        let start = Date()
        let poll = TimeInterval(pollIntervalMs) / 1000.0
        while process.isRunning {
            if Date().timeIntervalSince(start) > timeout {
                killProcessGroup(pid: pid, process: process)
                _ = stdoutRead.wait(timeout: .now() + 1)
                _ = stderrRead.wait(timeout: .now() + 1)
                logWarn(pluginId, "ccusage timed out after \(formatTimeout(timeout)) for \(kind.label)")
                return .timedOut
            }
            Thread.sleep(forTimeInterval: poll)
        }
        process.waitUntilExit()
        _ = stdoutRead.wait(timeout: .now() + 2)
        _ = stderrRead.wait(timeout: .now() + 2)

        if process.terminationStatus == 0 {
            let out = String(data: stdoutData, encoding: .utf8) ?? ""
            if let normalized = normalizeOutput(out) {
                return .success(normalized)
            }
            logWarn(pluginId, "ccusage output parse failed for \(kind.label)")
            return .failed
        }
        let err = String(data: stderrData, encoding: .utf8) ?? ""
        logWarn(pluginId, "ccusage failed for \(kind.label): \(err.trimmingCharacters(in: .whitespacesAndNewlines))")
        return .failed
    }

    private static func killProcessGroup(pid: Int32, process: Process) {
        // The group is set from outside after launch, which can lose the race
        // with the child's exec; kill the runner itself too so it never lingers.
        defer { if process.isRunning { kill(pid_t(pid), SIGKILL) } }
        let rc = kill(-pid_t(pid), SIGKILL)
        if rc != 0 {
            let err = errno
            if err != ESRCH {
                logWarn("ccusage", "ccusage process group kill failed: \(String(cString: strerror(err)))")
                process.terminate()
            }
        }
    }

    private static func runQueryWithRunners(
        runners: [(CcusageRunnerKind, String)],
        opts: CcusageQueryOpts,
        provider: CcusageProvider,
        pluginId: String,
        deadline: Date?,
        run: (CcusageRunnerKind, String, CcusageQueryOpts, CcusageProvider, String, Date?) -> CcusageRunnerResult
    ) -> String {
        if runners.isEmpty {
            logWarn(pluginId, "no package runner found for ccusage query")
            return #"{"status":"no_runner"}"#
        }
        for (kind, program) in runners {
            switch run(kind, program, opts, provider, pluginId, deadline) {
            case .success(let result):
                guard let data = result.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) else {
                    logWarn(pluginId, "ccusage normalized payload parse failed")
                    continue
                }
                let envelope: [String: Any] = ["status": "ok", "data": obj]
                if let out = try? JSONSerialization.data(withJSONObject: envelope),
                   let s = String(data: out, encoding: .utf8) { return s }
                continue
            case .failed:
                continue
            case .timedOut:
                logWarn(pluginId, "ccusage query timed out; skipping fallback runners")
                return #"{"status":"runner_failed"}"#
            }
        }
        logWarn(pluginId, "ccusage query failed with all available runners")
        return #"{"status":"runner_failed"}"#
    }

    private static func expandPath(_ path: String) -> String {
        if path.hasPrefix("~") {
            return (path as NSString).expandingTildeInPath
        }
        return path
    }

    private static func redact(_ message: String) -> String {
        PluginHostLog.redact(message)
    }

    private static func logInfo(_ pluginId: String, _ message: String) {
        PluginHostLog.write("info", pluginId: pluginId, message)
    }

    private static func logWarn(_ pluginId: String, _ message: String) {
        PluginHostLog.write("warn", pluginId: pluginId, message)
    }
}

private extension CcusageRunnerResult {
    func failingToLegacy(kind: CcusageRunnerKind, program: String, opts: CcusageQueryOpts, provider: CcusageProvider, pluginId: String, timeout: TimeInterval) -> CcusageRunnerResult {
        if case .failed = self {
            return PluginHostCcusageRun.runWithRunnerTimeoutStatic(kind: kind, program: program, opts: opts, provider: provider, pluginId: pluginId, flavor: .legacy, timeout: timeout)
        }
        return self
    }
}

// Small shim to call static from extension in same file; avoids repeating logic.
private enum PluginHostCcusageRun {
    static func runWithRunnerTimeoutStatic(kind: CcusageRunnerKind, program: String, opts: CcusageQueryOpts, provider: CcusageProvider, pluginId: String, flavor: CcusageCommandFlavor, timeout: TimeInterval) -> CcusageRunnerResult {
        // Reuse the public path through a helper: call via internal method by duplicating minimal call.
        // Simpler: expose via PluginHostCcusage.
        return PluginHostCcusage._runWithRunnerTimeoutForTest(kind: kind, program: program, opts: opts, provider: provider, pluginId: pluginId, flavor: flavor, timeout: timeout)
    }
}

extension PluginHostCcusage {
    static func _runWithRunnerTimeoutForTest(kind: CcusageRunnerKind, program: String, opts: CcusageQueryOpts, provider: CcusageProvider, pluginId: String, flavor: CcusageCommandFlavor, timeout: TimeInterval) -> CcusageRunnerResult {
        runWithRunnerTimeout(kind: kind, program: program, opts: opts, provider: provider, pluginId: pluginId, flavor: flavor, timeout: timeout)
    }
}
