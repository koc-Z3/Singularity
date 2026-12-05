// NotchViewModel.swift
// Singularity-specific port from boring.notch BoringViewModel.swift
// (GPL-3.0, https://github.com/TheBoredTeam/boring.notch).
// Original copyright retained per GPL-3.0 terms.
//
// Stripped: no music/calendar/camera/webcam/shelf managers. Just the
// notch state machine + fullscreen hide-on-closed logic.

import AppKit
import Combine
import SwiftUI

enum NotchState {
    case closed
    case open
}

enum NotchViewRoute: Equatable {
    case home
    case settings
}

@MainActor
final class NotchViewModel: ObservableObject {
    @Published private(set) var notchState: NotchState = .closed
    @Published private(set) var notchSize: CGSize = openNotchSize
    @Published private(set) var closedNotchSize: CGSize = openNotchSize
    /// §28: true while the notch is slid up out of sight between screens.
    @Published var screenSlideHidden = false
    @Published private(set) var hideOnClosed: Bool = false
    @Published private(set) var currentRoute: NotchViewRoute = .home
    /// Live preview of the hover guard while it's being tuned in
    /// settings: on = red side bands + green bottom strip, off = the
    /// guard zone is invisible (normal use). Off until the user turns it
    /// on, and drawn only while the Notch Speed page (where the guard
    /// fields are) is showing; kept for the rest of the app run.
    @Published private(set) var guardPreviewOn: Bool = false
    /// True while settings shows the page holding the hover guard fields.
    @Published private(set) var guardSettingsVisible: Bool = false
    /// True while an agent decision is pending. It no longer blocks the
    /// user from collapsing the notch (hover-out and ✕ both close it);
    /// it only stops the endAttention auto-close timer from yanking the
    /// popup shut while a newer request is still unresolved.
    @Published private(set) var attentionHold = false

    /// Whether the current open state was initiated by beginAttention —
    /// only then may endAttention auto-close the notch.
    private var attentionAutoOpened = false
    /// §17: when the auto-opened notch collapses again.
    private var popupTimer = AttentionPopupTimer()
    private var popupPoll: Timer?
    /// The agents bar's frame in the notch window's SwiftUI global space
    /// (top-left origin); reported by AgentSessionCardsView.
    var attentionBarFrame: CGRect = .null
    /// §35: a decision opened the closed notch as a small panel (only the
    /// agents bar) instead of the whole notch.
    @Published private(set) var attentionCompact = false
    static let compactWidth: CGFloat = 460
    var compactPanelWidth: CGFloat { min(Self.compactWidth, openNotchSize.width) }
    /// Drawn height of the compact panel, reported by NotchView.
    var compactPanelHeight: CGFloat = 160

    /// While true, hover-out of the notch waits for the pop-up timer
    /// instead of closing at once.
    var attentionPopupOwnsClose: Bool { attentionAutoOpened && popupTimer.isEngaged }

    /// The screen the notch is on; changes when §22 moves the notch.
    private(set) var screenUUID: String?
    private var cancellables = Set<AnyCancellable>()

    init(screenUUID: String? = nil) {
        self.screenUUID = screenUUID
        let closed = getClosedNotchSize(screenUUID: screenUUID)
        closedNotchSize = closed
        notchSize = closed
        setupFullscreenObserver()
        logClosedSize(closed, was: nil)
    }

    var effectiveClosedNotchHeight: CGFloat {
        if hideOnClosed {
            let currentScreen = screenUUID.flatMap { uuid in
                NSScreen.screens.first(where: { $0.displayUUID == uuid })
            }
            let hasNoNotch = (currentScreen?.safeAreaInsets.top ?? 0) <= 0
            return hasNoNotch ? 0 : CGFloat(Settings.int(.fullscreenRevealHeight))
        }
        return closedNotchSize.height
    }

    var topCornerRadius: CGFloat {
        notchState == .open
            ? cornerRadiusInsets.opened.top
            : cornerRadiusInsets.closed.top
    }

    var bottomCornerRadius: CGFloat {
        notchState == .open
            ? cornerRadiusInsets.opened.bottom
            : cornerRadiusInsets.closed.bottom
    }

    /// `compact` only for a decision popping up on a closed notch (§35);
    /// any other open (hover, shortcut, ⤢) shows the whole notch.
    /// §41: a locked notch does not shrink by itself.
    @Published private(set) var isLocked = false

