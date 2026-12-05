import Combine
import SwiftUI

struct NotchView: View {
    @ObservedObject var viewModel: NotchViewModel
    @Bindable var sessionStore: SessionStore = .shared
    var agentStore: AgentSessionStore = .shared
    @State private var hoverTask: Task<Void, Never>?
    @State private var isHovering: Bool = false
    /// Observed so a new Horizontal guard value redraws the notch at once;
    /// the value used is read through Settings so it stays clamped.
    @AppStorage(SettingsKey.browserTabsEnabled.rawValue)
    private var browserTabsEnabled: Bool = Settings.Defaults.browserTabsEnabled
    @AppStorage(SettingsKey.topBarMedia.rawValue)
    private var topBarMedia: Bool = Settings.Defaults.topBarMedia
    /// §11 finish chips and §13 music in the closed notch.
    @ObservedObject private var finishCenter = FinishAlertCenter.shared
    @ObservedObject private var nowPlaying = NowPlayingMonitor.shared
    @AppStorage(SettingsKey.closedNotchMusic.rawValue)
    private var closedNotchMusic: Bool = Settings.Defaults.closedNotchMusic
    @AppStorage(SettingsKey.topBarShelf.rawValue)
    private var topBarShelf: Bool = Settings.Defaults.topBarShelf
    /// A file drag is over the top row (§12).
    @State private var shelfDropTargeted = false
    /// Open top-bar dropdown (PLAN.md §16), drawn over the panel's content.
    @State private var topBarDropdown: TopBarDropdown?
    /// §27: the saved layout and ⌘-drag state.
    @ObservedObject private var topBar = TopBarStore.shared
    @State private var commandHeld = false
    @State private var dragItem: TopBarItem?
    @State private var dragOffset: CGFloat = 0
    @State private var dropTarget: (side: TopBarSide, index: Int)?
    @State private var noRoomSide: TopBarSide?
    @State private var itemFrames: [TopBarItem: CGRect] = [:]
    @State private var titleMaxX: CGFloat = 0
    @State private var gearMinX: CGFloat = 0
    @State private var gapMidX: CGFloat = 0
    @AppStorage(SettingsKey.hoverGuardPadding.rawValue)
    private var hoverGuardSetting: Int = Settings.Defaults.hoverGuardPadding
    private var hoverGuard: CGFloat { CGFloat(Settings.int(.hoverGuardPadding)) }
    @State private var pulseActive: Bool = false
    @State private var pulseProgress: CGFloat = 0
    @State private var hoverCountdownActive: Bool = false
    @State private var hoverPulse: CGFloat = 0
    @State private var hoverPulseTimer: Timer?
    @AppStorage(SettingsKey.notchBrightness.rawValue)
    private var notchBrightnessSetting: Int = Settings.Defaults.notchBrightness
    /// "Show all N sessions" pressed: suppress the attention panel and
    /// show the normal home content until the pending set changes.
    /// §17: the full decision panel shows only when asked for (the bar's
    /// "Answer in panel…" / "Other…"); otherwise decisions sit in the
    /// agents bar and the terminal stays visible.
    /// Remembers which request it was asked for, so it can't carry over to
    /// the next one (the view isn't there to reset it while the notch is closed).
    @State private var fullPanelEnvelope: UUID?

    /// Black overlay opacity implementing the notchBrightness setting:
    /// 100 → no dimming, 10 → heavily dimmed. An overlay (not a color
    /// filter) so it also covers the AppKit-hosted terminal view.
    private var notchDimOpacity: Double {
        let clamped = min(max(notchBrightnessSetting, 10), 100)
        return (1.0 - Double(clamped) / 100.0) * 0.9
    }

    private struct CollapsedStatus: Equatable {
        /// The single mascot's color (leading zone, left of the housing).
        let mascot: Color
        /// SF Symbol shown in the trailing zone (round-2 task 4 swapped
        /// status words for icons to keep the bar narrow).
        let icon: String
        let color: Color
        /// Animate the icon's variable layers (the working ellipsis).
        let animated: Bool
        /// Tooltip / accessibility text for the icon.
        let label: String
    }

