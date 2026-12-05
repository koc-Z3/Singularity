// TopBarWidgets.swift
// Singularity-specific: the open notch's top-row items (PLAN.md §10) — now
// playing (left, after "Singularity"), next calendar event and battery
// (right, before the gear). Data comes from NowPlayingMonitor,
// CalendarMonitor and BatteryMonitor; each item has a Settings switch.
// §16: clicking the media pill or the calendar item opens a dropdown
// drawn inside the notch (NotchView hosts it; system popovers close
// themselves in the notch's non-activating panel).

/// Which top-bar dropdown is open.
enum TopBarDropdown { case media, calendar, usage }

import AppKit
import SwiftUI

/// Starts and stops the monitors to match the Settings switches.
@MainActor
enum TopBarWidgets {
    static func applySettings() {
        if Settings.bool(.topBarMedia) { NowPlayingMonitor.shared.start() } else { NowPlayingMonitor.shared.stop() }
        if Settings.bool(.topBarBattery) { BatteryMonitor.shared.start() }
        if Settings.bool(.topBarCalendar) { CalendarMonitor.shared.start() } else { CalendarMonitor.shared.stop() }
        // §27: weather and AI usage are only in the saved layout.
        let layout = TopBarStore.shared.layout
        if layout.isOn(.weather) { WeatherMonitor.shared.start() } else { WeatherMonitor.shared.stop() }
        if layout.isOn(.usage) { UsagePluginStore.shared.start() } else { UsagePluginStore.shared.stop() }
    }

