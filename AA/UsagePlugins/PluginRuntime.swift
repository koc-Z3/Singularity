// PluginRuntime.swift
// Singularity AI usage (PLAN.md §30, run N4): runs an OpenUsage 0.6.28 (MIT)
// plugin's probe(ctx) in JavaScriptCore, the way plugin_engine/runtime.rs
// runs it in QuickJS, with the host API bound to PluginHostFiles/Net.
// Like upstream, the Keychain has read/write only (no delete), and a host
// error reaches the plugin as an Error whose message is the Rust text.

import Foundation
import JavaScriptCore

enum PluginRuntime {
    static let probeTimeout: TimeInterval = 30

    static func runProbe(
        _ plugin: LoadedPlugin,
        appDataDir: URL,
        appVersion: String,
        hostJSDirectory: URL,
        timeout: TimeInterval = probeTimeout,
        costLines: Bool = true
    ) -> PluginOutput {
        let timeoutMessage = probeTimeoutMessage(timeout)
        let deadline = Date().addingTimeInterval(timeout)
        let box = ProbeBox()

        let thread = Thread {
            let output = runProbeOnThread(plugin, appDataDir: appDataDir, appVersion: appVersion, hostJSDirectory: hostJSDirectory, deadline: deadline, timeoutMessage: timeoutMessage, costLines: costLines)
            box.lock.lock()
            box.output = output
            box.lock.unlock()
            box.semaphore.signal()
        }
        thread.qualityOfService = .userInitiated
        thread.start()

        let wait = box.semaphore.wait(timeout: .now() + timeout + 1.0)
        box.lock.lock()
        let output = box.output
        box.lock.unlock()
        if wait == .timedOut || output == nil {
            // Thread abandoned per spec.
            return PluginModel.errorOutput(plugin, message: timeoutMessage)
        }
        return output!
    }

    private final class ProbeBox {
        let semaphore = DispatchSemaphore(value: 0)
        let lock = NSLock()
        var output: PluginOutput?
    }

    private static func runProbeOnThread(
        _ plugin: LoadedPlugin,
        appDataDir: URL,
        appVersion: String,
        hostJSDirectory: URL,
        deadline: Date,
        timeoutMessage: String,
        costLines: Bool
    ) -> PluginOutput {
        guard let context = JSContext() else {
            return PluginModel.errorOutput(plugin, message: "runtime error")
        }

        // Capture JS exceptions as strings when possible.
        var lastException: String?
        context.exceptionHandler = { _, exc in
            if let exc {
                let s = jsValueToString(exc)
                if !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    lastException = s
                }
            }
        }

        do {
            try injectHostAPI(context: context, plugin: plugin, appDataDir: appDataDir, appVersion: appVersion, deadline: deadline, costLines: costLines)
        } catch {
            if Date() >= deadline { return PluginModel.errorOutput(plugin, message: timeoutMessage) }
            return PluginModel.errorOutput(plugin, message: "host api injection failed")
        }

        // Patch wrappers / utils from vendor host-js files in required order.
        let hostFiles = ["http-request.js", "ls-wrapper.js", "ccusage-wrapper.js", "utils.js"]
        for file in hostFiles {
            if Date() >= deadline { return PluginModel.errorOutput(plugin, message: timeoutMessage) }
            let url = hostJSDirectory.appendingPathComponent(file)
            guard let script = try? String(contentsOf: url, encoding: .utf8) else {
                let msg: String
                switch file {
                case "http-request.js": msg = "http wrapper patch failed"
                case "ls-wrapper.js": msg = "ls wrapper patch failed"
                case "ccusage-wrapper.js": msg = "ccusage wrapper patch failed"
                case "utils.js": msg = "utils injection failed"
                default: msg = "host api injection failed"
                }
                return PluginModel.errorOutput(plugin, message: msg)
            }
            context.exception = nil
            context.evaluateScript(script, withSourceURL: url)
            if context.exception != nil {
                if Date() >= deadline { return PluginModel.errorOutput(plugin, message: timeoutMessage) }
                let msg: String
                switch file {
                case "http-request.js": msg = "http wrapper patch failed"
                case "ls-wrapper.js": msg = "ls wrapper patch failed"
                case "ccusage-wrapper.js": msg = "ccusage wrapper patch failed"
                case "utils.js": msg = "utils injection failed"
                default: msg = "host api injection failed"
                }
                return PluginModel.errorOutput(plugin, message: msg)
            }
        }

