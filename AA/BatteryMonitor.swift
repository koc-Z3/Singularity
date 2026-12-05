// BatteryMonitor.swift
// Singularity-specific: battery state for the top bar (PLAN.md §10).
// - BatteryInfo: percent, charging and on-AC flags.
// - BatteryReader: reads and parses the IOKit power-source description.
// - BatteryMonitor: publishes the first internal battery and refreshes on
//   power-source changes.
// Foundation + IOKit only so SingularityHooksTest can cover the parser.

import Foundation
import IOKit.ps
import Combine

struct BatteryInfo: Equatable {
    var percent: Int
    var isCharging: Bool
    var onAC: Bool
}

enum BatteryReader {
    /// One power-source description (from IOPSGetPowerSourceDescription).
    static func parse(_ d: [String: Any]) -> BatteryInfo? {
        guard (d["Type"] as? String) == "InternalBattery" else { return nil }
        if let present = d["Is Present"] as? Bool, present == false { return nil }
        guard let current = number(d["Current Capacity"]),
              let maxCapacity = number(d["Max Capacity"]), maxCapacity > 0 else { return nil }

        let percent = min(max(Int((100 * current / maxCapacity).rounded()), 0), 100)
        let isCharging = (d["Is Charging"] as? Bool) ?? false
        let onAC = (d["Power Source State"] as? String) == "AC Power"
        return BatteryInfo(percent: percent, isCharging: isCharging, onAC: onAC)
    }

    /// First internal battery, nil if none.
    static func current() -> BatteryInfo? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }
        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(blob, source)?
                .takeUnretainedValue() as? [String: Any] else { continue }
            if let info = parse(description) { return info }
        }
        return nil
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let double = value as? Double { return double }
        if let int = value as? Int { return Double(int) }
        return nil
    }
}

@MainActor
final class BatteryMonitor: ObservableObject {
    static let shared = BatteryMonitor()

    @Published private(set) var info: BatteryInfo?

    private var runLoopSource: CFRunLoopSource?
    private var started = false

    private init() {}

    /// Reads now, then listens for power-source changes on the main run loop.
    /// Idempotent.
    func start() {
        if started { return }
        started = true
        refresh()

        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOPowerSourceCallbackType = { context in
            guard let context else { return }
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in monitor.refresh() }
        }
        guard let source = IOPSNotificationCreateRunLoopSource(callback, context)?
            .takeRetainedValue() else { return }
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
    }

    private func refresh() {
        info = BatteryReader.current()
    }
}
