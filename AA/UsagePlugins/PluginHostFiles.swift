// PluginHostFiles.swift
// Singularity AI usage (PLAN.md §30, run N2): files, environment, crypto,
// SQLite and log redaction for the plugin host, ported from OpenUsage
// 0.6.28 (MIT) plugin_engine/host_api.rs (inject_fs, inject_env,
// inject_crypto, inject_sqlite, inject_log). AES-GCM uses CryptoKit.

import Foundation
import CryptoKit

struct PluginHostError: Error, Equatable {
    let message: String
}

private enum HostProcess {
    static func run(program: String, arguments: [String]) -> (status: Int32, stdout: Data, stderr: Data)? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = arguments
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        do {
            try process.run()
        } catch {
            return nil
        }
        let stdout = out.fileHandleForReading.readDataToEndOfFile()
        let stderr = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, stdout, stderr)
    }
}

private enum HostText {
    static func ioError(_ code: Int32) -> String {
        "\(String(cString: strerror(code))) (os error \(code))"
    }

    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func lastNonEmptyTrimmedLine(_ text: String) -> String? {
        var result: String?
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let candidate = trimmed(String(line))
            if !candidate.isEmpty { result = candidate }
        }
        return result
    }

    static func replaceAll(
        _ pattern: String,
        in text: String,
        transform: ([String]) -> String
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        let result = NSMutableString(string: ns)
        for match in matches.reversed() {
            var captures: [String] = []
            for index in 0..<match.numberOfRanges {
                let range = match.range(at: index)
                captures.append(range.location == NSNotFound ? "" : ns.substring(with: range))
            }
            result.replaceCharacters(in: match.range, with: transform(captures))
        }
        return result as String
    }
}

enum PluginHostFS {
    static func expandPath(_ path: String) -> String {
        let home = NSHomeDirectory()
        if path == "~" { return home }
        if path.hasPrefix("~/") { return home + "/" + String(path.dropFirst(2)) }
        return path
    }

    static func exists(_ path: String) -> Bool {
        expandPath(path).withCString { access($0, F_OK) == 0 }
    }

    static func readText(_ path: String) throws -> String {
        let expanded = expandPath(path)
        let fd = expanded.withCString { open($0, O_RDONLY) }
        guard fd >= 0 else { throw PluginHostError(message: HostText.ioError(errno)) }
        defer { close(fd) }
        var bytes: [UInt8] = []
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let count = buffer.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
            if count < 0 { throw PluginHostError(message: HostText.ioError(errno)) }
            if count == 0 { break }
            bytes.append(contentsOf: buffer[0..<count])
        }
        guard let text = String(bytes: bytes, encoding: .utf8) else {
            throw PluginHostError(message: "stream did not contain valid UTF-8")
        }
        return text
    }

    static func writeText(_ path: String, _ content: String) throws {
        let expanded = expandPath(path)
        let fd = expanded.withCString {
            open($0, O_WRONLY | O_CREAT | O_TRUNC, mode_t(0o666))
        }
        guard fd >= 0 else { throw PluginHostError(message: HostText.ioError(errno)) }
        defer { close(fd) }
        let bytes = Array(content.utf8)
        var written = 0
        while written < bytes.count {
            let count = bytes.withUnsafeBytes { raw in
                write(fd, raw.baseAddress!.advanced(by: written), bytes.count - written)
            }
            if count < 0 { throw PluginHostError(message: HostText.ioError(errno)) }
            if count == 0 { break }
            written += count
        }
    }

    static func listDir(_ path: String) throws -> [String] {
        do {
            return try FileManager.default.contentsOfDirectory(atPath: expandPath(path))
                .filter { !$0.isEmpty }
                .sorted()
        } catch {
            throw PluginHostError(message: HostText.ioError(Int32((error as NSError).code)))
        }
    }
}

private enum HostBase64 {
    private static let table: [Int] = {
        var result = [Int](repeating: -1, count: 256)
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".utf8)
        for (index, byte) in alphabet.enumerated() { result[Int(byte)] = index }
        return result
    }()