    static func open(bundleId: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    static func appIcon(bundleId: String) -> NSImage? {
        guard !bundleId.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
}

/// Artwork (or the playing app's icon), "Title – Artist", and controls.
struct NowPlayingPill: View {
    var isOpen = false
    /// Most width the whole pill may take (§28); nil = no limit.
    var maxWidth: CGFloat? = nil
    var onOpen: () -> Void = {}
    @ObservedObject private var monitor = NowPlayingMonitor.shared
    @State private var hovering = false
    /// The title's width while not hovering (§19).
    @State private var titleWidth: CGFloat = 0

    private static let controlSize: CGFloat = 16
    private static let spacing: CGFloat = 7
    /// What ⏮ takes when it appears; the title gives up exactly this on
    /// hover so ⏯ doesn't move under the pointer (§19).
    private static let previousSlot = controlSize + spacing

    var body: some View {
        if let info = monitor.info {
            HStack(spacing: Self.spacing) {
                artwork(info)
                    .frame(width: 18, height: 18)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Text(info.artist.isEmpty ? info.title : "\(info.title) – \(info.artist)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(info.isPlaying ? 0.85 : 0.5))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                        if !hovering { titleWidth = width }
                    }
                    .frame(width: hovering && titleWidth > 0 ? max(0, titleWidth - Self.previousSlot) : nil,
                           alignment: .leading)
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.45))
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
                if hovering && info.bundleId != BrowserMedia.bundleId {
                    control("backward.fill", label: "Previous track") { monitor.previous() }
                }
                control(info.isPlaying ? "pause.fill" : "play.fill",
                        label: info.isPlaying ? "Pause" : "Play") { monitor.togglePlayPause() }
                if hovering && info.bundleId != BrowserMedia.bundleId {
                    control("forward.fill", label: "Next track") { monitor.next() }
                }
            }
            // Not hovering, the pill leaves room for the ⏮ ⏭ it gains on
            // hover (one slot net), so hovering never squeezes the title
            // further and ⏯ stays put (§19).
            .frame(maxWidth: maxWidth.map { max(0, $0 - 9 - (hovering ? 0 : Self.previousSlot)) }, alignment: .leading)
            .padding(.leading, 3)
            .padding(.trailing, 6)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.white.opacity(hovering || isOpen ? 0.12 : 0.06)))
            .contentShape(Capsule())
            .onTapGesture(perform: onOpen)
            .help("Show player")
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Now playing: \(info.title)")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onOpen() }
            .accessibilityHint("Show player")
        }
    }

    @ViewBuilder
    private func artwork(_ info: NowPlayingInfo) -> some View {
        if let data = info.artwork, let image = NSImage(data: data) {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
        } else if let icon = TopBarWidgets.appIcon(bundleId: info.bundleId) {
            Image(nsImage: icon).resizable()
        } else {
            Image(systemName: "music.note")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.7))
        }
    }

    private func control(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: Self.controlSize, height: Self.controlSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Calendar icon plus "14:30 Standup" / "in 25m · Standup" / "Now · Standup";
/// click opens the calendar dropdown (§16).
struct NextEventChip: View {
    var isOpen = false
    var onOpen: () -> Void = {}
    @ObservedObject private var monitor = CalendarMonitor.shared

    var body: some View {
        let now = Date()
        let event = monitor.next
        let happening = event.map { $0.start <= now && now < $0.end } ?? false
        Button(action: onOpen) {
            HStack(spacing: 5) {
                Image(systemName: "calendar")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(happening ? .orange : .white.opacity(0.65))
                if let event {
                    Text(CalendarPicker.label(event, now: now))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else {
                    Text(CalendarPicker.emptyLabel(eventsToday: monitor.eventsToday, hasAccess: monitor.hasAccess))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.45))
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.white.opacity(isOpen ? 0.12 : 0)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("Show calendar")
        .accessibilityLabel(event.map { "Calendar, next: \(CalendarPicker.label($0, now: now))" }
            ?? "Calendar, \(CalendarPicker.emptyLabel(eventsToday: monitor.eventsToday, hasAccess: monitor.hasAccess))")
    }
}

// MARK: - Calendar dropdown (§16)

struct CalendarDropdown: View {
    let close: () -> Void
    @ObservedObject private var monitor = CalendarMonitor.shared
    @State private var month = MonthGrid.monthStart(Date(), calendar: .current)
    @State private var hovered: Date?
    @State private var cellFrames: [Date: CGRect] = [:]

    private let calendar = Calendar.current
    private let cellSize = CGSize(width: 34, height: 28)
    /// The panel is exactly as wide as the grid (§18): the notch offers its
    /// whole width, and the header's Spacer would otherwise take it all.
    private var gridWidth: CGFloat { cellSize.width * 7 }

    var body: some View {
        let today = Date()
        let weeks = MonthGrid.weeks(of: month, today: today, calendar: calendar)
        let rangeStart = weeks.first?.first?.date ?? month
        let rangeEnd = calendar.date(byAdding: .day, value: 1, to: weeks.last?.last?.date ?? month) ?? month
        let byDay = MonthGrid.byDay(monitor.events(from: rangeStart, to: rangeEnd),
                                    rangeStart: rangeStart, rangeEnd: rangeEnd, calendar: calendar)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(MonthGrid.title(of: month, calendar: calendar))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                navButton("chevron.left", label: "Previous month") { month = MonthGrid.shift(month, by: -1, calendar: calendar) }
                Button("Today") { month = MonthGrid.monthStart(today, calendar: calendar) }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.white.opacity(0.1)))
                navButton("chevron.right", label: "Next month") { month = MonthGrid.shift(month, by: 1, calendar: calendar) }
            }
            HStack(spacing: 0) {
                // Very short symbols repeat ("S", "T"): identify by position.
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.4))
                        .frame(width: cellSize.width)
                }
            }
            VStack(spacing: 2) {
                ForEach(weeks.indices, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(weeks[row]) { day in
                            dayCell(day, events: byDay[day.date] ?? [])
                        }
                    }
                }
            }
            .coordinateSpace(name: "grid")
            .overlay(alignment: .topLeading) { hoverCard(byDay) }
            if !monitor.hasAccess {
                Text("Calendar access is off: allow Singularity in System Settings → Privacy & Security → Calendars.")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: gridWidth, alignment: .leading)
            }
        }
        .frame(width: gridWidth, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.11)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.1), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Calendar month")
        .shadow(color: .black.opacity(0.5), radius: 12, y: 4)
        .onPreferenceChange(CellFrameKey.self) { cellFrames = $0 }
        // Access may have been granted in System Settings since launch: check again.
        .onAppear { if !monitor.hasAccess { monitor.start() } }
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    private func dayCell(_ day: GridDay, events: [DayEvent]) -> some View {
        let number = calendar.component(.day, from: day.date)
        return VStack(spacing: 2) {
            Text("\(number)")
                .font(.system(size: 11.5, weight: day.isToday ? .bold : .regular).monospacedDigit())
                .foregroundStyle(day.isToday ? .black : .white.opacity(day.inMonth ? 0.88 : 0.3))
                .frame(width: 22, height: 18)
                .background(Circle().fill(day.isToday ? Color.orange : .clear))
            HStack(spacing: 2) {
                ForEach(Array(events.prefix(3).enumerated()), id: \.offset) { _, event in
                    Circle().fill(Self.color(event.colorHex)).frame(width: 4, height: 4)
                }
            }
            .frame(height: 4)
        }
        .frame(width: cellSize.width, height: cellSize.height)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(hovered == day.date ? 0.1 : 0)))
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { hovered = day.date } else if hovered == day.date { hovered = nil }
        }
        .onTapGesture { openCalendar(on: day.date) }
        .background(GeometryReader { geo in
            Color.clear.preference(key: CellFrameKey.self, value: [day.date: geo.frame(in: .named("grid"))])
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(DateFormatter.localizedString(from: day.date, dateStyle: .long, timeStyle: .none)), \(events.count) event\(events.count == 1 ? "" : "s")")
        .accessibilityAddTraits(.isButton)
    }

    /// The hovered day's events, dropped down under its cell.
    @ViewBuilder
    private func hoverCard(_ byDay: [Date: [DayEvent]]) -> some View {
        if let day = hovered, let frame = cellFrames[day] {
            let events = byDay[day] ?? []
            let width: CGFloat = 200
            VStack(alignment: .leading, spacing: 6) {
                Text(DateFormatter.localizedString(from: day, dateStyle: .full, timeStyle: .none))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                if events.isEmpty {
                    Text("No events")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                }
                ForEach(events.prefix(6)) { event in
                    HStack(alignment: .top, spacing: 7) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Self.color(event.colorHex))
                            .frame(width: 3, height: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(event.title.isEmpty ? "(No title)" : event.title)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.92))
                                .lineLimit(1)
                            Text([MonthGrid.timeRange(event, on: day, calendar: calendar), event.location]
                                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.55))
                                .lineLimit(1)
                        }
                    }
                }
                if events.count > 6 {
                    Text("+\(events.count - 6) more")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .padding(10)
            .frame(width: width, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color(white: 0.17)))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.12), lineWidth: 1))
            .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
            .offset(x: min(max(0, frame.midX - width / 2), gridWidth - width), y: frame.maxY + 2)
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }

    private func navButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    /// Calendar.app on that day (day view).
    private func openCalendar(on day: Date) {
        close()
        let offset = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: day).day ?? 0
        let source = """
        tell application "Calendar"
            activate
            switch view to day view
            view calendar at ((current date) + (\(offset) * days))
        end tell
        """
        DispatchQueue.main.async {
            var error: NSDictionary?
            _ = NSAppleScript(source: source)?.executeAndReturnError(&error)
        }
    }

    static func color(_ hex: String?) -> Color {
        guard let hex, hex.count == 7, hex.hasPrefix("#"), let value = Int(hex.dropFirst(), radix: 16) else {
            return .orange
        }
        return Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255,
                     blue: Double(value & 0xFF) / 255)
    }
}