    func toggleLock() {
        guard notchState == .open else { return }
        isLocked.toggle()
        if isLocked { attentionCompact = false; notchSize = openNotchSize }
        AppLogger.trace("notch: \(isLocked ? "locked" : "unlocked")", category: AppLogger.ui)
    }

    func openNotch(compact: Bool = false) {
        attentionCompact = compact
        notchSize = openNotchSize
        notchState = .open
    }

    func close() {
        let closed = getClosedNotchSize(screenUUID: screenUUID)
        logClosedSize(closed, was: closedNotchSize)
        closedNotchSize = closed
        notchSize = closed
        notchState = .closed
        isLocked = false   // §41: an explicit close unlocks
        attentionCompact = false
        currentRoute = .home
        attentionAutoOpened = false
        popupTimer.reset()
        popupPoll?.invalidate()
        popupPoll = nil
    }

    // MARK: - Attention popup (video-parity plan, task B)

    /// An agent needs a decision: pop the notch open (remembering that
    /// we did it) and hold it against hover-close.
    func beginAttention() {
        attentionHold = true
        if notchState == .closed {
            attentionAutoOpened = true
            withAnimation(.spring(response: 0.42, dampingFraction: 0.8)) {
                openNotch(compact: true)
            }
            popupTimer.popUp(
                at: Date(),
                stay: AttentionPopupTimer.seconds(Settings.int(.decisionPopupSeconds)),
                afterLeaving: AttentionPopupTimer.seconds(Settings.int(.decisionPopupLeaveSeconds))
            )
            startPopupPoll()
            AppLogger.trace("attention: popup auto-opened", category: AppLogger.ui)
        } else {
            AppLogger.trace("attention: hold on already-open notch", category: AppLogger.ui)
        }
    }

    /// Whether the pointer is over the agents bar. Checked against the
    /// bar's frame rather than hover events: the bar settles into place
    /// while the notch opens, and a still pointer gets no new hover event.
    func isPointerOnAttentionBar(position: NSPoint = NSEvent.mouseLocation) -> Bool {
        guard notchState == .open, !attentionBarFrame.isNull,
              let frame = getScreenFrame(screenUUID) else { return false }
        let left = frame.midX - windowSize.width / 2
        let bar = CGRect(x: left + attentionBarFrame.minX,
                         y: frame.maxY - attentionBarFrame.maxY,
                         width: attentionBarFrame.width, height: attentionBarFrame.height)
        return bar.contains(position)
    }