    static func encode(_ bytes: [UInt8]) -> String {
        Data(bytes).base64EncodedString()
    }

    static func decode(_ text: String) throws -> [UInt8] {
        let bytes = Array(text.utf8)
        var output: [UInt8] = []
        var offset = 0
        while offset < bytes.count {
            let remaining = bytes.count - offset
            if remaining == 1 {
                throw PluginHostError(message: "Invalid input length: \(bytes.count)")
            }
            if remaining < 4 && bytes[bytes.count - 1] != 0x3d {
                throw PluginHostError(message: "Invalid padding")
            }
            var values = [Int](repeating: 0, count: 4)
            var padding = 0
            for index in 0..<4 {
                let position = offset + index
                let byte = position < bytes.count ? bytes[position] : 0x3d
                if byte == 0x3d {
                    if index < 2 {
                        throw PluginHostError(message: "Invalid symbol 61, offset \(position).")
                    }
                    padding += 1
                } else {
                    if padding > 0 {
                        throw PluginHostError(message: "Invalid symbol \(byte), offset \(position).")
                    }
                    let value = table[Int(byte)]
                    if value < 0 {
                        throw PluginHostError(message: "Invalid symbol \(byte), offset \(position).")
                    }
                    values[index] = value
                }
            }
            if padding == 1 && values[3] & 0x01 != 0 {
                throw PluginHostError(message: "Invalid last symbol \(bytes[offset + 2]), offset \(offset + 2).")
            }
            if padding == 2 && values[2] & 0x03 != 0 {
                throw PluginHostError(message: "Invalid last symbol \(bytes[offset + 1]), offset \(offset + 1).")
            }
            output.append(UInt8((values[0] << 2) | (values[1] >> 4)))
            if padding < 2 { output.append(UInt8(((values[1] & 0x0f) << 4) | (values[2] >> 2))) }
            if padding < 1 { output.append(UInt8(((values[2] & 0x03) << 6) | values[3])) }
            offset += 4
            if padding > 0 {
                if offset != bytes.count {
                    throw PluginHostError(message: "Invalid symbol \(bytes[offset]), offset \(offset).")
                }
                return output
            }
        }
        return output
    }
}

/// AES-256-GCM with OpenUsage's 16-byte IV and 16-byte tag, via CryptoKit.
private enum AESGCM {
    static func seal(_ plaintext: [UInt8], key: [UInt8], iv: [UInt8]) -> (ciphertext: [UInt8], tag: [UInt8]) {
        guard let nonce = try? AES.GCM.Nonce(data: Data(iv)),
              let box = try? AES.GCM.seal(Data(plaintext), using: SymmetricKey(data: Data(key)), nonce: nonce)
        else { return ([], []) }
        return (Array(box.ciphertext), Array(box.tag))
    }

    static func open(_ ciphertext: [UInt8], key: [UInt8], iv: [UInt8], tag: [UInt8]) throws -> [UInt8] {
        do {
            let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: Data(iv)), ciphertext: Data(ciphertext), tag: Data(tag))
            return Array(try AES.GCM.open(box, using: SymmetricKey(data: Data(key))))
        } catch {
            throw PluginHostError(message: "decrypt finalize failed")
        }
    }
}

enum PluginHostCrypto {
    private static func decodeKey(_ keyBase64: String) throws -> [UInt8] {
        do {
            return try HostBase64.decode(keyBase64)
        } catch let error as PluginHostError {
            throw PluginHostError(message: "invalid base64 key: \(error.message)")
        }
    }

    private static func validate(_ key: [UInt8]) throws {
        if key.count != 32 {
            throw PluginHostError(message: "invalid AES-256 key length: expected 32 bytes, got \(key.count)")
        }
    }

