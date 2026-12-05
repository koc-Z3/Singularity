// AppDelegate.swift
// Adapted from speaktype's AppDelegate.swift (MIT,
// https://github.com/karansinghgit/speaktype). Original copyright retained.
//
// What is still speaktype's: the suppressing CGEvent-tap hotkey pattern
// and the terminal-app exclusion list (so the toggle-notch shortcut is
// not captured inside real terminals). Voice input was removed on
// 2026-11-17; the app no longer records or transcribes anything.

import AppKit
import Combine
import SwiftUI
import os

private let appLogger = Logger(subsystem: "io.github.koc-z3.singularity", category: "app")

/// Bundle identifiers of terminal-class apps. Hotkey is suppressed
/// while any of these is frontmost so we don't intercept keystrokes
/// intended for the user's actual terminal.
private let terminalBundleIDs: Set<String> = [
    "com.apple.Terminal",
    "com.googlecode.iterm2",
    "com.mitchellh.ghostty",
    "com.microsoft.VSCode",
    "com.cursor.Cursor",
    "dev.zed.Zed",
    "com.apple.dt.Xcode",
    "com.github.GitHubClient",
    "com.tinyspeck.chatlyio", // Slack
]

private func isTerminalAppFrontmost() -> Bool {
    guard let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else {
        return false
    }
    return terminalBundleIDs.contains(bundleID)
}

/// A parsed "ctrl+shift+r"-style shortcut string from Settings. Matching
/// is exact on the four standard modifiers so "ctrl+o" does not fire on
/// Ctrl+Shift+O.
private struct ParsedShortcut {
    let keyCode: Int64
    let modifiers: CGEventFlags

    init?(_ raw: String) {
        var mods: CGEventFlags = []
        var key: String?
        for part in raw.lowercased().split(separator: "+").map(String.init) {
            switch part {
            case "ctrl", "control": mods.insert(.maskControl)
            case "cmd", "command": mods.insert(.maskCommand)
            case "alt", "option": mods.insert(.maskAlternate)
            case "shift": mods.insert(.maskShift)
            default: key = part
            }
        }
        guard let key, let code = ShortcutKeys.codes[key] else { return nil }
        keyCode = code
        modifiers = mods
    }

    func matches(keyCode: Int64, flags: CGEventFlags) -> Bool {
        guard keyCode == self.keyCode else { return false }
        let relevant: CGEventFlags = [.maskControl, .maskCommand, .maskAlternate, .maskShift]
        return flags.intersection(relevant) == modifiers
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var hotkeyEventTap: CFMachPort?
    private var hotkeyEventTapSource: CFRunLoopSource?

    private var toggleNotchShortcut: ParsedShortcut?
    private var lockNotchShortcut: ParsedShortcut?
    private var shortcutSettingsObserver: NSObjectProtocol?
    private var attentionBeganObserver: NSObjectProtocol?
    private var attentionEndedObserver: NSObjectProtocol?
    private var hookEnvelopeCancellable: AnyCancellable?

    private var notchWindowController: NotchWindowController?
    /// §34: the keyboard follows the pointer into and out of the notch.
    private var keyboardFollower: KeyboardFollower?

    private var notchScreenUUID: String?
    private var pointerWatcher: Timer?
    private var screenFollower = ScreenFollower()
    /// §28: a follow-pointer slide is running.
    private var sliding = false
    private var notchScreenSettingObserver: NSObjectProtocol?
    /// Screen fingerprint captured at the last change (see ScreenSignature).
    /// Kept as strings, not NSScreen objects, whose `frame` reads the live value.
    private var previousScreenSignature: [String] = []
    private var screenParametersObserver: NSObjectProtocol?
    private var windowScreenChangeObserver: NSObjectProtocol?
    private var openNotchObserver: NSObjectProtocol?
    private var closeNotchObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = HermesPresence.check()
        // Voice input was removed 2026-11-17; drop its orphaned shortcut key
        // and the venv / debug log older builds left in ~/.singularity-app.
        UserDefaults.standard.removeObject(forKey: "shortcutStartRecording")
        // Never-read "pin" flag from the cba7b38 terminal layer, removed 2026-11-21.
        UserDefaults.standard.removeObject(forKey: "isPinned")
        let voiceRemoved = AppDataCleanup.removeVoiceLeftovers()
        // Logs of tabs that no longer exist (closed before this cleanup
        // existed, or lost to a crash) are never read again.
        let logsRemoved = AppDataCleanup.pruneOrphanLogs(
            openTabIds: Set(SessionStore.shared.sessions.map(\.id))
        )
        AppLogger.trace("cleanup: removed \(voiceRemoved) voice leftover(s), \(logsRemoved) orphaned tab log(s)")
        // Usage meters were removed 2026-11-25: take back only what they
        // installed — Singularity's own statusLine in Claude Code's settings
        // (a foreign statusLine is never touched), its script and cache,
        // and the optional OAuth-token Keychain item.
        let statusLineRemoved = (try? AppDataCleanup.removeOwnStatusLine(
            settingsPath: ClaudeHookInstaller.defaultSettingsPath)) ?? false
        let usageFilesRemoved = AppDataCleanup.removeUsageLeftovers()
        KeychainStore.delete("claude-oauth-token")
        if Settings.bool(.browserTabsEnabled), #available(macOS 15.4, *) {
            Task { await BrowserExtensionHost.shared.start() }
        }
        // Top-bar items (PLAN.md §10): now playing, battery, next event.
        TopBarWidgets.applySettings()
        AppLogger.trace("cleanup: usage meters — statusLine removed: \(statusLineRemoved), \(usageFilesRemoved) file(s)")

