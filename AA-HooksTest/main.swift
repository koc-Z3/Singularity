// Headless tests for the hooks slice-B logic: ClaudeHookInstaller
// (managed entries in settings.json) and AgentSessionReducer (phase
// machine). Exits nonzero on failure so scripts can gate on it.

import CoreGraphics
import CryptoKit
import Foundation
import Network

var failures = 0

func check(_ name: String, _ condition: Bool, _ detail: String = "") {
    if condition {
        print("PASS  \(name)")
    } else {
        failures += 1
        print("FAIL  \(name)\(detail.isEmpty ? "" : "  (\(detail))")")
    }
}

func readJSON(_ path: String) -> [String: Any] {
    guard let data = FileManager.default.contents(atPath: path),
          let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
        return [:]
    }
    return object
}

let tempDir = NSTemporaryDirectory() + "singularity-hooks-test-\(ProcessInfo.processInfo.processIdentifier)"
try? FileManager.default.createDirectory(atPath: tempDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(atPath: tempDir) }
let settingsPath = tempDir + "/settings.json"
let bridgePath = "/fake/bin/singularity-bridge"

// MARK: - Installer: fresh install

var changed = (try? ClaudeHookInstaller.install(settingsPath: settingsPath, bridgePath: bridgePath)) ?? false
var root = readJSON(settingsPath)
var hooks = root["hooks"] as? [String: Any] ?? [:]
check("install: reports change on fresh file", changed)
check("install: all events present", ClaudeHookInstaller.allEvents.allSatisfy { hooks[$0] != nil },
      "have \(hooks.keys.sorted())")

let permissionEntries = hooks["PermissionRequest"] as? [[String: Any]] ?? []
let permissionCommand = (permissionEntries.first?["hooks"] as? [[String: Any]])?.first
check("install: PermissionRequest has 86400 timeout", permissionCommand?["timeout"] as? Int == 86_400)
check("install: PermissionRequest has matcher", permissionEntries.first?["matcher"] as? String == "*")
check("install: command points at bridge",
      (permissionCommand?["command"] as? String)?.hasPrefix(bridgePath) == true,
      permissionCommand?["command"] as? String ?? "nil")

let stopEntries = hooks["Stop"] as? [[String: Any]] ?? []
check("install: lifecycle event has no matcher", stopEntries.first?["matcher"] == nil)

// MARK: - Installer: idempotency

changed = (try? ClaudeHookInstaller.install(settingsPath: settingsPath, bridgePath: bridgePath)) ?? true
root = readJSON(settingsPath)
hooks = root["hooks"] as? [String: Any] ?? [:]
check("install: second run is a no-op", changed == false)
check("install: no duplicate entries", (hooks["PreToolUse"] as? [[String: Any]])?.count == 1)

// MARK: - Installer: preserves foreign hooks and settings

var foreignRoot = readJSON(settingsPath)
foreignRoot["model"] = "opus"
var foreignHooks = foreignRoot["hooks"] as? [String: Any] ?? [:]
var preEntries = foreignHooks["PreToolUse"] as? [[String: Any]] ?? []
preEntries.append(["matcher": "Bash", "hooks": [["type": "command", "command": "/usr/local/bin/my-linter"]]])
foreignHooks["PreToolUse"] = preEntries
foreignHooks["CustomEvent"] = [["hooks": [["type": "command", "command": "/opt/other-tool"]]]]
foreignRoot["hooks"] = foreignHooks
try! JSONSerialization.data(withJSONObject: foreignRoot, options: [.prettyPrinted])
    .write(to: URL(fileURLWithPath: settingsPath))

_ = try? ClaudeHookInstaller.install(settingsPath: settingsPath, bridgePath: bridgePath)
root = readJSON(settingsPath)
hooks = root["hooks"] as? [String: Any] ?? [:]
let preAfter = hooks["PreToolUse"] as? [[String: Any]] ?? []
check("install: preserves top-level settings", root["model"] as? String == "opus")
check("install: preserves foreign entry in same event",
      preAfter.contains { entry in
          ((entry["hooks"] as? [[String: Any]]) ?? []).contains { ($0["command"] as? String) == "/usr/local/bin/my-linter" }
      })
check("install: exactly one managed entry after reinstall",
      preAfter.filter { entry in
          ((entry["hooks"] as? [[String: Any]]) ?? []).contains { ($0["command"] as? String)?.contains("singularity-bridge") == true }
      }.count == 1)
check("install: preserves foreign event", hooks["CustomEvent"] != nil)

// MARK: - Installer: refuses to clobber unparseable settings

let badPath = tempDir + "/bad.json"
try! Data("{not json".utf8).write(to: URL(fileURLWithPath: badPath))
var threw = false
do { try ClaudeHookInstaller.install(settingsPath: badPath, bridgePath: bridgePath) } catch { threw = true }
check("install: throws on unparseable settings", threw)
check("install: unparseable file untouched",
      String(data: FileManager.default.contents(atPath: badPath) ?? Data(), encoding: .utf8) == "{not json")

// MARK: - Installer: uninstall

changed = (try? ClaudeHookInstaller.uninstall(settingsPath: settingsPath)) ?? false
root = readJSON(settingsPath)
hooks = root["hooks"] as? [String: Any] ?? [:]
check("uninstall: reports change", changed)
check("uninstall: managed entries gone",
      !hooks.values.contains { value in
          ((value as? [[String: Any]]) ?? []).contains { entry in
              ((entry["hooks"] as? [[String: Any]]) ?? []).contains { ($0["command"] as? String)?.contains("singularity-bridge") == true }
          }
      })
check("uninstall: foreign entries survive", (hooks["PreToolUse"] as? [[String: Any]])?.count == 1
      && hooks["CustomEvent"] != nil)
check("uninstall: foreign settings survive", root["model"] as? String == "opus")
check("uninstall: events emptied of entries are removed", hooks["Stop"] == nil)

// MARK: - Codex installer (slice D)

let codexDir = tempDir + "/codex"
try? FileManager.default.createDirectory(atPath: codexDir, withIntermediateDirectories: true)
let codexPath = codexDir + "/hooks.json"
changed = (try? CodexHookInstaller.installIfPresent(settingsPath: codexPath, bridgePath: bridgePath)) ?? false
var codexHooks = readJSON(codexPath)["hooks"] as? [String: Any] ?? [:]
check("codex: installs into hooks.json", changed && CodexHookInstaller.allEvents.allSatisfy { codexHooks[$0] != nil })
check("codex: commands use --source codex",
      ((codexHooks["Stop"] as? [[String: Any]])?.first?["hooks"] as? [[String: Any]])?
          .first?["command"] as? String == "\(bridgePath) --source codex --event Stop")
changed = (try? CodexHookInstaller.installIfPresent(settingsPath: codexPath, bridgePath: bridgePath)) ?? true
check("codex: idempotent", changed == false)
let missingDirPath = tempDir + "/no-such-agent/hooks.json"
changed = (try? CodexHookInstaller.installIfPresent(settingsPath: missingDirPath, bridgePath: bridgePath)) ?? true
check("codex: skips when agent dir missing",
      changed == false && !FileManager.default.fileExists(atPath: missingDirPath))
_ = try? CodexHookInstaller.uninstall(settingsPath: codexPath)
codexHooks = readJSON(codexPath)["hooks"] as? [String: Any] ?? [:]
check("codex: uninstall strips managed entries", codexHooks.isEmpty)

// MARK: - OpenCode installer (slice D)