    static func decryptAes256Gcm(_ envelope: String, _ keyBase64: String) throws -> String {
        let parts = HostText.trimmed(envelope)
            .split(separator: ":", omittingEmptySubsequences: false)
            .map(String.init)
        guard parts.count == 3 else {
            throw PluginHostError(message: "invalid AES-GCM envelope")
        }
        let key = try decodeKey(HostText.trimmed(keyBase64))
        try validate(key)
        let iv: [UInt8]
        do {
            iv = try HostBase64.decode(parts[0])
        } catch let error as PluginHostError {
            throw PluginHostError(message: "invalid base64 iv: \(error.message)")
        }
        if iv.count != 16 {
            throw PluginHostError(message: "invalid AES-GCM iv length: expected 16 bytes, got \(iv.count)")
        }
        let tag: [UInt8]
        do {
            tag = try HostBase64.decode(parts[1])
        } catch let error as PluginHostError {
            throw PluginHostError(message: "invalid base64 auth tag: \(error.message)")
        }
        if tag.count != 16 {
            throw PluginHostError(message: "invalid AES-GCM auth tag length: expected 16 bytes, got \(tag.count)")
        }
        let ciphertext: [UInt8]
        do {
            ciphertext = try HostBase64.decode(parts[2])
        } catch let error as PluginHostError {
            throw PluginHostError(message: "invalid base64 ciphertext: \(error.message)")
        }
        let plaintext = try AESGCM.open(ciphertext, key: key, iv: iv, tag: tag)
        guard let text = String(bytes: plaintext, encoding: .utf8) else {
            throw PluginHostError(message: "decrypted payload is not UTF-8")
        }
        return text
    }

    static func encryptAes256Gcm(_ plaintext: String, _ keyBase64: String) throws -> String {
        let key = try decodeKey(HostText.trimmed(keyBase64))
        try validate(key)
        let iv = Array(SymmetricKey(size: .bits128).withUnsafeBytes { $0 })
        let sealed = AESGCM.seal(Array(plaintext.utf8), key: key, iv: iv)
        return "\(HostBase64.encode(iv)):\(HostBase64.encode(sealed.tag)):\(HostBase64.encode(sealed.ciphertext))"
    }

