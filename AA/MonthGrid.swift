// MonthGrid.swift
// Singularity-specific: the calendar dropdown's month grid (PLAN.md §16) —
// day cells, month shifting, event placement and labels. Foundation-only so
// SingularityHooksTest can cover it. Every function takes the Calendar to use;
// nothing here reads Calendar.current, Date() or TimeZone.current.

import Foundation

/// One cell of the month grid.
struct GridDay: Equatable, Identifiable {
    let date: Date        // start of that day in `calendar`
    let inMonth: Bool     // false for the leading/trailing days of other months
    let isToday: Bool
    var id: Date { date }
}

/// One calendar event shown in the grid.
struct DayEvent: Equatable, Identifiable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    var location: String? = nil
    var colorHex: String? = nil   // "#RRGGBB"
}

enum MonthGrid {
    /// First day of the month containing `date`.
    static func monthStart(_ date: Date, calendar: Calendar) -> Date {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: comps) ?? calendar.startOfDay(for: date)
    }

    /// `month` moved by `months` (negative = back), as a month start.
    static func shift(_ month: Date, by months: Int, calendar: Calendar) -> Date {
        let start = monthStart(month, calendar: calendar)
        return calendar.date(byAdding: .month, value: months, to: start) ?? start
    }

    /// Always 6 rows of 7 days, the first row starting on `calendar.firstWeekday`
    /// on or before the 1st of the month.
    static func weeks(of month: Date, today: Date, calendar: Calendar) -> [[GridDay]] {
        let start = monthStart(month, calendar: calendar)
        let weekday = calendar.component(.weekday, from: start)
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        let gridStart = calendar.date(byAdding: .day, value: -offset, to: start) ?? start
        var days: [GridDay] = []
        days.reserveCapacity(42)
        for index in 0..<42 {
            let date = calendar.date(byAdding: .day, value: index, to: gridStart) ?? gridStart
            days.append(GridDay(date: date,
                                inMonth: calendar.isDate(date, equalTo: start, toGranularity: .month),
                                isToday: calendar.isDate(date, inSameDayAs: today)))
        }
        return (0..<6).map { Array(days[($0 * 7)..<($0 * 7 + 7)]) }
    }

    /// Events per day (key: start of day). An event appears on every day it overlaps
    /// in [rangeStart, rangeEnd); `end` is exclusive, so an event ending exactly at
    /// midnight is not on the next day; a zero-length event counts on its start day.
    /// Each day's list: all-day events first, then by start, then by title.
    static func byDay(_ events: [DayEvent], rangeStart: Date, rangeEnd: Date,
                      calendar: Calendar) -> [Date: [DayEvent]] {
        var result: [Date: [DayEvent]] = [:]
        guard rangeStart < rangeEnd else { return result }
        for event in events {
            if event.start == event.end {
                guard event.start >= rangeStart && event.start < rangeEnd else { continue }
                let day = calendar.startOfDay(for: event.start)
                result[day, default: []].append(event)
                continue
            }
            let overlapStart = max(event.start, rangeStart)
            let overlapEnd = min(event.end, rangeEnd)
            guard overlapStart < overlapEnd else { continue }
            var day = calendar.startOfDay(for: overlapStart)
            while day < overlapEnd {
                result[day, default: []].append(event)
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
        }
        for (day, list) in result {
            result[day] = list.sorted { lhs, rhs in
                if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.title != rhs.title { return lhs.title < rhs.title }
                return lhs.id < rhs.id
            }
        }
        return result
    }

    /// "November 2026": DateFormatter, locale/timeZone from `calendar`,
    /// setLocalizedDateFormatFromTemplate("MMMMyyyy").
    static func title(of month: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        if let locale = calendar.locale { formatter.locale = locale }
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("MMMMyyyy")
        return formatter.string(from: monthStart(month, calendar: calendar))
    }

    /// For one event on one day: "All day" (all-day, or it covers the whole day);
    /// "<start> – <end>" when it starts and ends that day; "Until <end>" when it started
    /// before that day; "From <start>" when it ends after it. Times: DateFormatter,
    /// timeStyle .short, dateStyle .none, locale/timeZone from `calendar`. The dash is
    /// " – " (en dash with spaces).
    static func timeRange(_ event: DayEvent, on day: Date, calendar: Calendar) -> String {
        let dayStart = calendar.startOfDay(for: day)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
        if event.isAllDay || (event.start <= dayStart && event.end >= dayEnd) {
            return "All day"
        }
        let start = shortTime(event.start, calendar: calendar)
        let end = shortTime(event.end, calendar: calendar)
        if event.start >= dayStart && event.end <= dayEnd {
            return "\(start) – \(end)"
        }
        if event.start < dayStart {
            return "Until \(end)"
        }
        return "From \(start)"
    }

    /// Short time with plain spaces: newer systems put a narrow no-break space
    /// before AM/PM, which reads badly in the grid's labels.
    private static func shortTime(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        if let locale = calendar.locale { formatter.locale = locale }
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
    }
}