    /// What the collapsed bar shows (task E, round-2 tasks 3+4): nil =
    /// plain notch. One mascot only — its color is the highest-priority
    /// state across hook-based agent sessions and embedded terminal tabs.
    private var collapsedStatus: CollapsedStatus? {
        let embeddedStatuses = sessionStore.sessions.map(\.terminalStatus)
        let embeddedBusy = embeddedStatuses.contains { status in
            status == .working || status == .waitingForInput || status == .permissionRequired
        }
        guard embeddedBusy || !agentStore.sessions.isEmpty else { return nil }

        if agentAwaitingApproval || embeddedStatuses.contains(.permissionRequired) {
            return CollapsedStatus(
                mascot: .red, icon: "exclamationmark.triangle.fill",
                color: .red, animated: false, label: "Needs your OK"
            )
        }
        if agentAwaitingAnswer {
            return CollapsedStatus(
                mascot: .yellow, icon: "questionmark.circle.fill",
                color: .yellow, animated: false, label: "Question for you"
            )
        }
        if let working = agentStore.sessions.first(where: { $0.phase == .working }) {
            return CollapsedStatus(
                mascot: sourceAccent(working.source), icon: "ellipsis",
                color: .white.opacity(0.75), animated: true, label: "Working"
            )
        }
        if embeddedStatuses.contains(.working) {
            return CollapsedStatus(
                mascot: .cyan, icon: "ellipsis",
                color: .white.opacity(0.75), animated: true, label: "Working"
            )
        }
        if embeddedStatuses.contains(.waitingForInput) {
            return CollapsedStatus(
                mascot: .yellow, icon: "hourglass",
                color: .yellow.opacity(0.9), animated: false, label: "Waiting for input"
            )
        }
        return CollapsedStatus(
            mascot: .green, icon: "checkmark.circle.fill",
            color: .green.opacity(0.9), animated: false, label: "Done"
        )
    }

    private func sourceAccent(_ source: String) -> Color {
        switch source {
        case "claude": return .orange
        case "codex": return .teal
        case "hermes": return .purple
        case "opencode": return .green
        default: return .gray
        }
    }

    /// Width reserved on each side of the physical notch when the strip
    /// shows: mascot left of the camera housing, status icon right of
    /// it. Equal widths keep the black bar centered on the physical
    /// notch, and 30 pt per side stays clear of menu-bar icons (round-2
    /// task 4; was 108 pt with the old text status).
    private var collapsedStripZoneWidth: CGFloat {
        switch closedExtra {
        case .finish?:
            // §24: keep the chip inside the free menu-bar space beside the notch.
            return ClosedNotchFit.sideZone(
                requested: 140,
                screenWidth: getScreenFrame(viewModel.screenUUID)?.width ?? 1440,
                notchWidth: viewModel.closedNotchSize.width)
        case .music?: return 30
        case nil: return collapsedStatus == nil ? 0 : 30
        }
    }

    /// What else the closed bar may show (§11, §13). A pending decision
    /// always wins; a finish chip beats music; music shows only while no
    /// agent is busy.
    private enum ClosedExtra {
        case finish(FinishAlert)
        case music(NowPlayingInfo)
    }

    private var closedExtra: ClosedExtra? {
        if agentAwaitingApproval || agentAwaitingAnswer { return nil }
        if let finish = finishCenter.current { return .finish(finish) }
        let agentsBusy = agentStore.sessions.contains { $0.phase != .done }
            || sessionStore.sessions.contains {
                ([.working, .waitingForInput, .permissionRequired] as [TerminalStatus]).contains($0.terminalStatus)
            }
        if !agentsBusy, closedNotchMusic, topBarMedia, let info = nowPlaying.info, info.isPlaying {
            return .music(info)
        }
        return nil
    }

    private var agentAwaitingApproval: Bool {
        agentStore.sessions.contains { $0.phase == .awaitingApproval }
    }

    private var agentAwaitingAnswer: Bool {
        agentStore.sessions.contains { $0.phase == .awaitingAnswer }
    }

    private var agentWorking: Bool {
        agentStore.sessions.contains { $0.phase == .working }
    }

    /// Strong signals only (round-2 task 5): hook-based approvals and
    /// questions, or a text-matched permission prompt. Plain
    /// waitingForInput is a weak idle heuristic that fires during
    /// generation pauses — it changes the status icon quietly but must
    /// never fire the attention pulse.
    private var strongAttention: Bool {
        if agentAwaitingApproval || agentAwaitingAnswer { return true }
        guard let active = sessionStore.activeSession else { return false }
        return active.terminalStatus == .permissionRequired
    }

    private var attentionColor: Color {
        if agentAwaitingApproval { return .red }
        if agentAwaitingAnswer { return .yellow }
        guard let active = sessionStore.activeSession else { return .cyan }
        return active.terminalStatus == .permissionRequired ? .red : .cyan
    }