    static func sha256Hex(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

private enum HostShellEnv {
    private static let markerStart = "__OPENUSAGE_ENV_START__"
    private static let markerEnd = "__OPENUSAGE_ENV_END__"
    private static let cacheLock = NSLock()
    private static var cache: [String: String?] = [:]

    private static let ansiPattern = "\u{1b}\\[[0-?]*[ -/]*[@-~]"

    static func sanitize(_ text: String) -> String? {
        var cleaned = HostText.replaceAll(ansiPattern, in: text) { _ in "" }
        cleaned = String(String.UnicodeScalarView(cleaned.unicodeScalars.filter { scalar in
            scalar.value == 10 || scalar.value == 13 || scalar.value == 9
                || !CharacterSet.controlCharacters.contains(scalar)
        }))
        return HostText.lastNonEmptyTrimmedLine(cleaned)
    }

    private static func extractMarkedValue(_ text: String) -> String? {
        guard let start = text.range(of: markerStart) else { return nil }
        let afterStart = text[text.index(start.upperBound, offsetBy: 0)...]
        guard let end = afterStart.range(of: markerEnd) else { return nil }
        return sanitize(String(afterStart[..<end.lowerBound]))
    }

    private static func parseShellOutput(_ text: String) -> String? {
        if let marked = extractMarkedValue(text) { return marked }
        if text.contains(markerStart) && text.contains(markerEnd) { return nil }
        return sanitize(text)
    }

    private static func shellFromEnvironment() -> String? {
        guard let shell = getenv("SHELL") else { return nil }
        let value = HostText.trimmed(String(cString: shell))
        if value.isEmpty { return nil }
        let name = (value as NSString).lastPathComponent
        return ["zsh", "bash", "fish"].contains(name) ? value : nil
    }

    private static func readFromInteractiveShells(_ name: String) -> String? {
        var programs: [String] = []
        if let shell = shellFromEnvironment() { programs.append(shell) }
        for program in ["/bin/zsh", "/bin/bash", "/opt/homebrew/bin/fish", "/usr/local/bin/fish", "/opt/local/bin/fish"] {
            if !programs.contains(program) { programs.append(program) }
        }
        let script = "printf '\(markerStart)\n'; printenv \(name); printf '\(markerEnd)\n'"
        for program in programs {
            guard let result = HostProcess.run(program: program, arguments: ["-ilc", script]),
                  result.status == 0 else { continue }
            let output = String(decoding: result.stdout, as: UTF8.self)
            if let value = parseShellOutput(output) { return value }
        }
        return nil
    }

    static func resolve(_ name: String) -> String? {
        if let value = getenv(name), let sanitized = sanitize(String(cString: value)) {
            return sanitized
        }
        cacheLock.lock()
        let cached = cache[name]
        cacheLock.unlock()
        if let cached { return cached }
        let resolved = readFromInteractiveShells(name)
        cacheLock.lock()
        cache[name] = resolved
        cacheLock.unlock()
        return resolved
    }
}

enum PluginHostEnv {
    static let whitelist: [String] = [
        "CODEX_HOME",
        "CLAUDE_CONFIG_DIR",
        "CLAUDE_CODE_OAUTH_TOKEN",
        "USER_TYPE",
        "USE_STAGING_OAUTH",
        "USE_LOCAL_OAUTH",
        "CLAUDE_CODE_CUSTOM_OAUTH_URL",
        "CLAUDE_CODE_OAUTH_CLIENT_ID",
        "CLAUDE_LOCAL_OAUTH_API_BASE",
        "ZAI_API_KEY",
        "GLM_API_KEY",
        "MINIMAX_API_KEY",
        "MINIMAX_API_TOKEN",
        "MINIMAX_CN_API_KEY",
        "SYNTHETIC_API_KEY",
        "PI_CODING_AGENT_DIR",
    ]

    static func get(_ name: String) -> String? {
        guard whitelist.contains(name) else { return nil }
        return HostShellEnv.resolve(name)
    }
}

enum PluginHostSQLite {
    private static func rejectsDotCommands(_ sql: String) -> Bool {
        sql.split(separator: "\n", omittingEmptySubsequences: false).contains { line in
            HostText.trimmed(String(line)).hasPrefix(".")
        }
    }

    private static func run(_ arguments: [String]) throws -> (status: Int32, stdout: Data, stderr: Data) {
        guard let result = HostProcess.run(program: "/usr/bin/sqlite3", arguments: arguments) else {
            throw PluginHostError(message: "sqlite3 exec failed: executable is unavailable")
        }
        return result
    }

    static func query(_ dbPath: String, _ sql: String) throws -> String {
        if rejectsDotCommands(sql) {
            throw PluginHostError(message: "sqlite3 dot-commands are not allowed")
        }
        let expanded = PluginHostFS.expandPath(dbPath)
        let primary = try run(["-readonly", "-json", expanded, sql])
        if primary.status == 0 {
            return String(decoding: primary.stdout, as: UTF8.self)
        }
        let encoded = expanded
            .replacingOccurrences(of: "%", with: "%25")
            .replacingOccurrences(of: " ", with: "%20")
            .replacingOccurrences(of: "#", with: "%23")
            .replacingOccurrences(of: "?", with: "%3F")
        let fallback = try run(["-readonly", "-json", "file:\(encoded)?immutable=1", sql])
        if fallback.status != 0 {
            let primaryError = HostText.trimmed(String(decoding: primary.stderr, as: UTF8.self))
            let fallbackError = HostText.trimmed(String(decoding: fallback.stderr, as: UTF8.self))
            throw PluginHostError(message: "sqlite3 error: \(primaryError) (fallback: \(fallbackError))")
        }
        return String(decoding: fallback.stdout, as: UTF8.self)
    }

    static func exec(_ dbPath: String, _ sql: String) throws {
        if rejectsDotCommands(sql) {
            throw PluginHostError(message: "sqlite3 dot-commands are not allowed")
        }
        let output = try run([PluginHostFS.expandPath(dbPath), sql])
        if output.status != 0 {
            let error = HostText.trimmed(String(decoding: output.stderr, as: UTF8.self))
            throw PluginHostError(message: "sqlite3 error: \(error)")
        }
    }
}

enum PluginHostLog {
    static func redactValue(_ value: String) -> String {
        let characters = Array(value)
        if characters.count <= 12 { return "[REDACTED]" }
        return "\(String(characters.prefix(4)))...\(String(characters.suffix(4)))"
    }

    static func redactURL(_ url: String) -> String {
        let sensitive = [
            "key", "api_key", "apikey", "token", "access_token", "secret", "password",
            "auth", "authorization", "bearer", "credential", "user", "user_id", "userid",
            "account_id", "accountid", "profilearn", "profile_arn", "email", "login",
        ]
        guard let mark = url.firstIndex(of: "?") else { return url }
        let base = String(url[..<url.index(after: mark)])
        let query = String(url[url.index(after: mark)...])
        let params = query.split(separator: "&", omittingEmptySubsequences: false).map { param -> String in
            guard let equals = param.firstIndex(of: "=") else { return String(param) }
            let name = String(param[..<equals])
            let value = String(param[param.index(after: equals)...])
            let lowered = name.lowercased()
            if sensitive.contains(where: { lowered.contains($0) }) && !value.isEmpty {
                return "\(name)=\(redactValue(value))"
            }
            return String(param)
        }
        return base + params.joined(separator: "&")
    }

    static func redactBody(_ body: String) -> String {
        var result = HostText.replaceAll(
            "eyJ[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+", in: body
        ) { captures in redactValue(captures[0]) }
        result = HostText.replaceAll(
            "[\"']?(sk-|pk-|api_|key_|secret_)[A-Za-z0-9_-]{12,}[\"']?", in: result
        ) { captures in
            redactValue(captures[0].trimmingCharacters(in: CharacterSet(charactersIn: "\"'")))
        }
        result = HostText.replaceAll(
            "devin-session-token\\$[^\\s\"',}\\]]+", in: result
        ) { captures in redactValue(captures[0]) }
        let sensitiveKeys = [
            "name", "password", "token", "access_token", "refresh_token", "secret", "api_key",
            "apiKey", "authorization", "bearer", "credential", "session_token", "sessionToken",
            "auth_token", "authToken", "id_token", "idToken", "accessToken", "refreshToken",
            "user_id", "userId", "account_id", "accountId", "team_id", "teamId", "org_id",
            "orgId", "account_display_name", "accountDisplayName", "payment_id", "paymentId",
            "profile_arn", "profileArn", "email", "login", "analytics_tracking_id",
        ]
        for key in sensitiveKeys {
            result = HostText.replaceAll("\"\(key)\":\\s*\"([^\"]+)\"", in: result) { captures in
                "\"\(key)\": \"\(redactValue(captures[1]))\""
            }
        }
        return HostText.replaceAll(
            "/(?:Users|home|opt|private|var|tmp|Applications)/[^\\s\"')]+", in: result
        ) { _ in "[PATH]" }
    }

    static func redact(_ message: String) -> String {
        var result = HostText.replaceAll(
            "eyJ[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+", in: message
        ) { captures in redactValue(captures[0]) }
        result = HostText.replaceAll(
            "(sk-|pk-|api_|key_|secret_)[A-Za-z0-9_-]{12,}", in: result
        ) { captures in redactValue(captures[0]) }
        result = HostText.replaceAll(
            "devin-session-token\\$[^\\s\"',}\\]]+", in: result
        ) { captures in redactValue(captures[0]) }
        result = HostText.replaceAll("(account=)([^,\\s]+)", in: result) { captures in
            "\(captures[1])\(redactValue(captures[2]))"
        }
        return HostText.replaceAll(
            "/(?:Users|home|opt|private|var|tmp|Applications)/[^\\s\"')]+", in: result
        ) { _ in "[PATH]" }
    }

    static func write(_ level: String, pluginId: String, _ message: String) {
        let line = "[plugin:\(pluginId)] \(redact(message))"
        switch level {
        case "warn": AppLogger.warning(line)
        case "error": AppLogger.error(line)
        default: AppLogger.info(line)
        }
    }
}