private struct CellFrameKey: PreferenceKey {
    static let defaultValue: [Date: CGRect] = [:]
    static func reduce(value: inout [Date: CGRect], nextValue: () -> [Date: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

/// A drawn battery with the percentage inside it (§27): fill to the level,
/// green with a bolt while charging, red at 20 % or less on battery.
struct BatteryChip: View {
    @ObservedObject private var monitor = BatteryMonitor.shared

    var body: some View {
        if let battery = monitor.info {
            BatteryGlyph(percent: battery.percent, charging: battery.isCharging,
                         low: battery.percent <= 20 && !battery.onAC)
                .help(battery.isCharging ? "Charging" : (battery.onAC ? "Plugged in" : "On battery"))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Battery \(battery.percent)%\(battery.isCharging ? ", charging" : "")")
        }
    }
}

struct BatteryGlyph: View {
    let percent: Int
    let charging: Bool
    let low: Bool
    static let bodySize = CGSize(width: 26, height: 13)

    var body: some View {
        let size = Self.bodySize
        let level = CGFloat(min(max(percent, 0), 100)) / 100
        let fill: Color = low ? .red : (charging ? .green : .white.opacity(0.85))
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3.5)
                    .strokeBorder(.white.opacity(0.45), lineWidth: 1)
                RoundedRectangle(cornerRadius: 2)
                    .fill(fill.opacity(0.9))
                    .frame(width: max(2, (size.width - 4) * level))
                    .padding(2)
                // The number is drawn twice: dark where the fill is, light
                // over the empty part, so it stays readable at any level.
                label.foregroundStyle(.black.opacity(0.85))
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: 2 + (size.width - 4) * level)
                    }
                label.foregroundStyle(.white.opacity(0.9))
                    .mask(alignment: .trailing) {
                        Rectangle().frame(width: max(0, size.width - 2 - (size.width - 4) * level))
                    }
            }
            .frame(width: size.width, height: size.height)
            RoundedRectangle(cornerRadius: 1)
                .fill(.white.opacity(0.45))
                .frame(width: 1.5, height: 4.5)
        }
        .frame(width: TopBarItem.battery.budget, alignment: .center)
    }

    private var label: some View {
        HStack(spacing: 0) {
            if charging {
                Image(systemName: "bolt.fill").font(.system(size: 6.5, weight: .bold))
            }
            Text("\(percent)")
                .font(.system(size: percent == 100 ? 8 : 9, weight: .bold).monospacedDigit())
        }
        .frame(width: Self.bodySize.width, height: Self.bodySize.height)
    }
}