    private var openAnimation: Animation {
        .spring(
            response: Settings.double(.animationOpenResponse),
            dampingFraction: 0.8,
            blendDuration: 0
        )
    }
    private var closeAnimation: Animation {
        .spring(
            response: Settings.double(.animationCloseResponse),
            dampingFraction: 1.0,
            blendDuration: 0
        )
    }
    private var animationSpring: Animation {
        .interactiveSpring(
            response: Settings.double(.animationHoverResponse),
            dampingFraction: 0.8,
            blendDuration: 0
        )
    }

    private var topCornerRadius: CGFloat { viewModel.topCornerRadius }
    private var bottomCornerRadius: CGFloat { viewModel.bottomCornerRadius }

    private var currentNotchShape: NotchShape {
        NotchShape(
            topCornerRadius: topCornerRadius,
            bottomCornerRadius: bottomCornerRadius
        )
    }

    /// The transparent strip below the painted panel where the pointer
    /// may drift without closing the notch (shadow strip + vertical
    /// guard; the 8 pt window bottom margin is outside the hover area).
    /// Used to extend the hover region below the panel.
    private var guardExtensionHeight: CGFloat {
        max(0, windowSize.height - openNotchSize.height - 24)
    }

    /// Hover-guard colour preview (settings → Notch Speed, toggle on).
    /// Drawn in the guard margins themselves, beneath the panel, so it
    /// can never cover the notch and both sides are always the guard's
    /// exact width.
    private var showGuardPreview: Bool {
        viewModel.notchState == .open
            && viewModel.currentRoute == .settings
            && viewModel.guardSettingsVisible
            && viewModel.guardPreviewOn
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                mainLayout
                    .frame(alignment: .top)
                    // §35: the compact decision panel is narrow.
                    .frame(width: isCompact ? viewModel.compactPanelWidth - 2 * cornerRadiusInsets.opened.top : nil)
                    .padding(
                        .horizontal,
                        viewModel.notchState == .open
                            ? cornerRadiusInsets.opened.top
                            : cornerRadiusInsets.closed.bottom
                    )
                    // §21: no extra side padding — the corner inset above
                    // already puts content at the panel's side wall.
                    .padding(.bottom, viewModel.notchState == .open ? 6 : 0)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        if isCompact { viewModel.compactPanelHeight = height }
                    }
                    .background(.black)
                    .overlay(
                        Color.black
                            .opacity(notchDimOpacity)
                            .allowsHitTesting(false)
                    )
                    .clipShape(currentNotchShape)
                    // Transparent hover-catch zone: when open, the window
                    // extends by `hoverGuard` past the panel on each
                    // side, so briefly drifting just outside the notch no
                    // longer collapses it. The zone is clear (no painting
                    // outside the settings preview) and still catches the
                    // onHover events on the outer content.
                    .padding(.horizontal, viewModel.notchState == .open ? hoverGuard : 0)
                    // Red = the side guard zones, one guard-width each,
                    // left and right, as tall as the panel. A background,
                    // so it sits beneath the black panel.
                    .background(alignment: .top) {
                        if showGuardPreview {
                            HStack(spacing: 0) {
                                Color.red.opacity(0.35).frame(width: hoverGuard)
                                Spacer(minLength: 0)
                                Color.red.opacity(0.35).frame(width: hoverGuard)
                            }
                            .allowsHitTesting(false)
                        }
                    }
                    .overlay(
                        ZStack {
                            if hoverCountdownActive && viewModel.notchState == .closed {
                                currentNotchShape
                                    .fill(Color.white.opacity(0.04 + 0.06 * hoverPulse))
                            }
                        }
                    )
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(.black)
                            .frame(height: 1)
                            .padding(.horizontal, topCornerRadius)
                    }
                    .shadow(
                        color: (viewModel.notchState == .open || isHovering)
                            ? .black.opacity(0.7) : .clear,
                        radius: 6, x: 0, y: 2
                    )
                    // Attention pulse (round-2 task 5): an additive glow on
                    // the always-visible bar. The old implementation hid
                    // the bar and swapped in a stand-in shape for ~1 s,
                    // which read as the notch flickering out.
                    .shadow(
                        color: attentionColor.opacity(0.45 * pulseProgress),
                        radius: 10 + 8 * pulseProgress
                    )
                    .padding(.bottom, viewModel.effectiveClosedNotchHeight == 0 ? 10 : 0)
            }
            // Extend the hover region below the painted panel: the
            // transparent strip (shadow padding + vertical guard). The
            // extra 8 pt window bottom margin stays outside the hover
            // area. (Closed state: no extension — the hover region is
            // exactly the bar.)
            .padding(.bottom, viewModel.notchState == .open
                ? guardExtensionHeight : 0)
            // Green = the guard strip below the panel, full width.
            .background(alignment: .bottom) {
                if showGuardPreview {
                    Color.green.opacity(0.35)
                        .frame(height: guardExtensionHeight)
                        .allowsHitTesting(false)
                }
            }
            // Hover tracking on the full notch footprint (panel + the
            // transparent hover-guard margins when open — sides via the
            // `hoverGuard` window margin, below via the guard strip —
            // just the bar when closed). Tracking here, instead of on
            // the inner content, is what keeps the notch open while the
            // pointer drifts into the guard zone just past the edge.
            .contentShape(Rectangle())
            .onHover { hovering in handleHover(hovering) }
            // §28: slides up off one screen and down onto the next when it
            // follows the pointer; the window's top edge clips it.
            .offset(y: viewModel.screenSlideHidden ? -(viewModel.closedNotchSize.height + 12) : 0)
            .allowsHitTesting(!viewModel.screenSlideHidden)
        }
        .padding(.bottom, 8)
        .frame(maxWidth: windowSize.width, maxHeight: windowSize.height, alignment: .top)
        .preferredColorScheme(.dark)
        .animation(viewModel.notchState == .open ? openAnimation : closeAnimation, value: viewModel.notchState)
        .onReceive(NotificationCenter.default.publisher(for: .agentRequestIgnored)) { _ in
            viewModel.collapseAfterIgnore()
        }
        .onChange(of: strongAttention) { _, needsAttention in
            if needsAttention {
                triggerAttentionPulse()
            }
        }
    }

    private func triggerAttentionPulse() {
        guard !pulseActive else { return }
        pulseActive = true
        pulseProgress = 0
        withAnimation(.spring(response: 0.2, dampingFraction: 0.7)) {
            pulseProgress = 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            withAnimation(.spring(response: 0.2, dampingFraction: 0.7)) {
                pulseProgress = 0
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            pulseActive = false
        }
    }

    // MARK: - NotchLayout (closed + opened content)

    private func toggleDropdown(_ which: TopBarDropdown) {
        withAnimation(.easeOut(duration: 0.12)) {
            topBarDropdown = topBarDropdown == which ? nil : which
        }
    }

    /// The open top-bar dropdown, over everything below the header; a
    /// click anywhere else closes it.
    @ViewBuilder
    private var topBarDropdownLayer: some View {
        if viewModel.notchState == .open, let which = topBarDropdown {
            ZStack(alignment: dropdownSide(which) == .left ? .topLeading : .topTrailing) {
                Color.black.opacity(0.001)
                    .onTapGesture { withAnimation(.easeOut(duration: 0.12)) { topBarDropdown = nil } }
                    .accessibilityHidden(true)
                Group {
                    switch which {
                    case .media: MediaDropdown(close: { topBarDropdown = nil })
                    case .calendar: CalendarDropdown(close: { topBarDropdown = nil })
                    case .usage: UsageDropdown(close: { topBarDropdown = nil })
                    }
                }
                .padding(.top, viewModel.effectiveClosedNotchHeight + 2)
                .padding(.horizontal, 14)
                .onExitCommand { topBarDropdown = nil }
            }
            .transition(.opacity)
        }
    }

    private func dropdownSide(_ which: TopBarDropdown) -> TopBarSide {
        let item: TopBarItem
        switch which {
        case .media: item = .media
        case .calendar: item = .calendar
        case .usage: item = .usage
        }
        return topBar.layout.side(of: item) ?? .right
    }

    // MARK: - Top-bar items and ⌘-drag (PLAN.md §27)

    @ViewBuilder
    private func topBarItemContent(_ item: TopBarItem) -> some View {
        switch item {
        case .media: NowPlayingPill(isOpen: topBarDropdown == .media, maxWidth: itemMaxWidth(.media)) { toggleDropdown(.media) }
        case .calendar: NextEventChip(isOpen: topBarDropdown == .calendar) { toggleDropdown(.calendar) }
        case .battery: BatteryChip().fixedSize()
        case .weather: WeatherChip()
        case .usage: UsageChip(isOpen: topBarDropdown == .usage) { toggleDropdown(.usage) }
        }
    }

    /// §28/§29: media, calendar and AI usage grow into their side's free room (split
    /// evenly when both are there), as before §27; the others keep their
    /// budget. Either way the row stays clear of the camera.
    private func itemMaxWidth(_ item: TopBarItem) -> CGFloat {
        let flexible: Set<TopBarItem> = [.media, .calendar, .usage]
        guard flexible.contains(item), let side = topBar.layout.side(of: item) else { return item.budget }
        let room = TopBarStore.room(side, closedWidth: viewModel.closedNotchSize.width)
        let free = max(0, room - topBar.layout.used(side))
        let sharing = topBar.layout.items(side).filter { flexible.contains($0) }.count
        return item.budget + free / CGFloat(max(sharing, 1))
    }

    /// Each item is held to its budget, so the row can never run under the
    /// camera. While ⌘ is held the item stops taking clicks and drags instead.
    private func topBarItemView(_ item: TopBarItem) -> some View {
        CappedWidth(maxWidth: itemMaxWidth(item)) { topBarItemContent(item) }
            .allowsHitTesting(!commandHeld)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("topBar")) } action: { itemFrames[item] = $0 }
            .overlay {
                if commandHeld {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(.white.opacity(dragItem == item ? 0.85 : 0.4),
                                      style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                        .padding(-2)
                        .contentShape(Rectangle())
                        .gesture(topBarDrag(item))
                        .accessibilityLabel("Move \(item.title)")
                }
            }
            .offset(x: dragItem == item ? dragOffset : 0)
            .zIndex(dragItem == item ? 1 : 0)
    }

    private func topBarDrag(_ item: TopBarItem) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named("topBar"))
            .onChanged { value in
                dragItem = item
                dragOffset = value.translation.width
                dropTarget = topBarDropTarget(x: value.location.x, moving: item)
            }
            .onEnded { value in
                let target = topBarDropTarget(x: value.location.x, moving: item)
                let moved = topBar.move(item, to: target.side, index: target.index,
                                        closedWidth: viewModel.closedNotchSize.width)
                if !moved {
                    withAnimation(.easeOut(duration: 0.15)) { noRoomSide = target.side }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                        withAnimation(.easeOut(duration: 0.3)) { noRoomSide = nil }
                    }
                }
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    dragItem = nil
                    dragOffset = 0
                    dropTarget = nil
                }
                commandHeld = NSEvent.modifierFlags.contains(.command)
            }
    }

    private func topBarDropTarget(x: CGFloat, moving item: TopBarItem) -> (side: TopBarSide, index: Int) {
        let side = TopBarLayout.dropSide(x: x, gapMidX: gapMidX)
        let others = topBar.layout.items(side).filter { $0 != item }
        let midXs = others.compactMap { itemFrames[$0]?.midX }
        return (side, TopBarLayout.dropIndex(x: x, midXs: midXs))
    }

    /// Where a dropped item would land (a thin line), and "No room" when a
    /// drop was refused.
    @ViewBuilder
    private var topBarDragOverlay: some View {
        GeometryReader { geo in
            if let target = dropTarget, let item = dragItem {
                let others = topBar.layout.items(target.side).filter { $0 != item }
                let x: CGFloat = {
                    if target.index < others.count, let frame = itemFrames[others[target.index]] {
                        return frame.minX - TopBarLayout.spacing / 2
                    }
                    if let last = others.last, let frame = itemFrames[last] {
                        return frame.maxX + TopBarLayout.spacing / 2
                    }
                    // §33: an empty side's items would sit by the title / the gear.
                    return target.side == .left ? titleMaxX + TopBarLayout.spacing / 2
                                                : gearMinX - TopBarLayout.spacing / 2
                }()
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: 2, height: geo.size.height * 0.6)
                    .position(x: x, y: geo.size.height / 2)
                    .allowsHitTesting(false)
            }
            if let side = noRoomSide {
                Text("No room")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(Color.red.opacity(0.85)))
                    .position(x: side == .left ? (titleMaxX + gapMidX) / 2 : (gapMidX + gearMinX) / 2,
                              y: geo.size.height / 2)
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .accessibilityLabel("No room on the \(side.rawValue)")
            }
        }
    }

    @ViewBuilder
    private var mainLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            closedOrHeader
                .frame(height: viewModel.effectiveClosedNotchHeight)
                // §12: files dropped on the top row go on the shelf; a drag
                // reaching the closed notch opens it.
                .overlay {
                    if shelfDropTargeted, viewModel.notchState == .open { ShelfDropHint() }
                }
                .dropDestination(for: URL.self) { urls, _ in
                    guard topBarShelf else { return false }
                    ShelfModel.shared.add(urls)
                    return true
                } isTargeted: { targeted in
                    shelfDropTargeted = targeted && topBarShelf
                    if targeted, topBarShelf, viewModel.notchState == .closed { doOpen() }
                }

            if isCompact {
                compactContent
                    .transition(.opacity.animation(.easeOut(duration: 0.2)))
            } else if viewModel.notchState == .open {
                Group {
                    switch viewModel.currentRoute {
                    case .home:
                        openedContent
                    case .settings:
                        SettingsView(viewModel: viewModel)
                    }
                }
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.8, anchor: .top)
                        .combined(with: .opacity)
                        .animation(.smooth(duration: 0.35)),
                    removal: .opacity.animation(.easeOut(duration: 0.15))
                ))
                // Pin the panel to its configured open height (header +
                // content). The window is taller by the shadow strip +
                // vertical hover guard; without this pin the greedy
                // terminal/settings content would absorb that extra
                // height, so the DRAWN panel would grow/shrink when the
                // user tunes the vertical guard instead of the
                // transparent strip below it.
                .frame(
                    height: max(
                        0,
                        openNotchSize.height - viewModel.effectiveClosedNotchHeight
                    ),
                    alignment: .top
                )
            }
        }
        .overlay(alignment: .top) { topBarDropdownLayer }
        .onChange(of: viewModel.notchState) { _, state in
            if state != .open { topBarDropdown = nil }
        }
    }

    private var isCompact: Bool { viewModel.notchState == .open && viewModel.attentionCompact }

    /// §35: a decision popped up on the closed notch — only the agents bar,
    /// in a small panel, so it doesn't cover the screen.
    private var compactContent: some View {
        AgentSessionCardsView(store: agentStore, onFrame: { viewModel.attentionBarFrame = $0 })
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .padding(.top, 4)
            .onReceive(NotificationCenter.default.publisher(for: .showAttentionPanel)) { _ in
                // "Answer in panel…": open the whole notch with the full panel.
                fullPanelEnvelope = agentStore.pendingSessions.first?.pendingEnvelopeId
                withAnimation(openAnimation) { viewModel.openNotch() }
            }
    }

    /// The compact panel's top strip: the camera gap and ⤢ to open the notch.
    private var compactHeader: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            Button {
                withAnimation(openAnimation) { viewModel.openNotch() }
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open the notch")
            .accessibilityLabel("Open the notch")
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var closedOrHeader: some View {
        if isCompact {
            compactHeader
        } else if viewModel.notchState == .open {
            // The row straddles the camera housing: items sit either side
            // of a gap as wide as the closed notch (PLAN.md §10).
            HStack(spacing: 0) {
                HStack(spacing: TopBarLayout.spacing) {
                    Text("Singularity")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                        .fixedSize()
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("topBar")).maxX } action: { titleMaxX = $0 }
                    // §33: left items stick to the left (after the title); the
                    // free space sits by the camera.
                    ForEach(topBar.layout.left, id: \.self) { topBarItemView($0) }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)
                Color.clear
                    .frame(width: viewModel.closedNotchSize.width + 12)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("topBar")).midX } action: { gapMidX = $0 }
                HStack(spacing: TopBarLayout.spacing) {
                    // §33: right items stick to the right (before the gear).
                    Spacer(minLength: 0)
                    ForEach(topBar.layout.right, id: \.self) { topBarItemView($0) }
                    if pulseProgress > 0 && viewModel.notchState == .open {
                        PixelMascotView(color: attentionColor, size: 16)
                            .padding(.horizontal, 14 * pulseProgress)
                            .opacity(pulseProgress)
                            .scaleEffect(0.6 + 0.4 * pulseProgress)
                            .transition(.opacity.combined(with: .scale))
                    }
                    gearButton
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("topBar")).minX } action: { gearMinX = $0 }
                }
                .frame(maxWidth: .infinity)
            }
            .coordinateSpace(name: "topBar")
            .overlay(alignment: .topLeading) { topBarDragOverlay }
            .onReceive(Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()) { _ in
                // §27: hold ⌘ to rearrange. Polled: the notch's panel is
                // never key, so it gets no flagsChanged events.
                let held = NSEvent.modifierFlags.contains(.command)
                if held != commandHeld, dragItem == nil {
                    withAnimation(.easeOut(duration: 0.12)) { commandHeld = held }
                }
            }
            .onAppear { topBar.fit(closedWidth: viewModel.closedNotchSize.width) }
            // §32: 4 pt inside the panel's black edge (was 8). The rounded top
            // corners put that edge 19 pt in at this height, so less clips.
            .padding(.horizontal, 4)
        } else {
            // Collapsed bar (round-2 task 3): symmetric zones either side
            // of the physical notch — the single mascot lives in the
            // leading zone (left of the housing), the status indicator in
            // the trailing zone (right of the housing).
            let extra = closedExtra
            let showStrip = (collapsedStatus != nil || extra != nil) && viewModel.effectiveClosedNotchHeight >= 20
            HStack(spacing: 0) {
                ZStack {
                    if showStrip, case .finish(let alert)? = extra {
                        PixelMascotView(color: sourceAccent(alert.source), size: 15)
                    } else if showStrip, case .music(let info)? = extra {
                        ClosedNotchArtwork(info: info)
                    } else if showStrip, let status = collapsedStatus {
                        PixelMascotView(color: status.mascot, size: 15)
                            // Pulse pop: the mascot briefly grows with the
                            // attention glow; the bar itself never hides.
                            .scaleEffect(1 + 0.3 * pulseProgress)
                    }
                }
                .frame(width: collapsedStripZoneWidth)

                Rectangle()
                    .fill(.clear)
                    .frame(width: viewModel.closedNotchSize.width)

                ZStack {
                    if showStrip, case .finish(let alert)? = extra {
                        Text(FinishAlertText.label(alert))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .accessibilityLabel(FinishAlertText.label(alert))
                    } else if showStrip, case .music(let info)? = extra {
                        ClosedNotchBars(info: info)
                    } else if showStrip, let status = collapsedStatus {
                        Image(systemName: status.icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(status.color)
                            .symbolEffect(
                                .variableColor.iterative,
                                options: .repeating,
                                isActive: status.animated
                            )
                            .help(status.label)
                            .accessibilityLabel(status.label)
                    }
                }
                .frame(width: collapsedStripZoneWidth)
            }
            .frame(height: viewModel.effectiveClosedNotchHeight)
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: collapsedStripZoneWidth)
            .contentShape(Rectangle())
            .onTapGesture {
                if finishCenter.current != nil { finishCenter.dismissCurrent() }
                doOpen()
            }
        }
    }

    private var gearButton: some View {
        Button {
            withAnimation(animationSpring) {
                viewModel.openSettings()
            }
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 24, height: 24)
                .background(Color.white.opacity(0.08))
                .clipShape(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help("Settings")
        .accessibilityLabel("Settings")
    }

    // MARK: - Opened Content (tab bar + terminal)

    @ViewBuilder
    private var openedContent: some View {
        // A pending decision shows in the agents bar (§17); the full panel
        // takes over the notch only when the bar asks for it.
        Group {
            if let pending = agentStore.pendingSessions.first,
               fullPanelEnvelope != nil, pending.pendingEnvelopeId == fullPanelEnvelope {
                AttentionPanelView(
                    session: pending,
                    store: agentStore,
                    onShowAll: { fullPanelEnvelope = nil },
                    onDismiss: {
                        withAnimation(closeAnimation) { viewModel.close() }
                    },
                    sessionCount: agentStore.sessions.count
                )
                // Reset the panel's per-request state (question stepping)
                // whenever a different request is being shown.
                .id(pending.pendingEnvelopeId)
            } else {
                homeContent
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .showAttentionPanel)) { _ in
            fullPanelEnvelope = agentStore.pendingSessions.first?.pendingEnvelopeId
        }
        .onReceive(NotificationCenter.default.publisher(for: .openBrowserSettingsRequested)) { _ in
            viewModel.requestedSettingsCategory = .browser
            viewModel.openSettings()
        }

    }

    @ViewBuilder
    private var homeContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            tabBar

            if let session = sessionStore.activeSession, session.hasStarted, session.kind == .browser {
                BrowserTabView(session: session)
                    .id(session.id)
                    .frame(minHeight: 60, maxHeight: .infinity)
                    .padding(.horizontal, 4)
                    .padding(.top, 8)
            } else if let session = sessionStore.activeSession, session.hasStarted {
                TerminalViewRepresentable(
                    sessionId: session.id,
                    workingDirectory: session.workingDirectory,
                    generation: session.generation
                )
                .frame(minHeight: 60, maxHeight: .infinity)
                .padding(.horizontal, 4)
                .padding(.top, 8)
            } else if sessionStore.sessions.isEmpty {
                placeholderView(browserTabsEnabled
                    ? "Click the terminal button for a new terminal, or the globe for a browser"
                    : "Click the terminal button for a new terminal")
            } else {
                placeholderView("Select a tab to start")
            }

            // External agent sessions observed via hooks (slice B):
            // cards live below the embedded terminal per the hooks plan.
            // Height is intrinsic — approval/question cards grow taller.
            if topBarShelf {
                // The bottom row sits in the rounded corners (§21).
                ShelfRow()
                    .padding(.horizontal, 8)
                    .padding(.top, 6)
            }

            if !agentStore.sessions.isEmpty {
                AgentSessionCardsView(store: agentStore,
                                      onFrame: { viewModel.attentionBarFrame = $0 })
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var tabBar: some View {
        NotchTabBar(
            tabs: sessionStore.sessions.map { session in
                NotchTabItem(
                    id: session.id,
                    label: session.projectName,
                    isBrowser: session.kind == .browser
                )
            },
            // Route selection through selectSession so hasBeenSelected,
            // start-if-needed, and active-tab persistence all run.
            activeId: Binding(
                get: { sessionStore.activeSessionId },
                set: { id in
                    if let id {
                        sessionStore.selectSession(id)
                    } else {
                        sessionStore.activeSessionId = nil
                    }
                }
            ),
            onAdd: { sessionStore.createQuickSession() },
            onAddBrowser: browserTabsEnabled ? { sessionStore.createBrowserTab() } : nil,
            onClose: { id in sessionStore.closeSession(id) },
            isVisible: viewModel.notchState == .open,
            isLocked: viewModel.isLocked,
            lockShortcut: Settings.string(.shortcutLockNotch),
            onToggleLock: { withAnimation(.easeOut(duration: 0.2)) { viewModel.toggleLock() } }
        )
    }

    private func placeholderView(_ message: String) -> some View {
        Color(nsColor: NSColor(white: 0.1, alpha: 1.0))
            .overlay {
                Text(message)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }
    }

    // MARK: - Interactions

    private func doOpen() {
        withAnimation(animationSpring) {
            viewModel.openNotch()
        }
    }

    private func handleHover(_ hovering: Bool) {
        hoverTask?.cancel()

        if hovering {
            withAnimation(animationSpring) { isHovering = true }

            guard viewModel.notchState == .closed else { return }
            guard Settings.bool(.hoverToExpandEnabled) else { return }

            startHoverCountdown()

            hoverTask = Task { [weak viewModel] in
                try? await Task.sleep(for: .milliseconds(Settings.int(.hoverOpenDelayMs)))
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    stopHoverCountdown()
                    guard let viewModel, viewModel.notchState == .closed else { return }
                    withAnimation(self.openAnimation) {
                        viewModel.openNotch()
                    }
                }
            }
        } else {
            stopHoverCountdown()
            hoverTask = Task { [weak viewModel] in
                try? await Task.sleep(for: .milliseconds(Settings.int(.hoverCloseDelayMs)))
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    withAnimation(self.animationSpring) { self.isHovering = false }
                    // Hover-out closes even while a decision is pending —
                    // the request stays pending and the collapsed bar keeps
                    // showing the attention status (round-2 task 1).
                    // §17: after a decision pop-up, its timer decides.
                    if let viewModel, viewModel.notchState == .open, !viewModel.attentionPopupOwnsClose,
                       NotchLock.autoCloseAllowed(isLocked: viewModel.isLocked) {
                        withAnimation(self.closeAnimation) {
                            viewModel.close()
                        }
                    }
                }
            }
        }
    }

    private func startHoverCountdown() {
        stopHoverCountdown()
        hoverCountdownActive = true
        hoverPulseTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
            Task { @MainActor in
                let phase = Date().timeIntervalSinceReferenceDate * 8
                hoverPulse = 0.5 + 0.5 * sin(phase)
            }
        }
    }

    private func stopHoverCountdown() {
        hoverPulseTimer?.invalidate()
        hoverPulseTimer = nil
        hoverCountdownActive = false
        hoverPulse = 0
    }
}

/// §32: one child at its own width, but never wider than `maxWidth`.
/// Unlike `.frame(maxWidth:)`, it doesn't stretch to fill what's offered,
/// so items stay packed against the camera instead of floating in a wider
/// frame.
struct CappedWidth: Layout {
    var maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let width = min(proposal.width ?? maxWidth, maxWidth)
        return child.sizeThatFits(ProposedViewSize(width: width, height: proposal.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}
