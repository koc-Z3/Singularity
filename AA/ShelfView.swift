// ShelfView.swift
// Singularity-specific: the file shelf (PLAN.md §12). Drop files on the
// notch's top row (it opens when a drag reaches the closed notch) to keep
// them here; drag a chip out to Finder, another app, or onto a terminal
// tab (HermesTerminalView types the quoted path). Data: Shelf.swift.

import AppKit
import SwiftUI

@MainActor
final class ShelfModel: ObservableObject {
    static let shared = ShelfModel()
    private let store = ShelfStore.shared
    @Published private(set) var items: [ShelfItem] = []

    private init() {
        store.refresh()
        items = store.items
    }

    func add(_ urls: [URL]) {
        let files = urls.filter(\.isFileURL)
        guard !files.isEmpty else { return }
        store.add(files, now: Date())
        items = store.items
    }

    func remove(_ id: UUID) { store.remove(id: id); items = store.items }
    func clear() { store.clear(); items = store.items }
}

/// The row of kept files, above the agents bar.
struct ShelfRow: View {
    @ObservedObject private var model = ShelfModel.shared

    var body: some View {
        if !model.items.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "tray.full")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
                    .help("Shelf — drag files out, or onto a terminal tab to type their path")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(model.items) { item in chip(item) }
                    }
                }
                Button { model.clear() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(width: 16, height: 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Clear shelf")
                .accessibilityLabel("Clear shelf")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.05)))
            .dropDestination(for: URL.self) { urls, _ in
                model.add(urls)
                return true
            }
        }
    }

    private func chip(_ item: ShelfItem) -> some View {
        let url = URL(fileURLWithPath: item.path)
        return HStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.path))
                .resizable()
                .frame(width: 14, height: 14)
            Text(item.name)
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 110, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.07)))
        .contentShape(Rectangle())
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .help(item.path)
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(url) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Divider()
            Button("Remove from Shelf", role: .destructive) { model.remove(item.id) }
        }
        .accessibilityLabel("Shelf: \(item.name)")
    }
}

/// Shown on the top row while a file drag hovers it.
struct ShelfDropHint: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "tray.and.arrow.down.fill")
            Text("Drop to keep on the shelf")
        }
        .font(.system(size: 11.5, weight: .semibold))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 8)
            .strokeBorder(Color.white.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.85))))
        .padding(.horizontal, 12)
        .padding(.vertical, 2)
        .allowsHitTesting(false)
    }
}