// MARK: - Weather chip (§27)

/// "☀︎ 21°"; hover shows the place, condition and high/low; a click opens
/// the Weather app.
struct WeatherChip: View {
    @ObservedObject private var monitor = WeatherMonitor.shared

    var body: some View {
        Button {
            TopBarWidgets.open(bundleId: "com.apple.weather")
        } label: {
            HStack(spacing: 4) {
                if let now = monitor.now {
                    Image(systemName: WeatherData.symbol(code: now.code, isDay: now.isDay))
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 11))
                    Text(WeatherData.temperatureLabel(now.temperature))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                } else {
                    Image(systemName: "cloud")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.4))
                    Text("—°").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.4))
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }

    private var tooltip: String {
        guard let now = monitor.now else { return monitor.problem ?? "Weather loading" }
        var text = "\(monitor.place?.name ?? "Weather"): \(WeatherData.description(code: now.code)), \(WeatherData.temperatureLabel(now.temperature))"
        if let high = now.high, let low = now.low {
            text += " · H \(WeatherData.temperatureLabel(high)) L \(WeatherData.temperatureLabel(low))"
        }
        return text
    }
}

// MARK: - AI usage chip and dropdown (§30: OpenUsage 0.6.28's plugins and panel)

enum UsageLook {
    /// OpenUsage 0.6.28's dark theme.
    static let card = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)
    static let track = Color(red: 0x35 / 255, green: 0x35 / 255, blue: 0x37 / 255)
    static let fill = Color(red: 0xED / 255, green: 0xED / 255, blue: 0xED / 255)
    static let muted = Color(red: 0x88 / 255, green: 0x88 / 255, blue: 0x88 / 255)
}

/// A plugin's own icon, tinted.
struct UsagePluginIcon: View {
    let id: String
    var size: CGFloat = 13
    var color: Color = .white
    @ObservedObject private var store = UsagePluginStore.shared

