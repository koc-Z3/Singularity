// SettingsView.swift
// Singularity-specific: in-notch settings page rendered when the
// view model's currentRoute is .settings.

import SwiftUI
import ApplicationServices

// MARK: - Category Enum

enum SettingsCategory: String, CaseIterable {
    case notchSize
    case notchSpeed
    case fontSize
    case shortcutKeys
    case display
    case browser
    case topBar
    case agents
    case apiKeys

    var name: String {
        switch self {
        case .notchSize: return "Notch Size"
        case .notchSpeed: return "Notch Speed"
        case .fontSize:  return "Font Size"
        case .shortcutKeys: return "Shortcut Keys"
        case .display:   return "Display"
        case .browser:   return "Browser"
        case .topBar:    return "Top Bar"
        case .agents:    return "Agents"
        case .apiKeys:   return "API Keys"
        }
    }

    var icon: String {
        switch self {
        case .notchSize: return "rectangle.expand.diagonal"
        case .notchSpeed: return "speedometer"
        case .fontSize:  return "textformat.size"
        case .shortcutKeys: return "keyboard"
        case .display:   return "display"
        case .browser:   return "globe"
        case .topBar:    return "menubar.rectangle"
        case .agents:    return "person.2.fill"
        case .apiKeys:   return "key.fill"
        }
    }
}

// MARK: - Custom Text Box Style

/// Snaps a numeric settings field to its allowed range when the user
/// presses Return or leaves the field. The value is still written on every
/// keystroke (reads clamp), so typing "700" is never cut short at "7";
/// this only makes the field show the number the app actually uses.
private struct ClampOnCommit<Value: Equatable>: ViewModifier {
    @Binding var value: Value
    let clamp: (Value) -> Value
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            // Deferred: the formatter commits the typed value to the
            // binding around the same moment onSubmit fires.
            .onSubmit { DispatchQueue.main.async(execute: snap) }
            .onChange(of: isFocused) { _, focused in
                if !focused { DispatchQueue.main.async(execute: snap) }
            }
    }

    private func snap() {
        let clamped = clamp(value)
        if clamped != value { value = clamped }
    }
}

private extension View {
    func clampOnCommit(_ value: Binding<Int>, _ key: SettingsKey) -> some View {
        modifier(ClampOnCommit(value: value, clamp: { Settings.clampedInt($0, for: key) }))
    }

    func clampOnCommit(_ value: Binding<Double>, _ key: SettingsKey) -> some View {
        modifier(ClampOnCommit(value: value, clamp: { Settings.clampedDouble($0, for: key) }))
    }
}

struct CustomTextBoxStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.06))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.white.opacity(0.15), lineWidth: 1)
            )
            .font(.system(size: 12, design: .monospaced))
    }
}

// MARK: - Settings Card

struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 16) {
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.03))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

// MARK: - Hotkey Capture

struct HotkeyBadge: View {
    @Binding var shortcut: String
    @State private var isRecording = false

    var body: some View {
        ZStack {
            if isRecording {
                KeyCaptureView(isRecording: $isRecording) { newValue in
                    shortcut = newValue
                    isRecording = false
                } onCancel: {
                    isRecording = false
                }
                .frame(width: 0, height: 0)

                Text("Press ⌃/⌘/⌥ + key · esc cancels")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(6)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                    )
            } else {
                Button {
                    isRecording = true
                } label: {
                    Text(ShortcutKeys.symbols(shortcut))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.06))
                        .cornerRadius(6)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.white.opacity(0.15), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct KeyCaptureView: NSViewRepresentable {
    @Binding var isRecording: Bool
    var onCapture: (String) -> Void
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCapture: onCapture, onCancel: onCancel)
    }

    func makeNSView(context: Context) -> KeyCaptureNSView {
        let v = KeyCaptureNSView()
        v.onEvent = { context.coordinator.handle($0) }
        return v
    }

    func updateNSView(_ nsView: KeyCaptureNSView, context: Context) {
        if isRecording {
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }

    class Coordinator {
        let onCapture: (String) -> Void
        let onCancel: () -> Void
        init(onCapture: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
            self.onCapture = onCapture
            self.onCancel = onCancel
        }

        /// Records by key code through the same table the hotkey parser
        /// uses, so Return, Space, arrows and shifted keys come out as names
        /// it can match. Escape alone cancels; presses that can't be a
        /// global shortcut (no ⌃/⌘/⌥, unknown key) are ignored and
        /// recording continues.
        func handle(_ event: NSEvent) {
            let mods = event.modifierFlags
            let code = Int64(event.keyCode)
            if code == ShortcutKeys.escapeKeyCode,
               mods.intersection([.control, .command, .option, .shift]).isEmpty {
                onCancel()
                return
            }
            guard let shortcut = ShortcutKeys.shortcutString(
                keyCode: code,
                control: mods.contains(.control),
                command: mods.contains(.command),
                option: mods.contains(.option),
                shift: mods.contains(.shift)
            ) else { return }
            onCapture(shortcut)
        }
    }
}

class KeyCaptureNSView: NSView {
    var onEvent: ((NSEvent) -> Void)?
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) { onEvent?(event) }
}

// MARK: - Settings View

struct SettingsView: View {
    @ObservedObject var viewModel: NotchViewModel
    @State private var selectedCategory: SettingsCategory = .notchSpeed

