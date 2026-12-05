// ClosedNotchFit.swift
// Singularity-specific: the closed notch always fits inside the menu bar (PLAN.md §24).
// Foundation + CoreGraphics only so SingularityHooksTest can cover it.

import Foundation
import CoreGraphics

struct ClosedNotchInput: Equatable {
    var hasCameraNotch: Bool
    var cameraNotch: CGSize        // measured housing (camera screens; ignored otherwise)
    var menuBarHeight: CGFloat     // frame.maxY − visibleFrame.maxY; 0 = no visible menu bar
    var standardMenuBarHeight: CGFloat   // NSStatusBar.system.thickness; ≤ 0 → 24
    var referenceNotch: CGSize?    // this Mac's real notch, for notch-less screens
    var widthOverride: CGFloat     // 0 = none (already clamped 120…600 by Settings)
    var heightOverride: CGFloat    // 0 = none (already clamped 24…64 by Settings)
}

enum ClosedNotchFit {
    /// The menu bar the pill must fit in: menuBarHeight if > 0, else the standard
    /// height (≤ 0 → 24).
    static func menuBar(_ input: ClosedNotchInput) -> CGFloat {
        if input.menuBarHeight > 0 { return input.menuBarHeight }
        return input.standardMenuBarHeight > 0 ? input.standardMenuBarHeight : 24
    }

    /// The closed notch size; never taller than `menuBar(input)`.
    /// Camera screens: height = min(cameraNotch.height, menuBar) unless heightOverride
    /// > 0 → min(heightOverride, menuBar); width = cameraNotch.width, or widthOverride if
    /// it is larger (never narrower than the camera).
    /// Other screens: base = ScreenChoice.pretendNotchSize(menuBarHeight: menuBar,
    /// reference: referenceNotch); height = heightOverride > 0 ? min(heightOverride,
    /// menuBar) : base.height capped at menuBar; width = widthOverride > 0 ? widthOverride
    /// : base.width scaled to the final height (keep the shape).
    /// Camera screens with a hidden menu bar (menuBarHeight 0) use the camera height as the cap (§39 D5).
    static func size(_ input: ClosedNotchInput) -> CGSize {
        let menuBar = menuBar(input)
        if input.hasCameraNotch {
            let cap = input.menuBarHeight > 0 ? menuBar : max(menuBar, input.cameraNotch.height)
            let height: CGFloat
            if input.heightOverride > 0 {
                height = min(input.heightOverride, cap)
            } else {
                height = min(input.cameraNotch.height, cap)
            }
            let width = max(input.cameraNotch.width, input.widthOverride)
            return CGSize(width: width, height: height)
        }
        let base = ScreenChoice.pretendNotchSize(menuBarHeight: menuBar,
                                                  reference: input.referenceNotch)
        let height: CGFloat
        if input.heightOverride > 0 {
            height = min(input.heightOverride, menuBar)
        } else {
            height = min(base.height, menuBar)
        }
        let width: CGFloat
        if input.widthOverride > 0 {
            width = input.widthOverride
        } else if base.height > 0 {
            width = (height * base.width / base.height).rounded()
        } else {
            width = base.width
        }
        return CGSize(width: width, height: height)
    }

    /// Width allowed on each side of the closed notch for the finish chip:
    /// min(requested, 25 % of (screenWidth − notchWidth) / 2), rounded down, at least 30.
    static func sideZone(requested: CGFloat, screenWidth: CGFloat, notchWidth: CGFloat) -> CGFloat {
        let cap = (screenWidth - notchWidth) / 2 * 0.25
        return max(30, min(requested, cap).rounded(.down))
    }

    /// §39 D4: the open notch is never larger than the screen: width at most
    /// screen width − 16, height at most screen height − 40, but the cap is
    /// never below 320 × 200, and the result is never larger than requested.
    static func cappedOpenSize(requested: CGSize, screen: CGSize) -> CGSize {
        CGSize(width: min(requested.width, max(320, screen.width - 16)),
               height: min(requested.height, max(200, screen.height - 40)))
    }
}