    var body: some View {
        Group {
            if let image = store.icon(id) {
                Image(nsImage: image).resizable().renderingMode(.template).scaledToFit()
            } else {
                Image(systemName: "gauge.with.dots.needle.33percent").resizable().scaledToFit()
            }
        }
        .foregroundStyle(color)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// OpenUsage's "provider" menu-bar style: each enabled provider's icon in
/// white and the percentage left of its main limit, in OpenUsage's order.
/// Fewer providers are shown when the side runs out of room.
struct UsageChip: View {
    var isOpen = false
    var onOpen: () -> Void = {}
    @ObservedObject private var store = UsagePluginStore.shared

    private struct Item: Identifiable { let id: String; let name: String; let percent: Int }

    var body: some View {
        let items: [Item] = store.enabledPlugins.compactMap { plugin in
            guard let output = store.outputs[plugin.manifest.id],
                  let main = UsageFormat.primaryProgress(output, manifest: plugin.manifest) else { return nil }
            let left = UsageFormat.barFraction(used: main.used, limit: main.limit)
            return Item(id: plugin.manifest.id, name: plugin.manifest.name, percent: Int((left * 100).rounded()))
        }
        Button(action: onOpen) {
            Group {
                if items.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "gauge.with.dots.needle.33percent").font(.system(size: 11))
                        Text(store.running.isEmpty ? "—" : "…").font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(.white.opacity(0.45))
                } else {
                    ViewThatFits(in: .horizontal) {
                        ForEach(Array(stride(from: items.count, through: 1, by: -1)), id: \.self) { count in
                            row(Array(items.prefix(count)))
                        }
                    }
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.white.opacity(isOpen ? 0.12 : 0)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("AI plan usage")
        .accessibilityLabel(items.isEmpty ? "AI usage, nothing yet" :
            "AI usage, " + items.map { "\($0.name) \($0.percent)% left" }.joined(separator: ", "))
    }

    private func row(_ items: [Item]) -> some View {
        HStack(spacing: 8) {
            ForEach(items) { item in
                HStack(spacing: 4) {
                    UsagePluginIcon(id: item.id, size: 13, color: .white.opacity(0.92))
                    Text("\(item.percent)%")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .fixedSize()
    }
}

/// OpenUsage 0.6.28's panel: a rail of the enabled providers' icons in their
/// brand colours; for the chosen one its name, plan and every line the
/// plugin returns (bars with "% left" and "Resets in …", text, badges, the
/// usage trend); "Next update in …" and refresh.
struct UsageDropdown: View {
    let close: () -> Void
    @ObservedObject private var store = UsagePluginStore.shared
    @State private var picked: String?

    private var selected: String? {
        let enabled = store.enabledPlugins.map(\.manifest.id)
        if let picked, enabled.contains(picked) { return picked }
        return enabled.first
    }

    var body: some View {
        let now = Date()
        HStack(alignment: .top, spacing: 0) {
            rail
            Rectangle().fill(.white.opacity(0.08)).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                if let id = selected, let plugin = store.plugin(id) {
                    header(plugin)
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 14) {
                            if let output = store.outputs[id] {
                                ForEach(Array(output.lines.enumerated()), id: \.offset) { _, line in
                                    lineView(line, now: now)
                                }
                            } else {
                                Text(store.running.contains(id) ? "Checking…" : "No data yet")
                                    .font(.system(size: 12))
                                    .foregroundStyle(UsageLook.muted)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 250)
                } else {
                    Text("No providers are on. Turn some on in Settings → Top Bar → AI usage.")
                        .font(.system(size: 12))
                        .foregroundStyle(UsageLook.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.top, 12)
                footer(now: now)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(width: 290, alignment: .leading)
        }
        .background(RoundedRectangle(cornerRadius: 14).fill(UsageLook.card))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.08)))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .fixedSize(horizontal: true, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("AI plan usage")
    }

    private var rail: some View {
        VStack(spacing: 6) {
            ForEach(store.enabledPlugins, id: \.manifest.id) { plugin in
                let id = plugin.manifest.id
                Button { picked = id } label: {
                    UsagePluginIcon(id: id, size: 20, color: store.brandColor(id))
                        .frame(width: 44, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .leading) {
                    if id == selected { Capsule().fill(.white.opacity(0.9)).frame(width: 2.5, height: 20) }
                }
                .help(plugin.manifest.name)
                .accessibilityLabel("Show \(plugin.manifest.name)")
            }
        }
        .padding(.vertical, 12)
    }

    private func header(_ plugin: LoadedPlugin) -> some View {
        HStack(alignment: .center) {
            Text(plugin.manifest.name)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white.opacity(0.95))
            Spacer(minLength: 8)
            if let plan = store.outputs[plugin.manifest.id]?.plan, !plan.isEmpty {
                Text(plan)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.18)))
                    .lineLimit(1)
            }
        }
        .padding(.bottom, 10)
    }

    private func footer(now: Date) -> some View {
        HStack {
            Button { store.refresh(ids: selected.map { [$0] }) } label: {
                Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold))
                    .rotationEffect(.degrees(selected.map { store.running.contains($0) } == true ? 180 : 0))
            }
            .buttonStyle(.plain)
            .foregroundStyle(UsageLook.muted)
            .help("Refresh now")
            .accessibilityLabel("Refresh usage")
            Spacer()
            if let next = store.nextPoll {
                Text("Next update in \(UsageFormat.compactDuration(next.timeIntervalSince(now)) ?? "<1m")")
                    .font(.system(size: 11))
                    .foregroundStyle(UsageLook.muted)
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private func lineView(_ line: MetricLine, now: Date) -> some View {
        switch line {
        case let .progress(label, used, limit, format, resetsAt, _, color):
            let amount = UsageFormat.amountText(used: used, limit: limit, format: format)
            let reset = UsageFormat.resetLabel(resetsAt, now: now)
            VStack(alignment: .leading, spacing: 6) {
                Text(label).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.92))
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(UsageLook.track)
                        Capsule().fill(color.flatMap(Color.init(hex:)) ?? UsageLook.fill)
                            .frame(width: geo.size.width * UsageFormat.barFraction(used: used, limit: limit))
                    }
                }
                .frame(height: 10)
                HStack {
                    Text(amount)
                    Spacer()
                    if let reset { Text(reset) }
                }
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(UsageLook.muted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(label) \(amount)\(reset.map { ", " + $0 } ?? "")")
        case let .text(label, value, color, subtitle):
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(label).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(value).lineLimit(1)
                        .foregroundStyle(color.flatMap(Color.init(hex:)) ?? UsageLook.muted)
                }
                if let subtitle { Text(subtitle).font(.system(size: 10)).foregroundStyle(UsageLook.muted.opacity(0.8)) }
            }
            .font(.system(size: 11))
            .foregroundStyle(UsageLook.muted)
            .accessibilityElement(children: .combine)
        case let .badge(label, text, color, subtitle):
            let tint = color.flatMap(Color.init(hex:)) ?? .white.opacity(0.85)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(label).font(.system(size: 13)).foregroundStyle(UsageLook.muted)
                    Spacer(minLength: 4)
                    Text(text)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(tint)
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .overlay(Capsule().strokeBorder(tint.opacity(0.6)))
                        .lineLimit(2)
                }
                if let subtitle { Text(subtitle).font(.system(size: 10)).foregroundStyle(UsageLook.muted.opacity(0.8)) }
            }
            .accessibilityElement(children: .combine)
        case let .barChart(label, points, note, color):
            let top = max(points.map(\.value).max() ?? 0, 0.000_001)
            VStack(alignment: .leading, spacing: 6) {
                Text(label).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.92))
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(color.flatMap(Color.init(hex:)) ?? UsageLook.fill)
                            .frame(height: max(2, 44 * point.value / top))
                            .frame(maxWidth: .infinity)
                            .help("\(point.label): \(point.valueLabel ?? UsageFormat.countNumber(point.value))")
                    }
                }
                .frame(height: 44, alignment: .bottom)
                if let note { Text(note).font(.system(size: 10)).foregroundStyle(UsageLook.muted) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(label), \(points.count) days")
        }
    }
}

