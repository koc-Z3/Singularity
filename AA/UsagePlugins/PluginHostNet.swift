// PluginHostNet.swift
// Singularity AI usage (PLAN.md §30, run N3): the network and Keychain parts of
// the plugin host, ported from OpenUsage 0.6.28 (MIT) plugin_engine/host_api.rs
// (inject_http, inject_keychain). Differences on purpose: Keychain secrets go to
// `security -i` on stdin, never on the command line (any process can read
// arguments); ls/ccusage are the "nothing found" answers only.

import Foundation

struct PluginHostNetError: Error, Equatable {
    let message: String
}

enum PluginHostHTTP {
    private struct RequestParams: Decodable {
        let url: String
        let method: String?
        let headers: [String: String]?
        let bodyText: String?
        let timeoutMs: UInt64?
        let dangerouslyIgnoreTls: Bool?

        enum CodingKeys: String, CodingKey {
            case url
            case method
            case headers
            case bodyText
            case timeoutMs
            case dangerouslyIgnoreTls
        }
    }

    private struct ResponseParams: Encodable {
        let status: Int
        let headers: [String: String]
        let bodyText: String
    }

    private final class SessionDelegate: NSObject, URLSessionTaskDelegate, URLSessionDataDelegate {
        let allowInvalidTLS: Bool
        init(allowInvalidTLS: Bool) { self.allowInvalidTLS = allowInvalidTLS }

        func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
            if allowInvalidTLS,
               challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
               let trust = challenge.protectionSpace.serverTrust {
                completionHandler(.useCredential, URLCredential(trust: trust))
                return
            }
            completionHandler(.performDefaultHandling, nil)
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    static func requestRaw(_ json: String, pluginId: String, deadline: Date?) throws -> String {
        let req: RequestParams
        do {
            guard let data = json.data(using: .utf8) else { throw NSError(domain: "PluginHostHTTP", code: 0) }
            req = try JSONDecoder().decode(RequestParams.self, from: data)
        } catch {
            throw PluginHostNetError(message: "invalid request: \(error)")
        }

        let now = Date()
        if let d = deadline, d <= now {
            throw PluginHostNetError(message: "probe timed out")
        }

        let requestedMs = req.timeoutMs ?? 10000
        var timeoutSeconds = Double(requestedMs) / 1000.0
        if let d = deadline {
            let remaining = d.timeIntervalSince(now)
            if remaining <= 0 {
                throw PluginHostNetError(message: "probe timed out")
            }
            timeoutSeconds = min(timeoutSeconds, remaining)
        }
        if timeoutSeconds <= 0 {
            throw PluginHostNetError(message: "probe timed out")
        }

        // Validate headers.
        if let headers = req.headers {
            for (key, value) in headers {
                if !isValidHeaderName(key) {
                    throw PluginHostNetError(message: "invalid header name '\(key)': invalid header name")
                }
                if !isValidHeaderValue(value) {
                    throw PluginHostNetError(message: "invalid header value for '\(key)': invalid header value")
                }
            }
        }

        guard let url = URL(string: req.url) else {
            throw PluginHostNetError(message: "invalid URL '\(req.url)'")
        }

        let method = req.method ?? "GET"

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeoutSeconds
        if let headers = req.headers {
            for (key, value) in headers {
                request.setValue(value, forHTTPHeaderField: key)
            }
        }
        if let body = req.bodyText {
            request.httpBody = body.data(using: .utf8)
        }

        let delegate = SessionDelegate(allowInvalidTLS: req.dangerouslyIgnoreTls ?? false)
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        let semaphore = DispatchSemaphore(value: 0)
        var resultData: Data?
        var resultResponse: URLResponse?
        var resultError: Error?
        let task = session.dataTask(with: request) { data, response, error in
            resultData = data
            resultResponse = response
            resultError = error
            semaphore.signal()
        }
        task.resume()

        let wait = semaphore.wait(timeout: .now() + timeoutSeconds + 10)
        if wait == .timedOut {
            task.cancel()
            throw PluginHostNetError(message: "probe timed out")
        }

        if let error = resultError {
            throw PluginHostNetError(message: error.localizedDescription)
        }

        guard let httpResponse = resultResponse as? HTTPURLResponse else {
            throw PluginHostNetError(message: "no HTTP response")
        }

        let data = resultData ?? Data()
        guard let bodyString = String(data: data, encoding: .utf8) else {
            throw PluginHostNetError(message: "invalid response body encoding")
        }

        var headers: [String: String] = [:]
        for (key, value) in httpResponse.allHeaderFields {
            let keyString = key is String ? (key as! String) : String(describing: key)
            let valueString: String
            if let s = value as? String {
                valueString = s
            } else {
                valueString = String(describing: value)
            }
            headers[keyString.lowercased()] = valueString   // as reqwest/http: lowercase names
        }

        let response = ResponseParams(status: httpResponse.statusCode, headers: headers, bodyText: bodyString)
        let encoder = JSONEncoder()
        do {
            let encoded = try encoder.encode(response)
            return String(data: encoded, encoding: .utf8) ?? "{}"
        } catch {
            throw PluginHostNetError(message: error.localizedDescription)
        }
    }