    @State private var hoverToExpandEnabled = Settings.bool(.hoverToExpandEnabled)
    @State private var hoverOpenDelayMs = Settings.int(.hoverOpenDelayMs)
    @State private var hoverCloseDelayMs = Settings.int(.hoverCloseDelayMs)
    @State private var decisionPopupSeconds = Settings.int(.decisionPopupSeconds)
    @State private var decisionPopupLeaveSeconds = Settings.int(.decisionPopupLeaveSeconds)
    @State private var hoverGuardPadding = Settings.int(.hoverGuardPadding)
    @State private var hoverGuardVertical = Settings.int(.hoverGuardVertical)
    @State private var animationOpenResponse = Settings.double(.animationOpenResponse)
    @State private var animationCloseResponse = Settings.double(.animationCloseResponse)
    @State private var animationHoverResponse = Settings.double(.animationHoverResponse)
    @State private var notchClosedWidthOverride = Settings.int(.notchClosedWidthOverride)
    @State private var notchClosedHeightOverride = Settings.int(.notchClosedHeightOverride)
    @State private var notchOpenWidth = Settings.int(.notchOpenWidth)
    @State private var notchOpenHeight = Settings.int(.notchOpenHeight)
    @State private var notchShadowPadding = Settings.int(.notchShadowPadding)
    @State private var notchCornerRadiusClosedTop = Settings.int(.notchCornerRadiusClosedTop)
    @State private var notchCornerRadiusClosedBottom = Settings.int(.notchCornerRadiusClosedBottom)
    @State private var notchCornerRadiusOpenTop = Settings.int(.notchCornerRadiusOpenTop)
    @State private var notchCornerRadiusOpenBottom = Settings.int(.notchCornerRadiusOpenBottom)
    @State private var fullscreenRevealHeight = Settings.int(.fullscreenRevealHeight)
    @State private var terminalFontSize = Settings.int(.terminalFontSize)
    @State private var notchBrightness = Settings.int(.notchBrightness)
    @State private var textBrightness = Settings.int(.textBrightness)
    @State private var shortcutToggleNotch = Settings.string(.shortcutToggleNotch)
    @State private var shortcutLockNotch = Settings.string(.shortcutLockNotch)
    @State private var accessibilityOn = AXIsProcessTrusted()
    @State private var browserTabsEnabled = Settings.bool(.browserTabsEnabled)
    @State private var browserAppearance = Settings.string(.browserAppearance)

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().background(.white.opacity(0.1))
            HStack(spacing: 0) {
                sidebar
                Divider().background(.white.opacity(0.1))
                rightPanel
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white.opacity(0.9))
        .onChange(of: hoverToExpandEnabled) { _, newValue in Settings.setBool(newValue, for: .hoverToExpandEnabled) }
        .onChange(of: hoverOpenDelayMs) { _, newValue in Settings.setInt(newValue, for: .hoverOpenDelayMs) }
        .onChange(of: hoverCloseDelayMs) { _, newValue in Settings.setInt(newValue, for: .hoverCloseDelayMs) }
        .onChange(of: decisionPopupSeconds) { _, newValue in Settings.setInt(newValue, for: .decisionPopupSeconds) }
        .onChange(of: decisionPopupLeaveSeconds) { _, newValue in Settings.setInt(newValue, for: .decisionPopupLeaveSeconds) }
        .onChange(of: hoverGuardPadding) { _, newValue in Settings.setInt(newValue, for: .hoverGuardPadding) }
        .onChange(of: hoverGuardVertical) { _, newValue in Settings.setInt(newValue, for: .hoverGuardVertical) }
        .onChange(of: animationOpenResponse) { _, newValue in Settings.setDouble(newValue, for: .animationOpenResponse) }
        .onChange(of: animationCloseResponse) { _, newValue in Settings.setDouble(newValue, for: .animationCloseResponse) }
        .onChange(of: animationHoverResponse) { _, newValue in Settings.setDouble(newValue, for: .animationHoverResponse) }
        .onChange(of: notchClosedWidthOverride) { _, newValue in Settings.setInt(newValue, for: .notchClosedWidthOverride) }
        .onChange(of: notchClosedHeightOverride) { _, newValue in Settings.setInt(newValue, for: .notchClosedHeightOverride) }
        .onChange(of: notchOpenWidth) { _, newValue in Settings.setInt(newValue, for: .notchOpenWidth) }
        .onChange(of: notchOpenHeight) { _, newValue in Settings.setInt(newValue, for: .notchOpenHeight) }
        .onChange(of: notchShadowPadding) { _, newValue in Settings.setInt(newValue, for: .notchShadowPadding) }
        .onChange(of: notchCornerRadiusClosedTop) { _, newValue in Settings.setInt(newValue, for: .notchCornerRadiusClosedTop) }
        .onChange(of: notchCornerRadiusClosedBottom) { _, newValue in Settings.setInt(newValue, for: .notchCornerRadiusClosedBottom) }
        .onChange(of: notchCornerRadiusOpenTop) { _, newValue in Settings.setInt(newValue, for: .notchCornerRadiusOpenTop) }
        .onChange(of: notchCornerRadiusOpenBottom) { _, newValue in Settings.setInt(newValue, for: .notchCornerRadiusOpenBottom) }
        .onChange(of: fullscreenRevealHeight) { _, newValue in Settings.setInt(newValue, for: .fullscreenRevealHeight) }
        .onChange(of: terminalFontSize) { _, newValue in Settings.setInt(newValue, for: .terminalFontSize) }
        .onChange(of: notchBrightness) { _, newValue in Settings.setInt(newValue, for: .notchBrightness) }
        .onChange(of: textBrightness) { _, newValue in Settings.setInt(newValue, for: .textBrightness) }
        .onChange(of: shortcutToggleNotch) { _, newValue in Settings.setString(newValue, for: .shortcutToggleNotch) }
        .onChange(of: shortcutLockNotch) { _, newValue in Settings.setString(newValue, for: .shortcutLockNotch) }
        .onChange(of: browserTabsEnabled) { _, enabled in
            Settings.setBool(enabled, for: .browserTabsEnabled)
            if !enabled { SessionStore.shared.removeBrowserTabs() }
            if enabled, #available(macOS 15.4, *) { Task { await BrowserExtensionHost.shared.start() } }
        }
        .onChange(of: browserAppearance) { _, value in
            Settings.setString(value, for: .browserAppearance)
            BrowserManager.shared.applyAppearance()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack {
            Button {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) {
                    viewModel.closeSettings()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Back")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                }
                .foregroundStyle(.white.opacity(0.85))
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)

            Text("Settings")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))