    /// While the pop-up timer is engaged, look at the pointer 4× a second
    /// and feed the timer (§17).
    private func startPopupPoll() {
        popupPoll?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.pollPopup() } }
        }
        RunLoop.main.add(timer, forMode: .common)
        popupPoll = timer
    }

    private func pollPopup() {
        guard notchState == .open, attentionAutoOpened, popupTimer.isEngaged else {
            popupPoll?.invalidate()
            popupPoll = nil
            return
        }
        let onBar = isPointerOnAttentionBar()
        if onBar && !popupTimer.pointerOnBar {
            popupTimer.enterBar()
            AppLogger.trace("attention: pointer on bar", category: AppLogger.ui)
        } else if !onBar && popupTimer.pointerOnBar {
            popupTimer.leaveBar(at: Date())
            AppLogger.trace("attention: pointer left bar (bar \(Int(attentionBarFrame.minX)),\(Int(attentionBarFrame.minY)) \(Int(attentionBarFrame.width))×\(Int(attentionBarFrame.height)))", category: AppLogger.ui)
        }
        if popupTimer.fire(at: Date(), pointerOverNotch: isMouseHovering()),
           NotchLock.autoCloseAllowed(isLocked: isLocked) {
            withAnimation(.spring(response: 0.45, dampingFraction: 1.0)) { close() }
            AppLogger.trace("attention: popup collapsed (§17 timer)", category: AppLogger.ui)
        }
    }

    /// §36: after "Ignore", a notch that popped up for the decision closes.
    func collapseAfterIgnore() {
        guard notchState == .open, attentionAutoOpened || attentionCompact,
              NotchLock.autoCloseAllowed(isLocked: isLocked) else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 1.0)) { close() }
        AppLogger.trace("attention: ignored — popup closed", category: AppLogger.ui)
    }

    /// The last pending decision resolved. If the popup opened itself,
    /// close it again after a beat — unless the user is mousing over it
    /// or a new request arrived in the meantime.
    func endAttention() {
        attentionHold = false
        guard attentionAutoOpened else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self,
                  !self.attentionHold,
                  self.attentionAutoOpened,
                  self.notchState == .open,
                  NotchLock.autoCloseAllowed(isLocked: self.isLocked),
                  !self.isMouseHovering() else { return }
            withAnimation(.spring(response: 0.45, dampingFraction: 1.0)) {
                self.close()
            }
            AppLogger.trace("attention: popup auto-closed", category: AppLogger.ui)
        }
    }

    /// The Settings page to show when Settings next opens (then cleared).
    @Published var requestedSettingsCategory: SettingsCategory?

    func openSettings() {
        currentRoute = .settings
    }

    /// Toggle the hover-guard color preview.
    func setGuardPreview(_ on: Bool) {
        guardPreviewOn = on
    }

    func setGuardSettingsVisible(_ visible: Bool) {
        guardSettingsVisible = visible
    }

    func closeSettings() {
        currentRoute = .home
    }

    /// §24 diagnostics: the closed size whenever it changes (and at launch).
    private func logClosedSize(_ size: CGSize, was old: CGSize?) {
        guard size != old else { return }
        AppLogger.trace("notch: closed size \(Int(size.width))×\(Int(size.height)) on \(screenUUID ?? "?")", category: AppLogger.ui)
    }

    /// Move to another screen (§22): close first, then take that screen's
    /// geometry. The caller moves the window.
    func moveToScreen(_ uuid: String) {
        guard uuid != screenUUID else { return }
        if notchState == .open { close() }
        screenUUID = uuid
        NotchMetricsCache.shared.invalidateAll()
        refreshGeometry()
        refreshHideOnClosed()
    }

    func refreshGeometry() {
        let closed = getClosedNotchSize(screenUUID: screenUUID)
        logClosedSize(closed, was: closedNotchSize)
        closedNotchSize = closed
        if notchState == .closed {
            notchSize = closed
        }
    }

    func isMouseHovering(position: NSPoint = NSEvent.mouseLocation) -> Bool {
        guard let frame = getScreenFrame(screenUUID) else { return false }
        if notchState == .open, attentionCompact {
            // §35: only the small panel counts (plus 8 pt), not the large
            // invisible window around it.
            let w = compactPanelWidth + 16
            return position.y >= frame.maxY - compactPanelHeight - 8
                && position.y <= frame.maxY
                && position.x >= frame.midX - w / 2
                && position.x <= frame.midX + w / 2
        }
        if notchState == .open {
            // Mirror the SwiftUI hover region exactly: the full window
            // footprint (panel + horizontal guard on both sides + the
            // strip below the panel), minus the 8 pt bottom margin.
            let w = windowSize
            return position.y >= frame.maxY - w.height + 8
                && position.y <= frame.maxY
                && position.x >= frame.midX - w.width / 2
                && position.x <= frame.midX + w.width / 2
        }
        let baseY = frame.maxY - notchSize.height
        let baseX = frame.midX - notchSize.width / 2
        return position.y >= baseY
            && position.x >= baseX
            && position.x <= baseX + notchSize.width
    }

    // MARK: - Fullscreen observer

    private func setupFullscreenObserver() {
        NotificationCenter.default.publisher(
            for: NSWorkspace.didActivateApplicationNotification
        )
        .merge(with: NotificationCenter.default.publisher(
            for: NSWorkspace.activeSpaceDidChangeNotification
        ))
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _ in
            self?.refreshHideOnClosed()
        }
        .store(in: &cancellables)
    }

    private func refreshHideOnClosed() {
        guard let frame = getScreenFrame(screenUUID) else {
            hideOnClosed = false
            return
        }
        let isFullscreen = FullscreenAppDetector.isFullscreenAppActive(screenFrame: frame)
        withAnimation(.smooth) {
            hideOnClosed = isFullscreen
            if notchState == .closed {
                if isFullscreen {
                    let revealH = CGFloat(Settings.int(.fullscreenRevealHeight))
                    notchSize = CGSize(width: closedNotchSize.width, height: revealH)
                } else {
                    notchSize = closedNotchSize
                }
            }
        }
    }
}
