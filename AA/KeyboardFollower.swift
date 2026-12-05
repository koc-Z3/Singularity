// KeyboardFollower.swift
// Singularity-specific (PLAN.md §34): the keyboard follows the pointer. The
// notch is a non-activating panel, so opening it on hover leaves keyboard
// focus with the app in front — the page's search box blinks but typing
// goes elsewhere until a click. While the pointer is inside the open notch
// Singularity takes the keyboard; when it leaves (or the notch closes) the app
// that was in front gets it back, unless the user switched apps meanwhile.

import AppKit
import Combine
import WebKit

@MainActor
final class KeyboardFollower {
    private weak var controller: NotchWindowController?
    private var timer: Timer?
    /// The app that had the keyboard before the pointer came in.
    private var previousApp: NSRunningApplication?
    /// Singularity took the keyboard because of the pointer.
    private var holding = false
    private var openWatch: AnyCancellable?
    private var inputPanelWatch: NSObjectProtocol?

    init(controller: NotchWindowController) {
        self.controller = controller
    }

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.tick() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        // Take the keyboard the moment the notch opens under the pointer,
        // not on the next 0.1 s check (people start typing right away).
        // §38: input-method candidate lists (pinyin, Japanese, Korean …) are
        // system panels in this process; in a web page or terminal they open
        // at level 20, under the notch (27). Lift them above it as they appear.
        inputPanelWatch = NotificationCenter.default.addObserver(
            forName: NSApplication.didUpdateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.liftInputMethodPanels() }
        }
        openWatch = controller?.viewModel.$notchState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                guard state == .open else { return }
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.tick() } }
            }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        release()
    }

    private func tick() {
        guard let controller, let window = controller.window else { return }
        let model = controller.viewModel
        let inside = model.notchState == .open && model.isMouseHovering()
        if inside, !holding {
            // Not during a drag, and not while one of Singularity's own windows
            // (extension / bookmark pickers) is up — those handle focus.
            guard NSEvent.pressedMouseButtons == 0, !otherWindowVisible(besides: window) else { return }
            take(window)
        } else if !inside, holding {
            release()
        } else if inside, holding {
            // The tab's content appears during the open animation; keep
            // trying until something typeable inside the notch has focus.
            focusContent(in: window)
        }
    }

    private func take(_ window: NSWindow) {
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        holding = true
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        focusContent(in: window)
        AppLogger.trace("keyboard: taken from \(previousApp?.bundleIdentifier ?? "nobody")", category: AppLogger.ui)
    }

    private func release() {
        guard holding else { return }
        holding = false
        // Only if Singularity is still the app in front: a click into another
        // app meanwhile already moved the keyboard there. (NSApp.isActive is
        // not reliable here after cooperative activation; ask the workspace.)
        let ownPid = ProcessInfo.processInfo.processIdentifier
        let stillFront = NSWorkspace.shared.frontmostApplication?.processIdentifier == ownPid
        if stillFront, let previousApp, !previousApp.isTerminated {
            let ok = previousApp.activate()
            AppLogger.trace("keyboard: given back to \(previousApp.bundleIdentifier ?? "?") (\(ok ? "ok" : "refused"))", category: AppLogger.ui)
        } else {
            AppLogger.trace("keyboard: released (front: \(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?"))", category: AppLogger.ui)
        }
        previousApp = nil
    }

    /// Taking the window isn't enough: with nothing focused inside it the
    /// keys are dropped (the page's search box blinks, but only a web view
    /// that has focus feeds it). Focus the visible tab's web view or
    /// terminal — unless something typeable inside the notch already has it.
    private func focusContent(in window: NSWindow) {
        if let current = window.firstResponder as? NSView, current.window === window,
           !current.isHiddenOrHasHiddenAncestor, Self.isTypingTarget(current) {
            return
        }
        guard let root = window.contentView else { return }
        var best: NSView?
        var bestArea: CGFloat = 0
        func visit(_ view: NSView) {
            guard !view.isHidden, view.alphaValue > 0 else { return }
            if view is WKWebView || Self.isTerminal(view) {
                let visible = view.visibleRect
                let area = visible.width * visible.height
                if area > bestArea { best = view; bestArea = area }
                return
            }
            view.subviews.forEach(visit)
        }
        visit(root)
        if let best, window.makeFirstResponder(best) {
            AppLogger.trace("keyboard: focused \(type(of: best))", category: AppLogger.ui)
        }
    }

    private static func isTerminal(_ view: NSView) -> Bool {
        String(describing: type(of: view)).contains("TerminalView")
    }

    /// A text field's editor, a web view (or a view inside one), or a terminal.
    private static func isTypingTarget(_ view: NSView) -> Bool {
        if view is NSTextView || isTerminal(view) { return true }
        var node: NSView? = view
        while let current = node {
            if current is WKWebView { return true }
            node = current.superview
        }
        return false
    }

    /// §38: raise visible input-method panels above the open notch.
    private func liftInputMethodPanels() {
        guard let controller, let notch = controller.window,
              controller.viewModel.notchState == .open else { return }
        let above = NSWindow.Level(rawValue: notch.level.rawValue + 1)
        for window in NSApp.windows where window !== notch && window.isVisible && window.level < above {
            guard Self.isInputMethodPanel(window) else { continue }
            window.level = above
            AppLogger.trace("keyboard: input-method panel lifted above the notch", category: AppLogger.ui)
        }
    }

    /// The system's input-method windows: the candidate list (a ViewBridge
    /// panel), the input-mode badge (TUINSWindow), IMK candidate windows.
    static func isInputMethodPanel(_ window: NSWindow) -> Bool {
        let name = NSStringFromClass(type(of: window)) + " " + String(describing: type(of: window))
        return ["ViewBridge", "TUINSWindow", "Candidate", "IMK"].contains { name.contains($0) }
    }

    private func otherWindowVisible(besides notch: NSWindow) -> Bool {
        // Titled windows only: the menu-bar item's own window is always visible.
        NSApp.windows.contains { $0 !== notch && $0.isVisible && $0.styleMask.contains(.titled) }
    }
}
