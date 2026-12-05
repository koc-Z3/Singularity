// Singularity-specific: vendored from ping-island (Apache-2.0, https://github.com/erha19/ping-island)
// Original copyright retained per Apache-2.0 §4.
// Modification: unchanged for slice 6a — pure geometry + metrics + NSScreen extensions.

//
//  ScreenNotchMetrics.swift
//  PingIsland
//
//  Centralizes system notch detection and fallbacks.
//

import CoreGraphics

struct ScreenNotchMetrics: Equatable {
    static let fallbackClosedHeight: CGFloat = 32
    static let fallbackNotchWidth: CGFloat = 180
    static let fallbackSize = CGSize(width: 224, height: 38)

    let size: CGSize
    let hasPhysicalNotch: Bool

    /// §24: always the measured, menu-bar-fitted height. (It used to return a
    /// fixed 32 pt for screens without a notch, which made the pill stick out
    /// of a 24 pt menu bar from the second lookup on.)
    var closedHeight: CGFloat { size.height }

    static func detect(
        screenFrame: CGRect,
        safeAreaTop: CGFloat,
        auxiliaryTopLeftWidth: CGFloat?,
        auxiliaryTopRightWidth: CGFloat?,
        isBuiltinDisplay: Bool
    ) -> ScreenNotchMetrics {
        let detectedHeight = ceil(safeAreaTop)
        guard detectedHeight > 0 else {
            return ScreenNotchMetrics(
                size: Self.fallbackSize,
                hasPhysicalNotch: false
            )
        }

        let leftPadding = max(0, auxiliaryTopLeftWidth ?? 0)
        let rightPadding = max(0, auxiliaryTopRightWidth ?? 0)
        let detectedWidth: CGFloat

        if leftPadding > 0, rightPadding > 0 {
            detectedWidth = max(
                Self.fallbackNotchWidth,
                ceil(screenFrame.width - leftPadding - rightPadding + 4)
            )
        } else {
            detectedWidth = Self.fallbackNotchWidth
        }

        return ScreenNotchMetrics(
            size: CGSize(width: detectedWidth, height: detectedHeight),
            hasPhysicalNotch: isBuiltinDisplay
        )
    }
}

/// Cache keyed by display UUID so notch metrics are not recomputed
/// on every geometry query. Invalidated on screen configuration change.
final class NotchMetricsCache {
    static let shared = NotchMetricsCache()

    private var storage: [String: ScreenNotchMetrics] = [:]

    func metrics(for displayUUID: String) -> ScreenNotchMetrics? {
        storage[displayUUID]
    }

    func setMetrics(_ metrics: ScreenNotchMetrics, for displayUUID: String) {
        storage[displayUUID] = metrics
    }

    func removeMetrics(for displayUUID: String) {
        storage.removeValue(forKey: displayUUID)
    }

    func invalidateAll() {
        storage.removeAll()
    }
}