        if Date() >= deadline { return PluginModel.errorOutput(plugin, message: timeoutMessage) }

        context.exception = nil
        lastException = nil
        context.evaluateScript(plugin.entryScript)
        if let exc = context.exception {
            if Date() >= deadline { return PluginModel.errorOutput(plugin, message: timeoutMessage) }
            _ = exc
            return PluginModel.errorOutput(plugin, message: "script eval failed")
        }

        guard let pluginObj = context.objectForKeyedSubscript("__openusage_plugin"), !pluginObj.isUndefined, !pluginObj.isNull else {
            return PluginModel.errorOutput(plugin, message: "missing __openusage_plugin")
        }
        let probeFn = pluginObj.forProperty("probe")
        guard let probeFn, probeFn.isObject, !probeFn.isUndefined, !probeFn.isNull else {
            // In JS, functions are objects; isObject is true. Also check callable via invoke.
            return PluginModel.errorOutput(plugin, message: "missing probe()")
        }

        let ctxObj = context.objectForKeyedSubscript("__openusage_ctx") ?? JSValue(undefinedIn: context)

        context.exception = nil
        lastException = nil
        let resultValue = probeFn.call(withArguments: [ctxObj as Any])
        if let exc = context.exception {
            if Date() >= deadline { return PluginModel.errorOutput(plugin, message: timeoutMessage) }
            let msg = extractErrorString(exc, fallback: lastException)
            return PluginModel.errorOutput(plugin, message: msg)
        }
        guard let resultValue else {
            if Date() >= deadline { return PluginModel.errorOutput(plugin, message: timeoutMessage) }
            let msg = extractErrorString(nil, fallback: lastException)
            if msg != "The plugin failed, try again or contact plugin author." {
                return PluginModel.errorOutput(plugin, message: msg)
            }
            return PluginModel.errorOutput(plugin, message: "probe() returned non-object")
        }
        if resultValue.isUndefined, let lastException, !lastException.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if Date() >= deadline { return PluginModel.errorOutput(plugin, message: timeoutMessage) }
            return PluginModel.errorOutput(plugin, message: extractErrorString(nil, fallback: lastException))
        }
        if Date() >= deadline { return PluginModel.errorOutput(plugin, message: timeoutMessage) }

        let resolved: JSValue
        if isPromise(resultValue, context: context) {
            switch awaitPromise(resultValue, context: context, deadline: deadline, timeoutMessage: timeoutMessage) {
            case .fulfilled(let v):
                resolved = v
            case .rejected(let msg):
                if Date() >= deadline { return PluginModel.errorOutput(plugin, message: timeoutMessage) }
                return PluginModel.errorOutput(plugin, message: msg)
            case .timedOut:
                return PluginModel.errorOutput(plugin, message: timeoutMessage)
            }
        } else {
            resolved = resultValue
        }

        if Date() >= deadline { return PluginModel.errorOutput(plugin, message: timeoutMessage) }

        if !resolved.isObject || resolved.isNull || resolved.isUndefined {
            return PluginModel.errorOutput(plugin, message: "probe() returned non-object")
        }
        let obj = resolved.toObject() as Any
        return PluginModel.parseResult(obj, plugin: plugin)
    }

    private enum PromiseOutcome {
        case fulfilled(JSValue)
        case rejected(String)
        case timedOut
    }

    private static func isPromise(_ value: JSValue, context: JSContext) -> Bool {
        guard value.isObject else { return false }
        // A promise has a then function.
        let then = value.forProperty("then")
        return then?.isObject == true && then?.isUndefined == false
    }

    private static func awaitPromise(_ promise: JSValue, context: JSContext, deadline: Date, timeoutMessage: String) -> PromiseOutcome {
        var settled = false
        var fulfilled: JSValue?
        var rejected: String?

        let onFulfilled: @convention(block) (JSValue) -> Void = { val in
            if !settled { settled = true; fulfilled = val }
        }
        let onRejected: @convention(block) (JSValue) -> Void = { val in
            if !settled { settled = true; rejected = extractErrorString(val, fallback: nil) }
        }
        let f = JSValue(object: onFulfilled, in: context)
        let r = JSValue(object: onRejected, in: context)
        promise.invokeMethod("then", withArguments: [f as Any, r as Any])

        // Pump run loop so callbacks can fire. JSContext callbacks run on this thread.
        while !settled {
            if Date() >= deadline { return .timedOut }
            RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        }
        if let fulfilled { return .fulfilled(fulfilled) }
        return .rejected(rejected ?? "The plugin failed, try again or contact plugin author.")
    }

    private static func extractErrorString(_ value: JSValue?, fallback: String?) -> String {
        if let value {
            if value.isString, let s = value.toString() {
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
            if value.isObject {
                let msg = value.forProperty("message")?.toString() ?? ""
                let trimmed = msg.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
            let s = jsValueToString(value).trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty && s != "undefined" && s != "null" { return s }
        }
        if let fallback {
            let t = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { return t }
        }
        return "The plugin failed, try again or contact plugin author."
    }

    private static func jsValueToString(_ value: JSValue) -> String {
        value.toString() ?? ""
    }

    private static func probeTimeoutMessage(_ timeout: TimeInterval) -> String {
        if timeout.rounded() == timeout {
            let secs = Int(timeout)
            return "probe timed out after \(secs)s"
        }
        if timeout < 1 {
            let ms = Int((timeout * 1000).rounded())
            return "probe timed out after \(ms)ms"
        }
        return String(format: "probe timed out after %.3fs", timeout)
    }

    // MARK: - Host API injection

    private static func injectHostAPI(context: JSContext, plugin: LoadedPlugin, appDataDir: URL, appVersion: String, deadline: Date, costLines: Bool) throws {
        let ctxObj = JSValue(newObjectIn: context)!
        let appObj = JSValue(newObjectIn: context)!
        let hostObj = JSValue(newObjectIn: context)!

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        ctxObj.setObject(iso.string(from: Date()), forKeyedSubscript: "nowIso" as NSString)

        appObj.setObject(appVersion, forKeyedSubscript: "version" as NSString)
        appObj.setObject("macos", forKeyedSubscript: "platform" as NSString)
        appObj.setObject(appDataDir.path, forKeyedSubscript: "appDataDir" as NSString)
        let pluginDataDir = appDataDir.appendingPathComponent("plugins_data").appendingPathComponent(plugin.manifest.id)
        try? FileManager.default.createDirectory(at: pluginDataDir, withIntermediateDirectories: true)
        appObj.setObject(pluginDataDir.path, forKeyedSubscript: "pluginDataDir" as NSString)
        ctxObj.setObject(appObj, forKeyedSubscript: "app" as NSString)

        injectLog(context: context, host: hostObj, pluginId: plugin.manifest.id)
        injectFS(context: context, host: hostObj)
        injectCrypto(context: context, host: hostObj)
        injectEnv(context: context, host: hostObj)
        injectHTTP(context: context, host: hostObj, pluginId: plugin.manifest.id, deadline: deadline)
        injectKeychain(context: context, host: hostObj)
        injectSQLite(context: context, host: hostObj)
        injectLS(context: context, host: hostObj, pluginId: plugin.manifest.id)
        injectCCUsage(context: context, host: hostObj, pluginId: plugin.manifest.id, deadline: deadline, enabled: costLines)

        ctxObj.setObject(hostObj, forKeyedSubscript: "host" as NSString)
        context.setObject(ctxObj, forKeyedSubscript: "__openusage_ctx" as NSString)
    }

    private static func throwJS(_ context: JSContext, _ message: String) {
        context.exception = JSValue(newErrorFromMessage: message, in: context)
    }

    private static func injectLog(context: JSContext, host: JSValue, pluginId: String) {
        let logObj = JSValue(newObjectIn: context)!
        let info: @convention(block) (String) -> Void = { msg in PluginHostLog.write("info", pluginId: pluginId, msg) }
        let warn: @convention(block) (String) -> Void = { msg in PluginHostLog.write("warn", pluginId: pluginId, msg) }
        let error: @convention(block) (String) -> Void = { msg in PluginHostLog.write("error", pluginId: pluginId, msg) }
        logObj.setObject(info, forKeyedSubscript: "info" as NSString)
        logObj.setObject(warn, forKeyedSubscript: "warn" as NSString)
        logObj.setObject(error, forKeyedSubscript: "error" as NSString)
        host.setObject(logObj, forKeyedSubscript: "log" as NSString)
    }

    private static func injectFS(context: JSContext, host: JSValue) {
        let fsObj = JSValue(newObjectIn: context)!
        let exists: @convention(block) (String) -> Bool = { path in PluginHostFS.exists(path) }
        let readText: @convention(block) (String) -> Any? = { path in
            do { return try PluginHostFS.readText(path) }
            catch let e as PluginHostError { throwJS(JSContext.current()!, e.message); return nil }
            catch { throwJS(JSContext.current()!, String(describing: error)); return nil }
        }
        let writeText: @convention(block) (String, String) -> Void = { path, content in
            do { try PluginHostFS.writeText(path, content) }
            catch let e as PluginHostError { throwJS(JSContext.current()!, e.message) }
            catch { throwJS(JSContext.current()!, String(describing: error)) }
        }
        let listDir: @convention(block) (String) -> Any? = { path in
            do { return try PluginHostFS.listDir(path) }
            catch let e as PluginHostError { throwJS(JSContext.current()!, e.message); return nil }
            catch { throwJS(JSContext.current()!, String(describing: error)); return nil }
        }
        fsObj.setObject(exists, forKeyedSubscript: "exists" as NSString)
        fsObj.setObject(readText, forKeyedSubscript: "readText" as NSString)
        fsObj.setObject(writeText, forKeyedSubscript: "writeText" as NSString)
        fsObj.setObject(listDir, forKeyedSubscript: "listDir" as NSString)
        host.setObject(fsObj, forKeyedSubscript: "fs" as NSString)
    }

    private static func injectCrypto(context: JSContext, host: JSValue) {
        let obj = JSValue(newObjectIn: context)!
        let decrypt: @convention(block) (String, String) -> Any? = { env, key in
            do { return try PluginHostCrypto.decryptAes256Gcm(env, key) }
            catch let e as PluginHostError { throwJS(JSContext.current()!, e.message); return nil }
            catch { throwJS(JSContext.current()!, String(describing: error)); return nil }
        }
        let encrypt: @convention(block) (String, String) -> Any? = { plain, key in
            do { return try PluginHostCrypto.encryptAes256Gcm(plain, key) }
            catch let e as PluginHostError { throwJS(JSContext.current()!, e.message); return nil }
            catch { throwJS(JSContext.current()!, String(describing: error)); return nil }
        }
        let sha: @convention(block) (String) -> String = { text in PluginHostCrypto.sha256Hex(text) }
        obj.setObject(decrypt, forKeyedSubscript: "decryptAes256Gcm" as NSString)
        obj.setObject(encrypt, forKeyedSubscript: "encryptAes256Gcm" as NSString)
        obj.setObject(sha, forKeyedSubscript: "sha256Hex" as NSString)
        host.setObject(obj, forKeyedSubscript: "crypto" as NSString)
    }

    private static func injectEnv(context: JSContext, host: JSValue) {
        let obj = JSValue(newObjectIn: context)!
        let get: @convention(block) (String) -> Any? = { name in
            if let v = PluginHostEnv.get(name) { return v }
            return NSNull()
        }
        obj.setObject(get, forKeyedSubscript: "get" as NSString)
        host.setObject(obj, forKeyedSubscript: "env" as NSString)
    }

    private static func injectHTTP(context: JSContext, host: JSValue, pluginId: String, deadline: Date) {
        let obj = JSValue(newObjectIn: context)!
        let requestRaw: @convention(block) (String) -> Any? = { json in
            do { return try PluginHostHTTP.requestRaw(json, pluginId: pluginId, deadline: deadline) }
            catch let e as PluginHostNetError { throwJS(JSContext.current()!, e.message); return nil }
            catch { throwJS(JSContext.current()!, String(describing: error)); return nil }
        }
        obj.setObject(requestRaw, forKeyedSubscript: "_requestRaw" as NSString)
        host.setObject(obj, forKeyedSubscript: "http" as NSString)
    }

    private static func injectKeychain(context: JSContext, host: JSValue) {
        let obj = JSValue(newObjectIn: context)!
        // readGenericPassword(service[, account]) as upstream.
        let read: @convention(block) (String, JSValue) -> Any? = { service, account in
            let name: String? = account.isString ? account.toString() : nil
            do { return try PluginHostKeychain.readGenericPassword(service: service, account: name) }
            catch let e as PluginHostNetError { throwJS(JSContext.current()!, e.message); return nil }
            catch { throwJS(JSContext.current()!, String(describing: error)); return nil }
        }
        let readForUser: @convention(block) (String) -> Any? = { service in
            do { return try PluginHostKeychain.readGenericPasswordForCurrentUser(service) }
            catch let e as PluginHostNetError { throwJS(JSContext.current()!, e.message); return nil }
            catch { throwJS(JSContext.current()!, String(describing: error)); return nil }
        }
        let write: @convention(block) (String, String) -> Void = { service, value in
            do { try PluginHostKeychain.writeGenericPassword(service, value) }
            catch let e as PluginHostNetError { throwJS(JSContext.current()!, e.message) }
            catch { throwJS(JSContext.current()!, String(describing: error)) }
        }
        let writeForUser: @convention(block) (String, String) -> Void = { service, value in
            do { try PluginHostKeychain.writeGenericPasswordForCurrentUser(service, value) }
            catch let e as PluginHostNetError { throwJS(JSContext.current()!, e.message) }
            catch { throwJS(JSContext.current()!, String(describing: error)) }
        }
        obj.setObject(read, forKeyedSubscript: "readGenericPassword" as NSString)
        obj.setObject(readForUser, forKeyedSubscript: "readGenericPasswordForCurrentUser" as NSString)
        obj.setObject(write, forKeyedSubscript: "writeGenericPassword" as NSString)
        obj.setObject(writeForUser, forKeyedSubscript: "writeGenericPasswordForCurrentUser" as NSString)
        host.setObject(obj, forKeyedSubscript: "keychain" as NSString)
    }

    private static func injectSQLite(context: JSContext, host: JSValue) {
        let obj = JSValue(newObjectIn: context)!
        let query: @convention(block) (String, String) -> Any? = { db, sql in
            do { return try PluginHostSQLite.query(db, sql) }
            catch let e as PluginHostError { throwJS(JSContext.current()!, e.message); return nil }
            catch { throwJS(JSContext.current()!, String(describing: error)); return nil }
        }
        let exec: @convention(block) (String, String) -> Void = { db, sql in
            do { try PluginHostSQLite.exec(db, sql) }
            catch let e as PluginHostError { throwJS(JSContext.current()!, e.message) }
            catch { throwJS(JSContext.current()!, String(describing: error)) }
        }
        obj.setObject(query, forKeyedSubscript: "query" as NSString)
        obj.setObject(exec, forKeyedSubscript: "exec" as NSString)
        host.setObject(obj, forKeyedSubscript: "sqlite" as NSString)
    }

    /// §31: language-server discovery (Antigravity / Windsurf), PluginHostLS.
    private static func injectLS(context: JSContext, host: JSValue, pluginId: String) {
        let obj = JSValue(newObjectIn: context)!
        let discover: @convention(block) (String) -> Any? = { json in
            do { return try PluginHostLS.discoverRaw(json, pluginId: pluginId) }
            catch let e as PluginHostNetError { throwJS(JSContext.current()!, e.message); return nil }
            catch { throwJS(JSContext.current()!, String(describing: error)); return nil }
        }
        obj.setObject(discover, forKeyedSubscript: "_discoverRaw" as NSString)
        host.setObject(obj, forKeyedSubscript: "ls" as NSString)
    }

    /// §31: ccusage cost lines through PluginHostCcusage; with the Settings
    /// switch off, the "no runner" answer (the plugins then leave them out).
    private static func injectCCUsage(context: JSContext, host: JSValue, pluginId: String, deadline: Date, enabled: Bool) {
        let obj = JSValue(newObjectIn: context)!
        let query: @convention(block) (String) -> String = { json in
            enabled ? PluginHostCcusage.queryRaw(json, pluginId: pluginId, deadline: deadline)
                    : PluginHostStubs.ccusageQueryRaw(json)
        }
        obj.setObject(query, forKeyedSubscript: "_queryRaw" as NSString)
        host.setObject(obj, forKeyedSubscript: "ccusage" as NSString)
    }
}
