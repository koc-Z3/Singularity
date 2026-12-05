// Singularity-specific: ported from boring.notch sizing/matters.swift
// (GPL-3.0, https://github.com/TheBoredTeam/boring.notch).
// Original copyright retained per GPL-3.0 terms.
//
// All sizing values are now computed from Settings so the user can
// override them via the in-notch settings page.

import AppKit
import CoreGraphics
import SwiftUI

var shadowPadding: CGFloat {
    CGFloat(Settings.int(.notchShadowPadding))
}

/// Horizontal hover-catch margin (pt) on each side of the expanded
/// notch. The notch window is this wide on each side of the visible
/// panel, so briefly moving the pointer just past the edge does not
/// collapse it (customisable via "Hover Guard Area — Horizontal" in
/// Notch Speed).
var hoverGuard: CGFloat {
    CGFloat(Settings.int(.hoverGuardPadding))
}

/// Vertical hover-catch margin (pt) below the expanded notch, stacked
/// on top of the fixed shadow-padding strip (customisable via
/// "Hover Guard Area — Vertical").
var hoverGuardVertical: CGFloat {
    CGFloat(Settings.int(.hoverGuardVertical))
}

var openNotchSize: CGSize {
    let requested = CGSize(
        width: CGFloat(Settings.int(.notchOpenWidth)),
        height: CGFloat(Settings.int(.notchOpenHeight))
    )
    // §39 D4: fit the smallest screen the notch can move to.
    let sizes = NSScreen.screens.map(\.frame.size)
    guard let minWidth = sizes.map(\.width).min(),
          let minHeight = sizes.map(\.height).min() else { return requested }
    return ClosedNotchFit.cappedOpenSize(requested: requested,
                                         screen: CGSize(width: minWidth, height: minHeight))
}

var windowSize: CGSize {
    // Open width plus the horizontal hover guard on both sides; open
    // height plus the shadow strip and the vertical hover guard below.
    .init(
        width: openNotchSize.width + hoverGuard * 2,
        height: openNotchSize.height + shadowPadding + hoverGuardVertical
    )
}

var cornerRadiusInsets: (opened: (top: CGFloat, bottom: CGFloat), closed: (top: CGFloat, bottom: CGFloat)) {
    (
        opened: (
            top: CGFloat(Settings.int(.notchCornerRadiusOpenTop)),
            bottom: CGFloat(Settings.int(.notchCornerRadiusOpenBottom))
        ),
        closed: (
            top: CGFloat(Settings.int(.notchCornerRadiusClosedTop)),
            bottom: CGFloat(Settings.int(.notchCornerRadiusClosedBottom))
        )
    )
}

@MainActor func getScreenFrame(_ screenUUID: String? = nil) -> CGRect? {
    var selectedScreen = NSScreen.main
    if let uuid = screenUUID {
        selectedScreen = NSScreen.screens.first(where: { $0.displayUUID == uuid })
    }
    if let screen = selectedScreen {
        return screen.frame
    }
    return nil
}

@MainActor func getClosedNotchSize(screenUUID: String? = nil) -> CGSize {
    let selectedScreen: NSScreen?
    if let uuid = screenUUID {
        selectedScreen = NSScreen.screens.first(where: { $0.displayUUID == uuid })
    } else {
        selectedScreen = NSScreen.main
    }
    guard let screen = selectedScreen else { return CGSize(width: 185, height: 32) }

    // §24: one path for every screen and every call, so the closed notch is
    // never taller than that screen's menu bar (overrides included).
    let topLeft = screen.auxiliaryTopLeftArea?.width
    let topRight = screen.auxiliaryTopRightArea?.width
    let hasCamera = topLeft != nil && topRight != nil && screen.safeAreaInsets.top > 0
    let camera = hasCamera
        ? CGSize(width: screen.frame.width - (topLeft ?? 0) - (topRight ?? 0) + 4, height: screen.safeAreaInsets.top)
        : .zero
    let input = ClosedNotchInput(
        hasCameraNotch: hasCamera,
        cameraNotch: camera,
        menuBarHeight: screen.frame.maxY - screen.visibleFrame.maxY,
        standardMenuBarHeight: NSStatusBar.system.thickness,
        referenceNotch: realNotchSize(),
        widthOverride: CGFloat(Settings.int(.notchClosedWidthOverride)),
        heightOverride: CGFloat(Settings.int(.notchClosedHeightOverride))
    )
    let size = ClosedNotchFit.size(input)
    if let uuid = screen.displayUUID {
        NotchMetricsCache.shared.setMetrics(
            ScreenNotchMetrics(size: size, hasPhysicalNotch: hasCamera && screen.isBuiltinDisplay),
            for: uuid)
    }
    return size
}

/// The built-in screen's camera notch, when this Mac has one (§22: the
/// shape the pretend notch copies on screens without one).
@MainActor func realNotchSize() -> CGSize? {
    guard let screen = NSScreen.screens.first(where: { $0.isBuiltinDisplay && $0.safeAreaInsets.top > 0 }),
          let topLeft = screen.auxiliaryTopLeftArea?.width,
          let topRight = screen.auxiliaryTopRightArea?.width else { return nil }
    return CGSize(width: screen.frame.width - topLeft - topRight + 4, height: screen.safeAreaInsets.top)
}