            Spacer(minLength: 0)
            Color.clear.frame(width: 48, height: 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(SettingsCategory.allCases, id: \.self) { category in
                    Button {
                        selectedCategory = category
                    } label: {
                        Label(category.name, systemImage: category.icon)
                            .font(.system(size: 12))
                            .foregroundStyle(selectedCategory == category
                                ? .white
                                : .white.opacity(0.55))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                selectedCategory == category
                                    ? Color.white.opacity(0.1)
                                    : .clear
                            )
                            .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 8)
        }
        .frame(width: 140)
    }

    // MARK: - Right Panel

    private var rightPanel: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                Text(selectedCategory.name)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 4)

                Group {
                    switch selectedCategory {
                    case .notchSize: notchSizeSection
                    case .notchSpeed: notchSpeedSection
                    case .fontSize:  fontSizeSection
                    case .shortcutKeys: shortcutKeysSection
                    case .display:   displaySection
                    case .browser:   browserSection
                    case .topBar:    topBarSection
                    case .agents:    agentsSection
                    case .apiKeys:   apiKeysSection
                    }
                }
                // The guard colour preview only makes sense next to the
                // guard fields, which live on Notch Speed.
                .onChange(of: selectedCategory, initial: true) { _, category in
                    viewModel.setGuardSettingsVisible(category == .notchSpeed)
                }
                .onChange(of: viewModel.requestedSettingsCategory, initial: true) { _, category in
                    guard let category else { return }
                    selectedCategory = category
                    viewModel.requestedSettingsCategory = nil
                }
                .onDisappear { viewModel.setGuardSettingsVisible(false) }

                Color.clear.frame(height: 8)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .textSelection(.enabled)
        }
    }

    // MARK: - Section Content

    // MARK: - Row helpers

    /// One labelled setting: title row (label + grey "(Default: …)" hint)
    /// with a lighter-grey description underneath, then the control.
    private func settingRow(
        _ title: String,
        defaultHint: String,
        description: String,
        @ViewBuilder control: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.85))
                Text("(Default: \(defaultHint))")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.35))
                Spacer(minLength: 0)
                control()
                    .fixedSize()
            }
            Text(description)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.4))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var notchSpeedSection: some View {
        SettingsCard {
            settingRow("Hover to expand", defaultHint: "On",
                       description: "Automatically open the notch when your cursor rests on it.") {
                Toggle("", isOn: $hoverToExpandEnabled)
                    .labelsHidden()
                    .tint(.white.opacity(0.8))
            }
            settingRow("Open delay (ms)", defaultHint: "\(Settings.Defaults.hoverOpenDelayMs)",
                       description: "How long the cursor must rest on the closed notch before it opens.") {
                TextField("", value: $hoverOpenDelayMs, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($hoverOpenDelayMs, .hoverOpenDelayMs)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            settingRow("Close delay (ms)", defaultHint: "\(Settings.Defaults.hoverCloseDelayMs)",
                       description: "How long the cursor must stay away before the notch collapses again.") {
                TextField("", value: $hoverCloseDelayMs, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($hoverCloseDelayMs, .hoverCloseDelayMs)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            // Hover Guard Area: one group holding both the horizontal
            // and the vertical guard. The toggle shows both colored
            // zones (red = sides, green = bottom) while tuning; off =
            // transparent (normal use).
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text("Hover Guard Area")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                    Spacer(minLength: 0)
                    Toggle("", isOn: Binding(
                        get: { viewModel.guardPreviewOn },
                        set: { viewModel.setGuardPreview($0) }
                    ))
                    .labelsHidden()
                    .tint(.white.opacity(0.8))
                }
                // Indented to align with the field labels below.
                VStack(alignment: .leading, spacing: 12) {
                    Text("show colours while tuning")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                    settingRow("Horizontal (pt)", defaultHint: "\(Settings.Defaults.hoverGuardPadding)",
                               description: "Extra space on each side of the open notch where the pointer can drift without closing it. Previewed in red while the toggle is on.") {
                        TextField("", value: $hoverGuardPadding, format: .number.grouping(.never))
                            .modifier(CustomTextBoxStyle())
                            .clampOnCommit($hoverGuardPadding, .hoverGuardPadding)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                    settingRow("Vertical (pt)", defaultHint: "\(Settings.Defaults.hoverGuardVertical)",
                               description: "Extra space below the open notch (stacked on the shadow strip). Previewed in green while the toggle is on.") {
                        TextField("", value: $hoverGuardVertical, format: .number.grouping(.never))
                            .modifier(CustomTextBoxStyle())
                            .clampOnCommit($hoverGuardVertical, .hoverGuardVertical)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                }
                .padding(.horizontal, 12)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.02))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.white.opacity(0.06), lineWidth: 1)
            )
            settingRow("Open response (s)", defaultHint: String(format: "%.2f", Settings.Defaults.animationOpenResponse),
                       description: "Spring speed of the opening animation. Lower is snappier.") {
                TextField("", value: $animationOpenResponse, format: .number.precision(.fractionLength(2)).grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($animationOpenResponse, .animationOpenResponse)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            settingRow("Close response (s)", defaultHint: String(format: "%.2f", Settings.Defaults.animationCloseResponse),
                       description: "Spring speed of the collapsing animation. Lower is snappier.") {
                TextField("", value: $animationCloseResponse, format: .number.precision(.fractionLength(2)).grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($animationCloseResponse, .animationCloseResponse)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            settingRow("Hover response (s)", defaultHint: String(format: "%.2f", Settings.Defaults.animationHoverResponse),
                       description: "Spring speed of hover effects like the glow on the closed notch.") {
                TextField("", value: $animationHoverResponse, format: .number.precision(.fractionLength(2)).grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($animationHoverResponse, .animationHoverResponse)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            resetRow {
                hoverToExpandEnabled = Settings.Defaults.hoverToExpandEnabled
                hoverOpenDelayMs = Settings.Defaults.hoverOpenDelayMs
                hoverCloseDelayMs = Settings.Defaults.hoverCloseDelayMs
                hoverGuardPadding = Settings.Defaults.hoverGuardPadding
                hoverGuardVertical = Settings.Defaults.hoverGuardVertical
                animationOpenResponse = Settings.Defaults.animationOpenResponse
                animationCloseResponse = Settings.Defaults.animationCloseResponse
                animationHoverResponse = Settings.Defaults.animationHoverResponse
            }
        }
    }

    private var notchSizeSection: some View {
        SettingsCard {
            settingRow("Closed width", defaultHint: "0 (auto)",
                       description: "Width of the collapsed notch strip. 0 follows the built-in camera notch.") {
                TextField("", value: $notchClosedWidthOverride, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($notchClosedWidthOverride, .notchClosedWidthOverride)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            settingRow("Closed height", defaultHint: "0 (auto)",
                       description: "Height of the collapsed notch strip. 0 follows the built-in camera notch.") {
                TextField("", value: $notchClosedHeightOverride, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($notchClosedHeightOverride, .notchClosedHeightOverride)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            settingRow("Open width", defaultHint: "\(Settings.Defaults.notchOpenWidth)",
                       description: "Width of the notch when expanded.") {
                TextField("", value: $notchOpenWidth, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($notchOpenWidth, .notchOpenWidth)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            settingRow("Open height", defaultHint: "\(Settings.Defaults.notchOpenHeight)",
                       description: "Height of the notch when expanded.") {
                TextField("", value: $notchOpenHeight, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($notchOpenHeight, .notchOpenHeight)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            settingRow("Shadow padding", defaultHint: "\(Settings.Defaults.notchShadowPadding)",
                       description: "Extra window space below the notch for its drop shadow. Not visible on screen.") {
                TextField("", value: $notchShadowPadding, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($notchShadowPadding, .notchShadowPadding)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            settingRow("Corner radius, closed top", defaultHint: "\(Settings.Defaults.notchCornerRadiusClosedTop)",
                       description: "Rounding of the closed bar's upper corners.") {
                TextField("", value: $notchCornerRadiusClosedTop, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($notchCornerRadiusClosedTop, .notchCornerRadiusClosedTop)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            settingRow("Corner radius, closed bottom", defaultHint: "\(Settings.Defaults.notchCornerRadiusClosedBottom)",
                       description: "Rounding of the closed bar's lower corners.") {
                TextField("", value: $notchCornerRadiusClosedBottom, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($notchCornerRadiusClosedBottom, .notchCornerRadiusClosedBottom)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            settingRow("Corner radius, open top", defaultHint: "\(Settings.Defaults.notchCornerRadiusOpenTop)",
                       description: "Rounding of the expanded panel's upper corners.") {
                TextField("", value: $notchCornerRadiusOpenTop, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($notchCornerRadiusOpenTop, .notchCornerRadiusOpenTop)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            settingRow("Corner radius, open bottom", defaultHint: "\(Settings.Defaults.notchCornerRadiusOpenBottom)",
                       description: "Rounding of the expanded panel's lower corners.") {
                TextField("", value: $notchCornerRadiusOpenBottom, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($notchCornerRadiusOpenBottom, .notchCornerRadiusOpenBottom)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            resetRow {
                notchClosedWidthOverride = Settings.Defaults.notchClosedWidthOverride
                notchClosedHeightOverride = Settings.Defaults.notchClosedHeightOverride
                notchOpenWidth = Settings.Defaults.notchOpenWidth
                notchOpenHeight = Settings.Defaults.notchOpenHeight
                notchShadowPadding = Settings.Defaults.notchShadowPadding
                notchCornerRadiusClosedTop = Settings.Defaults.notchCornerRadiusClosedTop
                notchCornerRadiusClosedBottom = Settings.Defaults.notchCornerRadiusClosedBottom
                notchCornerRadiusOpenTop = Settings.Defaults.notchCornerRadiusOpenTop
                notchCornerRadiusOpenBottom = Settings.Defaults.notchCornerRadiusOpenBottom
            }
        }
    }

    @AppStorage(SettingsKey.notchScreen.rawValue) private var notchScreen = Settings.Defaults.notchScreen

    /// Connected displays for the "Show notch on" picker (§22).
    private var connectedDisplays: [(uuid: String, name: String)] {
        NSScreen.screens.compactMap { screen in screen.displayUUID.map { ($0, screen.localizedName) } }
    }

    private var displaySection: some View {
        SettingsCard {
            settingRow("Show notch on", defaultHint: "Built-in display",
                       description: "Where the notch lives. Follow the pointer moves it to the screen your pointer rests on (never while it's open). A picked display that's unplugged falls back to the built-in one until it's back. Screens without a camera notch get a pill shaped like the real notch, as tall as their menu bar.") {
                Picker("", selection: $notchScreen) {
                    Text("Built-in display").tag("builtin")
                    Text("Main display").tag("main")
                    Text("Follow the pointer").tag("followPointer")
                    Divider()
                    ForEach(connectedDisplays, id: \.uuid) { display in
                        Text(display.name).tag("display:\(display.uuid)")
                    }
                    if notchScreen.hasPrefix("display:"),
                       !connectedDisplays.contains(where: { "display:\($0.uuid)" == notchScreen }) {
                        Text("Saved display (not connected)").tag(notchScreen)
                    }
                }
                .labelsHidden()
                .frame(width: 200)
                .accessibilityLabel("Show notch on")
                .onChange(of: notchScreen) { _, _ in
                    NotificationCenter.default.post(name: .notchScreenSettingChanged, object: nil)
                }
            }
            settingRow("Full-screen reveal height", defaultHint: "\(Settings.Defaults.fullscreenRevealHeight)",
                       description: "How much of the notch stays visible over a full-screen app (px). 4–64.") {
                TextField("", value: $fullscreenRevealHeight, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($fullscreenRevealHeight, .fullscreenRevealHeight)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            resetRow {
                fullscreenRevealHeight = Settings.Defaults.fullscreenRevealHeight
            }
        }
    }

    private var browserSection: some View {
        SettingsCard {
            settingRow("Browser tabs", defaultHint: "Off",
                       description: "Adds a globe button next to the terminal button that opens a web page in a notch tab. Uses Safari's WebKit engine, already part of macOS — nothing to download. Turning this off closes any browser tabs.") {
                Toggle("", isOn: $browserTabsEnabled)
                    .labelsHidden()
                    .frame(width: 80)
            }
            settingRow("Appearance", defaultHint: "System",
                       description: "Light or dark pages. Sites that offer a dark theme switch to it; sites without one stay light. System follows your Mac's setting.") {
                Picker("", selection: $browserAppearance) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 180)
                .accessibilityLabel("Browser appearance")
            }
            if browserTabsEnabled {
                settingRow("Bookmarks bar", defaultHint: "On",
                           description: "A row of bookmarks under the address bar. The star in the address bar adds the current page; right-click a bookmark to rename or delete it; drag to reorder.") {
                    Toggle("", isOn: $showBookmarksBar).labelsHidden().frame(width: 80)
                }
                settingRow("Import bookmarks", defaultHint: "",
                           description: "Copy the bookmarks bar from Chrome, Brave or another Chromium browser on this Mac.") {
                    Button("Import…") { BookmarkImporter.show() }
                        .frame(width: 80)
                }
            }
            if #available(macOS 15.4, *), browserTabsEnabled {
                ExtensionSettingsList()
            }
        }
    }

    @AppStorage(SettingsKey.browserBookmarksBar.rawValue) private var showBookmarksBar = Settings.Defaults.browserBookmarksBar
    @AppStorage(SettingsKey.topBarShelf.rawValue) private var topBarShelf = Settings.Defaults.topBarShelf
    @AppStorage(SettingsKey.closedNotchMusic.rawValue) private var closedNotchMusic = Settings.Defaults.closedNotchMusic
    @AppStorage(SettingsKey.finishAlerts.rawValue) private var finishAlerts = Settings.Defaults.finishAlerts
    @AppStorage(SettingsKey.finishSound.rawValue) private var finishSound = Settings.Defaults.finishSound
    @ObservedObject private var calendarMonitor = CalendarMonitor.shared

    private var topBarSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            topBarItemsCard
            if topBarStore.layout.isOn(.weather) { weatherCard }
            if topBarStore.layout.isOn(.usage) { usageCard }
            SettingsCard {
                settingRow("Music in closed notch", defaultHint: "On",
                           description: "While something plays and no agent is busy, the closed notch shows its artwork and moving bars (an animation, not the real sound).") {
                    Toggle("", isOn: $closedNotchMusic).labelsHidden().frame(width: 80)
                }
                settingRow("File shelf", defaultHint: "On",
                           description: "Drop files on the notch's top row to keep them. Drag them out to any app, or onto a terminal tab to type their path. Right-click a file for Open, Show in Finder or Remove.") {
                    Toggle("", isOn: $topBarShelf).labelsHidden().frame(width: 80)
                }
            }
        }
    }

    // MARK: Top-bar items (§27)

    @ObservedObject private var topBarStore = TopBarStore.shared
    @ObservedObject private var weatherMonitor = WeatherMonitor.shared
    @ObservedObject private var usageStore = UsagePluginStore.shared
    @AppStorage(SettingsKey.usageCostLines.rawValue) private var usageCostLines = Settings.Defaults.usageCostLines
    /// Side chosen for an item that is off (where switching it on puts it).
    @State private var pickedSide: [TopBarItem: TopBarSide] = [:]
    @State private var refusedMove: TopBarItem?
    @AppStorage(SettingsKey.weatherUseLocation.rawValue) private var weatherUseLocation = Settings.Defaults.weatherUseLocation
    @AppStorage(SettingsKey.weatherCity.rawValue) private var weatherCity = ""
    @AppStorage(SettingsKey.weatherUnit.rawValue) private var weatherUnit = ""
    @State private var cityDraft = Settings.string(.weatherCity)

    private var closedWidth: CGFloat { viewModel.closedNotchSize.width }

    /// Shown items in bar order (left, then right), then the ones that are off.
    private var topBarRows: [TopBarItem] {
        let layout = topBarStore.layout
        return layout.left + layout.right + TopBarItem.allCases.filter { !layout.isOn($0) }
    }

    private func itemDescription(_ item: TopBarItem) -> String {
        switch item {
        case .media: return "What's playing in any app, with play/pause; previous/next on hover. Click for the player list."
        case .weather: return "Temperature and conditions where you are (or a city you type). Click to open Weather."
        case .calendar:
            return calendarMonitor.hasAccess || !topBarStore.layout.isOn(.calendar)
                ? "Your next event today from the Calendar app. Turning this on asks for Calendar access."
                : "Calendar access is off. Allow Singularity in System Settings → Privacy & Security → Calendars."
        case .usage: return "What's left of your AI plans (Claude, Codex, Cursor, MiniMax and more), using OpenUsage 0.6.28's provider plugins."
        case .battery: return "Battery level drawn with the percentage inside; green while charging, red at 20% or less."
        }
    }

    private func defaultSide(_ item: TopBarItem) -> TopBarSide { item == .media ? .left : .right }

    private var topBarItemsCard: some View {
        let layout = topBarStore.layout
        let leftRoom = TopBarStore.room(.left, closedWidth: closedWidth)
        let rightRoom = TopBarStore.room(.right, closedWidth: closedWidth)
        return SettingsCard {
            Text("Hold ⌘ in the open notch and drag an item to move it. An item can only go where there's room.")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                roomMeter("Left", used: layout.used(.left), room: leftRoom)
                roomMeter("Right", used: layout.used(.right), room: rightRoom)
            }
            ForEach(topBarRows, id: \.self) { item in
                topBarItemRow(item)
            }
        }
        .onChange(of: topBarStore.layout) { old, new in
            if new.isOn(.calendar), !old.isOn(.calendar), !calendarMonitor.hasAccess { calendarMonitor.requestAccess() }
        }
    }

    private func roomMeter(_ title: String, used: CGFloat, room: CGFloat) -> some View {
        let fraction = room > 0 ? min(used / room, 1) : 1
        return VStack(alignment: .leading, spacing: 3) {
            Text("\(title): \(Int(used)) of \(Int(room)) pt")
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(.white.opacity(0.55))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.1))
                    Capsule().fill(fraction > 0.92 ? Color.orange : Color.white.opacity(0.5))
                        .frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: 4)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) side: \(Int(used)) of \(Int(room)) points used")
    }

    private func topBarItemRow(_ item: TopBarItem) -> some View {
        let layout = topBarStore.layout
        let on = layout.isOn(item)
        let side = layout.side(of: item) ?? pickedSide[item] ?? defaultSide(item)
        let canTurnOn = on || topBarStore.canEnable(item, on: side, closedWidth: closedWidth)
        let other: TopBarSide = side == .left ? .right : .left
        let noRoom = !canTurnOn || refusedMove == item
        let blockedSide = refusedMove == item ? other : side
        let description = noRoom
            ? "No room on the \(blockedSide.rawValue) — turn something off, move it to the other side, or widen the open notch (Display)."
            : itemDescription(item)
        return settingRow(item.title, defaultHint: TopBarLayout.standard.isOn(item) ? "On" : "Off",
                          description: description) {
            HStack(spacing: 8) {
                Picker("", selection: Binding(
                    get: { side },
                    set: { newSide in
                        refusedMove = nil
                        if on {
                            let index = topBarStore.layout.items(newSide).count
                            if !topBarStore.move(item, to: newSide, index: index, closedWidth: closedWidth) {
                                refusedMove = item
                            }
                        } else {
                            pickedSide[item] = newSide
                        }
                    })) {
                    Text("Left").tag(TopBarSide.left)
                    Text("Right").tag(TopBarSide.right)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 100)
                Toggle("", isOn: Binding(
                    get: { on },
                    set: { turnOn in
                        refusedMove = nil
                        if turnOn { topBarStore.enable(item, on: side, closedWidth: closedWidth) }
                        else { topBarStore.disable(item) }
                    }))
                    .labelsHidden()
                    .disabled(!canTurnOn)
                    .frame(width: 50)
            }
        }
        .foregroundStyle(noRoom ? Color.orange : Color.primary)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.title)\(noRoom ? ", no room" : "")")
    }

    // MARK: Weather (§27)

    private var weatherCard: some View {
        SettingsCard {
            settingRow("Use my location", defaultHint: "On",
                       description: weatherLocationText) {
                Toggle("", isOn: $weatherUseLocation).labelsHidden().frame(width: 80)
            }
            settingRow("City", defaultHint: "None",
                       description: weatherUseLocation ? "Used when your location isn't available." : "The weather shown is for this city.") {
                TextField("e.g. Taipei", text: $cityDraft)
                    .modifier(CustomTextBoxStyle())
                    .frame(width: 160)
                    .onSubmit { weatherCity = cityDraft.trimmingCharacters(in: .whitespacesAndNewlines) }
            }
            settingRow("Unit", defaultHint: "From your region", description: "Temperature unit in the top bar.") {
                Picker("", selection: $weatherUnit) {
                    Text("Auto").tag("")
                    Text("°C").tag(TemperatureUnit.celsius.rawValue)
                    Text("°F").tag(TemperatureUnit.fahrenheit.rawValue)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 140)
            }
            HStack(spacing: 6) {
                if let now = weatherMonitor.now {
                    Text("Now: \(weatherMonitor.place?.name ?? "—") \(WeatherData.temperatureLabel(now.temperature)), \(WeatherData.description(code: now.code))")
                } else {
                    Text(weatherMonitor.problem ?? "Loading…")
                }
                Spacer(minLength: 0)
                Link("Weather data by Open-Meteo.com", destination: URL(string: "https://open-meteo.com/")!)
            }
            .font(.system(size: 10))
            .foregroundStyle(.white.opacity(0.5))
        }
        .onChange(of: weatherUseLocation) { _, _ in WeatherMonitor.shared.refresh() }
        .onChange(of: weatherCity) { _, _ in WeatherMonitor.shared.refresh() }
        .onChange(of: weatherUnit) { _, _ in WeatherMonitor.shared.refresh() }
    }

    private var weatherLocationText: String {
        switch weatherMonitor.locationStatus {
        case .denied, .restricted:
            return "Location is off for Singularity (System Settings → Privacy & Security → Location Services), so the city below is used."
        default:
            return "Asks for Location Services once. If you say no, the city below is used."
        }
    }

    // MARK: AI usage (§30)

    private var usageCard: some View {
        SettingsCard {
            Text(usageStore.importedFromOpenUsage
                 ? "Which providers show, and their order, were taken from your OpenUsage settings. Change them here."
                 : "Turn on the providers you use; the arrows set their order.")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
            ForEach(usageStore.orderedPlugins, id: \.manifest.id) { plugin in
                usagePluginRow(plugin)
            }
            Divider().background(.white.opacity(0.06))
            settingRow("Cost lines", defaultHint: "On",
                       description: "Claude's and Codex's Today / Yesterday / Last 30 Days and the usage trend, priced from their local logs by the open-source ccusage tool (run with bunx or npx; the first run downloads ccusage 20.0.2 from npm), as OpenUsage does.") {
                Toggle("", isOn: $usageCostLines).labelsHidden().frame(width: 80)
            }
            .onChange(of: usageCostLines) { _, _ in UsagePluginStore.shared.refresh() }
            Text("Uses OpenUsage 0.6.28's provider plugins (MIT; not affiliated with OpenUsage). Each finds the login its tool already keeps; like OpenUsage, it may refresh an expired login and save the new token where it found it. Checked every 5 minutes.")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.4))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func usagePluginRow(_ plugin: LoadedPlugin) -> some View {
        let id = plugin.manifest.id
        let on = usageStore.isEnabled(id)
        return HStack(spacing: 8) {
            UsagePluginIcon(id: id, size: 16, color: on ? usageStore.brandColor(id) : .white.opacity(0.3))
            VStack(alignment: .leading, spacing: 1) {
                Text(plugin.manifest.name).font(.system(size: 12)).foregroundStyle(.white.opacity(on ? 0.85 : 0.45))
                if on {
                    Text(usageStatus(plugin))
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button { usageStore.move(id, by: -1) } label: { Image(systemName: "chevron.up") }
                .buttonStyle(.plain).foregroundStyle(.white.opacity(0.5))
                .accessibilityLabel("Move \(plugin.manifest.name) up")
            Button { usageStore.move(id, by: 1) } label: { Image(systemName: "chevron.down") }
                .buttonStyle(.plain).foregroundStyle(.white.opacity(0.5))
                .accessibilityLabel("Move \(plugin.manifest.name) down")
            Toggle("", isOn: Binding(get: { on }, set: { usageStore.setEnabled(id, $0) }))
                .labelsHidden()
                .accessibilityLabel("Show \(plugin.manifest.name)")
        }
        .font(.system(size: 10, weight: .semibold))
    }

    private func usageStatus(_ plugin: LoadedPlugin) -> String {
        let id = plugin.manifest.id
        guard let output = usageStore.outputs[id] else {
            return usageStore.running.contains(id) ? "Checking…" : "Not checked yet"
        }
        if let main = UsageFormat.primaryProgress(output, manifest: plugin.manifest) {
            return "\(main.label): " + UsageFormat.amountText(used: main.used, limit: main.limit, format: main.format)
        }
        for line in output.lines {
            if case let .badge(label, text, _, _) = line { return "\(label): \(text)" }
        }
        return "\(output.lines.count) lines"
    }

    /// nil while loading or when Hermes isn't installed.
    @State private var hermesApprovals: Bool?
    @State private var hermesChecked = false
    @State private var hermesApprovalsFailed = false

    @State private var hooksOn = AgentHooks.consent == .granted

    private var agentsSection: some View {
        SettingsCard {
            settingRow("Agent hooks", defaultHint: "Ask",
                       description: hooksOn
                           ? "On. Singularity's hook is in the settings of each installed agent (Claude Code, Codex, OpenCode, OpenClaw, Hermes), so their requests and questions show in the notch."
                           : "Off. Agents ask in their own apps. Add the hooks to see their requests and questions in the notch.") {
                Button(hooksOn ? "Remove Hooks" : "Add Hooks") {
                    if hooksOn {
                        AgentHooks.consent = .declined
                        AgentHooksSetup.removeAll()
                    } else {
                        AgentHooks.consent = .granted
                        AgentHooksSetup.installAll()
                    }
                    hooksOn = AgentHooks.consent == .granted
                }
                .frame(width: 120)
            }
            .onReceive(NotificationCenter.default.publisher(for: .agentHooksChanged)) { _ in
                hooksOn = AgentHooks.consent == .granted
            }
            settingRow("Finish alerts", defaultHint: "On",
                       description: "When an agent finishes, the closed notch shows e.g. \"Claude done · 4m 12s\" for a few seconds. Click it to open the notch.") {
                Toggle("", isOn: $finishAlerts).labelsHidden().frame(width: 80)
            }
            settingRow("Finish sound", defaultHint: "Off",
                       description: "Play a sound with the finish alert.") {
                Picker("", selection: $finishSound) {
                    Text("Off").tag("off")
                    Text("Tink").tag("tink")
                    Text("Glass").tag("glass")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 180)
                .accessibilityLabel("Finish sound")
                .onChange(of: finishSound) { _, sound in
                    if sound == "tink" { NSSound(named: "Tink")?.play() }
                    if sound == "glass" { NSSound(named: "Glass")?.play() }
                }
            }
            // §40: how long a decision pop-up stays.
            settingRow("Decision pop-up (s)", defaultHint: "\(Settings.Defaults.decisionPopupSeconds)",
                       description: "How long a decision pop-up stays open when you do not move the pointer onto it (1–30 s). The request stays unanswered when it closes.") {
                TextField("", value: $decisionPopupSeconds, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($decisionPopupSeconds, .decisionPopupSeconds)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
                    .accessibilityLabel("Decision pop-up seconds")
            }
            settingRow("Pop-up after the pointer leaves (s)", defaultHint: "\(Settings.Defaults.decisionPopupLeaveSeconds)",
                       description: "How long the pop-up stays after the pointer moves off it (1–30 s). Moving back onto it keeps it open.") {
                TextField("", value: $decisionPopupLeaveSeconds, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($decisionPopupLeaveSeconds, .decisionPopupLeaveSeconds)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
                    .accessibilityLabel("Pop-up seconds after the pointer leaves")
            }
            settingRow("Hermes approvals in the notch", defaultHint: "Off",
                       description: !hermesChecked ? "Checking Hermes…"
                           : hermesApprovals == nil ? "Hermes isn't installed, or its settings couldn't be read."
                           : hermesApprovalsFailed ? "Couldn't change Hermes's setting. Try `hermes config set security.approval.transport singularity` in a terminal."
                           : "Approve or deny Hermes's commands from the notch. Changes Hermes's own approval setting (security.approval.transport). When Singularity isn't running, Hermes asks in its own window as before. Hermes's questions still need its window.") {
                Toggle("", isOn: Binding(
                    get: { hermesApprovals ?? false },
                    set: { on in
                        hermesApprovals = on
                        DispatchQueue.global(qos: .userInitiated).async {
                            let hermes = HermesPresence.findExecutable()
                            let ok = hermes.map { HermesApprovalTransport.set(on, hermes: $0) } ?? false
                            let now = HermesApprovalTransport.isOn(hermes: hermes)
                            DispatchQueue.main.async {
                                hermesApprovalsFailed = !ok
                                hermesApprovals = now
                            }
                        }
                    }))
                    .labelsHidden()
                    .frame(width: 80)
                    .disabled(hermesApprovals == nil)
                    .accessibilityLabel("Hermes approvals in the notch")
            }
        }
        .onAppear {
            // findExecutable runs `which`: keep it off the main thread.
            DispatchQueue.global(qos: .userInitiated).async {
                let hermes = HermesPresence.findExecutable()
                let now = HermesApprovalTransport.isOn(hermes: hermes)
                DispatchQueue.main.async {
                    hermesApprovals = now
                    hermesChecked = true
                }
            }
        }
    }

    private var fontSizeSection: some View {
        SettingsCard {
            settingRow("Terminal font size", defaultHint: "\(Settings.Defaults.terminalFontSize)",
                       description: "Text size used inside terminal sessions (pt).") {
                TextField("", value: $terminalFontSize, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($terminalFontSize, .terminalFontSize)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            settingRow("Notch brightness", defaultHint: "\(Settings.Defaults.notchBrightness)",
                       description: "Dim the whole notch panel. 100 = full, 10 = heavily dimmed.") {
                TextField("", value: $notchBrightness, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($notchBrightness, .notchBrightness)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            settingRow("Text brightness", defaultHint: "\(Settings.Defaults.textBrightness)",
                       description: "Brightness of text in the terminal (10 = dim, 100 = full).") {
                TextField("", value: $textBrightness, format: .number.grouping(.never))
                    .modifier(CustomTextBoxStyle())
                    .clampOnCommit($textBrightness, .textBrightness)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
            resetRow {
                terminalFontSize = Settings.Defaults.terminalFontSize
                notchBrightness = Settings.Defaults.notchBrightness
                textBrightness = Settings.Defaults.textBrightness
            }
        }
    }

    // MARK: - API Keys Section (round-2 task 7)

    private var apiKeysSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsCard {
                APIKeyRow(
                    label: "Anthropic API Key",
                    account: KeychainStore.anthropicAPIKeyAccount,
                    detail: "Held for upcoming features; not used yet."
                )
                Divider().background(.white.opacity(0.06))
                APIKeyRow(
                    label: "OpenAI API Key",
                    account: KeychainStore.openAIAPIKeyAccount,
                    detail: "Held for upcoming features; not used yet."
                )
            }

            Label {
                Text("Keys are stored only in your macOS Keychain (service \(KeychainStore.service)), never in files or preferences. Existing values are not displayed back — paste a new value to replace one.")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))
            } icon: {
                Image(systemName: "lock.shield")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: - Shortcut Keys Section

    private var shortcutKeysSection: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 5) {
                hotkeyRow(label: "Toggle notch", shortcut: $shortcutToggleNotch, default: Settings.Defaults.shortcutToggleNotch)
                Text("Open or close the notch from anywhere, even in full-screen apps.")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.4))
            }
            VStack(alignment: .leading, spacing: 5) {
                hotkeyRow(label: "Lock notch", shortcut: $shortcutLockNotch, default: Settings.Defaults.shortcutLockNotch)
                Text("Keep the open notch from shrinking. Works only while the notch is open, so other apps keep this key. Press it again, or click the lock, to unlock.")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.4))
            }
            settingRow("Accessibility", defaultHint: "Needed",
                       description: AccessibilityPolicy.statusText(trusted: accessibilityOn)) {
                if accessibilityOn {
                    Text("On")
                        .font(.system(size: 12))
                        .foregroundStyle(.green)
                } else {
                    Button("Open System Settings") { AccessibilityPermission.shared.openSystemSettings() }
                        .frame(width: 170)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .accessibilityPermissionChanged)) { _ in
                accessibilityOn = AccessibilityPermission.shared.isTrusted
            }
            .onAppear { accessibilityOn = AXIsProcessTrusted() }
            resetRow {
                shortcutToggleNotch = Settings.Defaults.shortcutToggleNotch
                shortcutLockNotch = Settings.Defaults.shortcutLockNotch
            }
        }
    }

    private func hotkeyRow(label: String, shortcut: Binding<String>, default: String) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
            Text("(Default: \(`default`))")
                .font(.caption).foregroundStyle(.white.opacity(0.3))
            Spacer(minLength: 0)
            HotkeyBadge(shortcut: shortcut)
        }
    }

    // MARK: - Per-Category Reset

    private func resetRow(_ reset: @escaping () -> Void) -> some View {
        HStack {
            Spacer()
            Button("Reset") {
                reset()
                NSApp.keyWindow?.makeFirstResponder(nil)
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(.red.opacity(0.85))
        }
    }
}

// MARK: - API key row (round-2 task 7)

/// One Keychain-backed key slot. Stored values are never read back into
/// the UI — the row only shows whether a value exists; pasting a new
/// value and saving replaces it, Remove deletes it.
private struct APIKeyRow: View {
    let label: String
    let account: String
    let detail: String

    @State private var input = ""
    @State private var stored: Bool
    @State private var saveFailed = false

    var onChange: () -> Void = {}

    init(label: String, account: String, detail: String, onChange: @escaping () -> Void = {}) {
        self.label = label
        self.account = account
        self.detail = detail
        self.onChange = onChange
        _stored = State(initialValue: KeychainStore.exists(account))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.85))
                if stored {
                    Label("Stored", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.green.opacity(0.85))
                } else {
                    Text("Not set")
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.35))
                }
                if saveFailed {
                    Text("Keychain error — try again")
                        .font(.system(size: 9))
                        .foregroundStyle(.red.opacity(0.9))
                }
                Spacer(minLength: 0)
                if stored {
                    Button("Remove") {
                        if KeychainStore.delete(account) {
                            stored = false
                            saveFailed = false
                            onChange()
                        } else {
                            saveFailed = true
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.red.opacity(0.85))
                }
            }

            HStack(spacing: 8) {
                SecureField(stored ? "Paste a new value to replace" : "Paste key…", text: $input)
                    .modifier(CustomTextBoxStyle())
                    .onSubmit(save)
                Button("Save", action: save)
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? .white.opacity(0.3) : .white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(
                    input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.05 : 0.14)))
                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Text(detail)
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.4))
        }
    }

    /// Save button and Return in the field both land here.
    private func save() {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        if KeychainStore.write(account, value: value) {
            stored = true
            saveFailed = false
            input = ""
            onChange()
        } else {
            saveFailed = true
        }
    }
}