let opencodeDir = tempDir + "/opencode"
try? FileManager.default.createDirectory(atPath: opencodeDir, withIntermediateDirectories: true)
let opencodePlugin = opencodeDir + "/plugins/singularity.js"
let opencodeConfig = opencodeDir + "/opencode.json"
try! Data(#"{"model": "some/model"}"#.utf8).write(to: URL(fileURLWithPath: opencodeConfig))
changed = (try? OpenCodeHookInstaller.installIfPresent(
    pluginPath: opencodePlugin, configPath: opencodeConfig, bridgePath: bridgePath)) ?? false
let pluginJS = (try? String(contentsOfFile: opencodePlugin, encoding: .utf8)) ?? ""
var opencodeRoot = readJSON(opencodeConfig)
check("opencode: plugin written with bridge path",
      changed && pluginJS.contains(bridgePath) && pluginJS.contains("singularity-managed"))
check("opencode: activation entry added",
      (opencodeRoot["plugin"] as? [String])?.contains("file://" + opencodePlugin) == true)
check("opencode: preserves foreign config", opencodeRoot["model"] as? String == "some/model")
check("opencode: plugin answers questions and permissions through OpenCode's server (§14)",
      pluginJS.contains("\"question.asked\"") && pluginJS.contains("\"/question/\" + requestID + \"/reply\"")
      && pluginJS.contains("\"/permission/\" + requestID + \"/reply\"") && pluginJS.contains("stopWaiting("))
changed = (try? OpenCodeHookInstaller.installIfPresent(
    pluginPath: opencodePlugin, configPath: opencodeConfig, bridgePath: bridgePath)) ?? true
check("opencode: idempotent", changed == false)
_ = try? OpenCodeHookInstaller.uninstall(pluginPath: opencodePlugin, configPath: opencodeConfig)
opencodeRoot = readJSON(opencodeConfig)
check("opencode: uninstall removes plugin + activation",
      !FileManager.default.fileExists(atPath: opencodePlugin) && opencodeRoot["plugin"] == nil
      && opencodeRoot["model"] as? String == "some/model")

// MARK: - OpenClaw installer (slice D)

let openclawDir = tempDir + "/openclaw"
try? FileManager.default.createDirectory(atPath: openclawDir, withIntermediateDirectories: true)
let openclawHooks = openclawDir + "/hooks/singularity-openclaw"
let openclawConfig = openclawDir + "/openclaw.json"
changed = (try? OpenClawHookInstaller.installIfPresent(
    hookDirectory: openclawHooks, configPath: openclawConfig, bridgePath: bridgePath)) ?? false
var openclawRoot = readJSON(openclawConfig)
let openclawEntries = ((openclawRoot["hooks"] as? [String: Any])?["internal"] as? [String: Any])?["entries"] as? [String]
check("openclaw: hook dir written",
      changed && FileManager.default.fileExists(atPath: openclawHooks + "/HOOK.md")
      && FileManager.default.fileExists(atPath: openclawHooks + "/handler.ts"))
check("openclaw: activation entry added", openclawEntries?.contains("singularity-openclaw") == true)
check("openclaw: handler maps message loop",
      ((try? String(contentsOfFile: openclawHooks + "/handler.ts", encoding: .utf8)) ?? "")
          .contains("\"message:sent\": \"Stop\""))
changed = (try? OpenClawHookInstaller.installIfPresent(
    hookDirectory: openclawHooks, configPath: openclawConfig, bridgePath: bridgePath)) ?? true
check("openclaw: idempotent", changed == false)
_ = try? OpenClawHookInstaller.uninstall(hookDirectory: openclawHooks, configPath: openclawConfig)
openclawRoot = readJSON(openclawConfig)
check("openclaw: uninstall removes dir + entry",
      !FileManager.default.fileExists(atPath: openclawHooks)
      && (((openclawRoot["hooks"] as? [String: Any])?["internal"] as? [String: Any])?["entries"] as? [String])?.isEmpty == true)

// MARK: - Reducer: lifecycle

func envelope(_ event: String, session: String = "s1", payload: [String: Any] = [:], id: UUID = UUID()) -> BridgeEnvelope {
    BridgeEnvelope(
        id: id,
        source: "claude",
        clientKind: "claude",
        event: event,
        expectsResponse: event == "PermissionRequest",
        cwd: "/tmp/project",
        sessionId: session,
        tty: nil,
        payload: JSONValue(any: payload) ?? .object([:])
    )
}

var sessions: [AgentSession] = []
AgentSessionReducer.apply(envelope("SessionStart"), to: &sessions)
check("reducer: SessionStart creates working session",
      sessions.count == 1 && sessions[0].phase == .working && sessions[0].id == "claude:s1")

AgentSessionReducer.apply(
    envelope("PreToolUse", payload: ["tool_name": "Bash", "tool_input": ["command": "ls -la"]]),
    to: &sessions
)
check("reducer: PreToolUse feeds tool feed",
      sessions[0].currentTool == "Bash" && sessions[0].toolFeed.last?.detail == "ls -la")

AgentSessionReducer.apply(envelope("PostToolUse", payload: ["tool_name": "Bash"]), to: &sessions)
check("reducer: PostToolUse clears current tool",
      sessions[0].currentTool == nil && sessions[0].phase == .working)

let permissionId = UUID()
AgentSessionReducer.apply(
    envelope("PermissionRequest", payload: ["tool_name": "Edit"], id: permissionId),
    to: &sessions
)
check("reducer: PermissionRequest → awaitingApproval with pending id",
      sessions[0].phase == .awaitingApproval && sessions[0].pendingEnvelopeId == permissionId
      && sessions[0].pendingTitle == "Edit")

AgentSessionReducer.markResponded(envelopeId: permissionId, in: &sessions)
check("reducer: markResponded returns to working",
      sessions[0].phase == .working && sessions[0].pendingEnvelopeId == nil)

AgentSessionReducer.apply(envelope("Stop"), to: &sessions)
check("reducer: Stop → done", sessions[0].phase == .done && sessions[0].endedAt != nil)

AgentSessionReducer.apply(envelope("UserPromptSubmit"), to: &sessions)
check("reducer: new prompt revives done session",
      sessions[0].phase == .working && sessions[0].endedAt == nil)

AgentSessionReducer.apply(envelope("SessionStart", session: "s2"), to: &sessions)
check("reducer: second session tracked separately", sessions.count == 2)

AgentSessionReducer.apply(BridgeEnvelope(
    source: "claude", clientKind: "claude", event: "PreToolUse",
    expectsResponse: false, cwd: nil, sessionId: nil, tty: nil, payload: .object([:])
), to: &sessions)
check("reducer: envelope without sessionId ignored", sessions.count == 2)

for i in 0..<30 {
    AgentSessionReducer.apply(
        envelope("PreToolUse", payload: ["tool_name": "Read", "tool_input": ["file_path": "/f\(i)"]]),
        to: &sessions
    )
}
check("reducer: tool feed capped", sessions[0].toolFeed.count == AgentSessionReducer.maxFeedEntries)

// MARK: - Reducer: questions (slice C)

let questionInput: [String: Any] = [
    "questions": [
        ["question": "Which database?", "id": "db", "header": "Storage",
         "options": [["label": "Postgres", "description": "Best for production"],
                     ["label": "SQLite"]]],
        ["question": "Deploy now?", "options": ["Yes", "No"]],
    ],
]
let questionId = UUID()
AgentSessionReducer.apply(
    envelope("PermissionRequest",
             payload: ["tool_name": "AskUserQuestion", "tool_input": questionInput],
             id: questionId),
    to: &sessions
)
let qSession = sessions[0]
check("reducer: AskUserQuestion → awaitingAnswer", qSession.phase == .awaitingAnswer)
check("reducer: questions parsed (dict + string options)",
      qSession.pendingQuestions.count == 2
      && qSession.pendingQuestions[0].id == "db"
      && qSession.pendingQuestions[0].options.map(\.label) == ["Postgres", "SQLite"]
      && qSession.pendingQuestions[1].options.map(\.label) == ["Yes", "No"])
check("reducer: question header + option descriptions parsed",
      qSession.pendingQuestions[0].header == "Storage"
      && qSession.pendingQuestions[0].options[0].detail == "Best for production"
      && qSession.pendingQuestions[0].options[1].detail == nil
      && qSession.pendingQuestions[1].header == nil)
let multiAnswer = AgentSessionReducer.answerPayload(
    toolInput: qSession.pendingToolInput,
    questions: qSession.pendingQuestions,
    selections: ["db": ["Postgres"], "1": ["Yes"]]
)
let multiAnswers = (multiAnswer.foundationObject as? [String: Any])?["answers"] as? [String: Any] ?? [:]
check("reducer: multi-question answers keyed by each question text",
      multiAnswers["Which database?"] as? String == "Postgres"
      && multiAnswers["Deploy now?"] as? String == "Yes")

let answerValue = AgentSessionReducer.answerPayload(
    toolInput: qSession.pendingToolInput,
    questions: qSession.pendingQuestions,
    selections: ["db": ["Postgres"]]
)
let answerObject = answerValue.foundationObject as? [String: Any] ?? [:]
let answersDict = answerObject["answers"] as? [String: Any] ?? [:]
check("reducer: answer payload keeps original tool_input", answerObject["questions"] != nil)
check("reducer: answers keyed by question text", answersDict["Which database?"] as? String == "Postgres")
let otherAnswer = AgentSessionReducer.answerPayload(
    toolInput: qSession.pendingToolInput,
    questions: qSession.pendingQuestions,
    selections: ["db": ["DuckDB, it's embedded"]]
)
check("reducer: a typed Other answer goes back as-is (§14)",
      ((otherAnswer.foundationObject as? [String: Any])?["answers"] as? [String: Any])?["Which database?"] as? String
        == "DuckDB, it's embedded")

AgentSessionReducer.markResponded(envelopeId: questionId, in: &sessions)
check("reducer: answered question clears pending state",
      sessions[0].phase == .working && sessions[0].pendingQuestions.isEmpty
      && sessions[0].pendingToolInput == nil)

// Terminal-side resolution: a new tool event clears a stale pending prompt.
AgentSessionReducer.apply(
    envelope("PermissionRequest", payload: ["tool_name": "Bash", "tool_input": ["command": "ls"]]),
    to: &sessions
)
check("reducer: approval carries tool_input preview",
      sessions[0].pendingToolInput?["command"]?.stringValue == "ls")
AgentSessionReducer.apply(envelope("PostToolUse", payload: ["tool_name": "Bash"]), to: &sessions)
check("reducer: terminal-side answer clears stale pending",
      sessions[0].phase == .working && sessions[0].pendingEnvelopeId == nil)

// MARK: - Reducer: attention-panel context (video-parity task C)

var panelSessions: [AgentSession] = []
AgentSessionReducer.apply(envelope("UserPromptSubmit", session: "p1",
                                   payload: ["prompt": "Polish the multi-agent session panel for release"]),
                          to: &panelSessions)
check("panel: prompt captured from UserPromptSubmit",
      panelSessions[0].lastPrompt == "Polish the multi-agent session panel for release")
AgentSessionReducer.apply(envelope("SessionStart", session: "p1", payload: ["model": "Fable 5"]),
                          to: &panelSessions)
check("panel: model captured when present", panelSessions[0].model == "Fable 5")

let diff = AgentSessionReducer.diffLines(
    oldText: "const theme = 'light'\nconst fontSize = 14",
    newText: "const theme = isDark ? 'dark' : 'light'\nconst fontSize = settings.fontSize ?? 14\nexport {}"
)
check("panel: diff counts", diff.removed == 2 && diff.added == 3)
check("panel: diff rows ordered old-then-new with per-side numbering",
      diff.lines.map { "\($0.kind == .removed ? "-" : "+")\($0.number)" } == ["-1", "-2", "+1", "+2", "+3"])
let capped = AgentSessionReducer.diffLines(oldText: Array(repeating: "x", count: 9).joined(separator: "\n"),
                                           newText: nil)
check("panel: diff rows capped per side", capped.lines.count == 4 && capped.removed == 9)
check("panel: empty diff", AgentSessionReducer.diffLines(oldText: nil, newText: nil).lines.isEmpty)

// MARK: - Browser tabs

check("browser: full URL kept", BrowserAddress.resolve("https://swift.org/docs")?.absoluteString == "https://swift.org/docs")
check("browser: bare host gets https", BrowserAddress.resolve("example.com")?.absoluteString == "https://example.com")
check("browser: host with path", BrowserAddress.resolve("docs.swift.org/x")?.absoluteString == "https://docs.swift.org/x")
check("browser: localhost gets http", BrowserAddress.resolve("localhost:3000")?.absoluteString == "http://localhost:3000")
check("browser: words become a Google search",
      BrowserAddress.resolve("swift concurrency")?.absoluteString == "https://www.google.com/search?q=swift%20concurrency")
check("browser: file and javascript are searched, not loaded",
      BrowserAddress.resolve("file:///etc/passwd")?.host == "www.google.com"
      && BrowserAddress.resolve("javascript:alert(1)")?.host == "www.google.com")
check("browser: empty input does nothing", BrowserAddress.resolve("   ") == nil)
let oldSaved = Data(#"[{"id":"8E6A2C5B-0000-4000-8000-0000000000AA","projectName":"Hermes","workingDirectory":"/tmp"}]"#.utf8)
let oldTabs = (try? JSONDecoder().decode([PersistedSession].self, from: oldSaved)) ?? []
check("tabs: tabs saved by older builds load as terminals",
      oldTabs.count == 1 && TerminalSession(persisted: oldTabs[0]).kind == .terminal)
let browserSaved = try! JSONEncoder().encode([PersistedSession(id: UUID(), projectName: "Docs", projectPath: nil,
    workingDirectory: "/tmp", kind: .browser, url: "https://swift.org")])
let browserBack = (try? JSONDecoder().decode([PersistedSession].self, from: browserSaved))?.first.map(TerminalSession.init(persisted:))
check("tabs: browser tab and its page survive a save/restore",
      browserBack?.kind == .browser && browserBack?.url == "https://swift.org")

// MARK: - Browser extensions: packages and library

let extRoot = tempDir + "/extensions-test"
let extSrc = extRoot + "/src/my-ext"
try? FileManager.default.createDirectory(atPath: extSrc, withIntermediateDirectories: true)
try? Data(#"{"manifest_version":3,"name":"Page Tint","version":"1.2","content_scripts":[{"matches":["<all_urls>"],"js":["c.js"]}]}"#.utf8)
    .write(to: URL(fileURLWithPath: extSrc + "/manifest.json"))
try? Data("document.documentElement.style.background='pink'".utf8).write(to: URL(fileURLWithPath: extSrc + "/c.js"))
func runTool(_ path: String, _ args: [String]) { let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args; p.standardOutput = Pipe(); p.standardError = Pipe(); try? p.run(); p.waitUntilExit() }
let flatZip = extRoot + "/flat.zip", wrappedZip = extRoot + "/wrapped.zip"
runTool("/usr/bin/ditto", ["-c", "-k", extSrc, flatZip])                          // manifest at the root
runTool("/usr/bin/ditto", ["-c", "-k", "--keepParent", extSrc, wrappedZip])        // inside my-ext/
var crx = Data("Cr24".utf8)
func le32(_ v: UInt32) -> Data { withUnsafeBytes(of: v.littleEndian) { Data($0) } }
crx += le32(3) + le32(5) + Data([1, 2, 3, 4, 5]) + ((try? Data(contentsOf: URL(fileURLWithPath: flatZip))) ?? Data())
let crxPath = extRoot + "/store.crx"
try? crx.write(to: URL(fileURLWithPath: crxPath))
check("crx: CRX3 header stripped down to the ZIP", CRX.zipData(from: crx)?.prefix(2) == Data([0x50, 0x4B]))
check("crx: non-CRX data refused", CRX.zipData(from: Data("PK not a crx".utf8)) == nil)

// MARK: - Chrome compatibility for WebKit extensions (PLAN.md §47)
do {
    let fm = FileManager.default
    func ext(_ name: String, _ manifest: String, files: [String: String] = [:]) -> URL {
        let dir = URL(fileURLWithPath: tempDir + "/compat/" + name)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try? Data(manifest.utf8).write(to: dir.appendingPathComponent("manifest.json"))
        for (file, text) in files {
            let url = dir.appendingPathComponent(file)
            try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data(text.utf8).write(to: url)
        }
        return dir
    }
    func manifest(_ dir: URL) -> [String: Any] {
        ((try? JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent("manifest.json")))) as? [String: Any]) ?? [:]
    }
    func text(_ dir: URL, _ file: String) -> String { (try? String(contentsOf: dir.appendingPathComponent(file), encoding: .utf8)) ?? "" }
    let original = #"{"manifest_version":3,"name":"W","version":"1","background":{"service_worker":"bg/main.js"}}"#
    let worker = ext("worker", original)
    let first = (try? ExtensionCompat.prepare(folder: worker)) == true
    let bg = manifest(worker)["background"] as? [String: Any]
    check("compat: a service worker is wrapped", first && bg?["service_worker"] as? String == ExtensionCompat.wrapperName
          && text(worker, ExtensionCompat.wrapperName) == "importScripts(\"/singularity-compat.js\", \"/bg/main.js\");\n")
    check("compat: the script is written and the original manifest kept",
          text(worker, ExtensionCompat.scriptName) == ExtensionCompat.script
          && text(worker, ExtensionCompat.originalManifestName) == original)
    let before = text(worker, "manifest.json")
    _ = try? ExtensionCompat.prepare(folder: worker)
    check("compat: running again changes nothing", text(worker, "manifest.json") == before
          && text(worker, ExtensionCompat.originalManifestName) == original)
    let module = ext("module", #"{"manifest_version":3,"name":"M","version":"1","background":{"service_worker":"/sw.js","type":"module"}}"#)
    _ = try? ExtensionCompat.prepare(folder: module)
    check("compat: a module worker imports the script first",
          text(module, ExtensionCompat.wrapperName) == "import \"/singularity-compat.js\";\nimport \"/sw.js\";\n"
          && (manifest(module)["background"] as? [String: Any])?["type"] as? String == "module")
    let scripts = ext("scripts", #"{"manifest_version":2,"name":"S","version":"1","background":{"scripts":["a.js","b.js"]}}"#)
    _ = try? ExtensionCompat.prepare(folder: scripts)
    _ = try? ExtensionCompat.prepare(folder: scripts)
    check("compat: background scripts get the script first, once",
          (manifest(scripts)["background"] as? [String: Any])?["scripts"] as? [String] == [ExtensionCompat.scriptName, "a.js", "b.js"])
    let page = ext("page", #"{"manifest_version":2,"name":"P","version":"1","background":{"page":"bg/page.html"}}"#,
                   files: ["bg/page.html": "<html><head><title>x</title></head><body><script src=\"a.js\"></script></body></html>"])
    _ = try? ExtensionCompat.prepare(folder: page)
    check("compat: a background page gets a copy with the script tag in its head",
          (manifest(page)["background"] as? [String: Any])?["page"] as? String == "bg/" + ExtensionCompat.pageName
          && text(page, "bg/" + ExtensionCompat.pageName).hasPrefix("<html><head><script src=\"/singularity-compat.js\"></script><title>")
          && text(page, "bg/page.html").hasPrefix("<html><head><title>"))
    let none = ext("none", #"{"manifest_version":3,"name":"N","version":"1","content_scripts":[]}"#)
    check("compat: no background, no change", (try? ExtensionCompat.prepare(folder: none)) == false
          && !fm.fileExists(atPath: none.appendingPathComponent(ExtensionCompat.scriptName).path)
          && !fm.fileExists(atPath: none.appendingPathComponent(ExtensionCompat.originalManifestName).path))
    check("compat: the script fills ResourceType without types WebKit rejects",
          ExtensionCompat.script.contains("ResourceType: E('main_frame'") && !ExtensionCompat.script.contains("webbundle")
          && ExtensionCompat.script.contains("idle: () =>"))
    check("compat: webRequest filters lose only ws:// patterns and unknown types",
          ExtensionCompat.script.contains("!/^wss?:/i.test(String(u))") && ExtensionCompat.script.contains("wrapWebRequest(ns);"))
}

let library = ExtensionLibrary(directory: URL(fileURLWithPath: extRoot + "/library"))
let fromFolder = try? library.install(from: URL(fileURLWithPath: extSrc))
let fromZip = try? library.install(from: URL(fileURLWithPath: flatZip))
let fromWrapped = try? library.install(from: URL(fileURLWithPath: wrappedZip))
let fromCRX = try? library.install(from: URL(fileURLWithPath: crxPath))
check("extensions: install from folder, zip, wrapped zip and crx",
      [fromFolder, fromZip, fromWrapped, fromCRX].allSatisfy { $0?.name == "Page Tint" && $0?.version == "1.2" })
check("extensions: every install has its manifest at the top of its folder",
      [fromFolder, fromZip, fromWrapped, fromCRX].compactMap { $0 }.allSatisfy {
          FileManager.default.fileExists(atPath: library.folder(for: $0.id).appendingPathComponent("manifest.json").path) })
check("extensions: new installs start disabled, permissions not granted",
      fromFolder?.enabled == false && fromFolder?.permissionsGranted == false)
let noManifestDir = extRoot + "/not-an-extension"
try? FileManager.default.createDirectory(atPath: noManifestDir, withIntermediateDirectories: true)
var noManifestRefused = false
do { _ = try library.install(from: URL(fileURLWithPath: noManifestDir)) } catch ExtensionLibraryError.noManifest { noManifestRefused = true } catch {}
check("extensions: a folder without manifest.json is refused and not kept",
      noManifestRefused && library.extensions.count == 4)
if var first = fromFolder { first.enabled = true; first.permissionsGranted = true; try? library.update(first) }
let reloaded = ExtensionLibrary(directory: URL(fileURLWithPath: extRoot + "/library"))
check("extensions: the list and on/off state survive a reload",
      reloaded.extensions.count == 4 && reloaded.extensions.first?.enabled == true)
if let gone = fromZip { try? library.remove(gone.id) }
check("extensions: remove deletes the entry and its folder",
      library.extensions.count == 3 && !FileManager.default.fileExists(atPath: library.folder(for: fromZip?.id ?? "x").path))

// MARK: - Browser extensions: puzzle menu fields and Chrome import (§9)

let oldIndex = Data(#"[{"id":"A","name":"Old","version":"1","enabled":true,"permissionsGranted":true}]"#.utf8)
let oldEntries = (try? JSONDecoder().decode([InstalledExtension].self, from: oldIndex)) ?? []
check("extensions: index.json from before pinning loads, and counts as pinned",
      oldEntries.count == 1 && oldEntries[0].isPinned && oldEntries[0].sourceId == nil)
check("extensions: manual installs start unpinned", fromFolder?.pinned == false && fromFolder?.isPinned == false)

func writeJSON(_ path: String, _ json: String) {
    try? FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
    try? Data(json.utf8).write(to: URL(fileURLWithPath: path))
}
let appSupport = extRoot + "/AppSupport"
let idA = String(repeating: "a", count: 32), idB = String(repeating: "b", count: 32)
let chrome = appSupport + "/Google/Chrome"
writeJSON(chrome + "/Local State", #"{"profile":{"info_cache":{"Default":{"name":"Personal"},"Profile 1":{"name":"Work"}}}}"#)
// A: two versions in Default (1.10 must beat 1.9), and in Profile 1 too.
writeJSON(chrome + "/Default/Extensions/\(idA)/1.9.0_0/manifest.json", #"{"name":"Old A","version":"1.9.0"}"#)
writeJSON(chrome + "/Default/Extensions/\(idA)/1.10.0_0/manifest.json",
          #"{"name":"__MSG_appName__","default_locale":"en","version":"1.10.0","icons":{"16":"i16.png","48":"i48.png","128":"i128.png"}}"#)
writeJSON(chrome + "/Default/Extensions/\(idA)/1.10.0_0/_locales/en/messages.json", #"{"AppName":{"message":"Dark Mode Pro"}}"#)
for icon in ["i16.png", "i48.png", "i128.png"] { writeJSON(chrome + "/Default/Extensions/\(idA)/1.10.0_0/\(icon)", "x") }
writeJSON(chrome + "/Profile 1/Extensions/\(idA)/1.10.0_0/manifest.json", #"{"name":"Dark Mode Pro","version":"1.10.0"}"#)
// B: in Brave only. Also a broken folder and a non-extension folder.
writeJSON(appSupport + "/BraveSoftware/Brave-Browser/Default/Extensions/\(idB)/2.0_0/manifest.json", #"{"name":"Blocker","version":"2.0"}"#)
try? FileManager.default.createDirectory(atPath: chrome + "/Default/Extensions/" + String(repeating: "c", count: 32) + "/1.0_0", withIntermediateDirectories: true)
writeJSON(chrome + "/Default/Extensions/Temp/manifest.json", #"{"name":"Temp"}"#)

let found = ChromeExtensionScanner.scan(appSupport: URL(fileURLWithPath: appSupport))
let foundA = found.first { $0.id == idA }, foundB = found.first { $0.id == idB }
check("import: finds Chrome and Brave extensions, skips broken and non-id folders",
      found.count == 2 && foundA != nil && foundB != nil)
check("import: newest version folder wins (1.10 over 1.9)",
      foundA?.version == "1.10.0" && foundA?.folder.lastPathComponent == "1.10.0_0")
check("import: __MSG_ name resolved from _locales (key case ignored)", foundA?.name == "Dark Mode Pro")
check("import: same extension in two profiles is one row, with profile names",
      foundA?.sources == ["Chrome: Personal", "Chrome: Work"] && foundB?.sources == ["Brave"])
check("import: icon closest to 32 px picked", foundA?.iconURL?.lastPathComponent == "i48.png")
check("import: sorted by name", found.map(\.name) == ["Blocker", "Dark Mode Pro"])
check("import: version compare", ChromeExtensionScanner.versionLess("1.9.0_0", "1.10.0_0")
      && !ChromeExtensionScanner.versionLess("2.0", "2.0.0") && ChromeExtensionScanner.versionLess("2.0", "2.0.1"))
let imported = foundA.flatMap { try? library.install(from: $0.folder, sourceId: $0.id) }
check("import: copied into the library with its source id and resolved name",
      imported?.sourceId == idA && imported?.name == "Dark Mode Pro" && imported?.isPinned == false
      && FileManager.default.fileExists(atPath: library.folder(for: imported?.id ?? "x").appendingPathComponent("_locales/en/messages.json").path))
check("import: already-imported ids are skipped on the next scan",
      ChromeExtensionScanner.scan(appSupport: URL(fileURLWithPath: appSupport),
                                  skipping: Set(library.extensions.compactMap(\.sourceId))).map(\.id) == [idB])
check("import: library icon lookup", library.iconURL(for: imported?.id ?? "x")?.lastPathComponent == "i48.png")

// MARK: - Now playing

func nowPlayingLine(_ object: [String: Any]) -> Data {
    (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
}

let freshPayload: [String: Any] = [
    "title": "Song", "artist": "Artist", "album": "Album",
    "duration": 200, "elapsedTime": 10, "playing": true,
    "timestamp": "2026-11-25T10:00:00Z", "artworkData": "aGVsbG8=",
    "bundleIdentifier": "com.foo", "parentApplicationBundleIdentifier": "com.spotify.client",
]
let fresh = NowPlayingStream.apply(nowPlayingLine(["type": "data", "diff": false, "payload": freshPayload]), to: nil)
check("nowplaying: fresh line fills every field",
      fresh?.bundleId == "com.spotify.client" && fresh?.title == "Song" && fresh?.artist == "Artist"
      && fresh?.album == "Album" && fresh?.duration == 200 && fresh?.elapsed == 10
      && fresh?.isPlaying == true && fresh?.timestamp != nil && fresh?.artwork == Data("hello".utf8))

let noParent = NowPlayingStream.apply(nowPlayingLine(["type": "data", "diff": false, "payload": [
    "title": "Song", "bundleIdentifier": "com.apple.Music",
    "parentApplicationBundleIdentifier": NSNull(),
]]), to: nil)
check("nowplaying: parent null falls back to bundleIdentifier", noParent?.bundleId == "com.apple.Music")

let diffed = NowPlayingStream.apply(nowPlayingLine(["type": "data", "diff": true, "payload": ["playing": false]]), to: fresh)
check("nowplaying: diff changes only playing and keeps title",
      diffed?.isPlaying == false && diffed?.title == "Song" && diffed?.artist == "Artist"
      && diffed?.bundleId == "com.spotify.client")

let cleared = NowPlayingStream.apply(nowPlayingLine(["type": "data", "diff": true, "payload": ["artist": NSNull()]]), to: fresh)
check("nowplaying: diff null clears artist", cleared?.artist == "" && cleared?.title == "Song")

check("nowplaying: empty payload means nothing playing",
      NowPlayingStream.apply(nowPlayingLine(["type": "data", "payload": [:]]), to: fresh) == nil)
check("nowplaying: error line leaves state unchanged",
      NowPlayingStream.apply(nowPlayingLine(["type": "error"]), to: fresh) == fresh)
check("nowplaying: garbage bytes leave state unchanged",
      NowPlayingStream.apply(Data([0xFF, 0x00, 0x01]), to: fresh) == fresh)
check("nowplaying: empty title means nothing playing",
      NowPlayingStream.apply(nowPlayingLine(["type": "data", "payload": ["title": ""]]), to: nil) == nil)
check("nowplaying: base64 artwork decoded",
      NowPlayingStream.apply(nowPlayingLine(["type": "data", "payload": [
          "title": "Song", "artworkData": "aGVsbG8=",
      ]]), to: nil)?.artwork == Data("hello".utf8))

let elapsedNow = Date(timeIntervalSince1970: 1_000_000)
var elapsedInfo = NowPlayingInfo(title: "Song")
elapsedInfo.duration = 20
elapsedInfo.elapsed = 10
elapsedInfo.timestamp = elapsedNow.addingTimeInterval(-5)
elapsedInfo.isPlaying = true
check("nowplaying: elapsed adds time while playing", elapsedInfo.elapsed(at: elapsedNow) == 15)
elapsedInfo.isPlaying = false
check("nowplaying: elapsed stays still while paused", elapsedInfo.elapsed(at: elapsedNow) == 10)
elapsedInfo.isPlaying = true
elapsedInfo.elapsed = 19
check("nowplaying: elapsed clamps at duration", elapsedInfo.elapsed(at: elapsedNow) == 20)

let music = NowPlayingAppleScript.parse("playing|||Song|||Artist|||Album|||210,5|||12,25", app: .music)
check("nowplaying: Music parse (comma decimals)",
      music?.bundleId == "com.apple.Music" && music?.title == "Song" && music?.duration == 210.5
      && music?.elapsed == 12.25 && music?.isPlaying == true)
let spotify = NowPlayingAppleScript.parse("paused|||Track|||Art|||Alb|||210000|||12.5", app: .spotify)
check("nowplaying: Spotify parse (ms to seconds)",
      spotify?.bundleId == "com.spotify.client" && spotify?.duration == 210
      && spotify?.elapsed == 12.5 && spotify?.isPlaying == false)
check("nowplaying: stopped output means nothing playing",
      NowPlayingAppleScript.parse("stopped", app: .music) == nil)
check("nowplaying: wrong part count means nothing playing",
      NowPlayingAppleScript.parse("playing|||Song|||Artist|||Album|||200", app: .music) == nil)
let spotifySource = NowPlayingAppleScript.source(for: .spotify)
check("nowplaying: Spotify script targets Spotify without activating",
      spotifySource.contains("tell application \"Spotify\"") && !spotifySource.contains("activate"))

let npOne = NowPlayingStream.apply(Data(#"{"type":"data","diff":false,"payload":{"title":"T","duration":1,"elapsedTime":50,"playing":true}}"#.utf8), to: nil)
let npReset = NowPlayingStream.apply(Data(#"{"type":"data","diff":true,"payload":{"elapsedTime":0,"duration":true}}"#.utf8), to: npOne)
check("nowplaying: numbers 0 and 1 are numbers, not booleans (and true is not a number)",
      npOne?.duration == 1 && npReset?.elapsed == 0 && npReset?.duration == 1)

// MARK: - Battery

func batteryDescription(_ overrides: [String: Any] = [:]) -> [String: Any] {
    var description: [String: Any] = [
        "Type": "InternalBattery", "Is Present": true,
        "Current Capacity": 50, "Max Capacity": 100,
    ]
    for (key, value) in overrides { description[key] = value }
    return description
}

check("battery: 50 of 100 is 50 percent", BatteryReader.parse(batteryDescription())?.percent == 50)
check("battery: 3 of 4 is 75 percent",
      BatteryReader.parse(batteryDescription(["Current Capacity": 3, "Max Capacity": 4]))?.percent == 75)
check("battery: a UPS is not an internal battery",
      BatteryReader.parse(batteryDescription(["Type": "UPS"])) == nil)
check("battery: max capacity zero means unknown",
      BatteryReader.parse(batteryDescription(["Max Capacity": 0])) == nil)
check("battery: not present means unknown",
      BatteryReader.parse(batteryDescription(["Is Present": false])) == nil)
let charging = BatteryReader.parse(batteryDescription([
    "Is Charging": true, "Power Source State": "AC Power",
]))
check("battery: charging and AC flags",
      charging?.isCharging == true && charging?.onAC == true && charging?.percent == 50)
check("battery: over max clamps to 100",
      BatteryReader.parse(batteryDescription(["Current Capacity": 120]))?.percent == 100)

// MARK: - Calendar

let calNow = Date(timeIntervalSince1970: 1_780_000_000)
let calEndOfDay = calNow.addingTimeInterval(8 * 60 * 60)

func calItem(_ title: String, start: TimeInterval, end: TimeInterval,
             allDay: Bool = false) -> CalendarItem {
    CalendarItem(title: title, start: calNow.addingTimeInterval(start),
                 end: calNow.addingTimeInterval(end), isAllDay: allDay)
}

check("calendar: all-day events are skipped",
      CalendarPicker.pick([calItem("All Day", start: -3600, end: 3600, allDay: true)],
                          now: calNow, endOfDay: calEndOfDay) == nil)
check("calendar: ended events are skipped",
      CalendarPicker.pick([calItem("Ended", start: -7200, end: -60)],
                          now: calNow, endOfDay: calEndOfDay) == nil)
check("calendar: happening now beats a sooner upcoming event",
      CalendarPicker.pick([calItem("Soon", start: 300, end: 900),
                           calItem("Now A", start: -600, end: 600)],
                          now: calNow, endOfDay: calEndOfDay)?.title == "Now A")
check("calendar: earliest of several happening events wins",
      CalendarPicker.pick([calItem("Later", start: -60, end: 600),
                           calItem("Earlier", start: -600, end: 600)],
                          now: calNow, endOfDay: calEndOfDay)?.title == "Earlier")
check("calendar: earliest upcoming event chosen",
      CalendarPicker.pick([calItem("Later", start: 3600, end: 7200),
                           calItem("Earlier", start: 1800, end: 2400)],
                          now: calNow, endOfDay: calEndOfDay)?.title == "Earlier")
check("calendar: events after the end of today are ignored",
      CalendarPicker.pick([calItem("Tomorrow", start: 9 * 3600, end: 10 * 3600)],
                          now: calNow, endOfDay: calEndOfDay) == nil)
check("calendar: running event labelled Now",
      CalendarPicker.label(calItem("A", start: -600, end: 600), now: calNow) == "Now · A")
check("calendar: event in 24m30s labelled in 25m",
      CalendarPicker.label(calItem("B", start: 24 * 60 + 30, end: 3600), now: calNow) == "in 25m · B")
let farLabel = CalendarPicker.label(calItem("Dentist", start: 3 * 3600, end: 4 * 3600), now: calNow)
check("calendar: a 3 h-away event labelled with its time and title",
      farLabel.hasSuffix("Dentist") && !farLabel.hasPrefix("Now") && !farLabel.hasPrefix("in "))

// MARK: - Bookmarks (§15)

let bookmarksRoot = tempDir + "/bookmarks-test"
let bookmarksFile = bookmarksRoot + "/bookmarks.json"
let bookmarkStore = BookmarkStore(fileURL: URL(fileURLWithPath: bookmarksFile))
let addedBookmark = bookmarkStore.add(title: "Example", url: "https://example.com/page",
                                      favicon: Data("icon".utf8))
let reloadedStore = BookmarkStore(fileURL: URL(fileURLWithPath: bookmarksFile))
check("bookmarks: add then reload from disk",
      bookmarkStore.items.count == 1 && reloadedStore.items == bookmarkStore.items
      && reloadedStore.items.first?.title == "Example")

let duplicateBookmark = bookmarkStore.add(title: "Other", url: "HTTPS://Example.com/page/#frag",
                                          favicon: nil)
check("bookmarks: duplicate add returns the existing bookmark and keeps the count",
      duplicateBookmark.id == addedBookmark.id && duplicateBookmark.title == "Example"
      && bookmarkStore.items.count == 1)
check("bookmarks: a trailing slash is the same url",
      bookmarkStore.add(title: "x", url: "https://example.com/page/", favicon: nil).id == addedBookmark.id)

bookmarkStore.importItems([Bookmark(title: "Dev", url: nil, children: [
    Bookmark(title: "Inner", url: "https://inner.example/a"),
])])
check("bookmarks: contains finds a URL inside a folder",
      bookmarkStore.contains(url: "https://INNER.example/a/"))

let devFolder = bookmarkStore.items.first { $0.isFolder }
let innerBookmark = devFolder?.children?.first
if let innerId = innerBookmark?.id { bookmarkStore.remove(id: innerId) }
check("bookmarks: remove by id works inside a folder",
      devFolder != nil && innerBookmark != nil
      && bookmarkStore.items.first { $0.id == devFolder?.id }?.children?.isEmpty == true)

bookmarkStore.add(title: "Remove Me", url: "https://remove.example/x", favicon: nil)
bookmarkStore.remove(url: "https://remove.example/x/")
check("bookmarks: remove by url removes every match",
      !bookmarkStore.contains(url: "https://remove.example/x"))

let renameTarget = bookmarkStore.items.first { !$0.isFolder }
if let id = renameTarget?.id { bookmarkStore.rename(id: id, to: "Renamed") }
check("bookmarks: rename changes the title",
      bookmarkStore.items.first { !$0.isFolder }?.title == "Renamed")
let titleBeforeEmptyRename = bookmarkStore.items.first { !$0.isFolder }?.title
if let id = renameTarget?.id { bookmarkStore.rename(id: id, to: "   ") }
check("bookmarks: empty rename ignored",
      bookmarkStore.items.first { !$0.isFolder }?.title == titleBeforeEmptyRename)

bookmarkStore.add(title: "Two", url: "https://two.example/", favicon: nil)
bookmarkStore.add(title: "Three", url: "https://three.example/", favicon: nil)
let firstBookmarkId = bookmarkStore.items.first?.id
if let id = firstBookmarkId { bookmarkStore.move(id: id, to: 99) }
check("bookmarks: move clamps to the last position", bookmarkStore.items.last?.title == "Renamed")
if let id = firstBookmarkId { bookmarkStore.move(id: id, to: -5) }
check("bookmarks: move clamps to the first position", bookmarkStore.items.first?.title == "Renamed")

let corruptBookmarksPath = bookmarksRoot + "/corrupt.json"
try? Data("not json".utf8).write(to: URL(fileURLWithPath: corruptBookmarksPath))
check("bookmarks: a corrupt file loads as an empty store",
      BookmarkStore(fileURL: URL(fileURLWithPath: corruptBookmarksPath)).items.isEmpty)

let chromeBookmarksJSON = """
{"roots":{"bookmark_bar":{"children":[
  {"type":"url","name":"Site","url":"https://site.example/"},
  {"type":"url","name":"Script","url":"javascript:alert(1)"},
  {"type":"folder","name":"Nested","children":[
    {"type":"folder","name":"Inner","children":[
      {"type":"url","name":"Deep","url":"https://deep.example/d"}
    ]}
  ]},
  {"type":"folder","name":"Empty","children":[]},
  {"type":"url","name":"","url":"https://noname.example/path"}
]}}}
"""
let parsedChrome = ChromeBookmarksImport.parse(Data(chromeBookmarksJSON.utf8))
check("bookmarks: Chrome parse keeps http(s) urls, skips javascript:",
      parsedChrome.count == 3 && parsedChrome.contains { $0.url == "https://site.example/" }
      && !parsedChrome.contains { ($0.url ?? "").hasPrefix("javascript:") })
check("bookmarks: Chrome parse flattens nested folders",
      parsedChrome.first { $0.title == "Nested" }?.children?.map(\.url) == ["https://deep.example/d"])
check("bookmarks: Chrome parse drops empty folders",
      !parsedChrome.contains { $0.title == "Empty" })
check("bookmarks: Chrome parse uses the host for an empty name",
      parsedChrome.first { $0.url == "https://noname.example/path" }?.title == "noname.example")

let importStore = BookmarkStore(fileURL: URL(fileURLWithPath: bookmarksRoot + "/import.json"))
importStore.importItems([Bookmark(title: "Keep", url: nil, children: [
    Bookmark(title: "Existing", url: "https://keep.example/"),
])])
importStore.importItems([Bookmark(title: "Keep", url: nil, children: [
    Bookmark(title: "Existing again", url: "https://KEEP.example"),
    Bookmark(title: "New", url: "https://new.example/"),
])])
check("bookmarks: import skips duplicates and merges into a same-named folder",
      importStore.items.count == 1 && importStore.items.first?.title == "Keep"
      && importStore.items.first?.children?.map(\.title) == ["Existing", "New"])

let filesRoot = tempDir + "/bookmarks-files"
writeJSON(filesRoot + "/Google/Chrome/Local State",
          #"{"profile":{"info_cache":{"Default":{"name":"Personal"},"Profile 1":{"name":"Work"}}}}"#)
writeJSON(filesRoot + "/Google/Chrome/Default/Bookmarks", "{}")
writeJSON(filesRoot + "/Google/Chrome/Profile 1/Bookmarks", "{}")
let bookmarkFiles = ChromeBookmarksImport.files(appSupport: URL(fileURLWithPath: filesRoot))
check("bookmarks: files finds each profile's Bookmarks with its name",
      bookmarkFiles.count == 2
      && bookmarkFiles.contains { $0.label == "Chrome: Personal" && $0.url.lastPathComponent == "Bookmarks" }
      && bookmarkFiles.contains { $0.label == "Chrome: Work" })

// MARK: - Now playing: player list (§16)

let playersOut = Data(#"[{"title":"Lofi","artist":"Lit","playing":true,"bundleIdentifier":"com.apple.WebKit.GPU","parentApplicationBundleIdentifier":"com.apple.Safari"},{"title":"","playing":false},{"title":"Song","playing":false}]"#.utf8)
let players = NowPlayingStream.players(fromGetOutput: playersOut, bundleId: "com.brave.Browser")
check("nowplaying: get --bundle-id list → players (untitled dropped, parent app kept, id filled in)",
      players.count == 2 && players[0].bundleId == "com.apple.Safari" && players[0].isPlaying
      && players[1].bundleId == "com.brave.Browser" && players[1].title == "Song")
check("nowplaying: empty or bad get output → no players",
      NowPlayingStream.players(fromGetOutput: Data("[]".utf8), bundleId: "x").isEmpty
      && NowPlayingStream.players(fromGetOutput: Data("nope".utf8), bundleId: "x").isEmpty)

// MARK: - Month grid

var monthCal = Calendar(identifier: .gregorian)
monthCal.timeZone = TimeZone(identifier: "UTC")!
monthCal.locale = Locale(identifier: "en_US_POSIX")
monthCal.firstWeekday = 1

func gridDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    monthCal.date(from: DateComponents(year: year, month: month, day: day,
                                       hour: hour, minute: minute))!
}

let november2026 = gridDate(2026, 11, 1)
let gridToday = gridDate(2026, 11, 15, 12, 0)
let novemberWeeks = MonthGrid.weeks(of: november2026, today: gridToday, calendar: monthCal)
check("monthgrid: November 2026 is 6 rows of 7 starting Sun 1 Nov",
      novemberWeeks.count == 6 && novemberWeeks.allSatisfy { $0.count == 7 }
      && novemberWeeks.first?.first?.date == november2026
      && novemberWeeks.last?.last?.date == gridDate(2026, 12, 12))
check("monthgrid: 1 Dec–12 Dec are trailing days outside the month",
      novemberWeeks.flatMap { $0 }.filter { !$0.inMonth }.map(\.date)
      == (1...12).map { gridDate(2026, 12, $0) })
check("monthgrid: isToday only on the given today",
      novemberWeeks.flatMap { $0 }.filter(\.isToday).map(\.date) == [gridDate(2026, 11, 15)])

var mondayFirstCal = monthCal
mondayFirstCal.firstWeekday = 2
let mondayFirstWeeks = MonthGrid.weeks(of: november2026, today: gridToday, calendar: mondayFirstCal)
check("monthgrid: Monday-first November 2026 starts Mon 26 Oct",
      mondayFirstWeeks.count == 6 && mondayFirstWeeks.allSatisfy { $0.count == 7 }
      && mondayFirstWeeks.first?.first?.date == gridDate(2026, 10, 26))

check("monthgrid: shift by -1 from Jan 2027 is Dec 2026",
      MonthGrid.shift(gridDate(2027, 1, 1), by: -1, calendar: monthCal) == gridDate(2026, 12, 1))
check("monthgrid: shift by +1 from Dec 2026 is Jan 2027",
      MonthGrid.shift(gridDate(2026, 12, 1), by: 1, calendar: monthCal) == gridDate(2027, 1, 1))
check("monthgrid: monthStart of 25 Nov 18:00 is 1 Nov 00:00",
      MonthGrid.monthStart(gridDate(2026, 11, 25, 18, 0), calendar: monthCal) == november2026)
check("monthgrid: title is November 2026",
      MonthGrid.title(of: november2026, calendar: monthCal) == "November 2026")

let gridRangeStart = gridDate(2026, 11, 10)
let gridRangeEnd = gridDate(2026, 11, 14)
let overnightEvent = DayEvent(id: "overnight", title: "Overnight",
                              start: gridDate(2026, 11, 10, 22, 0),
                              end: gridDate(2026, 11, 11, 2, 0), isAllDay: false)
let tillMidnightEvent = DayEvent(id: "midnight", title: "Till midnight",
                                 start: gridDate(2026, 11, 11, 9, 0),
                                 end: gridDate(2026, 11, 12, 0, 0), isAllDay: false)
let zeroLengthEvent = DayEvent(id: "zero", title: "Zero",
                               start: gridDate(2026, 11, 12, 12, 0),
                               end: gridDate(2026, 11, 12, 12, 0), isAllDay: false)
let outsideEvent = DayEvent(id: "outside", title: "Outside",
                            start: gridDate(2026, 11, 20, 9, 0),
                            end: gridDate(2026, 11, 20, 10, 0), isAllDay: false)
let allDayEvent = DayEvent(id: "allday", title: "Holiday",
                           start: gridDate(2026, 11, 12),
                           end: gridDate(2026, 11, 13), isAllDay: true)
let eightAEvent = DayEvent(id: "eight-a", title: "A",
                           start: gridDate(2026, 11, 12, 8, 0),
                           end: gridDate(2026, 11, 12, 8, 30), isAllDay: false)
let eightBEvent = DayEvent(id: "eight-b", title: "B",
                           start: gridDate(2026, 11, 12, 8, 0),
                           end: gridDate(2026, 11, 12, 8, 45), isAllDay: false)
let nineEvent = DayEvent(id: "nine", title: "Nine",
                         start: gridDate(2026, 11, 12, 9, 0),
                         end: gridDate(2026, 11, 12, 10, 0), isAllDay: false)
let gridByDay = MonthGrid.byDay([overnightEvent, tillMidnightEvent, zeroLengthEvent,
                                 outsideEvent, allDayEvent, eightAEvent, eightBEvent, nineEvent],
                                rangeStart: gridRangeStart, rangeEnd: gridRangeEnd,
                                calendar: monthCal)
check("monthgrid: byDay puts a 22:00–02:00 event on both days",
      gridByDay[gridDate(2026, 11, 10)]?.map(\.id) == ["overnight"]
      && gridByDay[gridDate(2026, 11, 11)]?.map(\.id) == ["overnight", "midnight"])
check("monthgrid: byDay keeps a 09:00–00:00 event on its own day only",
      gridByDay[gridDate(2026, 11, 11)]?.contains { $0.id == "midnight" } == true
      && gridByDay[gridDate(2026, 11, 12)]?.contains { $0.id == "midnight" } == false)
check("monthgrid: byDay keeps a zero-length event on its start day",
      gridByDay[gridDate(2026, 11, 12)]?.contains { $0.id == "zero" } == true)
check("monthgrid: byDay drops events outside the range",
      gridByDay.values.flatMap { $0 }.allSatisfy { $0.id != "outside" })
check("monthgrid: byDay orders all-day, then start, then title",
      gridByDay[gridDate(2026, 11, 12)]?.map(\.title) == ["Holiday", "A", "B", "Nine", "Zero"])

let morningEvent = DayEvent(id: "morning", title: "Morning",
                            start: gridDate(2026, 11, 11, 9, 0),
                            end: gridDate(2026, 11, 11, 10, 30), isAllDay: false)
check("monthgrid: timeRange shows start and end on one day",
      MonthGrid.timeRange(morningEvent, on: gridDate(2026, 11, 11), calendar: monthCal)
      == "9:00 AM – 10:30 AM")
check("monthgrid: timeRange of an overnight event on day one is From",
      MonthGrid.timeRange(overnightEvent, on: gridDate(2026, 11, 10), calendar: monthCal)
      == "From 10:00 PM")
check("monthgrid: timeRange of an overnight event on day two is Until",
      MonthGrid.timeRange(overnightEvent, on: gridDate(2026, 11, 11), calendar: monthCal)
      == "Until 2:00 AM")
check("monthgrid: timeRange of an all-day event is All day",
      MonthGrid.timeRange(allDayEvent, on: gridDate(2026, 11, 12), calendar: monthCal)
      == "All day")
let threeDayEvent = DayEvent(id: "trip", title: "Trip",
                             start: gridDate(2026, 11, 10, 9, 0),
                             end: gridDate(2026, 11, 13, 17, 0), isAllDay: false)
check("monthgrid: timeRange of a 3-day event's middle day is All day",
      MonthGrid.timeRange(threeDayEvent, on: gridDate(2026, 11, 11), calendar: monthCal)
      == "All day")

// MARK: - Attention pop-up timing (§17)

let popT0 = Date(timeIntervalSince1970: 1_000_000)
var popup = AttentionPopupTimer()
popup.popUp(at: popT0)
check("popup: untouched → no collapse before 4 s", !popup.fire(at: popT0.addingTimeInterval(3.9), pointerOverNotch: false))
check("popup: untouched → collapse at 4 s", popup.fire(at: popT0.addingTimeInterval(4), pointerOverNotch: false))
popup = AttentionPopupTimer(); popup.popUp(at: popT0); popup.enterBar()
check("popup: pointer on the bar → never collapses", !popup.fire(at: popT0.addingTimeInterval(60), pointerOverNotch: false) && popup.isEngaged)
popup.leaveBar(at: popT0.addingTimeInterval(10))
check("popup: left the bar → no collapse before 2 s", !popup.fire(at: popT0.addingTimeInterval(11.9), pointerOverNotch: false))
check("popup: left the bar → collapse at 2 s", popup.fire(at: popT0.addingTimeInterval(12), pointerOverNotch: false))
popup = AttentionPopupTimer(); popup.popUp(at: popT0); popup.enterBar(); popup.leaveBar(at: popT0.addingTimeInterval(1)); popup.enterBar()
check("popup: coming back to the bar cancels the 2 s", !popup.fire(at: popT0.addingTimeInterval(5), pointerOverNotch: false) && popup.pointerOnBar)
popup = AttentionPopupTimer(); popup.popUp(at: popT0)
check("popup: pointer elsewhere over the notch → stays open and lets go",
      !popup.fire(at: popT0.addingTimeInterval(4), pointerOverNotch: true) && !popup.isEngaged)
var idle = AttentionPopupTimer(); idle.enterBar()
check("popup: bar hover without a pop-up does nothing", !idle.isEngaged)
// §40: both times come from Settings (1–30 s).
popup = AttentionPopupTimer(); popup.popUp(at: popT0, stay: 10, afterLeaving: 5)
check("popup §40: stays 10 s → no collapse at 9.9 s", !popup.fire(at: popT0.addingTimeInterval(9.9), pointerOverNotch: false))
check("popup §40: stays 10 s → collapse at 10 s", popup.fire(at: popT0.addingTimeInterval(10), pointerOverNotch: false))
popup = AttentionPopupTimer(); popup.popUp(at: popT0, stay: 10, afterLeaving: 5); popup.enterBar(); popup.leaveBar(at: popT0.addingTimeInterval(20))
check("popup §40: after leaving 5 s → no collapse at 4.9 s", !popup.fire(at: popT0.addingTimeInterval(24.9), pointerOverNotch: false))
check("popup §40: after leaving 5 s → collapse at 5 s", popup.fire(at: popT0.addingTimeInterval(25), pointerOverNotch: false))
check("popup §40: Settings value kept to 1–30 s",
      AttentionPopupTimer.seconds(0) == 1 && AttentionPopupTimer.seconds(4) == 4 && AttentionPopupTimer.seconds(99) == 30)

// MARK: - Finish alerts (§11)

func faAlert(_ key: String, _ agent: String, _ source: String, _ worked: TimeInterval) -> FinishAlert {
    FinishAlert(id: UUID(), sessionKey: key, agentName: agent, source: source, worked: worked)
}

let faT0 = Date(timeIntervalSince1970: 2_000_000)
var faQueue = FinishAlertQueue()
faQueue.add(faAlert("claude:a", "Claude", "claude", 4), now: faT0)
check("finish: short work ignored",
      faQueue.current == nil && faQueue.pending.isEmpty && faQueue.currentSince == nil)

faQueue.add(faAlert("claude:a", "Claude", "claude", 252), now: faT0)
check("finish: first alert becomes current",
      faQueue.current?.sessionKey == "claude:a" && faQueue.currentSince == faT0)

faQueue.add(faAlert("opencode:b", "OpenCode", "opencode", 45), now: faT0.addingTimeInterval(1))
check("finish: second waits",
      faQueue.current?.sessionKey == "claude:a"
      && faQueue.pending.map(\.sessionKey) == ["opencode:b"])

check("finish: tick before 4 s keeps the first",
      faQueue.tick(now: faT0.addingTimeInterval(3.9))?.sessionKey == "claude:a")
check("finish: at 4 s promotes the second",
      faQueue.tick(now: faT0.addingTimeInterval(4))?.sessionKey == "opencode:b")
check("finish: at 8 s the queue is empty",
      faQueue.tick(now: faT0.addingTimeInterval(8)) == nil && faQueue.current == nil)

var faDup = FinishAlertQueue()
let faDupAlert = faAlert("claude:dup", "Claude", "claude", 10)
faDup.add(faDupAlert, now: faT0)
faDup.add(faAlert("claude:dup", "Claude", "claude", 20), now: faT0.addingTimeInterval(1))
check("finish: same sessionKey twice → one alert",
      faDup.current?.id == faDupAlert.id && faDup.pending.isEmpty)

var faDismiss = FinishAlertQueue()
faDismiss.add(faAlert("claude:d1", "Claude", "claude", 10), now: faT0)
faDismiss.add(faAlert("opencode:d2", "OpenCode", "opencode", 10), now: faT0)
faDismiss.dismissCurrent(now: faT0.addingTimeInterval(0.5))
check("finish: dismiss promotes the next immediately",
      faDismiss.current?.sessionKey == "opencode:d2"
      && faDismiss.currentSince == faT0.addingTimeInterval(0.5))

check("finish: duration 0 → 0s", FinishAlertText.duration(0) == "0s")
check("finish: duration 45 → 45s", FinishAlertText.duration(45) == "45s")
check("finish: duration 252 → 4m 12s", FinishAlertText.duration(252) == "4m 12s")
check("finish: duration 3780 → 1h 03m", FinishAlertText.duration(3780) == "1h 03m")
check("finish: duration 59.6 rounds down to 59s", FinishAlertText.duration(59.6) == "59s")

check("finish: label text",
      FinishAlertText.label(faAlert("claude:l", "Claude", "claude", 252)) == "Claude done · 4m 12s")

import ImageIO
// MARK: - Visualizer (§13)

func vzMakePNG(r: UInt8, g: UInt8, b: UInt8, width: Int = 4, height: Int = 4) -> Data? {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bytesPerPixel = 4
    let bytesPerRow = width * bytesPerPixel
    var pixels = [UInt8](repeating: 0, count: width * height * bytesPerPixel)
    for i in 0..<(width * height) {
        let offset = i * bytesPerPixel
        pixels[offset] = r
        pixels[offset + 1] = g
        pixels[offset + 2] = b
        pixels[offset + 3] = 255
    }
    guard let context = CGContext(
        data: &pixels,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: bytesPerRow,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ), let image = context.makeImage() else {
        return nil
    }
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, "public.png" as CFString, 1, nil) else {
        return nil
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { return nil }
    return data as Data
}

func vzBrightness(hex: String) -> Double? {
    guard hex.count == 7, hex.first == "#" else { return nil }
    let values = Array(hex.dropFirst())
    guard values.count == 6 else { return nil }
    func component(_ start: Int) -> Double? {
        let pair = String(values[start..<(start + 2)])
        guard let intValue = Int(pair, radix: 16) else { return nil }
        return Double(intValue) / 255.0
    }
    guard let r = component(0), let g = component(2), let b = component(4) else { return nil }
    let maxV = max(r, max(g, b))
    let minV = min(r, min(g, b))
    return maxV == 0 ? 0 : (maxV + minV) / 2.0 <= 0 ? 0 : maxV
}

if let vzRedPNG = vzMakePNG(r: 255, g: 0, b: 0) {
    check("visualizer: solid red 4x4 PNG -> #FF0000", ArtworkTint.hex(vzRedPNG) == "#FF0000")
} else {
    check("visualizer: solid red 4x4 PNG -> #FF0000", false, "failed to build PNG")
}

if let vzDarkBluePNG = vzMakePNG(r: 0, g: 0, b: 40) {
    let vzDarkBlueHex = ArtworkTint.hex(vzDarkBluePNG)
    let vzDarkBlueBrightness = vzDarkBlueHex.flatMap(vzBrightness) ?? -1
    let vzDarkBlueIsBlueDominant: Bool = {
        guard let hex = vzDarkBlueHex, hex.count == 7 else { return false }
        let chars = Array(hex.dropFirst())
        let r = Int(String(chars[0...1]), radix: 16) ?? 0
        let g = Int(String(chars[2...3]), radix: 16) ?? 0
        let b = Int(String(chars[4...5]), radix: 16) ?? 0
        return b > r && b > g
    }()
    check("visualizer: dark blue brightened and still blue-dominant",
          vzDarkBlueHex != nil && vzDarkBlueBrightness >= 0.55 && vzDarkBlueIsBlueDominant,
          vzDarkBlueHex ?? "nil")
} else {
    check("visualizer: dark blue brightened and still blue-dominant", false, "failed to build PNG")
}

check("visualizer: garbage data -> nil", ArtworkTint.hex(Data([0x00, 0x01, 0x02, 0x03])) == nil)

let vzHeightsT0 = VisualizerBars.heights(count: 4, t: 0, playing: true)
let vzHeightsT025 = VisualizerBars.heights(count: 4, t: 0.25, playing: true)
let vzHeightsRepeat = VisualizerBars.heights(count: 4, t: 0, playing: true)
let vzHeightsPaused = VisualizerBars.heights(count: 4, t: 0.25, playing: false)
check("visualizer: heights count = 4", vzHeightsT0.count == 4)
check("visualizer: heights within 0.15...1.0", vzHeightsT0.allSatisfy { $0 >= 0.15 && $0 <= 1.0 } && vzHeightsT025.allSatisfy { $0 >= 0.15 && $0 <= 1.0 })
check("visualizer: heights change between t=0 and t=0.25", vzHeightsT0 != vzHeightsT025)
check("visualizer: heights repeatable for same t", vzHeightsT0 == vzHeightsRepeat)
check("visualizer: heights all 0.15 when not playing", vzHeightsPaused == [0.15, 0.15, 0.15, 0.15])

// MARK: - File shelf (§12)

let shelfRoot = tempDir + "/shelf-test"
let shelfFile = shelfRoot + "/shelf.json"
let shelfManager = FileManager.default
try? shelfManager.createDirectory(atPath: shelfRoot, withIntermediateDirectories: true)
let shelfPathA = shelfRoot + "/alpha.txt"
let shelfPathB = shelfRoot + "/beta.txt"
try? Data("a".utf8).write(to: URL(fileURLWithPath: shelfPathA))
try? Data("b".utf8).write(to: URL(fileURLWithPath: shelfPathB))
let shelfURLs = [URL(fileURLWithPath: shelfPathA), URL(fileURLWithPath: shelfPathB)]

let shelfStore = ShelfStore(fileURL: URL(fileURLWithPath: shelfFile))
shelfStore.add(shelfURLs, now: Date(timeIntervalSince1970: 1_000))
let shelfReloaded = ShelfStore(fileURL: URL(fileURLWithPath: shelfFile))
check("shelf: add two files then reload from disk",
      shelfStore.items.count == 2 && shelfReloaded.items == shelfStore.items
      && shelfReloaded.items.map(\.path) == [shelfPathA, shelfPathB]
      && shelfReloaded.items.first?.name == "alpha.txt")

shelfStore.add([URL(fileURLWithPath: shelfPathA)], now: Date(timeIntervalSince1970: 2_000))
check("shelf: adding the same path again is skipped",
      shelfStore.items.count == 2 && shelfStore.items.first?.addedAt == Date(timeIntervalSince1970: 1_000))

let shelfBulkDir = shelfRoot + "/bulk"
try? shelfManager.createDirectory(atPath: shelfBulkDir, withIntermediateDirectories: true)
var shelfBulkURLs: [URL] = []
for shelfIndex in 0..<34 {
    let shelfBulkPath = shelfBulkDir + "/f\(shelfIndex).txt"
    try? Data("x".utf8).write(to: URL(fileURLWithPath: shelfBulkPath))
    shelfBulkURLs.append(URL(fileURLWithPath: shelfBulkPath))
}
shelfStore.add(shelfBulkURLs, now: Date(timeIntervalSince1970: 3_000))
check("shelf: capped at 30 by dropping the oldest",
      shelfStore.items.count == 30
      && shelfStore.items.first?.path == shelfBulkDir + "/f4.txt"
      && shelfStore.items.last?.path == shelfBulkDir + "/f33.txt"
      && !shelfStore.items.contains { $0.path == shelfPathA })
check("shelf: the cap is saved to disk",
      ShelfStore(fileURL: URL(fileURLWithPath: shelfFile)).items.count == 30)

let shelfRemoveID = shelfStore.items.first?.id
if let shelfID = shelfRemoveID { shelfStore.remove(id: shelfID) }
check("shelf: remove drops just that item",
      shelfStore.items.count == 29 && !(shelfStore.items.contains { $0.id == shelfRemoveID })
      && ShelfStore(fileURL: URL(fileURLWithPath: shelfFile)).items.count == 29)

shelfStore.clear()
check("shelf: clear empties the shelf on disk too",
      shelfStore.items.isEmpty && ShelfStore(fileURL: URL(fileURLWithPath: shelfFile)).items.isEmpty)

let shelfRefreshFile = shelfRoot + "/refresh.json"
let shelfKeepPath = shelfRoot + "/keep.txt"
let shelfGonePath = shelfRoot + "/gone.txt"
let shelfOldPath = shelfRoot + "/before-rename.txt"
let shelfNewPath = shelfRoot + "/after-rename.txt"
for shelfOnePath in [shelfKeepPath, shelfGonePath, shelfOldPath] {
    try? Data("x".utf8).write(to: URL(fileURLWithPath: shelfOnePath))
}
let shelfRefreshStore = ShelfStore(fileURL: URL(fileURLWithPath: shelfRefreshFile))
shelfRefreshStore.add([shelfKeepPath, shelfGonePath, shelfOldPath].map { URL(fileURLWithPath: $0) },
                      now: Date(timeIntervalSince1970: 4_000))
try? shelfManager.removeItem(atPath: shelfGonePath)
try? shelfManager.moveItem(atPath: shelfOldPath, toPath: shelfNewPath)
let shelfDropped = shelfRefreshStore.refresh()
check("shelf: refresh drops a deleted file and follows a rename",
      shelfDropped == 1
      && shelfRefreshStore.items.map(\.path) == [shelfKeepPath, shelfNewPath]
      && ShelfStore(fileURL: URL(fileURLWithPath: shelfRefreshFile)).items.map(\.path) == [shelfKeepPath, shelfNewPath])

let shelfDirFile = shelfRoot + "/dirs.json"
let shelfDirStore = ShelfStore(fileURL: URL(fileURLWithPath: shelfDirFile))
shelfDirStore.add([URL(fileURLWithPath: shelfRoot, isDirectory: true)], now: Date(timeIntervalSince1970: 5_000))
check("shelf: directories can be added",
      shelfDirStore.items.count == 1 && shelfDirStore.items.first?.name == "shelf-test")

let shelfCorruptFile = shelfRoot + "/corrupt.json"
try? Data("not json {{".utf8).write(to: URL(fileURLWithPath: shelfCorruptFile))
let shelfCorruptStore = ShelfStore(fileURL: URL(fileURLWithPath: shelfCorruptFile))
check("shelf: corrupt JSON → empty shelf", shelfCorruptStore.items.isEmpty)

check("shelf: shellQuoted single-quotes for a POSIX shell",
      ShelfStore.shellQuoted("/tmp/it's here") == "'/tmp/it'\\''s here'"
      && ShelfStore.shellQuoted("/tmp/plain") == "'/tmp/plain'")

// MARK: - Calendar item: no events (§20)

check("calendar: no access → \"Calendar off\"", CalendarPicker.emptyLabel(eventsToday: 3, hasAccess: false) == "Calendar off")
check("calendar: nothing today → \"No events today\"", CalendarPicker.emptyLabel(eventsToday: 0, hasAccess: true) == "No events today")
check("calendar: today's events over → \"No more events today\"", CalendarPicker.emptyLabel(eventsToday: 2, hasAccess: true) == "No more events today")

// MARK: - Screen choice (§22)

let scA = ScreenInfo(uuid: "A", name: "Built-in",
                     frame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
                     isBuiltin: true, isMain: true)
let scANotMain = ScreenInfo(uuid: "A", name: "Built-in",
                            frame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
                            isBuiltin: true, isMain: false)
let scB = ScreenInfo(uuid: "B", name: "External",
                     frame: CGRect(x: 1728, y: 0, width: 2560, height: 1440),
                     isBuiltin: false, isMain: false)
let scBOnly = ScreenInfo(uuid: "B", name: "External",
                         frame: CGRect(x: 1728, y: 0, width: 2560, height: 1440),
                         isBuiltin: false, isMain: true)
let scScreens = [scA, scB]

check("screens: builtin mode → built-in screen",
      ScreenChoice.target(mode: .builtin, screens: scScreens, pointer: .zero, current: nil) == "A")
check("screens: builtin mode, lid closed (B only, B main) → B",
      ScreenChoice.target(mode: .builtin, screens: [scBOnly], pointer: .zero, current: nil) == "B")
check("screens: main mode with B main → B",
      ScreenChoice.target(mode: .main, screens: [scANotMain, scBOnly], pointer: .zero, current: nil) == "B")

check("screens: follow pointer (2000,500) → B",
      ScreenChoice.target(mode: .followPointer, screens: scScreens,
                          pointer: CGPoint(x: 2000, y: 500), current: "A") == "B")
check("screens: follow pointer (100,100) → A",
      ScreenChoice.target(mode: .followPointer, screens: scScreens,
                          pointer: CGPoint(x: 100, y: 100), current: "B") == "A")
check("screens: follow pointer in no screen → current",
      ScreenChoice.target(mode: .followPointer, screens: scScreens,
                          pointer: CGPoint(x: -500, y: -500), current: "B") == "B")
check("screens: follow pointer in no screen, current gone → builtin rule",
      ScreenChoice.target(mode: .followPointer, screens: scScreens,
                          pointer: CGPoint(x: -500, y: -500), current: "Z") == "A")
check("screens: follow pointer on B's right edge → B",
      ScreenChoice.target(mode: .followPointer, screens: scScreens,
                          pointer: CGPoint(x: 4288, y: 500), current: "A") == "B")
check("screens: follow pointer on B's top edge → B",
      ScreenChoice.target(mode: .followPointer, screens: scScreens,
                          pointer: CGPoint(x: 2000, y: 1440), current: "A") == "B")
check("screens: empty screens → nil",
      ScreenChoice.target(mode: .builtin, screens: [], pointer: .zero, current: nil) == nil)

check("screens: display(B) → B",
      ScreenChoice.target(mode: .display("B"), screens: scScreens, pointer: .zero, current: nil) == "B")
check("screens: display(B) with B unplugged → A (builtin rule)",
      ScreenChoice.target(mode: .display("B"), screens: [scA], pointer: .zero, current: nil) == "A")

check("screens: storage round-trips all four kinds",
      NotchScreenMode.builtin.storage == "builtin"
      && NotchScreenMode.main.storage == "main"
      && NotchScreenMode.followPointer.storage == "followPointer"
      && NotchScreenMode.display("XYZ").storage == "display:XYZ"
      && NotchScreenMode(storage: "builtin") == .builtin
      && NotchScreenMode(storage: "main") == .main
      && NotchScreenMode(storage: "followPointer") == .followPointer
      && NotchScreenMode(storage: "display:XYZ") == .display("XYZ"))
check("screens: empty and unknown storage → nil",
      NotchScreenMode(storage: "") == nil && NotchScreenMode(storage: "nonsense") == nil)

let scPillA = ScreenChoice.pretendNotchSize(menuBarHeight: 24, reference: CGSize(width: 200, height: 38))
check("screens: pretendNotchSize(24, 200×38) → 126×24", scPillA == CGSize(width: 126, height: 24))
let scPillB = ScreenChoice.pretendNotchSize(menuBarHeight: 37, reference: nil)
check("screens: pretendNotchSize(37, nil) → 214×37", scPillB == CGSize(width: 214, height: 37))
let scPillC = ScreenChoice.pretendNotchSize(menuBarHeight: 20, reference: nil)
check("screens: pretendNotchSize(20, nil) → 139×24", scPillC == CGSize(width: 139, height: 24))
let scPillD = ScreenChoice.pretendNotchSize(menuBarHeight: 30, reference: CGSize(width: 200, height: 0))
check("screens: pretendNotchSize(30, 200×0) → 173×30", scPillD == CGSize(width: 173, height: 30))

let scT0 = Date(timeIntervalSinceReferenceDate: 0)
var scFollower = ScreenFollower()
let scFollowFirst = scFollower.update(target: "B", current: "A", now: scT0)
let scFollow03 = scFollower.update(target: "B", current: "A", now: scT0.addingTimeInterval(0.3))
let scFollow04 = scFollower.update(target: "B", current: "A", now: scT0.addingTimeInterval(0.4))
let scFollow05 = scFollower.update(target: "B", current: "A", now: scT0.addingTimeInterval(0.5))
check("screens: follower B for 0.3 s → nil, at 0.4 s → B, then nil again",
      scFollowFirst == nil && scFollow03 == nil && scFollow04 == "B" && scFollow05 == nil)

var scFlicker = ScreenFollower()
_ = scFlicker.update(target: "B", current: "A", now: scT0)
_ = scFlicker.update(target: "A", current: "A", now: scT0.addingTimeInterval(0.2))
_ = scFlicker.update(target: "B", current: "A", now: scT0.addingTimeInterval(0.3))
let scFlickBefore = scFlicker.update(target: "B", current: "A", now: scT0.addingTimeInterval(0.5))
let scFlickAt = scFlicker.update(target: "B", current: "A", now: scT0.addingTimeInterval(0.75))
check("screens: flicking B→A→B resets the dwell timer",
      scFlickBefore == nil && scFlickAt == "B")

var scSameFollower = ScreenFollower()
_ = scSameFollower.update(target: "B", current: "A", now: scT0)
let scSameResult = scSameFollower.update(target: "A", current: "A", now: scT0.addingTimeInterval(0.5))
check("screens: target == current → nil and candidate cleared",
      scSameResult == nil && scSameFollower.candidate == nil)

// MARK: - Agents bar jump label (§23)

var claudeAppSessions: [AgentSession] = []
AgentSessionReducer.apply(BridgeEnvelope(
    source: "claude", clientKind: "claude", event: "SessionStart",
    expectsResponse: false, cwd: "/tmp", sessionId: "claude-app-1", tty: nil,
    terminalBundleId: "com.anthropic.claudefordesktop", payload: .object([:])
), to: &claudeAppSessions)
check("reducer: Claude's desktop app is named \"Claude\", not \"claudefordesktop\"",
      claudeAppSessions.first?.terminalDisplayName == "Claude")

// MARK: - Closed notch fit (§24)

let cfCamera = CGSize(width: 189, height: 32)

let cfCam1 = ClosedNotchFit.size(ClosedNotchInput(
    hasCameraNotch: true, cameraNotch: cfCamera, menuBarHeight: 34,
    standardMenuBarHeight: 24, referenceNotch: nil,
    widthOverride: 0, heightOverride: 0))
check("closedfit: camera 189×32, menu bar 34 → 189×32",
      cfCam1 == CGSize(width: 189, height: 32))

let cfCam2 = ClosedNotchFit.size(ClosedNotchInput(
    hasCameraNotch: true, cameraNotch: cfCamera, menuBarHeight: 34,
    standardMenuBarHeight: 24, referenceNotch: nil,
    widthOverride: 0, heightOverride: 40))
check("closedfit: camera, height override 40, menu bar 34 → 189×34",
      cfCam2 == CGSize(width: 189, height: 34))

let cfCam3 = ClosedNotchFit.size(ClosedNotchInput(
    hasCameraNotch: true, cameraNotch: cfCamera, menuBarHeight: 34,
    standardMenuBarHeight: 24, referenceNotch: nil,
    widthOverride: 150, heightOverride: 0))
check("closedfit: camera, width override 150 → width 189",
      cfCam3 == CGSize(width: 189, height: 32))

let cfCam4 = ClosedNotchFit.size(ClosedNotchInput(
    hasCameraNotch: true, cameraNotch: cfCamera, menuBarHeight: 34,
    standardMenuBarHeight: 24, referenceNotch: nil,
    widthOverride: 250, heightOverride: 0))
check("closedfit: camera, width override 250 → width 250",
      cfCam4 == CGSize(width: 250, height: 32))

let cfPlain1 = ClosedNotchFit.size(ClosedNotchInput(
    hasCameraNotch: false, cameraNotch: .zero, menuBarHeight: 24,
    standardMenuBarHeight: 24, referenceNotch: cfCamera,
    widthOverride: 0, heightOverride: 0))
check("closedfit: no camera, menu bar 24, reference 189×32 → 142×24",
      cfPlain1 == CGSize(width: 142, height: 24))

let cfPlain2 = ClosedNotchFit.size(ClosedNotchInput(
    hasCameraNotch: false, cameraNotch: .zero, menuBarHeight: 0,
    standardMenuBarHeight: 24, referenceNotch: cfCamera,
    widthOverride: 0, heightOverride: 0))
check("closedfit: no camera, menu bar 0, standard 24 → height 24",
      cfPlain2.height == 24)

let cfPlain3 = ClosedNotchFit.size(ClosedNotchInput(
    hasCameraNotch: false, cameraNotch: .zero, menuBarHeight: 0,
    standardMenuBarHeight: 0, referenceNotch: cfCamera,
    widthOverride: 0, heightOverride: 0))
check("closedfit: no camera, standard 0 → height 24",
      cfPlain3.height == 24)

let cfPlain4 = ClosedNotchFit.size(ClosedNotchInput(
    hasCameraNotch: false, cameraNotch: .zero, menuBarHeight: 37,
    standardMenuBarHeight: 24, referenceNotch: nil,
    widthOverride: 0, heightOverride: 0))
check("closedfit: no camera, menu bar 37, reference nil → 214×37",
      cfPlain4 == CGSize(width: 214, height: 37))

let cfPlain5 = ClosedNotchFit.size(ClosedNotchInput(
    hasCameraNotch: false, cameraNotch: .zero, menuBarHeight: 24,
    standardMenuBarHeight: 24, referenceNotch: cfCamera,
    widthOverride: 0, heightOverride: 40))
check("closedfit: height override 40 on a 24 pt menu bar → height 24 and width 142",
      cfPlain5 == CGSize(width: 142, height: 24))

let cfPlain6 = ClosedNotchFit.size(ClosedNotchInput(
    hasCameraNotch: false, cameraNotch: .zero, menuBarHeight: 24,
    standardMenuBarHeight: 24, referenceNotch: cfCamera,
    widthOverride: 300, heightOverride: 0))
check("closedfit: no camera, width override 300 → 300 wide",
      cfPlain6.width == 300)

check("closedfit: sideZone(140, 1728, 189) → 140",
      ClosedNotchFit.sideZone(requested: 140, screenWidth: 1728, notchWidth: 189) == 140)
check("closedfit: sideZone(140, 1280, 142) → 140",
      ClosedNotchFit.sideZone(requested: 140, screenWidth: 1280, notchWidth: 142) == 140)
check("closedfit: sideZone(140, 1024, 200) → 103",
      ClosedNotchFit.sideZone(requested: 140, screenWidth: 1024, notchWidth: 200) == 103)
check("closedfit: sideZone(140, 300, 280) → 30",
      ClosedNotchFit.sideZone(requested: 140, screenWidth: 300, notchWidth: 280) == 30)

// MARK: - Release fixes (§39 D4 D5 D6)

var rfSessions: [AgentSession] = []
AgentSessionReducer.apply(envelope("SessionStart", session: "rf1"), to: &rfSessions)
let rfReq = envelope("PermissionRequest", session: "rf1", payload: ["tool_name": "Bash"])
AgentSessionReducer.apply(rfReq, to: &rfSessions)
check("release: shown request is not released", !AgentSessionReducer.isUnshownRequest(rfReq, in: rfSessions))

let rfUnshown = BridgeEnvelope(id: UUID(), source: "claude", clientKind: "claude", event: "PermissionRequest", expectsResponse: true, cwd: "/tmp/project", sessionId: nil, tty: nil, payload: .object([:]))
AgentSessionReducer.apply(rfUnshown, to: &rfSessions)
check("release: request without session_id is released", AgentSessionReducer.isUnshownRequest(rfUnshown, in: rfSessions))

let rfEmpty = BridgeEnvelope(id: UUID(), source: "claude", clientKind: "claude", event: "PermissionRequest", expectsResponse: true, cwd: "/tmp/project", sessionId: "", tty: nil, payload: .object([:]))
AgentSessionReducer.apply(rfEmpty, to: &rfSessions)
check("release: request with empty session_id is released", AgentSessionReducer.isUnshownRequest(rfEmpty, in: rfSessions))

check("release: event without a reply is never released", !AgentSessionReducer.isUnshownRequest(envelope("PreToolUse", session: "rf1"), in: rfSessions))

let rfCamHidden = ClosedNotchFit.size(ClosedNotchInput(
    hasCameraNotch: true, cameraNotch: cfCamera, menuBarHeight: 0,
    standardMenuBarHeight: 24, referenceNotch: nil,
    widthOverride: 0, heightOverride: 0))
check("closedfit: camera, hidden menu bar → camera height 32", rfCamHidden == CGSize(width: 189, height: 32))

let rfCamHiddenH40 = ClosedNotchFit.size(ClosedNotchInput(
    hasCameraNotch: true, cameraNotch: cfCamera, menuBarHeight: 0,
    standardMenuBarHeight: 24, referenceNotch: nil,
    widthOverride: 0, heightOverride: 40))
check("closedfit: camera, hidden menu bar, height override 40 → height 32", rfCamHiddenH40.height == 32)

let rfCamHiddenH28 = ClosedNotchFit.size(ClosedNotchInput(
    hasCameraNotch: true, cameraNotch: cfCamera, menuBarHeight: 0,
    standardMenuBarHeight: 24, referenceNotch: nil,
    widthOverride: 0, heightOverride: 28))
check("closedfit: camera, hidden menu bar, height override 28 → height 28", rfCamHiddenH28.height == 28)

check("opencap: requested 1100×700, screen 1728×1117 → 1100×700",
      ClosedNotchFit.cappedOpenSize(requested: CGSize(width: 1100, height: 700), screen: CGSize(width: 1728, height: 1117)) == CGSize(width: 1100, height: 700))
check("opencap: requested 2000×1200, screen 1366×768 → 1350×728",
      ClosedNotchFit.cappedOpenSize(requested: CGSize(width: 2000, height: 1200), screen: CGSize(width: 1366, height: 768)) == CGSize(width: 1350, height: 728))
check("opencap: requested 640×400, screen 1280×800 → 640×400",
      ClosedNotchFit.cappedOpenSize(requested: CGSize(width: 640, height: 400), screen: CGSize(width: 1280, height: 800)) == CGSize(width: 640, height: 400))
check("opencap: requested 2000×1200, screen 300×200 → 320×200",
      ClosedNotchFit.cappedOpenSize(requested: CGSize(width: 2000, height: 1200), screen: CGSize(width: 300, height: 200)) == CGSize(width: 320, height: 200))
check("opencap: requested 300×150, screen 1366×768 → 300×150",
      ClosedNotchFit.cappedOpenSize(requested: CGSize(width: 300, height: 150), screen: CGSize(width: 1366, height: 768)) == CGSize(width: 300, height: 150))

// MARK: - Browser zoom (§25)

check("zoom: steps up and down like Chrome",
      BrowserZoom.zoomIn(from: 1) == 1.1 && BrowserZoom.zoomOut(from: 1) == 0.9
      && BrowserZoom.zoomIn(from: 1.25) == 1.5 && BrowserZoom.zoomOut(from: 0.33) == 0.25)
check("zoom: clamped at 25 % and 500 %", BrowserZoom.zoomOut(from: 0.25) == 0.25 && BrowserZoom.zoomIn(from: 5) == 5)
check("zoom: an odd level snaps to the next step", BrowserZoom.zoomIn(from: 1.05) == 1.1 && BrowserZoom.zoomOut(from: 1.05) == 1)
check("zoom: labels", BrowserZoom.label(1.25) == "125%" && BrowserZoom.label(0.33) == "33%" && BrowserZoom.label(1) == "100%")
let zoomDefaults = UserDefaults(suiteName: "singularity-zoom-test")!
zoomDefaults.removePersistentDomain(forName: "singularity-zoom-test")
let zoomStore = BrowserZoomStore(defaults: zoomDefaults)
zoomStore.set(1.25, forHost: "Example.COM")
check("zoom: remembered per site (host case ignored)", zoomStore.level(forHost: "example.com") == 1.25)
check("zoom: other sites stay at 100 %", zoomStore.level(forHost: "other.org") == 1 && zoomStore.level(forHost: nil) == 1)
zoomStore.set(1, forHost: "example.com")
check("zoom: back to 100 % forgets the site",
      (zoomDefaults.dictionary(forKey: "browserZoomBySite") ?? [:]).isEmpty)
zoomDefaults.removePersistentDomain(forName: "singularity-zoom-test")

// MARK: - Weather data (§27)

let wxCelsiusURL = "https://api.open-meteo.com/v1/forecast?latitude=51.5072&longitude=-0.1276&current=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min&forecast_days=1&timezone=auto&temperature_unit=celsius"
check("weather: forecastURL is exact (celsius)",
      WeatherData.forecastURL(latitude: 51.5072, longitude: -0.1276, unit: .celsius).absoluteString == wxCelsiusURL)
check("weather: forecastURL is exact (fahrenheit)",
      WeatherData.forecastURL(latitude: 51.5072, longitude: -0.1276, unit: .fahrenheit).absoluteString
        == wxCelsiusURL.replacingOccurrences(of: "temperature_unit=celsius", with: "temperature_unit=fahrenheit"))

let wxGeocodeURL = WeatherData.geocodeURL(city: "New York")
check("weather: geocodeURL encodes the city", wxGeocodeURL?.absoluteString.contains("name=New%20York") == true)
check("weather: a blank city has no geocodeURL", WeatherData.geocodeURL(city: "   ") == nil)

let wxFullForecast = Data(#"{"current":{"temperature_2m":21.4,"weather_code":2,"is_day":1},"daily":{"temperature_2m_max":[24.0],"temperature_2m_min":[12.5]}}"#.utf8)
let wxForecast = WeatherData.parseForecast(wxFullForecast)
check("weather: full forecast with all fields",
      wxForecast?.temperature == 21.4 && wxForecast?.code == 2 && wxForecast?.isDay == true
        && wxForecast?.high == 24 && wxForecast?.low == 12.5)
let wxNoDaily = Data(#"{"current":{"temperature_2m":5,"weather_code":3,"is_day":0}}"#.utf8)
let wxNoDailyForecast = WeatherData.parseForecast(wxNoDaily)
check("weather: a forecast without daily has no high or low",
      wxNoDailyForecast?.high == nil && wxNoDailyForecast?.low == nil
        && wxNoDailyForecast?.isDay == false)
check("weather: {} and non-JSON are not forecasts",
      WeatherData.parseForecast(Data("{}".utf8)) == nil
        && WeatherData.parseForecast(Data("not json".utf8)) == nil)

let wxGeoCountry = Data(#"{"results":[{"name":"New York","latitude":40.7128,"longitude":-74.006,"country":"United States"}]}"#.utf8)
let wxGeoPlace = WeatherData.parseGeocode(wxGeoCountry)
check("weather: geocode with country",
      wxGeoPlace?.name == "New York, United States"
        && wxGeoPlace?.latitude == 40.7128 && wxGeoPlace?.longitude == -74.006)
let wxGeoNoCountry = Data(#"{"results":[{"name":"Paris","latitude":48.8566,"longitude":2.3522}]}"#.utf8)
check("weather: geocode without country", WeatherData.parseGeocode(wxGeoNoCountry)?.name == "Paris")
check("weather: empty results give no place",
      WeatherData.parseGeocode(Data(#"{"results":[]}"#.utf8)) == nil)

check("weather: day and night symbols",
      WeatherData.symbol(code: 0, isDay: true) == "sun.max.fill"
        && WeatherData.symbol(code: 0, isDay: false) == "moon.stars.fill"
        && WeatherData.symbol(code: 2, isDay: false) == "cloud.moon.fill")
check("weather: rain, snow, hail and unknown symbols",
      WeatherData.symbol(code: 65, isDay: true) == "cloud.heavyrain.fill"
        && WeatherData.symbol(code: 75, isDay: true) == "cloud.snow.fill"
        && WeatherData.symbol(code: 99, isDay: true) == "cloud.bolt.rain.fill"
        && WeatherData.symbol(code: 1234, isDay: true) == "cloud.fill")
check("weather: descriptions",
      WeatherData.description(code: 3) == "Overcast"
        && WeatherData.description(code: 96) == "Thunderstorm with hail"
        && WeatherData.description(code: 500) == "Unknown")
check("weather: temperature labels",
      WeatherData.temperatureLabel(21.4) == "21°"
        && WeatherData.temperatureLabel(-0.4) == "0°"
        && WeatherData.temperatureLabel(-3.6) == "-4°")

// MARK: - Top bar layout (§27)

check("tb: titles", TopBarItem.media.title == "Now playing"
      && TopBarItem.weather.title == "Weather"
      && TopBarItem.calendar.title == "Next event"
      && TopBarItem.usage.title == "AI usage"
      && TopBarItem.battery.title == "Battery")
check("tb: budgets", TopBarItem.media.budget == 110 && TopBarItem.weather.budget == 50
      && TopBarItem.calendar.budget == 100 && TopBarItem.usage.budget == 64
      && TopBarItem.battery.budget == 30)

let tbRoom = TopBarLayout.room(openWidth: 640, closedWidth: 189)
check("tb: room(640, 189) == (130, 166)", tbRoom == (left: 130, right: 166))

let tbRoomSmall = TopBarLayout.room(openWidth: 100, closedWidth: 189)
check("tb: room never negative for openWidth 100", tbRoomSmall.left >= 0 && tbRoomSmall.right >= 0)

check("tb: used of standard right == 142", TopBarLayout.standard.used(.right) == 142)

check("tb: enabling weather on standard right with room 187 → nil",
      TopBarLayout.standard.enabling(.weather, on: .right, room: 187) == nil)

let tbEnabledUsage = TopBarLayout.standard.enabling(.usage, on: .left, room: 200)
check("tb: enabling usage on left with room 200 → left [media, usage]",
      tbEnabledUsage?.left == [.media, .usage])

check("tb: enabling an item already on → nil",
      TopBarLayout.standard.enabling(.media, on: .left, room: 200) == nil
      && TopBarLayout.standard.enabling(.calendar, on: .left, room: 200) == nil)

let tbDisabled = TopBarLayout.standard.disabling(.battery)
check("tb: disabling battery", tbDisabled == TopBarLayout(left: [.media], right: [.calendar]))

let tbMoveNil = TopBarLayout.standard.moving(.battery, to: .left, index: 0, room: 145)
check("tb: moving battery to left index 0 room 145 → nil", tbMoveNil == nil)

let tbMoveOk = TopBarLayout.standard.moving(.battery, to: .left, index: 0, room: 200)
check("tb: moving battery to left index 0 room 200 → left [battery, media]",
      tbMoveOk?.left == [.battery, .media])

let tbReorder = TopBarLayout(left: [.media], right: [.calendar, .battery])
    .moving(.calendar, to: .right, index: 1, room: 0)
check("tb: same-side reorder calendar→index 1 → right [battery, calendar]",
      tbReorder?.right == [.battery, .calendar])

check("tb: moving an off item → nil",
      TopBarLayout.standard.moving(.weather, to: .left, index: 0, room: 200) == nil)

check("tb: dropIndex(50, [20, 80]) == 1", TopBarLayout.dropIndex(x: 50, midXs: [20, 80]) == 1)
check("tb: dropIndex(0, []) == 0", TopBarLayout.dropIndex(x: 0, midXs: []) == 0)

check("tb: dropSide", TopBarLayout.dropSide(x: 50, gapMidX: 100) == .left
      && TopBarLayout.dropSide(x: 150, gapMidX: 100) == .right)

let tbFitted = TopBarLayout.standard.fitted(left: 100, right: 110)
check("tb: fitted(left:100, right:110) of standard → left [], right [calendar]",
      tbFitted == TopBarLayout(left: [], right: [.calendar]))

check("tb: migrated(false,true,false)", TopBarLayout.migrated(media: false, calendar: true, battery: false)
      == TopBarLayout(left: [], right: [.calendar]))

let tbEncoded = TopBarLayout.standard.encoded()
check("tb: encode → decode round-trip", TopBarLayout.decode(tbEncoded) == TopBarLayout.standard)

let tbDup = TopBarLayout.decode("{\"left\":[\"media\",\"foo\",\"media\"],\"right\":[\"media\",\"foo\"]}")
check("tb: decode with unknown and duplicate → left [media], right []",
      tbDup == TopBarLayout(left: [.media], right: []))

check("tb: decode(\"nope\") == nil", TopBarLayout.decode("nope") == nil)

// MARK: - N3 PluginHostNet

func n3Error(_ json: String) -> String {
    do { return try PluginHostHTTP.requestRaw(json, pluginId: "p", deadline: nil) } catch let e as PluginHostNetError { return "ERR " + e.message } catch { return "ERR other" }
}
check("n3 http invalid json", n3Error("not json").hasPrefix("ERR invalid request"))

let n3BadHeaderJson = "{\"url\":\"http://127.0.0.1:1/\",\"headers\":{\"Bad Header\":\"x\"}}"
check("n3 http bad header", n3Error(n3BadHeaderJson).hasPrefix("ERR invalid header name"))

// Local HTTP server round trip
let n3Ready = DispatchSemaphore(value: 0)
let n3ListenerQueue = DispatchQueue(label: "n3listener")
let n3Listener = try! NWListener(using: .tcp)
n3Listener.stateUpdateHandler = { state in
    if case .ready = state { n3Ready.signal() }
}
n3Listener.newConnectionHandler = { conn in
    conn.start(queue: n3ListenerQueue)
    conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { _, _, _, _ in
        let response = "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nX-Test: hello\r\nContent-Length: 4\r\nConnection: close\r\n\r\nbody"
        conn.send(content: response.data(using: .utf8), completion: .contentProcessed { _ in conn.cancel() })
    }
}
n3Listener.start(queue: n3ListenerQueue)
_ = n3Ready.wait(timeout: .now() + 5)
let n3Port = n3Listener.port!.rawValue
let n3Url = "http://127.0.0.1:\(n3Port)/"
let n3ReqJson = "{\"url\":\"\(n3Url)\",\"method\":\"GET\",\"timeoutMs\":5000}"
let n3RespString = n3Error(n3ReqJson)
let n3RespData = n3RespString.data(using: .utf8) ?? Data()
let n3RespObj = (try? JSONSerialization.jsonObject(with: n3RespData)) as? [String: Any] ?? [:]
check("n3 http status", n3RespObj["status"] as? Int == 200)
check("n3 http body", n3RespObj["bodyText"] as? String == "body")
let n3RespHeaders = n3RespObj["headers"] as? [String: String]
check("n3 http header", n3RespHeaders?["x-test"] == "hello")
n3Listener.cancel()

// Timeout
let n3SlowReady = DispatchSemaphore(value: 0)
let n3SlowQueue = DispatchQueue(label: "n3slow")
let n3SlowListener = try! NWListener(using: .tcp)
n3SlowListener.stateUpdateHandler = { state in
    if case .ready = state { n3SlowReady.signal() }
}
n3SlowListener.newConnectionHandler = { conn in
    conn.start(queue: n3SlowQueue)
    // never respond
}
n3SlowListener.start(queue: n3SlowQueue)
_ = n3SlowReady.wait(timeout: .now() + 5)
let n3SlowPort = n3SlowListener.port!.rawValue
let n3SlowUrl = "http://127.0.0.1:\(n3SlowPort)/"
let n3SlowJson = "{\"url\":\"\(n3SlowUrl)\",\"method\":\"GET\",\"timeoutMs\":200}"
check("n3 http timeout", n3Error(n3SlowJson).hasPrefix("ERR") && n3Error(n3SlowJson).lowercased().contains("timed out"))
check("n3 http past deadline", (try? PluginHostHTTP.requestRaw(n3SlowJson, pluginId: "p", deadline: Date().addingTimeInterval(-1))) == nil)
n3SlowListener.cancel()

// Keychain round trip
let n3Service = "singularity-test-\(UUID().uuidString)"
do {
    try PluginHostKeychain.writeGenericPassword(n3Service, "secret-value-123")
    let n3Read = try PluginHostKeychain.readGenericPassword(n3Service)
    check("n3 keychain read", n3Read == "secret-value-123")
    try PluginHostKeychain.deleteGenericPassword(n3Service)
    var n3Deleted = false
    do {
        _ = try PluginHostKeychain.readGenericPassword(n3Service)
    } catch {
        n3Deleted = true
    }
    check("n3 keychain delete", n3Deleted)
} catch {
    check("n3 keychain roundtrip", false)
}

check("n3 secret only on stdin", PluginHostKeychain.interactiveAddCommand(service: "s", account: "a", value: "p\"w") == "add-generic-password -U -a \"a\" -s \"s\" -w \"p\\\"w\"\n")
check("n3 line break refused", PluginHostKeychain.interactiveAddCommand(service: "s", account: "a", value: "x\ny") == nil)

// Stubs
check("n3 ls stub", PluginHostStubs.lsDiscoverRaw("{}") == "null")
check("n3 ccusage stub", PluginHostStubs.ccusageQueryRaw("{}") == "{\"status\":\"no_runner\"}")


// MARK: - Plugin model (§30 N1)

let n1VendorRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("vendor/openusage-0.6.28/plugins")
let n1Loaded = PluginModel.loadPlugins(in: n1VendorRoot)
check("n1: load plugins present (>=6)", n1Loaded.count >= 6)
if let n1Claude = n1Loaded.first(where: { $0.manifest.id == "claude" }) {
    check("n1: claude brandColor is #DE7356", n1Claude.manifest.brandColor == "#DE7356")
} else {
    check("n1: claude present", false)
}

// manifest valid
let n1ValidManifestJSON = """
{"schemaVersion":1,"id":"x","name":"X","version":"0.0.1","entry":"plugin.js","icon":"icon.svg","brandColor":"#fff","lines":[{"type":"progress","label":"A","scope":"overview","primaryOrder":1}]}
""".data(using: .utf8)!
switch PluginModel.parseManifest(n1ValidManifestJSON) {
case .success(let m):
    let ok = (m.id == "x") && (m.lines.first?.primaryOrder == 1)
    if !ok { print("DEBUG n1 manifest fail id=\(m.id) po=\(String(describing: m.lines.first?.primaryOrder))") }
    check("n1: manifest valid parses", ok)
case .failure(let e):
    print("DEBUG n1 manifest failure: \(e)")
    check("n1: manifest valid parses", false)
}
// manifest invalid
let n1BadManifestJSON = "{not json".data(using: .utf8)!
do {
    let res = PluginModel.parseManifest(n1BadManifestJSON)
    var failed = false
    if case .failure = res { failed = true }
    check("n1: manifest invalid fails", failed)
} catch {
    check("n1: manifest invalid fails", false)
}

// parseResult lines
let n1Plugin = n1Loaded.first ?? LoadedPlugin(manifest: PluginManifest(schemaVersion: 1, id: "x", name: "X", version: "0.0.1", entry: "plugin.js", icon: "icon.svg", brandColor: nil, lines: [], links: []), entryScript: "", iconSVG: nil, directory: URL(fileURLWithPath: "/tmp"))
let n1TextOut = PluginModel.parseResult(["lines": [["type": "text", "label": "L", "value": "V"]]], plugin: n1Plugin)
do {
    var ok = false
    if n1TextOut.lines.count == 1 {
        if case .text(let label, let value, _, _) = n1TextOut.lines[0] {
            ok = label == "L" && value == "V"
        }
    }
    check("n1: text line parsed", ok)
}
let n1BadgeOut = PluginModel.parseResult(["lines": [["type": "badge", "label": "B", "text": "T"]]], plugin: n1Plugin)
do {
    var ok = false
    if case .badge(let label, let text, _, _) = n1BadgeOut.lines[0] {
        ok = label == "B" && text == "T"
    }
    check("n1: badge line parsed", ok)
}
let n1ProgressOut = PluginModel.parseResult(["lines": [["type": "progress", "label": "P", "used": 5, "limit": 10, "format": ["kind": "count", "suffix": "pts"]]]], plugin: n1Plugin)
do {
    var ok = false
    if case .progress(_, let used, let limit, let fmt, _, _, _) = n1ProgressOut.lines[0] {
        if used == 5 && limit == 10 {
            if case .count(let suffix) = fmt { ok = suffix == "pts" }
        }
    }
    check("n1: progress count parsed", ok)
}
let n1BarOut = PluginModel.parseResult(["lines": [["type": "barChart", "label": "BC", "points": [["label": "d1", "value": 2]]]]], plugin: n1Plugin)
do {
    var ok = false
    if case .barChart(let label, let points, _, _) = n1BarOut.lines[0] {
        ok = label == "BC" && points.count == 1 && points[0].label == "d1" && points[0].value == 2
    }
    check("n1: barChart parsed", ok)
}
// bad lines -> error line text
let n1BadProgress = PluginModel.parseResult(["lines": [["type": "progress", "label": "P", "used": "no", "limit": 10, "format": ["kind": "percent"]]]], plugin: n1Plugin)
do {
    var ok = false
    if let first = n1BadProgress.lines.first {
        if case .badge(_, let text, _, _) = first {
            ok = text.contains("missing used")
        }
    }
    check("n1: bad progress used -> error badge", ok)
}
let n1BadBar = PluginModel.parseResult(["lines": [["type": "barChart", "label": "BC", "points": [["label": "", "value": 1]]]]], plugin: n1Plugin)
do {
    var ok = false
    if let first = n1BadBar.lines.first {
        if case .badge(_, let text, _, _) = first {
            ok = text.contains("empty point label")
        }
    }
    check("n1: bad barChart point -> error badge", ok)
}
// bar chart point cap
var n1BigPoints: [[String: Any]] = []
for i in 0..<400 {
    n1BigPoints.append(["label": "d\(i)", "value": Double(i)])
}
let n1BigBar = PluginModel.parseResult(["lines": [["type": "barChart", "label": "Big", "points": n1BigPoints]], "plan": NSNull()], plugin: n1Plugin)
check("n1: barChart points capped at 366", {
    if case .barChart(_, let points, _, _) = n1BigBar.lines[0] { return points.count == 366 } else { return false }
}())

// MARK: - N2: plugin host files

func n2HostError(_ body: () throws -> Void) -> String? {
    do { try body(); return nil } catch let error as PluginHostError { return error.message } catch { return "\(error)" }
}

let n2Dir = tempDir + "/plugin-host"
try! FileManager.default.createDirectory(atPath: n2Dir, withIntermediateDirectories: true)
let n2File = n2Dir + "/note.txt"
try? PluginHostFS.writeText(n2File, "hello\nworld")
check("n2: fs write/read", (try? PluginHostFS.readText(n2File)) == "hello\nworld")
check("n2: fs exists", PluginHostFS.exists(n2File) && !PluginHostFS.exists(n2Dir + "/missing"))
check("n2: fs missing read throws Rust error",
      n2HostError { _ = try PluginHostFS.readText(n2Dir + "/missing") } == "No such file or directory (os error 2)")
try? PluginHostFS.writeText(n2Dir + "/a.txt", "a")
try? PluginHostFS.writeText(n2Dir + "/b.txt", "b")
check("n2: fs listDir sorted", (try? PluginHostFS.listDir(n2Dir)) == ["a.txt", "b.txt", "note.txt"])
check("n2: fs tilde expansion", PluginHostFS.exists("~")
      && PluginHostFS.expandPath("~/.claude-custom") == NSHomeDirectory() + "/.claude-custom")

check("n2: env whitelist is the Rust allowlist",
      PluginHostEnv.whitelist.count == 16
      && ["CLAUDE_CONFIG_DIR", "CLAUDE_CODE_OAUTH_TOKEN", "USER_TYPE", "USE_STAGING_OAUTH",
          "USE_LOCAL_OAUTH", "CLAUDE_CODE_CUSTOM_OAUTH_URL", "CLAUDE_CODE_OAUTH_CLIENT_ID",
          "CLAUDE_LOCAL_OAUTH_API_BASE", "ZAI_API_KEY", "GLM_API_KEY", "MINIMAX_API_KEY",
          "MINIMAX_API_TOKEN", "MINIMAX_CN_API_KEY", "SYNTHETIC_API_KEY", "PI_CODING_AGENT_DIR",
          "CODEX_HOME"].allSatisfy { PluginHostEnv.whitelist.contains($0) })
check("n2: env blocks non-whitelisted names",
      PluginHostEnv.get("__OPENUSAGE_TEST_NOT_WHITELISTED__") == nil && PluginHostEnv.get("HOME") == nil)
let n2OldEnv = getenv("ZAI_API_KEY").flatMap { String(cString: $0) }
setenv("ZAI_API_KEY", "sk-process-env-test-1234567890", 1)
let n2EnvFromProcess = PluginHostEnv.get("ZAI_API_KEY")
check("n2: env prefers process value", n2EnvFromProcess == "sk-process-env-test-1234567890",
      n2EnvFromProcess ?? "nil")
setenv("ZAI_API_KEY", "\u{1b}[?1000l\n  sk-test-key-12345\u{1b}[?2004h\r\n", 1)
let n2EnvSanitized = PluginHostEnv.get("ZAI_API_KEY")
check("n2: env sanitizes terminal sequences", n2EnvSanitized == "sk-test-key-12345",
      n2EnvSanitized ?? "nil")
if let n2OldEnv { setenv("ZAI_API_KEY", n2OldEnv, 1) } else { unsetenv("ZAI_API_KEY") }

let n2Key = Data([UInt8](repeating: 11, count: 32)).base64EncodedString()
let n2Envelope = "BwcHBwcHBwcHBwcHBwcHBw==:yFbCs4LOJ0aj9NPNf5pfVA==:7PKjtOdATLClvaWrMw0b0M8Nov4KPhxwQX4hdczqQlcZi9Zhi6DjAoK+WolvMwuhPIk="
let n2VectorPlaintext = #"{"access_token":"token","refresh_token":"refresh"}"#
check("n2: crypto decrypts Rust fixed vector",
      (try? PluginHostCrypto.decryptAes256Gcm(n2Envelope, n2Key)) == n2VectorPlaintext)
let n2Plaintext = #"{"access_token":"token-2","refresh_token":"refresh-2"}"#
var n2RoundTrip = false
if let n2Encrypted = try? PluginHostCrypto.encryptAes256Gcm(n2Plaintext, n2Key) {
    n2RoundTrip = (try? PluginHostCrypto.decryptAes256Gcm(n2Encrypted, n2Key)) == n2Plaintext
}
check("n2: crypto encrypt/decrypt round trip", n2RoundTrip)
check("n2: crypto rejects envelope shape",
      n2HostError { _ = try PluginHostCrypto.decryptAes256Gcm("one:two", n2Key) } == "invalid AES-GCM envelope")
check("n2: crypto rejects short key",
      (n2HostError { _ = try PluginHostCrypto.decryptAes256Gcm(n2Envelope,
          Data([UInt8](repeating: 7, count: 31)).base64EncodedString()) } ?? "").contains("expected 32 bytes"))
let n2BadIV = "\(Data([UInt8](repeating: 1, count: 15)).base64EncodedString()):\(Data([UInt8](repeating: 2, count: 16)).base64EncodedString()):AQ=="
check("n2: crypto rejects short iv",
      (n2HostError { _ = try PluginHostCrypto.decryptAes256Gcm(n2BadIV, n2Key) } ?? "").contains("iv length"))
let n2BadTag = "\(Data([UInt8](repeating: 1, count: 16)).base64EncodedString()):\(Data([UInt8](repeating: 2, count: 15)).base64EncodedString()):AQ=="
check("n2: crypto rejects short auth tag",
      (n2HostError { _ = try PluginHostCrypto.decryptAes256Gcm(n2BadTag, n2Key) } ?? "").contains("auth tag length"))
let n2TamperedTag = "BwcHBwcHBwcHBwcHBwcHBw==:AAAAAAAAAAAAAAAAAAAAAA==:AQ=="
check("n2: crypto rejects tampered tag",
      n2HostError { _ = try PluginHostCrypto.decryptAes256Gcm(n2TamperedTag, n2Key) } == "decrypt finalize failed")
check("n2: crypto sha256Hex(abc)",
      PluginHostCrypto.sha256Hex("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")

let n2DB = n2Dir + "/usage.db"
try? PluginHostSQLite.exec(n2DB, "CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT);")
try? PluginHostSQLite.exec(n2DB, "INSERT INTO items (name) VALUES ('alpha');")
var n2Rows = ""
do { n2Rows = try PluginHostSQLite.query(n2DB, "SELECT name FROM items ORDER BY id;") } catch {}
check("n2: sqlite query returns JSON rows", n2Rows.contains("\"name\":\"alpha\""), n2Rows)
check("n2: sqlite dot-command refused",
      n2HostError { _ = try PluginHostSQLite.query(n2DB, ".tables") } == "sqlite3 dot-commands are not allowed"
      && n2HostError { try PluginHostSQLite.exec(n2DB, ".tables") } == "sqlite3 dot-commands are not allowed")
check("n2: sqlite bad SQL reports sqlite3 error",
      (n2HostError { _ = try PluginHostSQLite.query(n2DB, "SELECT missing FROM items;") } ?? "").hasPrefix("sqlite3 error: "))
let n2SpacedDB = n2Dir + "/usage spaced.db"
try? PluginHostSQLite.exec(n2SpacedDB, "CREATE TABLE t (v TEXT);")
try? PluginHostSQLite.exec(n2SpacedDB, "INSERT INTO t VALUES ('space');")
var n2SpacedRows = ""
do { n2SpacedRows = try PluginHostSQLite.query(n2SpacedDB, "SELECT v FROM t;") } catch {}
check("n2: sqlite path with spaces", n2SpacedRows.contains("space"), n2SpacedRows)

check("n2: redactValue", PluginHostLog.redactValue("sk-1234567890abcdef") == "sk-1...cdef"
      && PluginHostLog.redactValue("short") == "[REDACTED]")
let n2RedactURL1 = PluginHostLog.redactURL("https://api.example.com/v1?api_key=sk-1234567890abcdef&other=value")
check("n2: redactURL api_key", n2RedactURL1.contains("api_key=sk-1...cdef")
      && n2RedactURL1.contains("other=value"), n2RedactURL1)
let n2RedactURL2 = PluginHostLog.redactURL("https://cursor.com/api/usage?user=user_abcdefghijklmnopqrstuvwxyz&limit=10")
check("n2: redactURL user", n2RedactURL2.contains("user=user...wxyz")
      && n2RedactURL2.contains("limit=10"), n2RedactURL2)
check("n2: redactURL keeps safe params",
      PluginHostLog.redactURL("https://api.example.com/v1?limit=10&offset=20")
        == "https://api.example.com/v1?limit=10&offset=20")
let n2Arn = "https://q.us-east-1.amazonaws.com/getUsageLimits?profileArn=arn:aws:codewhisperer:us-east-1:123456789012:profile/ABCDEFGHQMUK&origin=AI_EDITOR"
let n2RedactURL3 = PluginHostLog.redactURL(n2Arn)
check("n2: redactURL profileArn", !n2RedactURL3.contains("123456789012")
      && n2RedactURL3.contains("origin=AI_EDITOR"), n2RedactURL3)
let n2JWT = #"{"token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U"}"#
check("n2: redactBody jwt", !PluginHostLog.redactBody(n2JWT).contains("eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9"))
check("n2: redactBody api key",
      PluginHostLog.redactBody(#"{"key": "sk-1234567890abcdefghij"}"#).contains("sk-1...ghij"))
let n2Devin = "metadata apiKey=devin-session-token$abcdefghijklmnopqrstuvwxyz123456"
let n2RedactedDevin = PluginHostLog.redactBody(n2Devin)
check("n2: redactBody devin token", !n2RedactedDevin.contains("devin-session-token$abcdefghijklmnopqrstuvwxyz123456")
      && n2RedactedDevin.contains("devi...3456"), n2RedactedDevin)
check("n2: redactBody password",
      !PluginHostLog.redactBody(#"{"password": "supersecretpassword123"}"#).contains("supersecretpassword123"))
let n2UserEmail = PluginHostLog.redactBody(#"{"user_id": "user-AbCdEfGhIjKlMnOpQrSt7wjo", "email": "sam@example.com"}"#)
check("n2: redactBody user_id and email", !n2UserEmail.contains("user-AbCdEfGhIjKlMnOpQrSt7wjo")
      && !n2UserEmail.contains("sam@example.com") && n2UserEmail.contains("user...7wjo")
      && n2UserEmail.contains("sam@....com"), n2UserEmail)
let n2Camel = PluginHostLog.redactBody(#"{"userId": "user_abcdefghijklmnopqrstuvwxyz", "accountId": "acct_1234567890abcdef"}"#)
check("n2: redactBody camelCase ids", !n2Camel.contains("user_abcdefghijklmnopqrstuvwxyz")
      && !n2Camel.contains("acct_1234567890abcdef") && n2Camel.contains("user...wxyz")
      && n2Camel.contains("acct...cdef"), n2Camel)
let n2Org = PluginHostLog.redactBody(#"{"orgId":"org-0123456789abcdef0123456789ab3dc0","accountDisplayName":"sam@example.com","devinInfo":{"org_id":"org-abcdef1234567890","account_display_name":"team@example.com"}}"#)
check("n2: redactBody org and display name", !n2Org.contains("org-0123456789abcdef0123456789ab3dc0")
      && !n2Org.contains("sam@example.com") && !n2Org.contains("org-abcdef1234567890")
      && !n2Org.contains("team@example.com") && n2Org.contains("org-...3dc0"), n2Org)
let n2Paths = PluginHostLog.redactBody(#"{"teamId":"00000000-1111-4222-8333-444444444444","paymentId":"cus_Example1234567","binaryPath":"/opt/homebrew/bin/bunx","homePath":"/Users/someone/.claude"}"#)
check("n2: redactBody ids and paths", !n2Paths.contains("00000000-1111-4222-8333-444444444444")
      && !n2Paths.contains("cus_Example1234567") && !n2Paths.contains("/opt/homebrew/bin/bunx")
      && !n2Paths.contains("/Users/someone/.claude") && n2Paths.contains("[PATH]"), n2Paths)
let n2Profile = PluginHostLog.redactBody(#"{"profileArn":"arn:aws:codewhisperer:us-east-1:123456789012:profile/ABCDEFGHQMUK","profile_arn":"arn:aws:codewhisperer:us-east-1:123456789012:profile/ABCDEFGHQMUK"}"#)
check("n2: redactBody profile arn", !n2Profile.contains("123456789012")
      && n2Profile.contains("arn:...QMUK"), n2Profile)
let n2Login = PluginHostLog.redactBody(#"{"login":"example-user","analytics_tracking_id":"c9df000011112222333344445555a6cf"}"#)
check("n2: redactBody login and analytics id", !n2Login.contains("example-user")
      && !n2Login.contains("c9df000011112222333344445555a6cf") && n2Login.contains("[REDACTED]")
      && n2Login.contains("c9df...a6cf"), n2Login)
let n2Name = PluginHostLog.redactBody(#"{"userStatus":{"name":"Sam Example","email":"sam@example.com","planStatus":{}}}"#)
check("n2: redactBody name field", !n2Name.contains("Sam Example") && !n2Name.contains("sam@example.com")
      && n2Name.contains("\"name\": \"[REDACTED]\""), n2Name)
let n2LogJWT = "token=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U key=sk-1234567890abcdef"
let n2RedactedLog = PluginHostLog.redact(n2LogJWT)
check("n2: redact log jwt and api key", !n2RedactedLog.contains("eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9")
      && !n2RedactedLog.contains("sk-1234567890abcdef"), n2RedactedLog)
let n2LogDevin = PluginHostLog.redact("auth=devin-session-token$abcdefghijklmnopqrstuvwxyz123456")
check("n2: redact log devin token", !n2LogDevin.contains("devin-session-token$abcdefghijklmnopqrstuvwxyz123456")
      && n2LogDevin.contains("devi...3456"), n2LogDevin)
let n2LogAccount = PluginHostLog.redact("keychain read: service=Claude Code-credentials, account=someone path=/opt/homebrew/bin/bunx home=/Users/someone/.claude")
check("n2: redact log account and paths", !n2LogAccount.contains("account=someone")
      && !n2LogAccount.contains("/opt/homebrew/bin/bunx") && !n2LogAccount.contains("/Users/someone/.claude")
      && n2LogAccount.contains("account=[REDACTED]") && n2LogAccount.contains("[PATH]"), n2LogAccount)
PluginHostLog.write("info", pluginId: "n2-test", "token=sk-1234567890abcdef")
check("n2: log write accepts a redacted message", true)

// MARK: - AI usage formatting and plugin settings (§30)

let ufNow = Date(timeIntervalSince1970: 1_700_000_000)
check("uf: compact 2d 5h", UsageFormat.compactDuration(2 * 86400 + 5 * 3600 + 59) == "2d 5h")
check("uf: compact 4h 0m", UsageFormat.compactDuration(4 * 3600) == "4h 0m")
check("uf: compact 45m", UsageFormat.compactDuration(45 * 60 + 30) == "45m")
check("uf: compact <1m", UsageFormat.compactDuration(30) == "<1m")
check("uf: compact none", UsageFormat.compactDuration(0) == nil)
let ufIso = ISO8601DateFormatter()
check("uf: reset soon", UsageFormat.resetLabel(ufIso.string(from: ufNow.addingTimeInterval(240)), now: ufNow) == "Resets soon")
check("uf: reset in", UsageFormat.resetLabel(ufIso.string(from: ufNow.addingTimeInterval(3 * 3600 + 12 * 60 + 5)), now: ufNow) == "Resets in 3h 12m")
check("uf: reset fractional", UsageFormat.resetLabel("2023-11-15T01:13:20.500Z", now: ufNow) != nil)
check("uf: reset bad", UsageFormat.resetLabel("soon", now: ufNow) == nil)
check("uf: percent left", UsageFormat.amountText(used: 14.4, limit: 100, format: .percent) == "86% left")
check("uf: percent used", UsageFormat.amountText(used: 14.4, limit: 100, format: .percent, left: false) == "14%")
check("uf: dollars", UsageFormat.amountText(used: 10, limit: 1338.5, format: .dollars) == "$1,328.50 left")
check("uf: dollars whole", UsageFormat.amountText(used: 0, limit: 20, format: .dollars) == "$20 left")
check("uf: count", UsageFormat.amountText(used: 0.5, limit: 1500, format: .count(suffix: "requests")) == "1,499.5 requests left")
check("uf: over limit", UsageFormat.amountText(used: 120, limit: 100, format: .percent) == "0% left")
check("uf: bar left", UsageFormat.barFraction(used: 25, limit: 100) == 0.75)
check("uf: bar clamp", UsageFormat.barFraction(used: 150, limit: 100) == 0)
let ufNorm = UsagePluginSettings(order: ["b", "zzz", "a", "b"], disabled: ["a", "gone"]).normalized(knownIds: ["a", "b", "claude", "newone"])
check("uf: order known, deduped, new appended", ufNorm.order == ["b", "a", "claude", "newone"])
check("uf: new non-default disabled", ufNorm.disabled == ["a", "newone"])
check("uf: enabled in order", ufNorm.enabledInOrder == ["b", "claude"])
let ufImported = UsagePluginSettings.fromOpenUsageSettings(Data(#"{"plugins":{"order":["minimax","claude"],"disabled":["codex"]},"themeMode":"system"}"#.utf8))
check("uf: import from OpenUsage", ufImported == UsagePluginSettings(order: ["minimax", "claude"], disabled: ["codex"]))
check("uf: import none", UsagePluginSettings.fromOpenUsageSettings(Data("{}".utf8)) == nil)
let ufClaude = PluginModel.loadPlugins(in: URL(fileURLWithPath: "vendor/openusage-0.6.28/plugins")).first { $0.manifest.id == "claude" }
check("uf: claude primary labels", ufClaude.map { UsageFormat.primaryLabels($0.manifest) } == ["Session", "Weekly", "Extra usage spent"])
if let ufPlugin = ufClaude {
    let ufOut = PluginOutput(providerId: "claude", displayName: "Claude", plan: nil, lines: [
        .text(label: "Today", value: "$1", color: nil, subtitle: nil),
        .progress(label: "Weekly", used: 40, limit: 100, format: .percent, resetsAt: nil, periodDurationMs: nil, color: nil),
        .progress(label: "Session", used: 10, limit: 100, format: .percent, resetsAt: nil, periodDurationMs: nil, color: nil)])
    check("uf: primary picks Session first", UsageFormat.primaryProgress(ufOut, manifest: ufPlugin.manifest)?.label == "Session")
    let ufWeeklyOnly = PluginOutput(providerId: "claude", displayName: "Claude", plan: nil, lines: [
        .progress(label: "Weekly", used: 40, limit: 100, format: .percent, resetsAt: nil, periodDurationMs: nil, color: nil)])
    check("uf: primary falls back to Weekly", UsageFormat.primaryProgress(ufWeeklyOnly, manifest: ufPlugin.manifest)?.used == 40)
}

// MARK: - Plugin runtime (N4)

let n4HostJS = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("vendor/openusage-0.6.28/host-js")
let n4PluginsRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("vendor/openusage-0.6.28/plugins")
let n4AppData = URL(fileURLWithPath: tempDir).appendingPathComponent("n4-app-data")
try? FileManager.default.createDirectory(at: n4AppData, withIntermediateDirectories: true)

func n4Load(_ id: String) -> LoadedPlugin? {
    let dir = n4PluginsRoot.appendingPathComponent(id)
    switch PluginModel.loadPlugin(at: dir) {
    case .success(let p): return p
    case .failure: return nil
    }
}

func n4TempPlugin(id: String, script: String) -> LoadedPlugin {
    let dir = URL(fileURLWithPath: tempDir).appendingPathComponent("n4-plugin-\(id)-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let manifest = """
    {"schemaVersion":1,"id":"\(id)","name":"\(id)","version":"0.0.0","entry":"plugin.js","icon":"icon.svg","lines":[]}
    """
    try? manifest.data(using: .utf8)!.write(to: dir.appendingPathComponent("plugin.json"))
    try? script.data(using: .utf8)!.write(to: dir.appendingPathComponent("plugin.js"))
    try? "<svg></svg>".data(using: .utf8)!.write(to: dir.appendingPathComponent("icon.svg"))
    if case .success(let p) = PluginModel.loadPlugin(at: dir) { return p }
    fatalError("n4TempPlugin load failed")
}

func n4ErrorText(_ out: PluginOutput) -> String {
    if case .badge(let label, let text, _, _) = out.lines.first, label == "Error" { return text }
    return "<no-error>"
}

if let n4Mock = n4Load("mock") {
    let n4MockOut = PluginRuntime.runProbe(n4Mock, appDataDir: n4AppData, appVersion: "1.0.0", hostJSDirectory: n4HostJS)
    check("n4 mock: provider id", n4MockOut.providerId == "mock")
    check("n4 mock: plan", n4MockOut.plan == "stress-test")
    check("n4 mock: has lines", n4MockOut.lines.count > 5)
    var n4HasProgress = false
    var n4HasText = false
    var n4HasBadge = false
    for l in n4MockOut.lines {
        switch l {
        case .progress: n4HasProgress = true
        case .text: n4HasText = true
        case .badge(let label, _, _, _): if label != "Error" { n4HasBadge = true }
        case .barChart: break
        }
    }
    check("n4 mock: has progress/text/badge", n4HasProgress && n4HasText && n4HasBadge)
} else {
    check("n4 mock: load", false, "missing mock plugin")
}

let n4Throw = n4TempPlugin(id: "n4throw", script: """
(function(){
  globalThis.__openusage_plugin = { id: "n4throw", probe() { throw "boom"; } };
})();
""")
let n4ThrowOut = PluginRuntime.runProbe(n4Throw, appDataDir: n4AppData, appVersion: "1.0.0", hostJSDirectory: n4HostJS)
check("n4 throw: error badge", n4ErrorText(n4ThrowOut) == "boom", n4ErrorText(n4ThrowOut))

let n4Reject = n4TempPlugin(id: "n4reject", script: """
(function(){
  globalThis.__openusage_plugin = { id: "n4reject", probe() { return Promise.reject("nope"); } };
})();
""")
let n4RejectOut = PluginRuntime.runProbe(n4Reject, appDataDir: n4AppData, appVersion: "1.0.0", hostJSDirectory: n4HostJS)
check("n4 reject: error badge", n4ErrorText(n4RejectOut) == "nope")

let n4Hang = n4TempPlugin(id: "n4hang", script: """
(function(){
  globalThis.__openusage_plugin = { id: "n4hang", probe() { while(true){} } };
})();
""")
let n4HangOut = PluginRuntime.runProbe(n4Hang, appDataDir: n4AppData, appVersion: "1.0.0", hostJSDirectory: n4HostJS, timeout: 0.2)
check("n4 hang: timeout", n4ErrorText(n4HangOut) == "probe timed out after 200ms")

let n4FsFile = URL(fileURLWithPath: tempDir).appendingPathComponent("n4-read.txt")
try? "hello-n4".data(using: .utf8)!.write(to: n4FsFile)
let n4FS = n4TempPlugin(id: "n4fs", script: """
(function(){
  globalThis.__openusage_plugin = {
    id: "n4fs",
    probe(ctx) {
      var text = ctx.host.fs.readText("\(n4FsFile.path)");
      var parsed = ctx.util.tryParseJson("{\\"a\\":1}");
      var ok = parsed && parsed.a === 1 && text === "hello-n4";
      return { lines: [ctx.line.text({label:"fs", value: ok ? "ok" : "bad"})] };
    }
  };
})();
""")
let n4FSOut = PluginRuntime.runProbe(n4FS, appDataDir: n4AppData, appVersion: "1.0.0", hostJSDirectory: n4HostJS)
var n4FSValue = ""
if case .text(_, let v, _, _) = n4FSOut.lines.first { n4FSValue = v }
check("n4 fs+util: readText and tryParseJson", n4FSValue == "ok", n4FSValue)

let n4Errors = n4TempPlugin(id: "n4errors", script: """
(function () {
  globalThis.__openusage_plugin = { id: "n4errors", probe(ctx) {
    var msg = "none";
    try { ctx.host.fs.readText("/nonexistent-singularity/x.txt"); } catch (e) { msg = (e instanceof Error) + ":" + (e.message ? "has-message" : "no-message"); }
    var del = typeof ctx.host.keychain.deleteGenericPassword;
    return { lines: [ctx.line.text({ label: "err", value: msg }), ctx.line.text({ label: "del", value: del })] };
  } };
})();
""")
let n4ErrorsOut = PluginRuntime.runProbe(n4Errors, appDataDir: n4AppData, appVersion: "1.0.0", hostJSDirectory: n4HostJS)
check("n4 host errors are Error objects with a message", n4ErrorsOut.lines.first == .text(label: "err", value: "true:has-message", color: nil, subtitle: nil), "\(n4ErrorsOut.lines)")
check("n4 no keychain delete (as upstream)", n4ErrorsOut.lines.dropFirst().first == .text(label: "del", value: "undefined", color: nil, subtitle: nil))


// MARK: - N5: ccusage host

func n5WriteScript(_ dir: String, name: String, body: String) -> String {
    let p = (dir as NSString).appendingPathComponent(name)
    try! body.write(toFile: p, atomically: true, encoding: .utf8)
    try! FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: p)
    return p
}

let n5Opts = CcusageQueryOpts(provider: nil, since: "20260101", until: "20260131", homePath: nil, claudePath: nil)
let n5Pkg = "ccusage@20.0.2"
check("n5: bunx current args", PluginHostCcusage.runnerArgs(kind: .bunx, opts: n5Opts, provider: .claude, flavor: .current) == ["--silent", n5Pkg, "claude", "daily", "--json", "--order", "desc", "--since", "20260101", "--until", "20260131"])
check("n5: pnpm current args", PluginHostCcusage.runnerArgs(kind: .pnpmDlx, opts: n5Opts, provider: .claude, flavor: .current) == ["-s", "dlx", n5Pkg, "claude", "daily", "--json", "--order", "desc", "--since", "20260101", "--until", "20260131"])
check("n5: yarn current args", PluginHostCcusage.runnerArgs(kind: .yarnDlx, opts: n5Opts, provider: .claude, flavor: .current) == ["dlx", "-q", n5Pkg, "claude", "daily", "--json", "--order", "desc", "--since", "20260101", "--until", "20260131"])
check("n5: npm exec current args", PluginHostCcusage.runnerArgs(kind: .npmExec, opts: n5Opts, provider: .claude, flavor: .current) == ["exec", "--yes", "--package=\(n5Pkg)", "--", "ccusage", "claude", "daily", "--json", "--order", "desc", "--since", "20260101", "--until", "20260131"])
check("n5: npx current args", PluginHostCcusage.runnerArgs(kind: .npx, opts: n5Opts, provider: .claude, flavor: .current) == ["--yes", n5Pkg, "claude", "daily", "--json", "--order", "desc", "--since", "20260101", "--until", "20260131"])

let n5CodexOpts = CcusageQueryOpts(provider: "codex", since: "20260101", until: "20260131", homePath: nil, claudePath: nil)
check("n5: bunx codex current args", PluginHostCcusage.runnerArgs(kind: .bunx, opts: n5CodexOpts, provider: .codex, flavor: .current) == ["--silent", n5Pkg, "codex", "daily", "--json", "--order", "desc", "--since", "20260101", "--until", "20260131"])
check("n5: npm exec codex current args", PluginHostCcusage.runnerArgs(kind: .npmExec, opts: n5CodexOpts, provider: .codex, flavor: .current) == ["exec", "--yes", "--package=\(n5Pkg)", "--", "ccusage", "codex", "daily", "--json", "--order", "desc", "--since", "20260101", "--until", "20260131"])

check("n5: legacy claude bunx args", PluginHostCcusage.runnerArgs(kind: .bunx, opts: n5Opts, provider: .claude, flavor: .legacy) == ["--silent", "ccusage@18.0.11", "daily", "--json", "--order", "desc", "--since", "20260101", "--until", "20260131"])
check("n5: legacy codex npm exec args", PluginHostCcusage.runnerArgs(kind: .npmExec, opts: n5Opts, provider: .codex, flavor: .legacy) == ["exec", "--yes", "--package=@ccusage/codex@18.0.11", "--", "ccusage-codex", "daily", "--json", "--order", "desc", "--since", "20260101", "--until", "20260131"])

check("n5: extract last json array", PluginHostCcusage.extractLastJSONValue("noise\n[]\n") == "[]")
check("n5: extract last json object", PluginHostCcusage.extractLastJSONValue("prefix\n{\"daily\":[]}") == "{\"daily\":[]}")
check("n5: normalize array to daily object", {
    guard let s = PluginHostCcusage.normalizeOutput("noise\n[]\n"),
          let d = s.data(using: .utf8),
          let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
          let daily = o["daily"] as? [Any] else { return false }
    return daily.isEmpty
}())
check("n5: normalize keeps daily object", {
    guard let s = PluginHostCcusage.normalizeOutput("{\"daily\":[{\"date\":\"2026-02-21\"}],\"totals\":{\"x\":1}}"),
          let d = s.data(using: .utf8),
          let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return false }
    return (o["daily"] as? [Any])?.count == 1 && o["totals"] != nil
}())
check("n5: normalize rejects invalid payloads", PluginHostCcusage.normalizeOutput("not-json") == nil && PluginHostCcusage.normalizeOutput("{\"totals\":{\"totalTokens\":1}}") == nil)

let n5Home = URL(fileURLWithPath: "/tmp/n5-home")
let n5Entries = PluginHostCcusage.pathEntries(home: n5Home, existingPath: "/usr/bin:/bin:/usr/local/bin")
check("n5: path entries order and dedupe", n5Entries == ["/tmp/n5-home/.bun/bin", "/tmp/n5-home/.nvm/current/bin", "/tmp/n5-home/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"])

check("n5: infer provider", PluginHostCcusage.inferProvider(pluginId: "claude") == .claude && PluginHostCcusage.inferProvider(pluginId: "codex") == .codex && PluginHostCcusage.inferProvider(pluginId: "unknown") == nil)
check("n5: resolve provider explicit wins", PluginHostCcusage.resolveProvider(opts: CcusageQueryOpts(provider: "codex", since: nil, until: nil, homePath: nil, claudePath: nil), pluginId: "claude") == .codex)
check("n5: resolve provider falls back to plugin", PluginHostCcusage.resolveProvider(opts: CcusageQueryOpts(), pluginId: "codex") == .codex)
check("n5: resolve provider default claude", PluginHostCcusage.resolveProvider(opts: CcusageQueryOpts(), pluginId: "unknown") == .claude)

let n5Dir = tempDir + "/n5-ccusage"
try? FileManager.default.createDirectory(atPath: n5Dir, withIntermediateDirectories: true)
let n5ArgsLog = n5Dir + "/args.log"
let n5Ok = n5WriteScript(n5Dir, name: "fake-bunx-ok.sh", body: """
#!/bin/sh
echo "$*" >> "\(n5ArgsLog)"
printf 'log line\\n{"daily":[{"date":"2026-01-01","totalCost":1.5}]}\\n'
""")
_ = try? FileManager.default.removeItem(atPath: n5ArgsLog)
let n5OkResult = PluginHostCcusage.queryRaw("{\"since\":\"20260101\",\"until\":\"20260131\"}", pluginId: "claude", runners: [(.bunx, n5Ok)], timeout: 5)
check("n5: fake runner ok returns status ok", n5OkResult.contains("\"status\":\"ok\"") || n5OkResult.contains("\"status\":\"ok\"".replacingOccurrences(of: " ", with: "")), n5OkResult)
check("n5: fake runner ok has daily data", n5OkResult.contains("\"daily\"") && n5OkResult.contains("2026-01-01"), n5OkResult)
let n5Logged = (try? String(contentsOfFile: n5ArgsLog, encoding: .utf8)) ?? ""
check("n5: fake runner receives args", n5Logged.contains("ccusage@20.0.2") && n5Logged.contains("claude") && n5Logged.contains("daily") && n5Logged.contains("--since") && n5Logged.contains("20260101"), n5Logged)

let n5Hang = n5WriteScript(n5Dir, name: "fake-bunx-hang.sh", body: """
#!/bin/sh
sleep 30
""")
let n5HangStart = Date()
let n5HangResult = PluginHostCcusage.queryRaw("{}", pluginId: "claude", runners: [(.bunx, n5Hang)], timeout: 0.2)
let n5HangElapsed = Date().timeIntervalSince(n5HangStart)
check("n5: hanging runner returns runner_failed", n5HangResult == "{\"status\":\"runner_failed\"}", n5HangResult)
check("n5: hanging runner killed quickly", n5HangElapsed < 3.0, "\(n5HangElapsed)")

let n5FailThenOkLog = n5Dir + "/fallback.log"
_ = try? FileManager.default.removeItem(atPath: n5FailThenOkLog)
let n5FailThenOk = n5WriteScript(n5Dir, name: "fake-bunx-fallback.sh", body: """
#!/bin/sh
echo "$*" >> "\(n5FailThenOkLog)"
case "$*" in
  *"@ccusage/codex@18.0.11"*)
    printf '{"daily":[]}\n'
    exit 0
    ;;
  *)
    echo "blocked" >&2
    exit 1
    ;;
esac
""")
let n5FallbackResult = PluginHostCcusage.queryRaw("{\"provider\":\"codex\",\"since\":\"20260101\"}", pluginId: "codex", runners: [(.bunx, n5FailThenOk)], timeout: 5)
check("n5: legacy fallback returns ok", n5FallbackResult.contains("\"status\":\"ok\"") && n5FallbackResult.contains("\"daily\""), n5FallbackResult)
let n5FallbackLog = (try? String(contentsOfFile: n5FailThenOkLog, encoding: .utf8)) ?? ""
check("n5: legacy fallback tried current then legacy", n5FallbackLog.contains("ccusage@20.0.2 codex daily") && n5FallbackLog.contains("@ccusage/codex@18.0.11 daily"), n5FallbackLog)

// MARK: - N6 PluginHostLS

// extractFlag
let n6CmdFlag = "/tmp/language_server --csrf_token abc --extension_server_port 4321 --app_data_dir antigravity"
check("n6 extractFlag space", PluginHostLS.extractFlag(n6CmdFlag, "--csrf_token") == "abc")
check("n6 extractFlag second", PluginHostLS.extractFlag(n6CmdFlag, "--extension_server_port") == "4321")
check("n6 extractFlag missing", PluginHostLS.extractFlag(n6CmdFlag, "--nope") == nil)
check("n6 extractFlag equals form", PluginHostLS.extractFlag("/x --flag=value tail", "--flag") == "value")

// markerRank
let n6Markers = ["antigravity"]
check("n6 markerRank exact flag", PluginHostLS.markerRank("/tmp/windsurf/language_server --ide_name antigravity", n6Markers) == 0)
check("n6 markerRank path fallback", PluginHostLS.markerRank("/tmp/antigravity/language_server", n6Markers) == 1)
check("n6 markerRank none", PluginHostLS.markerRank("/tmp/antigravity/language_server --ide_name windsurf", n6Markers) == nil)
check("n6 markerRank empty markers", PluginHostLS.markerRank("/tmp/anything", []) == 0)

// argv0
check("n6 argv0 plain", PluginHostLS.argv0("/opt/homebrew/bin/agy --some-flag") == "/opt/homebrew/bin/agy")
check("n6 argv0 quoted", PluginHostLS.argv0("\"/Applications/Antigravity IDE.app/Contents/Resources/agy\" --some-flag") == "/Applications/Antigravity IDE.app/Contents/Resources/agy")

// commandMatchesProcess
check("n6 cmp variant 1", PluginHostLS.commandMatchesProcess("/Applications/Antigravity IDE.app/Contents/Resources/language_server_macos_arm --app_data_dir antigravity-ide", "language_server"))
check("n6 cmp variant 2", PluginHostLS.commandMatchesProcess("/tmp/language_server --app_data_dir antigravity-ide", "language_server"))
check("n6 cmp short 1", PluginHostLS.commandMatchesProcess("/opt/homebrew/bin/agy --some-flag", "agy"))
check("n6 cmp short 2", PluginHostLS.commandMatchesProcess("/Applications/Antigravity IDE.app/Contents/Resources/agy --some-flag", "agy"))
check("n6 cmp short quoted", PluginHostLS.commandMatchesProcess("\"/Applications/Antigravity IDE.app/Contents/Resources/agy\" --some-flag", "agy"))
check("n6 cmp short negative", !PluginHostLS.commandMatchesProcess("/opt/homebrew/bin/not-agy-helper --some-flag agy", "agy"))

// parseListeningPorts
let n6PortsSample = """
COMMAND   PID USER   FD   TYPE  DEVICE SIZE/OFF NODE NAME
language  123 u      12u  IPv4  0x0    0t0   TCP 127.0.0.1:42100 (LISTEN)
language  123 u      13u  IPv6  0x0    0t0   TCP *:42101 (LISTEN)
"""
check("n6 parseListeningPorts", PluginHostLS.parseListeningPorts(n6PortsSample) == [42100, 42101])

// discoverRaw: basic success
let n6Json = "{\"processName\":\"language_server\",\"markers\":[\"antigravity\"],\"csrfFlag\":\"--csrf_token\",\"portFlag\":\"--extension_server_port\",\"extraFlags\":[\"--app_data_dir\"]}"
let n6Ps = "  123 /tmp/antigravity/language_server --csrf_token secret --extension_server_port 9999 --app_data_dir antigravity\n"
let n6Lsof: (Int) -> String? = { pid in
    if pid == 123 {
        return "COMMAND PID USER FD TYPE DEVICE SIZE/OFF NODE NAME\nlang 123 u 10u IPv4 0 0 TCP 127.0.0.1:42100 (LISTEN)\n"
    }
    return nil
}
let n6Out = try! PluginHostLS.discoverRaw(n6Json, pluginId: "p", psOutput: n6Ps, lsof: n6Lsof)
let n6Data = n6Out.data(using: .utf8) ?? Data()
let n6Obj = (try? JSONSerialization.jsonObject(with: n6Data)) as? [String: Any] ?? [:]
check("n6 discover pid", n6Obj["pid"] as? Int == 123)
check("n6 discover csrf", n6Obj["csrf"] as? String == "secret")
check("n6 discover ports", n6Obj["ports"] as? [Int] == [42100])
check("n6 discover extensionPort", n6Obj["extensionPort"] as? Int == 9999)
let n6Extra = n6Obj["extra"] as? [String: String]
check("n6 discover extra", n6Extra?["app_data_dir"] == "antigravity")

// discoverRaw: nothing matches -> null
let n6NullOut = try! PluginHostLS.discoverRaw(n6Json, pluginId: "p", psOutput: "  999 /bin/bash\n", lsof: { _ in nil })
check("n6 discover null", n6NullOut == "null")

// discoverRaw: invalid json throws
var n6Threw = false
do { _ = try PluginHostLS.discoverRaw("not json", pluginId: "p") } catch { n6Threw = true }
check("n6 discover invalid throws", n6Threw)

// discoverRaw: missing csrf -> candidate skipped -> null
let n6NoCsrfPs = "  123 /tmp/antigravity/language_server --app_data_dir antigravity\n"
let n6NoCsrfOut = try! PluginHostLS.discoverRaw(n6Json, pluginId: "p", psOutput: n6NoCsrfPs, lsof: { _ in "x" })
check("n6 discover no csrf null", n6NoCsrfOut == "null")

// discoverRaw: no ports and no extension port -> null
let n6NoPortJson = "{\"processName\":\"language_server\",\"markers\":[\"antigravity\"],\"csrfFlag\":\"--csrf_token\"}"
let n6NoPortPs = "  123 /tmp/antigravity/language_server --csrf_token secret\n"
let n6NoPortOut = try! PluginHostLS.discoverRaw(n6NoPortJson, pluginId: "p", psOutput: n6NoPortPs, lsof: { _ in "" })
check("n6 discover no ports null", n6NoPortOut == "null")

// discoverRaw: marker rank 0 candidate preferred
let n6TwoJson = "{\"processName\":\"language_server\",\"markers\":[\"antigravity\"],\"csrfFlag\":\"--csrf_token\"}"
let n6TwoPs = "  1 /tmp/antigravity/language_server --csrf_token a\n  2 /tmp/windsurf/language_server --ide_name antigravity --csrf_token b\n"
let n6TwoLsof: (Int) -> String? = { _ in "x TCP 127.0.0.1:100 (LISTEN)\n" }
let n6TwoOut = try! PluginHostLS.discoverRaw(n6TwoJson, pluginId: "p", psOutput: n6TwoPs, lsof: n6TwoLsof)
let n6TwoData = n6TwoOut.data(using: .utf8) ?? Data()
let n6TwoObj = (try? JSONSerialization.jsonObject(with: n6TwoData)) as? [String: Any] ?? [:]
check("n6 discover prefers rank 0", n6TwoObj["pid"] as? Int == 2)

// discover alias
let n6AliasOut = try! PluginHostLS.discover(n6Json, pluginId: "p", psOutput: n6Ps, lsof: n6Lsof)
let n6AliasData = n6AliasOut.data(using: .utf8) ?? Data()
let n6AliasObj = (try? JSONSerialization.jsonObject(with: n6AliasData)) as? [String: Any] ?? [:]
check("n6 discover alias works", n6AliasObj["pid"] as? Int == 123 && (n6AliasObj["ports"] as? [Int]) == [42100])


// MARK: - Ignore (§36)

var igSessions: [AgentSession] = []
let igId = UUID()
AgentSessionReducer.apply(envelope("PermissionRequest", session: "ig", payload: ["tool_name": "Bash"], id: igId), to: &igSessions)
AgentSessionReducer.markIgnored(envelopeId: igId, in: &igSessions)
check("ignore: request cleared, session waits in its app",
      igSessions[0].pendingEnvelopeId == nil && igSessions[0].phase == .working && igSessions[0].waitingInApp)
AgentSessionReducer.apply(envelope("Notification", session: "ig", payload: ["message": "Claude needs your permission"]), to: &igSessions)
check("ignore: the agent's own-prompt notification keeps it", igSessions[0].waitingInApp)
AgentSessionReducer.apply(envelope("PostToolUse", session: "ig", payload: ["tool_name": "Bash"]), to: &igSessions)
check("ignore: the agent's next step clears it", !igSessions[0].waitingInApp)
AgentSessionReducer.markIgnored(envelopeId: UUID(), in: &igSessions)
check("ignore: unknown request changes nothing", !igSessions[0].waitingInApp)

// MARK: - Browser media (§42)

let bmPlayingJSON = #"{"hasMedia":true,"title":"Billie Jean","artist":"Michael Jackson","album":"","duration":294.5,"currentTime":6,"paused":false,"artwork":"https://i.ytimg.com/a.jpg"}"#
let bmInfo = BrowserMedia.parse(json: bmPlayingJSON)
check("browser media: page JSON fills title, artist, duration, elapsed, playing and browser id",
      bmInfo?.title == "Billie Jean" && bmInfo?.artist == "Michael Jackson"
      && bmInfo?.duration == 294.5 && bmInfo?.elapsed == 6
      && bmInfo?.isPlaying == true && bmInfo?.bundleId == BrowserMedia.bundleId)

let bmPausedJSON = #"{"hasMedia":true,"title":"Billie Jean","artist":"Michael Jackson","album":"","duration":294.5,"currentTime":6,"paused":true,"artwork":"https://i.ytimg.com/a.jpg"}"#
check("browser media: paused page JSON gives isPlaying false",
      BrowserMedia.parse(json: bmPausedJSON)?.isPlaying == false)
check("browser media: no media element → nil",
      BrowserMedia.parse(json: #"{"hasMedia":false,"title":"Page"}"#) == nil)
check("browser media: empty title → nil",
      BrowserMedia.parse(json: #"{"hasMedia":true,"title":""}"#) == nil)
check("browser media: malformed JSON → nil", BrowserMedia.parse(json: "not json") == nil)

check("browser media: artwork URL from the artwork field",
      BrowserMedia.artworkURL(json: bmPlayingJSON)?.absoluteString == "https://i.ytimg.com/a.jpg")
check("browser media: empty artwork → nil",
      BrowserMedia.artworkURL(json: #"{"artwork":""}"#) == nil)

func bmPlayer(_ title: String, playing: Bool) -> NowPlayingInfo {
    var x = NowPlayingInfo()
    x.title = title
    x.isPlaying = playing
    return x
}
let bmBrowserPlaying = bmPlayer("Browser", playing: true)
let bmSystemPlaying = bmPlayer("System", playing: true)
let bmBrowserPaused = bmPlayer("Browser", playing: false)
let bmSystemPaused = bmPlayer("System", playing: false)
check("browser media: both playing → browser",
      BrowserMedia.pick(system: bmSystemPlaying, browser: bmBrowserPlaying)?.title == "Browser")
check("browser media: browser paused, system playing → system",
      BrowserMedia.pick(system: bmSystemPlaying, browser: bmBrowserPaused)?.title == "System")
check("browser media: both paused → browser",
      BrowserMedia.pick(system: bmSystemPaused, browser: bmBrowserPaused)?.title == "Browser")
check("browser media: no browser, system paused → system",
      BrowserMedia.pick(system: bmSystemPaused, browser: nil)?.title == "System")
check("browser media: neither → nil", BrowserMedia.pick(system: nil, browser: nil) == nil)

// MARK: - Notch lock (§41)

check("lock: unlocked notch may close by itself", NotchLock.autoCloseAllowed(isLocked: false))
check("lock: locked notch never closes by itself", !NotchLock.autoCloseAllowed(isLocked: true))
check("lock: shortcut on an open, unlocked notch locks it", NotchLock.shortcut(isOpen: true, isLocked: false) == true)
check("lock: shortcut on an open, locked notch unlocks it", NotchLock.shortcut(isOpen: true, isLocked: true) == false)
check("lock: shortcut on a closed notch passes the key on", NotchLock.shortcut(isOpen: false, isLocked: false) == nil)
check("lock: tip names the shortcut and the lock", NotchLock.tip(shortcut: "cmd+l").contains("⌘L") && NotchLock.tip(shortcut: "cmd+l").contains("lock"))
check("lock: help text differs locked / unlocked",
      NotchLock.buttonHelp(isLocked: true, shortcut: "cmd+l").hasPrefix("Unlock") && NotchLock.buttonHelp(isLocked: false, shortcut: "cmd+l").hasPrefix("Lock"))
check("shortcut symbols: cmd+shift+o → ⌘⇧O", ShortcutKeys.symbols("cmd+shift+o") == "⌘⇧O")
check("shortcut symbols: ctrl+alt+l → ⌃⌥L", ShortcutKeys.symbols("ctrl+alt+l") == "⌃⌥L")

// MARK: - Accessibility (§39 D8)

check("accessibility: shouldPrompt trusted+prompted → false",
      !AccessibilityPolicy.shouldPrompt(trusted: true, alreadyPrompted: true))
check("accessibility: shouldPrompt trusted+not prompted → false",
      !AccessibilityPolicy.shouldPrompt(trusted: true, alreadyPrompted: false))
check("accessibility: shouldPrompt not trusted+prompted → false",
      !AccessibilityPolicy.shouldPrompt(trusted: false, alreadyPrompted: true))
check("accessibility: shouldPrompt not trusted+not prompted → true",
      AccessibilityPolicy.shouldPrompt(trusted: false, alreadyPrompted: false))
check("accessibility: trusted status says the shortcut works everywhere",
      AccessibilityPolicy.statusText(trusted: true).hasPrefix("On."))
check("accessibility: missing status points to System Settings",
      AccessibilityPolicy.statusText(trusted: false).hasPrefix("Off.")
      && AccessibilityPolicy.statusText(trusted: false).contains("Open System Settings"))
check("accessibility: settings URL opens the Accessibility privacy pane",
      AccessibilityPolicy.settingsURL.hasPrefix("x-apple.systempreferences:")
      && AccessibilityPolicy.settingsURL.contains("Privacy_Accessibility"))
check("accessibility: poll interval is positive and short",
      AccessibilityPolicy.pollInterval > 0 && AccessibilityPolicy.pollInterval <= 5)

// MARK: - Agent hook consent (§39 D3)

check("hooks consent: granted+false", AgentHooks.launchAction(consent: .granted, alreadyInstalled: false) == .install)
check("hooks consent: granted+true", AgentHooks.launchAction(consent: .granted, alreadyInstalled: true) == .install)
check("hooks consent: declined+true", AgentHooks.launchAction(consent: .declined, alreadyInstalled: true) == .nothing)
check("hooks consent: declined+false", AgentHooks.launchAction(consent: .declined, alreadyInstalled: false) == .nothing)
check("hooks consent: unknown+true", AgentHooks.launchAction(consent: .unknown, alreadyInstalled: true) == .install)
check("hooks consent: unknown+false", AgentHooks.launchAction(consent: .unknown, alreadyInstalled: false) == .ask)

check("hooks consent from: nil", AgentHooks.consent(from: nil) == .unknown)
check("hooks consent from: granted", AgentHooks.consent(from: "granted") == .granted)
check("hooks consent from: declined", AgentHooks.consent(from: "declined") == .declined)
check("hooks consent from: bogus", AgentHooks.consent(from: "bogus") == .unknown)

let ahDir = NSTemporaryDirectory() + "ah-\(UUID().uuidString)"
try FileManager.default.createDirectory(atPath: ahDir, withIntermediateDirectories: true)
let ahWith = ahDir + "/with.json"
let ahWithout = ahDir + "/without.json"
try Data(#"{"hooks":{"Stop":[{"hooks":[{"command":"/x/singularity-bridge --source claude"}]}]}}"#.utf8).write(to: URL(fileURLWithPath: ahWith))
try Data(#"{"hooks":{}}"#.utf8).write(to: URL(fileURLWithPath: ahWithout))
check("hooks isInstalled: config with marker", AgentHooks.isInstalled(configFiles: [ahWith], ownedPaths: []))
check("hooks isInstalled: config without marker", !AgentHooks.isInstalled(configFiles: [ahWithout], ownedPaths: []))
check("hooks isInstalled: missing config", !AgentHooks.isInstalled(configFiles: [ahDir + "/missing.json"], ownedPaths: []))
check("hooks isInstalled: owned path exists", AgentHooks.isInstalled(configFiles: [], ownedPaths: [ahDir]))
check("hooks isInstalled: no marker and missing owned", !AgentHooks.isInstalled(configFiles: [ahWithout], ownedPaths: [ahDir + "/missing-dir"]))
try? FileManager.default.removeItem(atPath: ahDir)

// MARK: - Exact-tab jump

check("tty: plain pty paths accepted", TerminalTabScript.isValidTTY("/dev/ttys003") && TerminalTabScript.isValidTTY("/dev/tty1"))
check("tty: anything else refused (no script injection)",
      !TerminalTabScript.isValidTTY("/dev/ttys003\" then do shell script \"x") && !TerminalTabScript.isValidTTY("/etc/passwd")
      && TerminalTabScript.source(bundleId: TerminalTabScript.terminalBundleId, tty: "/dev/ttys1\"") == nil)
check("tty script: Terminal.app script names the tty",
      TerminalTabScript.source(bundleId: TerminalTabScript.terminalBundleId, tty: "/dev/ttys007")?.contains("tty of t is \"/dev/ttys007\"") == true)
check("tty script: iTerm2 script walks sessions",
      TerminalTabScript.source(bundleId: TerminalTabScript.iTermBundleId, tty: "/dev/ttys007")?.contains("sessions of t") == true)
check("tty script: other apps get none", TerminalTabScript.source(bundleId: "com.mitchellh.ghostty", tty: "/dev/ttys007") == nil)
var ttySessions: [AgentSession] = []
AgentSessionReducer.apply(BridgeEnvelope(source: "claude", clientKind: "claude", event: "SessionStart",
    expectsResponse: false, sessionId: "tty-1", tty: "/dev/ttys009", terminalBundleId: "com.apple.Terminal",
    payload: .object([:])), to: &ttySessions)
check("reducer: tty kept for the jump", ttySessions.first?.tty == "/dev/ttys009")

// MARK: - Shortcut recording

check("shortcut: ctrl+o recorded by key code", ShortcutKeys.shortcutString(keyCode: 31, control: true, command: false, option: false, shift: false) == "ctrl+o")
check("shortcut: special keys get names the parser knows",
      ShortcutKeys.shortcutString(keyCode: 49, control: false, command: true, option: false, shift: false) == "cmd+space"
      && ShortcutKeys.shortcutString(keyCode: 36, control: true, command: false, option: true, shift: false) == "ctrl+alt+return"
      && ShortcutKeys.shortcutString(keyCode: 126, control: true, command: false, option: false, shift: false) == "ctrl+up")
check("shortcut: shift keeps the base key (ctrl+shift+1, not ctrl+shift+!)",
      ShortcutKeys.shortcutString(keyCode: 18, control: true, command: false, option: false, shift: true) == "ctrl+shift+1")
check("shortcut: a bare key is refused", ShortcutKeys.shortcutString(keyCode: 31, control: false, command: false, option: false, shift: false) == nil)
check("shortcut: shift alone is refused", ShortcutKeys.shortcutString(keyCode: 31, control: false, command: false, option: false, shift: true) == nil)
check("shortcut: unknown key refused", ShortcutKeys.shortcutString(keyCode: 999, control: true, command: false, option: false, shift: false) == nil)
check("shortcut: every name maps back to its code",
      ShortcutKeys.codes.allSatisfy { ShortcutKeys.name(forKeyCode: $0.value) == $0.key })

// MARK: - Bridge install replaces the binary atomically

let biDir = tempDir + "/bridge-install"
try? FileManager.default.createDirectory(atPath: biDir, withIntermediateDirectories: true)
let biSource = URL(fileURLWithPath: biDir + "/bundled-bridge")
let biDest = URL(fileURLWithPath: biDir + "/bin/singularity-bridge")
try? Data("v1".utf8).write(to: biSource)
let biFirst = (try? BridgeInstaller.installAtomically(from: biSource, to: biDest)) ?? false
check("bridge install: fresh install writes the binary", biFirst
      && (try? String(contentsOf: biDest, encoding: .utf8)) == "v1")
let biPerms = ((try? FileManager.default.attributesOfItem(atPath: biDest.path))?[.posixPermissions] as? NSNumber)?.intValue
check("bridge install: installed binary is executable", biPerms == 0o755)
check("bridge install: unchanged binary is not rewritten",
      (try? BridgeInstaller.installAtomically(from: biSource, to: biDest)) == false)
let oldInode = (try? FileManager.default.attributesOfItem(atPath: biDest.path))?[.systemFileNumber] as? Int
let heldOpen = FileHandle(forReadingAtPath: biDest.path)
try? Data("v2".utf8).write(to: biSource)
_ = try? BridgeInstaller.installAtomically(from: biSource, to: biDest)
let newInode = (try? FileManager.default.attributesOfItem(atPath: biDest.path))?[.systemFileNumber] as? Int
check("bridge install: update is a rename over the old file (new inode)", oldInode != nil && newInode != nil && oldInode != newInode)
check("bridge install: a process still holding the old binary keeps reading it",
      heldOpen.flatMap { String(data: $0.readDataToEndOfFile(), encoding: .utf8) } == "v1")
check("bridge install: no staging files left behind",
      ((try? FileManager.default.contentsOfDirectory(atPath: biDir + "/bin")) ?? []) == ["singularity-bridge"])

// MARK: - ~/.singularity-app housekeeping

let slDir = tempDir + "/statusline-cleanup"
try? FileManager.default.createDirectory(atPath: slDir, withIntermediateDirectories: true)
let ownSL = slDir + "/own.json"
try? Data(#"{"statusLine":{"type":"command","command":"/Users/x/.singularity-app/bin/singularity-statusline"},"theme":"dark"}"#.utf8).write(to: URL(fileURLWithPath: ownSL))
check("cleanup: Singularity's own statusLine is removed",
      (try? AppDataCleanup.removeOwnStatusLine(settingsPath: ownSL)) == true)
let ownAfter = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: ownSL)))) as? [String: Any]
check("cleanup: other settings survive the statusLine removal",
      ownAfter?["statusLine"] == nil && ownAfter?["theme"] as? String == "dark")
let foreignSL = slDir + "/foreign.json"
let foreignText = #"{"statusLine":{"type":"command","command":"/usr/local/bin/my-status"}}"#
try? Data(foreignText.utf8).write(to: URL(fileURLWithPath: foreignSL))
check("cleanup: a foreign statusLine is left untouched",
      (try? AppDataCleanup.removeOwnStatusLine(settingsPath: foreignSL)) == false
      && (try? String(contentsOfFile: foreignSL, encoding: .utf8)) == foreignText)
check("cleanup: missing settings file is a no-op",
      (try? AppDataCleanup.removeOwnStatusLine(settingsPath: slDir + "/missing.json")) == false)
try? FileManager.default.createDirectory(atPath: slDir + "/bin", withIntermediateDirectories: true)
FileManager.default.createFile(atPath: slDir + "/bin/singularity-statusline", contents: nil)
FileManager.default.createFile(atPath: slDir + "/rate-limits.json", contents: nil)
FileManager.default.createFile(atPath: slDir + "/bin/singularity-bridge", contents: nil)
check("cleanup: usage script and cache removed, bridge kept",
      AppDataCleanup.removeUsageLeftovers(in: slDir) == 2
      && FileManager.default.fileExists(atPath: slDir + "/bin/singularity-bridge"))


let openTab = UUID(), closedTab = UUID()
let orphanNames = AppDataCleanup.orphanLogs(
    fileNames: ["\(openTab.uuidString).log", "\(closedTab.uuidString).log", "notes.log", "x.txt", ".DS_Store"],
    openTabIds: [openTab])
check("cleanup: only the closed tab's log is an orphan", orphanNames == ["\(closedTab.uuidString).log"])

let cleanDir = tempDir + "/cleanup"
let cleanSessions = cleanDir + "/sessions"
try? FileManager.default.createDirectory(atPath: cleanSessions, withIntermediateDirectories: true)
for id in [openTab, closedTab] { FileManager.default.createFile(atPath: AppDataCleanup.logPath(for: id, in: cleanSessions), contents: Data("x".utf8)) }
FileManager.default.createFile(atPath: cleanSessions + "/keep-me.txt", contents: nil)
let prunedCount = AppDataCleanup.pruneOrphanLogs(openTabIds: [openTab], in: cleanSessions)
check("cleanup: prune removes one orphan and keeps the open tab's log",
      prunedCount == 1
      && FileManager.default.fileExists(atPath: AppDataCleanup.logPath(for: openTab, in: cleanSessions))
      && !FileManager.default.fileExists(atPath: AppDataCleanup.logPath(for: closedTab, in: cleanSessions)))
check("cleanup: other files in sessions/ are left alone",
      FileManager.default.fileExists(atPath: cleanSessions + "/keep-me.txt"))

try? FileManager.default.createDirectory(atPath: cleanDir + "/stt-venv/bin", withIntermediateDirectories: true)
FileManager.default.createFile(atPath: cleanDir + "/stt-debug.log", contents: nil)
FileManager.default.createFile(atPath: cleanDir + "/plugin.log", contents: nil)
check("cleanup: voice leftovers removed", AppDataCleanup.removeVoiceLeftovers(in: cleanDir) == 2
      && !FileManager.default.fileExists(atPath: cleanDir + "/stt-venv"))
check("cleanup: other data files kept", FileManager.default.fileExists(atPath: cleanDir + "/plugin.log"))
check("cleanup: second run is a no-op", AppDataCleanup.removeVoiceLeftovers(in: cleanDir) == 0)

// MARK: - Paths with spaces in shell commands

check("shell quote: ordinary path left as-is (no config churn)",
      ShellQuote.quote("/Users/me/.singularity-app/bin/singularity-bridge") == "/Users/me/.singularity-app/bin/singularity-bridge")
check("shell quote: a path with a space is single-quoted",
      ShellQuote.quote("/Users/John Smith/x") == "'/Users/John Smith/x'")
check("shell quote: an apostrophe is escaped", ShellQuote.quote("/a/O'Brien") == #"'/a/O'\''Brien'"#)

let spacedDir = tempDir + "/John Smith/.singularity-app/bin"
try? FileManager.default.createDirectory(atPath: spacedDir, withIntermediateDirectories: true)
let spacedBridge = spacedDir + "/singularity-bridge"
let spacedMark = tempDir + "/spaced-bridge-ran"
try? "#!/bin/sh\ntouch '\(spacedMark)'\n".write(toFile: spacedBridge, atomically: true, encoding: .utf8)
chmod(spacedBridge, 0o755)
let spacedSettings = tempDir + "/spaced-settings.json"
_ = try? ClaudeHookInstaller.install(settingsPath: spacedSettings, bridgePath: spacedBridge)
let spacedRoot = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: spacedSettings)))) as? [String: Any]
let spacedCommand = ((((spacedRoot?["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]])?.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String) ?? ""
let sh = Process(); sh.executableURL = URL(fileURLWithPath: "/bin/sh"); sh.arguments = ["-c", spacedCommand]
sh.standardOutput = Pipe(); sh.standardError = Pipe()
try? sh.run(); sh.waitUntilExit()
check("hook command: runs through a shell when the home folder has a space",
      sh.terminationStatus == 0 && FileManager.default.fileExists(atPath: spacedMark))

// MARK: - OpenClaw handler runtime

let ocSource = OpenClawHookInstaller.handlerSource(bridgePath: "/tmp/bridge")
check("openclaw handler: uses node:child_process (works on Node and Bun)",
      ocSource.contains("from \"node:child_process\""))
check("openclaw handler: no Bun-only API (the gateway runs on Node)",
      !ocSource.contains("Bun.spawn") && !ocSource.contains("Bun.file"))

// MARK: - Overlapping permission requests

var overlap: [AgentSession] = []
let firstReq = envelope("PermissionRequest", session: "ov-1", payload: ["tool_name": "Bash"])
check("overlap: first request supersedes nothing",
      AgentSessionReducer.supersededEnvelopeId(by: firstReq, in: overlap) == nil)
AgentSessionReducer.apply(firstReq, to: &overlap)
let secondReq = envelope("PermissionRequest", session: "ov-1", payload: ["tool_name": "Edit"])
check("overlap: a second request in the same session frees the first",
      AgentSessionReducer.supersededEnvelopeId(by: secondReq, in: overlap) == firstReq.id)
check("overlap: a request in another session frees nothing",
      AgentSessionReducer.supersededEnvelopeId(by: envelope("PermissionRequest", session: "ov-2"), in: overlap) == nil)
check("overlap: non-permission events free nothing",
      AgentSessionReducer.supersededEnvelopeId(by: envelope("PostToolUse", session: "ov-1"), in: overlap) == nil)

// MARK: - Multi-select questions

let msInput = JSONValue(any: ["questions": [
    ["id": "langs", "question": "Which languages?", "multiSelect": true,
     "options": [["label": "Swift"], ["label": "Python"], ["label": "Go"]]],
    ["id": "go", "question": "Ship it?", "multiSelect": false, "options": ["Yes", "No"]],
]])
let msQuestions = AgentSessionReducer.parseQuestions(msInput)
check("questions: multiSelect parsed", msQuestions.first?.multiSelect == true && msQuestions.last?.multiSelect == false)
let msAnswers = (AgentSessionReducer.answerPayload(
    toolInput: msInput, questions: msQuestions,
    selections: ["langs": ["Swift", "Go"], "go": ["Yes"]]
).foundationObject as? [String: Any])?["answers"] as? [String: Any] ?? [:]
check("questions: multi-select answer is an array of labels",
      msAnswers["Which languages?"] as? [String] == ["Swift", "Go"])
check("questions: single-choice answer stays a string", msAnswers["Ship it?"] as? String == "Yes")
check("questions: no multiSelect key means single choice",
      AgentSessionReducer.parseQuestions(JSONValue(any: ["questions": [["question": "Q?", "options": ["A"]]]])).first?.multiSelect == false)

// MARK: - Reducer: terminal hint (slice E)

var jumpSessions: [AgentSession] = []
AgentSessionReducer.apply(BridgeEnvelope(
    source: "claude", clientKind: "claude", event: "SessionStart",
    expectsResponse: false, cwd: "/tmp", sessionId: "jump-1", tty: "/dev/ttys001",
    terminalBundleId: "com.googlecode.iterm2", payload: .object([:])
), to: &jumpSessions)
check("reducer: terminal bundle id captured",
      jumpSessions.first?.terminalBundleId == "com.googlecode.iterm2")
check("reducer: iTerm shown by name", jumpSessions.first?.terminalDisplayName == "iTerm")
var ownTabSessions: [AgentSession] = []
AgentSessionReducer.apply(BridgeEnvelope(
    source: "claude", clientKind: "claude", event: "SessionStart",
    expectsResponse: false, cwd: "/tmp", sessionId: "own-tab-1", tty: nil,
    terminalBundleId: "io.github.koc-z3.singularity", payload: .object([:])
), to: &ownTabSessions)
check("reducer: agent in an Singularity tab is labelled Singularity, not \"app\"",
      ownTabSessions.first?.terminalDisplayName == "Singularity")
AgentSessionReducer.apply(BridgeEnvelope(
    source: "claude", clientKind: "claude", event: "UserPromptSubmit",
    expectsResponse: false, cwd: "/tmp", sessionId: "own-tab-1",
    singularityTabId: "8E6A2C5B-0000-4000-8000-000000000001", payload: .object([:])
), to: &ownTabSessions)
check("reducer: notch tab id captured for jump",
      ownTabSessions.first?.singularityTabId == "8E6A2C5B-0000-4000-8000-000000000001")
let tabEnvelopeData = try! JSONEncoder().encode(BridgeEnvelope(
    source: "claude", clientKind: "claude", event: "Stop", expectsResponse: false,
    singularityTabId: "T1", payload: .object([:])))
check("protocol: tab id round-trips",
      (try? JSONDecoder().decode(BridgeEnvelope.self, from: tabEnvelopeData))?.singularityTabId == "T1")
let oldBridgeJSON = Data(#"{"v":1,"id":"8E6A2C5B-0000-4000-8000-000000000002","source":"claude","clientKind":"claude","event":"Stop","expectsResponse":false,"payload":{}}"#.utf8)
check("protocol: envelope from an older bridge (no tab id) still decodes",
      (try? JSONDecoder().decode(BridgeEnvelope.self, from: oldBridgeJSON)) != nil)

// MARK: - Transcript tail summary (video-parity task F)

let transcriptPath = tempDir + "/transcript.jsonl"
try! Data("""
{"type":"user","message":{"content":[{"type":"text","text":"do the thing"}]}}
{"type":"assistant","message":{"content":[{"type":"text","text":"On it."}]}}
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash"}]}}
{"type":"assistant","message":{"content":[{"type":"text","text":"Shipped the routing update.\\n- All tests passing"}]}}
{"type":"system","subtype":"stop"}
""".utf8).write(to: URL(fileURLWithPath: transcriptPath))
let summary = TranscriptTail.lastAssistantText(path: transcriptPath)
check("transcript: last assistant text extracted",
      summary == "Shipped the routing update.\n- All tests passing", summary ?? "nil")
check("transcript: skips non-text assistant entries", summary?.contains("Bash") == false)
check("transcript: missing file returns nil",
      TranscriptTail.lastAssistantText(path: tempDir + "/nope.jsonl") == nil)

// MARK: - Keychain store round-trip (round-2 task 7)
// Uses a unique throwaway account under Singularity's own service; the
// item is deleted again before the process exits.

let kcAccount = "hooks-test-\(ProcessInfo.processInfo.processIdentifier)"
check("keychain: read of missing item is nil", KeychainStore.read(kcAccount) == nil)
check("keychain: delete of missing item succeeds", KeychainStore.delete(kcAccount))
check("keychain: write creates", KeychainStore.write(kcAccount, value: "secret-1"))
check("keychain: read back", KeychainStore.read(kcAccount) == "secret-1")
check("keychain: exists", KeychainStore.exists(kcAccount))
check("keychain: write updates in place", KeychainStore.write(kcAccount, value: "secret-2")
      && KeychainStore.read(kcAccount) == "secret-2")
check("keychain: delete removes", KeychainStore.delete(kcAccount)
      && KeychainStore.read(kcAccount) == nil)
// Belt-and-braces cleanup: exit() below skips any pending defers, so
// remove the throwaway item explicitly even if a check above failed.
KeychainStore.delete(kcAccount)

// MARK: - Pruning (pending sessions outlive the stale cutoff)

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
func pruneFixture() -> [AgentSession] {
    var list: [AgentSession] = []
    AgentSessionReducer.apply(envelope("SessionStart", session: "p-working"), to: &list, now: t0)
    AgentSessionReducer.apply(envelope("PermissionRequest", session: "p-pending",
        payload: ["tool_name": "Bash", "tool_input": ["command": "ls"]]), to: &list, now: t0)
    AgentSessionReducer.apply(envelope("Stop", session: "p-done"), to: &list, now: t0)
    return list
}
var pruned = pruneFixture()
check("prune fixture: one working, one pending, one done",
      Set(pruned.map(\.phase)) == [.working, .awaitingApproval, .done])
AgentSessionReducer.prune(&pruned, now: t0.addingTimeInterval(7 * 3600))
check("prune: an approval left 7 h is still answerable",
      pruned.contains { $0.phase == .awaitingApproval })
check("prune: idle working and done sessions go after 7 h",
      !pruned.contains { $0.phase == .working || $0.phase == .done })
AgentSessionReducer.prune(&pruned, now: t0.addingTimeInterval(25 * 3600))
check("prune: pending goes once the bridge timeout has passed", pruned.isEmpty)

// MARK: - Installer writes keep the user's file intact

let fsDir = tempDir + "/write-safety"
try? FileManager.default.createDirectory(atPath: fsDir, withIntermediateDirectories: true)
let privatePath = fsDir + "/private-settings.json"
try? Data(#"{"env":{"TOKEN":"x"},"statusLine":{"command":"/usr/local/bin/x"}}"#.utf8).write(to: URL(fileURLWithPath: privatePath))
chmod(privatePath, 0o600)
_ = try? ClaudeHookInstaller.install(settingsPath: privatePath, bridgePath: bridgePath)
let privatePerms = ((try? FileManager.default.attributesOfItem(atPath: privatePath))?[.posixPermissions] as? NSNumber)?.intValue
check("installer: owner-only (0600) settings stay owner-only", privatePerms == 0o600)
let privateText = (try? String(contentsOfFile: privatePath, encoding: .utf8)) ?? ""
check("installer: paths are not rewritten with escaped slashes", !privateText.contains("\\/"))

let realTarget = fsDir + "/dotfiles-settings.json"
let linkPath = fsDir + "/linked-settings.json"
try? Data("{}".utf8).write(to: URL(fileURLWithPath: realTarget))
try? FileManager.default.createSymbolicLink(atPath: linkPath, withDestinationPath: realTarget)
_ = try? ClaudeHookInstaller.install(settingsPath: linkPath, bridgePath: bridgePath)
let linkStillLink = (try? FileManager.default.destinationOfSymbolicLink(atPath: linkPath)) == realTarget
check("installer: a symlinked settings file stays a symlink", linkStillLink)
check("installer: hooks land in the symlink's target",
      ((try? String(contentsOfFile: realTarget, encoding: .utf8)) ?? "").contains("singularity-bridge"))

// MARK: - Hermes config: enabling the plugin

func enable(_ yaml: String) -> String { HermesConfigEditor.insertPlugin(pluginName: "singularity", into: yaml) ?? "<nil>" }
check("hermes config: no plugins section → block appended",
      enable("model: x\n") == "model: x\n\nplugins:\n  enabled:\n    - singularity\n")
check("hermes config: block list gains the plugin",
      enable("plugins:\n  enabled:\n    - web-ddgs\n  disabled: []\n")
        == "plugins:\n  enabled:\n    - singularity\n    - web-ddgs\n  disabled: []\n")
let alreadyOn = "plugins:\n  enabled:\n    - web-ddgs\n    - singularity\n  disabled: []\n"
check("hermes config: already enabled → unchanged", enable(alreadyOn) == alreadyOn)
check("hermes config: quoted entry counts as enabled",
      enable("plugins:\n  enabled:\n    - \"singularity\"\n") == "plugins:\n  enabled:\n    - \"singularity\"\n")
check("hermes config: empty inline list (Hermes's own style) stays valid",
      enable("plugins:\n  enabled: []\n  disabled: []\n") == "plugins:\n  enabled: [singularity]\n  disabled: []\n")
check("hermes config: inline list gains the plugin",
      enable("plugins:\n  enabled: [web-ddgs, web-exa]\n") == "plugins:\n  enabled: [web-ddgs, web-exa, singularity]\n")
let inlineOn = "plugins:\n  enabled: ['singularity']\n"
check("hermes config: inline list already enabled → unchanged", enable(inlineOn) == inlineOn)
check("hermes config: plugins: {} becomes a block",
      enable("plugins: {}\nmodel: x\n") == "plugins:\n  enabled:\n    - singularity\nmodel: x\n")
check("hermes config: enabled: null becomes a block",
      enable("plugins:\n  enabled: null\n") == "plugins:\n  enabled:\n    - singularity\n")
check("hermes config: nested plugins: key elsewhere is ignored",
      enable("browser:\n  plugins:\n    - x\n") == "browser:\n  plugins:\n    - x\n\nplugins:\n  enabled:\n    - singularity\n")
check("hermes config: plugins without enabled gains it",
      enable("plugins:\n  disabled: []\n") == "plugins:\n  enabled:\n    - singularity\n  disabled: []\n")

// MARK: - plugin.log line (metadata only)

let secretPayload: [String: Any] = [
    "hook_event_name": "PostToolUse", "session_id": "s-1", "tool_name": "Bash",
    "tool_result": ["output": "SECRET-TOOL-OUTPUT"], "message": "SECRET-REPLY",
    "completed": true,
]
let logLine = PluginLogLine.make(payload: secretPayload)
check("plugin log: keeps event, session and tool",
      logLine.contains("event=PostToolUse") && logLine.contains("session=s-1") && logLine.contains("tool=Bash"))
check("plugin log: never writes payload contents",
      !logLine.contains("SECRET-TOOL-OUTPUT") && !logLine.contains("SECRET-REPLY"))
check("plugin log: one line per event", logLine.filter { $0 == "\n" }.count == 1 && logLine.hasSuffix("\n"))

// MARK: - Screen signature (display-change detection)

let builtIn = (uuid: Optional("A"), frame: CGRect(x: 0, y: 0, width: 1512, height: 982))
let external = (uuid: Optional("B"), frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440))
check("screens: order does not matter",
      ScreenSignature.make([builtIn, external]) == ScreenSignature.make([external, builtIn]))
check("screens: resolution change on the same display is a change",
      ScreenSignature.make([builtIn])
        != ScreenSignature.make([(uuid: "A", frame: CGRect(x: 0, y: 0, width: 1800, height: 1169))]))
check("screens: display swap with the same frame is a change",
      ScreenSignature.make([external])
        != ScreenSignature.make([(uuid: "C", frame: external.frame)]))
let mirror = (uuid: Optional<String>.none, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
check("screens: unplugging one of two identical mirrored screens is a change",
      ScreenSignature.make([mirror, mirror]) != ScreenSignature.make([mirror]))
check("screens: unchanged setup is not a change",
      ScreenSignature.make([builtIn, external]) == ScreenSignature.make([builtIn, external]))

print(failures == 0 ? "\nALL PASS" : "\n\(failures) FAILURES")
// MARK: - Rebrand: moving an AskAgent install over (PLAN.md §43)

do {
    let home = tempDir + "/legacy-home"
    let fm = FileManager.default
    func write(_ path: String, _ text: String) {
        try? fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try? Data(text.utf8).write(to: URL(fileURLWithPath: path))
    }
    func json(_ path: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path)))) as? [String: Any]
    }
    write(home + "/.askagent/bookmarks.json", "[1]")
    write(home + "/.askagent/agent.sock", "")
    write(home + "/.askagent/bin/askagent-bridge", "old")
    write(home + "/Library/Application Support/AskAgent/usage/x.json", "{}")
    let oldHook = #"{"hooks":[{"type":"command","command":"/Users/x/.askagent/bin/askagent-bridge --source claude --event Stop"}]}"#
    let otherHook = #"{"hooks":[{"type":"command","command":"/usr/local/bin/notify"}]}"#
    write(home + "/.claude/settings.json", #"{"theme":"dark","statusLine":{"type":"command","command":"/Users/x/.askagent/bin/askagent-statusline"},"hooks":{"Stop":["# + oldHook + "," + otherHook + "]}}")
    write(home + "/.codex/hooks.json", #"{"hooks":{"Stop":["# + oldHook + "]}}")
    write(home + "/.config/opencode/plugins/askagent.js", "// old")
    write(home + "/.config/opencode/opencode.json", #"{"plugin":["file:///Users/x/.config/opencode/plugins/askagent.js","other-plugin"]}"#)
    write(home + "/.openclaw/hooks/askagent-openclaw/HOOK.md", "old")
    write(home + "/.openclaw/openclaw.json", #"{"hooks":{"internal":{"enabled":true,"entries":["askagent-openclaw","mine"]}}}"#)
    write(home + "/.hermes/plugins/askagent/plugin.yaml", "old")
    write(home + "/.hermes/config.yaml", "plugins:\n  enabled:\n    - camofox\n    - askagent\nsecurity:\n  approval:\n    transport: askagent\n")

    let suite = "singularity.hookstest.legacy.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.set("kept", forKey: "already")
    let report = LegacyRename.run(home: home, defaults: defaults, newDomain: suite,
                                  oldDefaults: ["agentHooksConsent": "granted", "already": "old"])
    check("rename: data folder moved", report?.movedDataFolder == true
          && fm.fileExists(atPath: home + "/.singularity-app/bookmarks.json")
          && !fm.fileExists(atPath: home + "/.askagent"))
    check("rename: old socket and old bridge are not carried over",
          !fm.fileExists(atPath: home + "/.singularity-app/agent.sock")
          && !fm.fileExists(atPath: home + "/.singularity-app/bin/askagent-bridge"))
    check("rename: usage folder moved", report?.movedUsageFolder == true
          && fm.fileExists(atPath: home + "/Library/Application Support/Singularity/usage/x.json"))
    check("rename: old settings copied, newer ones kept",
          defaults.string(forKey: "agentHooksConsent") == "granted" && defaults.string(forKey: "already") == "kept")
    let claude = json(home + "/.claude/settings.json")
    let claudeStop = (claude?["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]]
    check("rename: old Claude hook and status line removed, foreign hook and settings kept",
          claudeStop?.count == 1 && claude?["statusLine"] == nil && claude?["theme"] as? String == "dark"
          && ((claudeStop?.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String) == "/usr/local/bin/notify")
    check("rename: old Codex hook removed", (json(home + "/.codex/hooks.json")?["hooks"]) == nil)
    check("rename: old OpenCode plugin removed, other plugin kept",
          !fm.fileExists(atPath: home + "/.config/opencode/plugins/askagent.js")
          && (json(home + "/.config/opencode/opencode.json")?["plugin"] as? [String]) == ["other-plugin"])
    let claw = ((json(home + "/.openclaw/openclaw.json")?["hooks"] as? [String: Any])?["internal"] as? [String: Any])?["entries"] as? [String]
    check("rename: old OpenClaw hook removed, other entry kept",
          claw == ["mine"] && !fm.fileExists(atPath: home + "/.openclaw/hooks/askagent-openclaw"))
    check("rename: Hermes plugin and transport renamed",
          !fm.fileExists(atPath: home + "/.hermes/plugins/askagent")
          && (try? String(contentsOfFile: home + "/.hermes/config.yaml", encoding: .utf8))
             == "plugins:\n  enabled:\n    - camofox\n    - singularity\nsecurity:\n  approval:\n    transport: singularity\n")
    check("rename: inline Hermes list renamed, other lines untouched",
          LegacyRename.renamedHermesConfig("plugins:\n  enabled: [a, askagent]\nname: askagent-x\n")
          == "plugins:\n  enabled: [a, singularity]\nname: askagent-x\n")

    // Runs once: a second AskAgent folder appearing later is left alone.
    write(home + "/.askagent/late.json", "{}")
    check("rename: runs only once", LegacyRename.run(home: home, defaults: defaults, newDomain: suite, oldDefaults: [:]) == nil
          && fm.fileExists(atPath: home + "/.askagent/late.json"))
    // Never overwrites a Singularity folder that already exists.
    check("rename: an existing new folder is never overwritten",
          LegacyRename.moveFolder(from: home + "/.askagent", to: home + "/.singularity-app") == false
          && fm.fileExists(atPath: home + "/.singularity-app/bookmarks.json"))
    // The JSON installer replaces an old-name entry on install.
    let reinstall = tempDir + "/legacy-reinstall.json"
    write(reinstall, #"{"hooks":{"Stop":["# + oldHook + "]}}")
    _ = try? JSONHookInstaller.install(settingsPath: reinstall, bridgePath: "/b/singularity-bridge", source: "claude", events: ["Stop"], matcherEvents: [])
    let reStop = ((json(reinstall)?["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]]) ?? []
    check("rename: install replaces the old-name hook entry",
          reStop.count == 1 && (((reStop.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String) ?? "").contains("singularity-bridge"))
    UserDefaults().removePersistentDomain(forName: suite)
}

exit(failures == 0 ? 0 : 1)
