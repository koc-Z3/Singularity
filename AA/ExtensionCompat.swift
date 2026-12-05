// ExtensionCompat.swift
// Singularity-specific (PLAN.md §47): Chrome extensions on WebKit. WebKit's
// extension API leaves out some of Chrome's constants (webRequest.ResourceType
// and friends), events and whole namespaces (idle). A Chrome extension that
// touches one at start-up throws, and WebKit reports only "The background
// content failed to load" — AdBlock did exactly that. Before an extension
// loads, its background is pointed at a small wrapper that first runs
// `singularity-compat.js`, which adds the missing pieces (never replacing
// what WebKit has), then the extension's own background. The manifest as
// installed is kept next to it, so the change is made again from the
// original each time and can be undone.

import Foundation

enum ExtensionCompat {
    static let scriptName = "singularity-compat.js"
    static let wrapperName = "singularity-background.js"
    static let pageName = "singularity-background.html"
    static let originalManifestName = "manifest.singularity-original.json"

    /// Points the extension's background at the compatibility script.
    /// Returns false when there is nothing to do (no background, or a
    /// manifest it can't read); it then leaves the folder as it is.
    @discardableResult
    static func prepare(folder: URL) throws -> Bool {
        let fm = FileManager.default
        let manifestURL = folder.appendingPathComponent("manifest.json")
        let originalURL = folder.appendingPathComponent(originalManifestName)
        let source = fm.fileExists(atPath: originalURL.path) ? originalURL : manifestURL
        guard let data = try? Data(contentsOf: source),
              var manifest = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let background = manifest["background"] as? [String: Any],
              let patched = patchedBackground(background, folder: folder) else { return false }
        if source == manifestURL { try data.write(to: originalURL, options: .atomic) }
        manifest["background"] = patched.background
        try writeIfChanged(Data(script.utf8), to: folder.appendingPathComponent(scriptName))
        for (name, text) in patched.files {
            try writeIfChanged(Data(text.utf8), to: folder.appendingPathComponent(name))
        }
        let out = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try writeIfChanged(out, to: manifestURL)
        return true
    }

    /// The new background entry and the generated files it needs.
    static func patchedBackground(_ background: [String: Any], folder: URL)
        -> (background: [String: Any], files: [String: String])? {
        var result = background
        let isModule = (background["type"] as? String) == "module"
        if let worker = background["service_worker"] as? String, !worker.isEmpty {
            let path = "/" + worker.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let text = isModule
                ? "import \"/\(scriptName)\";\nimport \"\(path)\";\n"
                : "importScripts(\"/\(scriptName)\", \"\(path)\");\n"
            result["service_worker"] = wrapperName
            return (result, [wrapperName: text])
        }
        if let scripts = background["scripts"] as? [String], !scripts.isEmpty {
            result["scripts"] = [scriptName] + scripts.filter { $0.trimmingCharacters(in: CharacterSet(charactersIn: "/")) != scriptName }
            return (result, [:])
        }
        if let page = background["page"] as? String, !page.isEmpty,
           let html = try? String(contentsOf: folder.appendingPathComponent(page), encoding: .utf8) {
            let tag = "<script src=\"/\(scriptName)\"></script>"
            var text = html
            if let head = text.range(of: "<head[^>]*>", options: [.regularExpression, .caseInsensitive]) {
                text.insert(contentsOf: tag, at: head.upperBound)
            } else {
                text = tag + text
            }
            // The page's own relative links still resolve: it sits in the same folder.
            let dir = (page as NSString).deletingLastPathComponent
            let name = dir.isEmpty ? pageName : dir + "/" + pageName
            result["page"] = name
            return (result, [name: text])
        }
        return nil
    }

    private static func writeIfChanged(_ data: Data, to url: URL) throws {
        if (try? Data(contentsOf: url)) == data { return }
        try data.write(to: url, options: .atomic)
    }

