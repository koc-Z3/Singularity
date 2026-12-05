// Singularity-specific: ported from boring.notch BoringNotchWindow.swift
// (GPL-3.0, https://github.com/TheBoredTeam/boring.notch).
// Original copyright retained per GPL-3.0 terms.
//
// Stripped: no SkyLight operator, no sharingType observer, no screen-lock
// handling. The BoringNotchSkyLightWindow private-framework code path is
// NOT used here — Singularity stays on public NSPanel APIs.

import AppKit

class NotchWindow: NSPanel {
    override init(
        contentRect: NSRect,
        styleMask: NSWindow.StyleMask,
        backing: NSWindow.BackingStoreType,
        defer flag: Bool
    ) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel, .utilityWindow, .hudWindow],
            backing: backing,
            defer: flag
        )

        isFloatingPanel = true
        isOpaque = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        backgroundColor = .clear
        isMovable = false

        collectionBehavior = [
            .fullScreenAuxiliary,
            .stationary,
            .canJoinAllSpaces,
            .ignoresCycle,
        ]

        isReleasedWhenClosed = false
        level = .mainMenu + 3
        hasShadow = false
        appearance = NSAppearance(named: .darkAqua)
        sharingType = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