    private static func isValidHeaderName(_ name: String) -> Bool {
        guard !name.isEmpty else { return false }
        let allowed = CharacterSet(charactersIn: "!#$%&'*+-.^_`|~")
            .union(.alphanumerics)
        return name.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func isValidHeaderValue(_ value: String) -> Bool {
        // Reject control characters except horizontal tab.
        for scalar in value.unicodeScalars {
            if scalar.value < 0x20 && scalar.value != 0x09 {
                return false
            }
            if scalar.value == 0x7F {
                return false
            }
        }
        return true
    }
}

enum PluginHostKeychain {
    // MARK: - account helpers

    static func currentMacOSKeychainAccount() -> String {
        if let user = ProcessInfo.processInfo.environment["USER"] {
            let trimmed = user.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/id")
        process.arguments = ["-un"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus == 0 {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let s = String(data: data, encoding: .utf8) {
                    let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { return trimmed }
                }
            }
        } catch {
        }
        return "openusage-user"
    }

    // MARK: - read

    static func readGenericPassword(_ service: String) throws -> String {
        try readGenericPassword(service: service, account: nil)
    }

    static func readGenericPassword(service: String, account: String? = nil) throws -> String {
        let acct = normalizedAccount(account)
        let args: [String]
        if let acct = acct {
            args = ["find-generic-password", "-a", acct, "-s", service, "-w"]
        } else {
            args = ["find-generic-password", "-s", service, "-w"]
        }
        let result = runSecurity(args)
        guard result.status == 0 else {
            let firstLine = firstLine(result.stderr)
            throw PluginHostNetError(message: "keychain item not found: \(firstLine)")
        }
        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func readGenericPassword(_ service: String, _ account: String?) throws -> String {
        try readGenericPassword(service: service, account: account)
    }

    static func readGenericPasswordForCurrentUser(_ service: String) throws -> String {
        try readGenericPasswordForCurrentUser(service: service)
    }

    static func readGenericPasswordForCurrentUser(service: String) throws -> String {
        let account = currentMacOSKeychainAccount()
        let args = ["find-generic-password", "-a", account, "-s", service, "-w"]
        let result = runSecurity(args)
        guard result.status == 0 else {
            let firstLine = firstLine(result.stderr)
            throw PluginHostNetError(message: "keychain item not found: \(firstLine)")
        }
        return result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - write

    static func writeGenericPassword(_ service: String, _ value: String) throws {
        try writeGenericPassword(service: service, value: value)
    }

    static func writeGenericPassword(service: String, value: String) throws {
        // Look up existing account, if any.
        let findResult = runSecurity(["find-generic-password", "-s", service])
        var accountArg: String? = nil
        if findResult.status == 0 {
            for line in findResult.stdout.split(separator: "\n") {
                if let start = line.range(of: "\"acct\"<blob>=\"") {
                    let rest = line[start.upperBound...]
                    if let end = rest.firstIndex(of: "\"") {
                        accountArg = String(rest[..<end])
                        break
                    }
                }
            }
        }

        let result = try addGenericPassword(service: service, account: accountArg ?? "", value: value)
        guard result.status == 0 else {
            let firstLine = firstLine(result.stderr)
            throw PluginHostNetError(message: "keychain write failed: \(firstLine)")
        }
    }

    static func writeGenericPasswordForCurrentUser(_ service: String, _ value: String) throws {
        try writeGenericPasswordForCurrentUser(service: service, value: value)
    }

    static func writeGenericPasswordForCurrentUser(service: String, value: String) throws {
        let account = currentMacOSKeychainAccount()
        let result = try addGenericPassword(service: service, account: account, value: value)
        guard result.status == 0 else {
            let firstLine = firstLine(result.stderr)
            throw PluginHostNetError(message: "keychain write failed: \(firstLine)")
        }
    }

    // MARK: - delete

    static func deleteGenericPassword(_ service: String) throws {
        try deleteGenericPassword(service: service, account: nil)
    }

    static func deleteGenericPassword(service: String, account: String? = nil) throws {
        let acct = normalizedAccount(account)
        let args: [String]
        if let acct = acct {
            args = ["delete-generic-password", "-a", acct, "-s", service]
        } else {
            args = ["delete-generic-password", "-s", service]
        }
        let result = runSecurity(args)
        guard result.status == 0 else {
            let firstLine = firstLine(result.stderr)
            throw PluginHostNetError(message: "keychain delete failed: \(firstLine)")
        }
    }

    static func deleteGenericPassword(_ service: String, _ account: String?) throws {
        try deleteGenericPassword(service: service, account: account)
    }

    static func deleteGenericPasswordForCurrentUser(_ service: String) throws {
        try deleteGenericPasswordForCurrentUser(service: service)
    }

    static func deleteGenericPasswordForCurrentUser(service: String) throws {
        let account = currentMacOSKeychainAccount()
        let args = ["delete-generic-password", "-a", account, "-s", service]
        let result = runSecurity(args)
        guard result.status == 0 else {
            let firstLine = firstLine(result.stderr)
            throw PluginHostNetError(message: "keychain delete failed: \(firstLine)")
        }
    }

    // MARK: - helpers

    /// `add-generic-password -U` through `security -i`, the secret on stdin.
    private static func addGenericPassword(service: String, account: String, value: String) throws -> SecurityResult {
        guard let line = interactiveAddCommand(service: service, account: account, value: value) else {
            throw PluginHostNetError(message: "keychain write failed: value contains a line break")
        }
        return runSecurity(["-i"], input: line)
    }

    /// One command line for `security -i`, every value double-quoted.
    /// Nil when a value has a line break (it would end the command).
    static func interactiveAddCommand(service: String, account: String, value: String) -> String? {
        let fields = [service, account, value]
        guard !fields.contains(where: { $0.contains("\n") || $0.contains("\r") }) else { return nil }
        func quoted(_ s: String) -> String {
            "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        return "add-generic-password -U -a \(quoted(account)) -s \(quoted(service)) -w \(quoted(value))\n"
    }

    private static func normalizedAccount(_ account: String?) -> String? {
        guard let value = account else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        return trimmed
    }

    private struct SecurityResult {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    private static func runSecurity(_ args: [String], input: String? = nil) -> SecurityResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = args
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        if input != nil { process.standardInput = Pipe() }
        do {
            try process.run()
            if let input, let stdin = process.standardInput as? Pipe {
                stdin.fileHandleForWriting.write(Data(input.utf8))
                try? stdin.fileHandleForWriting.close()
            }
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return SecurityResult(
                status: process.terminationStatus,
                stdout: String(data: outData, encoding: .utf8) ?? "",
                stderr: String(data: errData, encoding: .utf8) ?? ""
            )
        } catch {
            return SecurityResult(status: -1, stdout: "", stderr: error.localizedDescription)
        }
    }

    private static func firstLine(_ text: String) -> String {
        text.split(separator: "\n").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
    }
}

enum PluginHostStubs {
    static func lsDiscoverRaw(_ json: String) -> String {
        "null"
    }

    static func ccusageQueryRaw(_ json: String) -> String {
        "{\"status\":\"no_runner\"}"
    }
}