// MARK: - Media dropdown (§16)

struct MediaDropdown: View {
    let close: () -> Void
    @ObservedObject private var monitor = NowPlayingMonitor.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let info = monitor.info {
                HStack(alignment: .top, spacing: 12) {
                    artwork(info)
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(info.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.95))
                            .lineLimit(2)
                        let subtitle = [info.artist, info.album].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.6))
                                .lineLimit(1)
                        }
                        Button("Open \(appName(info.bundleId))") {
                            close()
                            TopBarWidgets.open(bundleId: info.bundleId)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.orange)
                        .padding(.top, 2)
                    }
                    Spacer(minLength: 0)
                }
                progress(info)
                HStack(spacing: 28) {
                    Spacer()
                    if info.bundleId != BrowserMedia.bundleId {
                        bigButton("backward.fill", size: 15, label: "Previous track") { monitor.previous() }
                    }
                    bigButton(info.isPlaying ? "pause.fill" : "play.fill", size: 20,
                              label: info.isPlaying ? "Pause" : "Play") { monitor.togglePlayPause() }
                    if info.bundleId != BrowserMedia.bundleId {
                        bigButton("forward.fill", size: 15, label: "Next track") { monitor.next() }
                    }
                    Spacer()
                }
            } else {
                Text("Nothing is playing.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
            }

            if !monitor.players.isEmpty || monitor.info == nil {
                Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)
                Text("Players")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
                if monitor.players.isEmpty {
                    Text("No other app is playing or paused.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.4))
                }
                ForEach(Array(monitor.players.enumerated()), id: \.offset) { _, player in
                    playerRow(player)
                }
            }
        }
        .padding(14)
        .frame(width: 300)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.11)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.1), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 12, y: 4)
        .onAppear { monitor.startPlayerScan() }
        .onDisappear { monitor.stopPlayerScan() }
    }

    private func isCurrent(_ player: NowPlayingInfo) -> Bool {
        guard let info = monitor.info else { return false }
        return player.bundleId == info.bundleId && player.title == info.title
    }

    private func playerRow(_ player: NowPlayingInfo) -> some View {
        Button {
            guard !isCurrent(player) else { return }
            monitor.switchTo(player)
        } label: {
            HStack(spacing: 9) {
                Group {
                    if let icon = TopBarWidgets.appIcon(bundleId: player.bundleId) {
                        Image(nsImage: icon).resizable()
                    } else {
                        Image(systemName: "music.note")
                    }
                }
                .frame(width: 20, height: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(player.title)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                    Text("\(appName(player.bundleId)) · \(player.isPlaying ? "playing" : "paused")")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if isCurrent(player) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.orange)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(isCurrent(player) ? 0.08 : 0.04)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isCurrent(player) ? "Playing here now"
              : MediaApp(rawValue: player.bundleId) != nil ? "Play in \(appName(player.bundleId))"
              : "Bring \(appName(player.bundleId)) to the front")
        .accessibilityLabel("\(appName(player.bundleId)): \(player.title)")
    }

    private func progress(_ info: NowPlayingInfo) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = info.elapsed(at: context.date)
            VStack(spacing: 3) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.15))
                        Capsule().fill(Color.white.opacity(0.85))
                            .frame(width: info.duration > 0 ? geo.size.width * CGFloat(min(1, elapsed / info.duration)) : 0)
                    }
                }
                .frame(height: 4)
                HStack {
                    Text(Self.clock(elapsed))
                    Spacer()
                    Text(info.duration > 0 ? Self.clock(info.duration) : "")
                }
                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.45))
            }
        }
    }

    static func clock(_ seconds: Double) -> String {
        let total = Int(max(0, seconds))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    @ViewBuilder
    private func artwork(_ info: NowPlayingInfo) -> some View {
        if let data = info.artwork, let image = NSImage(data: data) {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
        } else if let icon = TopBarWidgets.appIcon(bundleId: info.bundleId) {
            Image(nsImage: icon).resizable().padding(8)
                .background(Color.white.opacity(0.06))
        } else {
            Image(systemName: "music.note").font(.system(size: 24))
                .foregroundStyle(.white.opacity(0.6))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white.opacity(0.06))
        }
    }

    private func bigButton(_ symbol: String, size: CGFloat, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 34, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private func appName(_ bundleId: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) else { return "the app" }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}