    /// Runs in the extension's background before its own code.
    static let script = #"""
// Chrome's API constants (enums) that WebKit's extension API leaves out.
(() => {
  const E = (...v) => Object.freeze(Object.fromEntries(v.map(x => [x.toUpperCase().replace(/[^A-Z0-9]/g, '_'), x])));
  const enums = {
    webRequest: {
      ResourceType: E('main_frame', 'sub_frame', 'stylesheet', 'script', 'image', 'font', 'object', 'xmlhttprequest', 'ping', 'csp_report', 'media', 'websocket', 'other'),
      OnBeforeRequestOptions: E('blocking', 'requestBody', 'extraHeaders'),
      OnBeforeSendHeadersOptions: E('requestHeaders', 'blocking', 'extraHeaders'),
      OnSendHeadersOptions: E('requestHeaders', 'extraHeaders'),
      OnHeadersReceivedOptions: E('blocking', 'responseHeaders', 'extraHeaders'),
      OnAuthRequiredOptions: E('responseHeaders', 'blocking', 'asyncBlocking', 'extraHeaders'),
      OnResponseStartedOptions: E('responseHeaders', 'extraHeaders'),
      OnBeforeRedirectOptions: E('responseHeaders', 'extraHeaders'),
      OnCompletedOptions: E('responseHeaders', 'extraHeaders'),
      OnErrorOccurredOptions: E('extraHeaders'),
    },
    declarativeNetRequest: {
      ResourceType: E('main_frame', 'sub_frame', 'stylesheet', 'script', 'image', 'font', 'object', 'xmlhttprequest', 'ping', 'csp_report', 'media', 'websocket', 'other'),
      RuleActionType: E('block', 'redirect', 'allow', 'upgradeScheme', 'modifyHeaders', 'allowAllRequests'),
      DomainType: E('firstParty', 'thirdParty'),
      HeaderOperation: E('append', 'set', 'remove'),
      RequestMethod: E('connect', 'delete', 'get', 'head', 'options', 'patch', 'post', 'put', 'other'),
      UnsupportedRegexReason: E('syntaxError', 'memoryLimitExceeded'),
    },
    runtime: {
      OnInstalledReason: E('install', 'update', 'chrome_update', 'shared_module_update'),
      OnRestartRequiredReason: E('app_update', 'os_update', 'periodic'),
      PlatformOs: E('mac', 'win', 'android', 'cros', 'linux', 'openbsd', 'fuchsia'),
      PlatformArch: E('arm', 'arm64', 'x86-32', 'x86-64', 'mips', 'mips64'),
      ContextType: E('TAB', 'POPUP', 'BACKGROUND', 'OFFSCREEN_DOCUMENT', 'SIDE_PANEL', 'DEVELOPER_TOOLS'),
    },
    tabs: {
      TabStatus: E('unloaded', 'loading', 'complete'),
      MutedInfoReason: E('user', 'capture', 'extension'),
      WindowType: E('normal', 'popup', 'panel', 'app', 'devtools'),
      ZoomSettingsMode: E('automatic', 'manual', 'disabled'),
      ZoomSettingsScope: E('per-origin', 'per-tab'),
    },
    windows: { WindowType: E('normal', 'popup', 'panel', 'app', 'devtools'), WindowState: E('normal', 'minimized', 'maximized', 'fullscreen', 'locked-fullscreen'), CreateType: E('normal', 'popup', 'panel') },
    contextMenus: { ContextType: E('all', 'page', 'frame', 'selection', 'link', 'editable', 'image', 'video', 'audio', 'launcher', 'browser_action', 'page_action', 'action'), ItemType: E('normal', 'checkbox', 'radio', 'separator') },
    scripting: { ExecutionWorld: E('ISOLATED', 'MAIN') },
    storage: {},
  };
  // APIs WebKit does not have at all: a minimal stand-in, so a Chrome
  // extension that touches them at start-up keeps running.
  const event = () => {
    const listeners = new Set();
    return { addListener: f => listeners.add(f), removeListener: f => listeners.delete(f),
             hasListener: f => listeners.has(f), hasListeners: () => listeners.size > 0 };
  };
  const missing = {
    idle: () => ({ IdleState: E('active', 'idle', 'locked'), onStateChanged: event(),
                   queryState: (_seconds, callback) => { const p = Promise.resolve('active'); if (callback) p.then(callback); return p; },
                   setDetectionInterval: () => {}, getAutoLockDelay: callback => { const p = Promise.resolve(0); if (callback) p.then(callback); return p; } }),
  };
  // webRequest listeners: Chrome accepts ws:// and wss:// patterns and types
  // WebKit does not know; WebKit throws and the extension's start-up stops.
  // Drop just those from the filter (a filter left empty is not registered).
  const webRequestTypes = new Set(Object.values(enums.webRequest.ResourceType));
  const cleanFilter = filter => {
    if (!filter || typeof filter !== 'object') return filter;
    const out = { ...filter };
    if (Array.isArray(out.urls)) out.urls = out.urls.filter(u => !/^wss?:/i.test(String(u)));
    if (Array.isArray(out.types)) out.types = out.types.filter(t => webRequestTypes.has(t));
    return out;
  };
  const wrapWebRequest = ns => {
    const api = ns && ns.webRequest;
    if (!api) return;
    for (const name of ['onBeforeRequest', 'onBeforeSendHeaders', 'onSendHeaders', 'onHeadersReceived', 'onAuthRequired',
                        'onResponseStarted', 'onBeforeRedirect', 'onCompleted', 'onErrorOccurred']) {
      const ev = api[name];
      if (!ev || typeof ev.addListener !== 'function' || ev.addListener.__singularity) continue;
      const original = ev.addListener.bind(ev);
      const wrapped = (listener, filter, ...rest) => {
        const clean = cleanFilter(filter);
        if (clean && ((Array.isArray(clean.urls) && clean.urls.length === 0) || (Array.isArray(clean.types) && clean.types.length === 0))) return;
        return original(listener, clean, ...rest);
      };
      wrapped.__singularity = true;
      try { Object.defineProperty(ev, 'addListener', { value: wrapped, configurable: true }); } catch (_) {}
    }
  };
  // Chrome events WebKit does not fire: listeners are accepted and never called.
  const missingEvents = {
    webNavigation: ['onCreatedNavigationTarget', 'onHistoryStateUpdated', 'onReferenceFragmentUpdated', 'onTabReplaced'],
    tabs: ['onReplaced', 'onHighlighted', 'onAttached', 'onDetached', 'onZoomChange'],
    runtime: ['onUpdateAvailable', 'onRestartRequired', 'onSuspend', 'onSuspendCanceled'],
  };
  for (const ns of [globalThis.chrome, globalThis.browser]) {
    if (!ns) continue;
    wrapWebRequest(ns);
    for (const [api, names] of Object.entries(missingEvents)) {
      const target = ns[api];
      if (!target) continue;
      for (const name of names) {
        try { if (target[name] === undefined) Object.defineProperty(target, name, { value: event(), configurable: true }); } catch (_) {}
      }
    }
    for (const [api, make] of Object.entries(missing)) {
      try { if (ns[api] === undefined) Object.defineProperty(ns, api, { value: make(), configurable: true, enumerable: true }); } catch (_) {}
    }
    for (const [api, table] of Object.entries(enums)) {
      const target = ns[api];
      if (!target) continue;
      for (const [name, value] of Object.entries(table)) {
        try { if (target[name] === undefined) Object.defineProperty(target, name, { value, configurable: true }); } catch (_) {}
      }
    }
  }
})();
"""#
}
