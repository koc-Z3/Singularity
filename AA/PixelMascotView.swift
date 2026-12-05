// PixelMascotView.swift
// Singularity-specific: pixel-art mascot (video-parity plan task E,
// reduced to a single mascot in round-2 task 3). It sits in the
// collapsed bar's leading zone and in the attention pulse; its color is
// the highest-priority session state. Drawn on a Canvas grid — no
// bundled sprite assets.

import SwiftUI

/// Classic-invader pixel mascot with a gentle bob.
struct PixelMascotView: View {
    let color: Color
    var size: CGFloat = 15
    var animated: Bool = true

    @State private var bob = false

    private static let grid: [String] = [
        "..X.....X..",
        "...X...X...",
        "..XXXXXXX..",
        ".XX.XXX.XX.",
        "XXXXXXXXXXX",
        "X.XXXXXXX.X",
        "X.X.....X.X",
        "...XX.XX...",
    ]

    var body: some View {
        Canvas { context, canvasSize in
            let rows = Self.grid
            let cols = rows[0].count
            let cell = min(
                canvasSize.width / CGFloat(cols),
                canvasSize.height / CGFloat(rows.count)
            )
            let xOffset = (canvasSize.width - cell * CGFloat(cols)) / 2
            let yOffset = (canvasSize.height - cell * CGFloat(rows.count)) / 2
            for (rowIndex, row) in rows.enumerated() {
                for (colIndex, character) in row.enumerated() where character == "X" {
                    context.fill(
                        Path(CGRect(
                            x: xOffset + CGFloat(colIndex) * cell,
                            y: yOffset + CGFloat(rowIndex) * cell,
                            width: cell,
                            height: cell
                        )),
                        with: .color(color)
                    )
                }
            }
        }
        .frame(width: size, height: size * 8 / 11)
        .offset(y: bob ? -0.8 : 0.8)
        .onAppear {
            guard animated else { return }
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) {
                bob.toggle()
            }
        }
    }
}