// MARK: - Closed-notch music (§13)

/// Four bars beside the camera while music plays, tinted by the artwork.
/// An animation, not the real audio (that would need audio capture).
struct ClosedNotchBars: View {
    let info: NowPlayingInfo

    var body: some View {
        let tint = Self.tint(for: info)
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !info.isPlaying)) { context in
            let heights = VisualizerBars.heights(count: 4, t: context.date.timeIntervalSinceReferenceDate,
                                                 playing: info.isPlaying)
            HStack(alignment: .center, spacing: 2) {
                ForEach(heights.indices, id: \.self) { i in
                    Capsule()
                        .fill(tint)
                        .frame(width: 2.5, height: max(2.5, 13 * heights[i]))
                }
            }
            .frame(height: 13)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Music playing")
    }

    /// One tint per track (computing it decodes the artwork).
    private static var cache: [String: Color] = [:]
    static func tint(for info: NowPlayingInfo) -> Color {
        let key = info.bundleId + "|" + info.title
        if let cached = cache[key] { return cached }
        let color = info.artwork.flatMap(ArtworkTint.hex).map(CalendarDropdown.color) ?? .white.opacity(0.85)
        if cache.count > 50 { cache.removeAll() }
        cache[key] = color
        return color
    }
}

/// The track's artwork (or app icon) in the closed notch.
struct ClosedNotchArtwork: View {
    let info: NowPlayingInfo

    var body: some View {
        Group {
            if let data = info.artwork, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else if let icon = TopBarWidgets.appIcon(bundleId: info.bundleId) {
                Image(nsImage: icon).resizable()
            } else {
                Image(systemName: "music.note").font(.system(size: 9)).foregroundStyle(.white.opacity(0.7))
            }
        }
        .frame(width: 15, height: 15)
        .clipShape(RoundedRectangle(cornerRadius: 3.5))
        .accessibilityLabel("Now playing: \(info.title)")
    }
}