        // The PTY/process is now created and owned by `HermesTerminalView`
        // when `TerminalViewRepresentable.makeNSView` runs.  Nothing to
        // start here — SwiftTerm's `LocalProcess` handles fork/exec/IO.

        startHookSocketServer()
        // §39 D3: hooks only with the user's consent, only for installed agents.
        AgentHooksSetup.runAtLaunch()
        _ = AgentSessionStore.shared
        #if DEBUG
        installDebugAutoApprover()
        #endif
        reloadShortcuts()
        shortcutSettingsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // queue: .main, so this is already on the main thread.
            MainActor.assumeIsolated { self?.reloadShortcuts() }
        }
        setupSuppressingHotkeyEventTap()
        // §39 D8: without Accessibility the tap can't be made. Ask once and
        // make the tap as soon as the permission is given (no relaunch).
        AccessibilityPermission.shared.start { [weak self] in
            self?.setupSuppressingHotkeyEventTap()
        }
        setupNotchWindow()
        closeNotchObserver = NotificationCenter.default.addObserver(
            forName: .closeNotchRequested,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.notchWindowController?.viewModel.close() }
        }
        openNotchObserver = NotificationCenter.default.addObserver(
            forName: .openNotchRequested,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // queue: .main, so this is already on the main thread.
            MainActor.assumeIsolated { self?.notchWindowController?.viewModel.openNotch() }
        }

        attentionBeganObserver = NotificationCenter.default.addObserver(
            forName: .agentAttentionBegan,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // queue: .main, so this is already on the main thread.
            MainActor.assumeIsolated { self?.notchWindowController?.viewModel.beginAttention() }
        }
        attentionEndedObserver = NotificationCenter.default.addObserver(
            forName: .agentAttentionEnded,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // queue: .main, so this is already on the main thread.
            MainActor.assumeIsolated { self?.notchWindowController?.viewModel.endAttention() }
        }

        AppLogger.trace("AppDelegate ready; toggle-notch shortcut = \(Settings.string(.shortcutToggleNotch))")
    }

    private func reloadShortcuts() {
        toggleNotchShortcut = ParsedShortcut(Settings.string(.shortcutToggleNotch))
        lockNotchShortcut = ParsedShortcut(Settings.string(.shortcutLockNotch))
    }

    private func toggleNotch() {
        guard let viewModel = notchWindowController?.viewModel else { return }
        if viewModel.notchState == .open, viewModel.attentionCompact {
            viewModel.openNotch()          // §35: the shortcut opens the whole notch
        } else if viewModel.notchState == .open {
            viewModel.close()
        } else {
            // §22: in follow mode, open on the pointer's screen straight away.
            if notchScreenMode == .followPointer { placeNotch() }
            viewModel.openNotch()
        }
    }

    // MARK: - Which screen (§22)

    private var notchScreenMode: NotchScreenMode {
        NotchScreenMode(storage: Settings.string(.notchScreen)) ?? .builtin
    }

    static func screenInfos() -> [ScreenInfo] {
        let main = NSScreen.screens.first
        return NSScreen.screens.compactMap { screen in
            screen.displayUUID.map {
                ScreenInfo(uuid: $0, name: screen.localizedName, frame: screen.frame,
                           isBuiltin: screen.isBuiltinDisplay, isMain: screen == main)
            }
        }
    }

    /// Put the notch on the screen the setting asks for, now.
    private func placeNotch() {
        guard let viewModel = notchWindowController?.viewModel,
              let target = ScreenChoice.target(mode: notchScreenMode, screens: Self.screenInfos(),
                                               pointer: NSEvent.mouseLocation, current: notchScreenUUID)
        else { return }
        if target != notchScreenUUID {
            notchScreenUUID = target
            viewModel.moveToScreen(target)
            appLogger.notice("Notch moved to screen \(target, privacy: .public)")
        }
        adjustWindowPosition(animated: false)
    }

    /// Follow mode only: look at the pointer 4× a second; move the closed
    /// notch once the pointer has stayed on another screen for 0.4 s.
    private func updatePointerWatcher() {
        pointerWatcher?.invalidate()
        pointerWatcher = nil
        screenFollower = ScreenFollower()
        guard notchScreenMode == .followPointer else { return }
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.followPointer() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        pointerWatcher = timer
    }

    private func followPointer() {
        guard let viewModel = notchWindowController?.viewModel,
              viewModel.notchState == .closed,            // never while open or popping up
              !sliding,
              NSEvent.pressedMouseButtons == 0 else { return }   // nor during a drag
        let target = ScreenChoice.target(mode: .followPointer, screens: Self.screenInfos(),
                                         pointer: NSEvent.mouseLocation, current: notchScreenUUID)
        if screenFollower.update(target: target, current: notchScreenUUID, now: Date()) != nil {
            slideNotch(viewModel)
        }
    }

    /// §28: up and out of sight on the old screen, move while hidden, then
    /// down onto the new one.
    private func slideNotch(_ viewModel: NotchViewModel) {
        sliding = true
        AppLogger.trace("notch: slide up (follow pointer)", category: AppLogger.ui)
        withAnimation(.easeIn(duration: 0.18)) { viewModel.screenSlideHidden = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self else { return }
            self.placeNotch()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                AppLogger.trace("notch: slide down", category: AppLogger.ui)
                withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) { viewModel.screenSlideHidden = false }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.sliding = false }
            }
        }
    }

    private func setupNotchWindow() {
        let chosen = ScreenChoice.target(mode: notchScreenMode, screens: Self.screenInfos(),
                                         pointer: NSEvent.mouseLocation, current: nil)
        guard let screen = NSScreen.screens.first(where: { $0.displayUUID == chosen })
                ?? NSScreen.builtin ?? NSScreen.main else {
            appLogger.error("No screen available for notch window")
            return
        }
        let viewModel = NotchViewModel(screenUUID: screen.displayUUID)
        notchWindowController = NotchWindowController(screen: screen, viewModel: viewModel)
        if let controller = notchWindowController {
            keyboardFollower = KeyboardFollower(controller: controller)
            keyboardFollower?.start()
        }
        notchScreenUUID = screen.displayUUID
        previousScreenSignature = Self.screenSignature(NSScreen.screens)
        observeScreenChanges()
        updatePointerWatcher()
        notchScreenSettingObserver = NotificationCenter.default.addObserver(
            forName: .notchScreenSettingChanged, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.placeNotch()
                self?.updatePointerWatcher()
            }
        }
        appLogger.notice("Notch window created on screen \(screen.displayUUID ?? "unknown", privacy: .public)")
    }

    private func observeScreenChanges() {
        screenParametersObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // queue: .main, so this is already on the main thread.
            MainActor.assumeIsolated { self?.handleScreenParametersChanged() }
        }

        if let window = notchWindowController?.window {
            windowScreenChangeObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeScreenNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.handleWindowScreenChanged() }
            }
        }
    }

    private func handleScreenParametersChanged() {
        let signature = Self.screenSignature(NSScreen.screens)
        let screensChanged = signature != previousScreenSignature
        previousScreenSignature = signature

        guard screensChanged else { return }
        NotchMetricsCache.shared.invalidateAll()
        notchWindowController?.viewModel.refreshGeometry()
        // §22: the chosen screen may have gone (lid closed, display unplugged)
        // or come back; placeNotch also hands the view model the new screen.
        placeNotch()
    }

    private static func screenSignature(_ screens: [NSScreen]) -> [String] {
        ScreenSignature.make(screens.map { (uuid: $0.displayUUID, frame: $0.frame) })
    }

    private func handleWindowScreenChanged() {
        notchWindowController?.viewModel.refreshGeometry()
        adjustWindowPosition(animated: true)
    }

    private func adjustWindowPosition(animated: Bool) {
        guard let controller = notchWindowController, let window = controller.window else { return }

        // Find the screen we should be on
        let targetScreen: NSScreen?
        if let uuid = notchScreenUUID, let screen = NSScreen.screens.first(where: { $0.displayUUID == uuid }) {
            targetScreen = screen
        } else {
            targetScreen = NSScreen.builtin ?? NSScreen.main
        }

        guard let screen = targetScreen else { return }

        let screenFrame = screen.frame
        let newOrigin = NSPoint(
            x: screenFrame.origin.x + (screenFrame.width / 2) - window.frame.width / 2,
            y: screenFrame.origin.y + screenFrame.height - window.frame.height
        )

        if animated {
            window.animator().setFrameOrigin(newOrigin)
        } else {
            window.setFrameOrigin(newOrigin)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    /// Explicitly allow termination. The default already returns
    /// `.terminateNow`, but adding it makes the intent obvious and
    /// sidesteps any SwiftUI/MenuBarExtra quirk where the default
    /// path is bypassed.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        // The now-playing adapter is a separate perl process: end it too.
        NowPlayingMonitor.shared.stop()
        // 1. Disable the CGEvent tap so it stops consuming keystrokes.
        //    Don't remove the CFRunLoopSource here — we're already inside
        //    the main run loop's event processing (willTerminate is a
        //    notification dispatched by AppKit on the main runloop), and
        //    CFRunLoopRemoveSource on the current loop blocks waiting for
        //    the loop to drain, which never happens during terminate.
        //    The source is cleaned up automatically when the run loop
        //    exits and the CFMachPort is invalidated below.
        if let tap = hotkeyEventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        hotkeyEventTap = nil
        hotkeyEventTapSource = nil

        // 2. Kill every tab's shell, then stop background services.
        //    SwiftTerm's `LocalProcess` does NOT kill the child on deinit
        //    (its WNOHANG waitpid only reaps already-dead children), so
        //    without this every tab's zsh would outlive the app.
        TerminalManager.shared.terminateAllProcesses()
        HookSocketServer.shared.stop()

        // 3. Remove observers last so any teardown notifications still
        //    have a chance to fire before we tear the runloop down.
        if let observer = screenParametersObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = windowScreenChangeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = openNotchObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = shortcutSettingsObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = attentionBeganObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = attentionEndedObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: - Hook socket server

    private func startHookSocketServer() {
        do {
            try HookSocketServer.shared.start()
        } catch {
            appLogger.error(
                "HookSocketServer failed to start: \(String(describing: error), privacy: .public)"
            )
        }
    }

    #if DEBUG
    /// Debug builds only (PLAN.md §39 D2) — test scaffolding: with `defaults write io.github.koc-z3.singularity
    /// debugAutoApproveHooks -bool true`, response envelopes are allowed
    /// automatically so the bridge round-trip is verifiable without UI.
    /// Slice C's approval cards become the real responder.
    private func installDebugAutoApprover() {
        hookEnvelopeCancellable = HookSocketServer.shared.envelopePublisher
            .sink { envelope in
                guard envelope.expectsResponse,
                      UserDefaults.standard.bool(forKey: "debugAutoApproveHooks") else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    AgentSessionStore.shared.respond(
                        envelopeId: envelope.id,
                        decision: BridgeDecision.allow
                    )
                }
            }
    }
    #endif

    // MARK: - Hotkey monitoring

    private func setupSuppressingHotkeyEventTap() {
        guard hotkeyEventTap == nil else { return }

        let eventMask = (1 << CGEventType.keyDown.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else {
                return Unmanaged.passUnretained(event)
            }
            let appDelegate = Unmanaged<AppDelegate>.fromOpaque(refcon).takeUnretainedValue()
            return appDelegate.handleHotkeyEventTap(type: type, event: event)
        }

        guard
            let eventTap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: CGEventMask(eventMask),
                callback: callback,
                userInfo: Unmanaged.passUnretained(self).toOpaque()
            )
        else {
            appLogger.warning("Failed to create hotkey event tap")
            return
        }
        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)

        hotkeyEventTap = eventTap
        hotkeyEventTapSource = runLoopSource
    }

    private func handleHotkeyEventTap(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let hotkeyEventTap {
                CGEvent.tapEnable(tap: hotkeyEventTap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .keyDown {
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let flags = event.flags

            guard !isTerminalAppFrontmost() else {
                return Unmanaged.passUnretained(event)
            }

            if let shortcut = toggleNotchShortcut,
               shortcut.matches(keyCode: keyCode, flags: flags) {
                DispatchQueue.main.async { [weak self] in
                    self?.toggleNotch()
                }
                return nil
            }
            // §41: the lock shortcut only while the notch is open; otherwise
            // the key goes on to the app in front (⌘L = address bar there).
            if let shortcut = lockNotchShortcut,
               shortcut.matches(keyCode: keyCode, flags: flags),
               let viewModel = notchWindowController?.viewModel,
               NotchLock.shortcut(isOpen: viewModel.notchState == .open, isLocked: viewModel.isLocked) != nil {
                DispatchQueue.main.async {
                    withAnimation(.easeOut(duration: 0.2)) { viewModel.toggleLock() }
                }
                return nil
            }
        }

        return Unmanaged.passUnretained(event)
    }

    // MARK: - Full-screen transition management
    //
    // The notch window uses .fullScreenAuxiliary collection behavior which
    // provides smooth auto-hide/reveal only when BOTH the departing and
    // arriving spaces are full-screen. For transitions involving the
    // default desktop we manually show/hide the notch after the
    // transition completes — a known macOS window-server limitation
    // shared by all apps using NSPanel for this purpose.
    //
    // Fullscreen detection is now in NotchViewModel itself
    // (was extracted from AppDelegate in the boring.notch V2 port).
}
