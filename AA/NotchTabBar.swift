import SwiftUI

struct NotchTabItem: Identifiable, Equatable {
    let id: UUID
    let label: String
    var isBrowser: Bool = false
}

struct NotchTabBar: View {
    let tabs: [NotchTabItem]
    @Binding var activeId: NotchTabItem.ID?
    var onAdd: (() -> Void)? = nil
    /// Set only while Settings → Browser is on: shows the globe button.
    var onAddBrowser: (() -> Void)? = nil
    var onClose: ((NotchTabItem.ID) -> Void)? = nil
    var isVisible: Bool = true
    /// §41: lock button and, while locked, the sign with how to unlock.
    var isLocked: Bool = false
    var lockShortcut: String = "cmd+l"
    var onToggleLock: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 1) {
                    ForEach(tabs) { tab in
                        NotchTab(
                            item: tab,
                            isActive: activeId.map { $0 == tab.id } ?? false,
                            onSelect: { activeId = tab.id },
                            onClose: { onClose?(tab.id) }
                        )
                        .transition(.scale.combined(with: .opacity))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // §41: while locked, the tip sits just left of the button group and
            // takes its room from the tab strip (which shrinks), so the browser,
            // terminal and lock buttons stay anchored at the right edge.
            if isLocked, let onToggleLock {
                Button(action: onToggleLock) {
                    Text(NotchLock.tip(shortcut: lockShortcut))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.orange)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .frame(height: 20)
                        .background(Capsule().fill(Color.orange.opacity(0.14)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .transition(.opacity)
                .help(NotchLock.buttonHelp(isLocked: true, shortcut: lockShortcut))
                .accessibilityLabel(NotchLock.tip(shortcut: lockShortcut))
            }
            HStack(spacing: 6) {
                if let onAddBrowser {
                    Button(action: onAddBrowser) {
                        Image(systemName: "globe")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5))
                            .frame(width: 22, height: 22)
                            .contentShape(RoundedRectangle(cornerRadius: 5))
                    }
                    .buttonStyle(.plain)
                    .help("New browser tab")
                    .accessibilityLabel("New browser tab")
                    .frame(height: 24, alignment: .center)
                }
                if let onAdd {
                    NotchAddButton(action: onAdd)
                }
                if let onToggleLock {
                    Button(action: onToggleLock) {
                        Image(systemName: isLocked ? "lock.fill" : "lock.open")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isLocked ? Color.orange : Color.white.opacity(0.5))
                            .frame(width: 22, height: 22)
                            .contentShape(RoundedRectangle(cornerRadius: 5))
                    }
                    .buttonStyle(.plain)
                    .help(NotchLock.buttonHelp(isLocked: isLocked, shortcut: lockShortcut))
                    .accessibilityLabel(isLocked ? "Unlock notch" : "Lock notch")
                    .frame(height: 24, alignment: .center)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.06))
                .frame(height: 1)
        }
        .frame(minHeight: 32)
        .font(.system(size: 10, weight: .medium, design: .monospaced))
        .opacity(isVisible ? 1 : 0)
        .offset(y: isVisible ? 0 : -6)
        .animation(.easeInOut(duration: 0.25).delay(0.12), value: isVisible)
        .allowsHitTesting(isVisible)
    }
}

private struct NotchTab: View {
    let item: NotchTabItem
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    @State private var isHovering = false
    @State private var isRemoving = false

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 6,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: 6,
            style: .continuous
        )
    }

    var body: some View {
        HStack(spacing: 6) {
            if item.isBrowser {
                Image(systemName: "globe")
                    .font(.system(size: 9))
            }
            Text(item.label)
                .lineLimit(1)
                .truncationMode(.tail)
            closeButton
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .frame(maxWidth: 120)
        .foregroundStyle(foregroundColor)
        .background(shape.fill(backgroundFill))
        .overlay(shape.stroke(borderColor, lineWidth: 1))
        .contentShape(shape)
        .onHover { isHovering = $0 }
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(item.label)
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { onSelect() }
        .opacity(isRemoving ? 0 : 1)
        .scaleEffect(isRemoving ? 0.8 : 1)
        .animation(.spring(response: 0.25, dampingFraction: 0.55), value: item.id)
    }

    private var closeButton: some View {
        Button(action: closeTapped) {
            Image(systemName: "xmark")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(closeForeground)
                .frame(width: 14, height: 14)
                .background(closeBackground)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close \(item.label)")
        // Always shown on the active tab: a hover-only control vanishes
        // from the accessibility tree, so keyboard and VoiceOver users
        // could never close a tab.
        .opacity(isHovering || isActive ? 1 : 0)
        .animation(.easeOut(duration: 0.1), value: isHovering)
    }

    private var closeForeground: Color {
        if isHovering { return Color.red.opacity(0.85) }
        return isActive ? Color.white.opacity(0.45) : .clear
    }

    private var closeBackground: some View {
        Circle()
            .fill(isHovering ? Color.red.opacity(0.18) : .clear)
    }

    private var foregroundColor: Color {
        isActive
            ? Color.white.opacity(0.95)
            : Color.white.opacity(isHovering ? 0.7 : 0.4)
    }

    private var backgroundFill: Color {
        isActive
            ? Color.white.opacity(0.12)
            : (isHovering ? Color.white.opacity(0.06) : Color.clear)
    }

    private var borderColor: Color {
        isActive ? Color.white.opacity(0.08) : Color.clear
    }

    private func closeTapped() {
        withAnimation(.easeOut(duration: 0.2)) {
            isRemoving = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            onClose()
        }
    }
}

private struct NotchAddButton: View {
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            // A terminal symbol rather than "+", so it sits beside the
            // globe (new browser tab) as "which kind of tab" buttons.
            Image(systemName: "apple.terminal")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isHovering ? Color.white.opacity(0.75) : Color.white.opacity(0.5))
                .frame(width: 22, height: 22)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(isHovering ? Color.white.opacity(0.06) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
        .help("New terminal")
        .accessibilityLabel("New terminal")
        .frame(height: 24, alignment: .center)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }
}