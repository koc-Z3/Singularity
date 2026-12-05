// CalendarMonitor.swift
// Singularity-specific: next calendar event for the top bar (PLAN.md §10).
// - CalendarItem: one event.
// - CalendarPicker: picks the next event and formats its label.
// - CalendarMonitor: publishes the next event, refreshing on calendar changes
//   and every minute.

import Foundation
import EventKit
import CoreGraphics
import Combine

struct CalendarItem: Equatable {
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
}

enum CalendarPicker {
    /// Skip all-day and ended (end <= now). Prefer one happening now (start <= now < end,
    /// earliest start); else the earliest upcoming one that starts before `endOfDay`.
    static func pick(_ items: [CalendarItem], now: Date, endOfDay: Date) -> CalendarItem? {
        let candidates = items.filter { !$0.isAllDay && $0.end > now }
        if let happening = candidates
            .filter({ $0.start <= now })
            .min(by: { $0.start < $1.start }) {
            return happening
        }
        return candidates
            .filter({ $0.start > now && $0.start < endOfDay })
            .min(by: { $0.start < $1.start })
    }

    /// What the calendar item says when no event is left today (§20).
    static func emptyLabel(eventsToday: Int, hasAccess: Bool) -> String {
        if !hasAccess { return "Calendar off" }
        return eventsToday == 0 ? "No events today" : "No more events today"
    }

    /// "Now · Title" while it runs; "in 25m · Title" when it starts within 60 min
    /// (minutes rounded up, at least 1); otherwise "<short time> Title".
    static func label(_ item: CalendarItem, now: Date) -> String {
        if item.start <= now, now < item.end {
            return "Now · \(item.title)"
        }
        let interval = item.start.timeIntervalSince(now)
        if interval > 0, interval <= 60 * 60 {
            let minutes = max(1, Int((interval / 60).rounded(.up)))
            return "in \(minutes)m · \(item.title)"
        }
        let time = DateFormatter.localizedString(from: item.start, dateStyle: .none, timeStyle: .short)
        return "\(time) \(item.title)"
    }
}

@MainActor
final class CalendarMonitor: ObservableObject {
    static let shared = CalendarMonitor()

    @Published private(set) var next: CalendarItem?
    @Published private(set) var hasAccess = false
    /// Events overlapping today, all-day ones included (§20).
    @Published private(set) var eventsToday = 0

    private let store = EKEventStore()
    private var timer: Timer?
    private var observer: NSObjectProtocol?
    private var started = false

    private init() {}

    /// Only refreshes if access is already granted. Idempotent.
    /// Safe to call again: it re-reads the authorisation, so access granted later in
    /// System Settings takes effect without a relaunch. Asks macOS once when it has no answer yet.
    func start() {
        let status = EKEventStore.authorizationStatus(for: .event)
        hasAccess = status == .fullAccess
        if status == .notDetermined { requestAccess(); return }
        guard hasAccess else { return }
        if !started {
            started = true
            observer = NotificationCenter.default.addObserver(
                forName: .EKEventStoreChanged, object: store, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
            timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        }
        refresh()
    }

    /// Events in [start, end) for the calendar dropdown (PLAN.md §16).
    /// Empty without Calendar access.
    func events(from start: Date, to end: Date) -> [DayEvent] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate).map { event in
            DayEvent(id: event.eventIdentifier ?? UUID().uuidString,
                     title: event.title ?? "",
                     start: event.startDate, end: event.endDate, isAllDay: event.isAllDay,
                     location: event.location,
                     colorHex: event.calendar.flatMap { Self.hex($0.cgColor) })
        }
    }

    private static func hex(_ color: CGColor?) -> String? {
        guard let color, let rgb = color.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil),
              let c = rgb.components, c.count >= 3 else { return nil }
        let r = Int((c[0] * 255).rounded()), g = Int((c[1] * 255).rounded()), b = Int((c[2] * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    func requestAccess() {
        Task { @MainActor in
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            hasAccess = granted
            if granted { start() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
        observer = nil
        started = false
    }

    private func refresh() {
        hasAccess = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        guard hasAccess else {
            next = nil
            return
        }
        let calendar = Calendar.current
        let now = Date()
        guard let endOfDay = calendar.date(byAdding: .day, value: 1,
                                           to: calendar.startOfDay(for: now)) else {
            next = nil
            return
        }
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-12 * 60 * 60),
                                                 end: endOfDay, calendars: nil)
        let items = store.events(matching: predicate).map {
            CalendarItem(title: $0.title ?? "", start: $0.startDate, end: $0.endDate,
                         isAllDay: $0.isAllDay)
        }
        next = CalendarPicker.pick(items, now: now, endOfDay: endOfDay)
        let startOfDay = calendar.startOfDay(for: now)
        eventsToday = items.filter { $0.end > startOfDay && $0.start < endOfDay }.count
    }
}
