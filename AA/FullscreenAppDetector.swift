// Singularity-specific: adapted from ping-island FullscreenAppDetector.swift
// (Apache-2.0, https://github.com/erha19/ping-island).
// Original copyright retained per Apache-2.0 §4.
//
// Slimmed: dropped browser-specific detection (not needed).

import AppKit

enum FullscreenAppDetector {
    /// Returns true when the frontmost app (excluding self) owns a window
    /// whose on-screen bounds cover ~98.5%+ of the given screen frame with
    /// ≤2 px insets — the standard macOS full‑screen window heuristic.
    static func isFullscreenAppActive(screenFrame: CGRect) -> Bool {
        guard let frontmostApp = frontmostApplicationExcludingSelf() else {
            return false
        }
        return isFullscreenWindowOwned(by: frontmostApp.processIdentifier, screenFrame: screenFrame)
    }

    private static func frontmostApplicationExcludingSelf() -> NSRunningApplication? {
        guard let frontmostApp = NSWorkspace.shared.frontmostApplication else {
            return nil
        }
        if frontmostApp.bundleIdentifier == Bundle.main.bundleIdentifier {
            return nil
        }
        return frontmostApp
    }

    private static func isFullscreenWindowOwned(by processIdentifier: pid_t, screenFrame: CGRect) -> Bool {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windowList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        for window in windowList {
            guard let ownerPID = window[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID == processIdentifier,
                  let layer = window[kCGWindowLayer as String] as? Int,
                  layer == 0,
                  let boundsDict = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict) else {
                continue
            }
            if isLikelyFullscreenWindow(bounds: bounds, screenFrame: screenFrame) {
                return true
            }
        }
        return false
    }

    private static func isLikelyFullscreenWindow(bounds: CGRect, screenFrame: CGRect, tolerance: CGFloat = 2) -> Bool {
        let visibleBounds = bounds.intersection(screenFrame)
        guard !visibleBounds.isNull else { return false }

        let widthRatio = visibleBounds.width / screenFrame.width
        let heightRatio = visibleBounds.height / screenFrame.height
        guard widthRatio >= 0.985, heightRatio >= 0.985 else {
            return false
        }

        let leftInset = abs(visibleBounds.minX - screenFrame.minX)
        let rightInset = abs(screenFrame.maxX - visibleBounds.maxX)
        let bottomInset = abs(visibleBounds.minY - screenFrame.minY)
        let topInset = abs(screenFrame.maxY - visibleBounds.maxY)

        return leftInset <= tolerance
            && rightInset <= tolerance
            && bottomInset <= tolerance
            && topInset <= tolerance
    }
}
