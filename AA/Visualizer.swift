// Visualizer.swift
// Singularity-specific: the closed-notch music visualizer's maths (PLAN.md
// §13) — the artwork's tint and the animated bar heights (an animation,
// not the real audio). Foundation + CoreGraphics + ImageIO so
// SingularityHooksTest can cover it. UI: ClosedNotchBars in TopBarWidgets.swift.

import CoreGraphics
import Foundation
import ImageIO

enum ArtworkTint {
    /// Average colour of the image (PNG/JPEG data via CGImageSource, drawn into an
    /// 8×8 RGBA bitmap), as "#RRGGBB". Brightened so its HSB brightness is at least
    /// 0.55 (bars must show on black); nil for undecodable data.
    static func hex(_ data: Data) -> String? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }

        let width = 8
        let height = 8
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: width * height * bytesPerPixel)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var totalR = 0
        var totalG = 0
        var totalB = 0
        let count = width * height
        for i in 0..<count {
            let offset = i * bytesPerPixel
            let alpha = Int(pixels[offset + 3])
            if alpha > 0 {
                totalR += Int(pixels[offset]) * 255 / alpha
                totalG += Int(pixels[offset + 1]) * 255 / alpha
                totalB += Int(pixels[offset + 2]) * 255 / alpha
            }
        }

        let avgR = Double(totalR) / Double(count) / 255.0
        let avgG = Double(totalG) / Double(count) / 255.0
        let avgB = Double(totalB) / Double(count) / 255.0

        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        let color = NSColorEquivalent(red: avgR, green: avgG, blue: avgB)
        color.getHSB(&hue, &saturation, &brightness)
        if brightness < 0.55 {
            brightness = 0.55
        }

        let brightened = NSColorEquivalent(hue: hue, saturation: saturation, brightness: brightness)
        var rgb = brightened.rgbComponents()
        let maxComponent = max(rgb.r, max(rgb.g, rgb.b))
        let minVisible: CGFloat = 141.0 / 255.0
        if maxComponent > 0, maxComponent < minVisible {
            let scale = minVisible / maxComponent
            rgb = (r: min(1, rgb.r * scale), g: min(1, rgb.g * scale), b: min(1, rgb.b * scale))
        }
        let r = Int((rgb.r * 255.0).rounded()).clamped(to: 0...255)
        let g = Int((rgb.g * 255.0).rounded()).clamped(to: 0...255)
        let b = Int((rgb.b * 255.0).rounded()).clamped(to: 0...255)
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

enum VisualizerBars {
    /// Heights 0.15…1.0 for `count` bars at time `t` (seconds): each bar a sum of two
    /// sines with its own fixed phase and speed (deterministic, no randomness), so it
    /// looks lively but repeatable. `playing == false` → all 0.15.
    static func heights(count: Int, t: TimeInterval, playing: Bool) -> [Double] {
        guard count > 0 else { return [] }
        if !playing {
            return Array(repeating: 0.15, count: count)
        }
        return (0..<count).map { index in
            let i = Double(index)
            let phase1 = i * 0.9
            let phase2 = i * 1.7 + 0.5
            let speed1 = 1.8 + i * 0.35
            let speed2 = 2.6 + i * 0.2
            let wave = (sin(t * speed1 + phase1) + sin(t * speed2 + phase2)) / 2.0
            let normalized = (wave + 1.0) / 2.0
            let value = 0.15 + normalized * 0.85
            return min(1.0, max(0.15, value))
        }
    }
}

private struct NSColorEquivalent {
    var r: CGFloat
    var g: CGFloat
    var b: CGFloat

    init(red: Double, green: Double, blue: Double) {
        r = CGFloat(red)
        g = CGFloat(green)
        b = CGFloat(blue)
    }

    init(hue: CGFloat, saturation: CGFloat, brightness: CGFloat) {
        let h = hue.truncatingRemainder(dividingBy: 1.0)
        let hh = (h < 0 ? h + 1 : h) * 6.0
        let sector = Int(hh)
        let fraction = hh - CGFloat(sector)
        let p = brightness * (1.0 - saturation)
        let q = brightness * (1.0 - saturation * fraction)
        let t = brightness * (1.0 - saturation * (1.0 - fraction))
        switch sector % 6 {
        case 0: r = brightness; g = t; b = p
        case 1: r = q; g = brightness; b = p
        case 2: r = p; g = brightness; b = t
        case 3: r = p; g = q; b = brightness
        case 4: r = t; g = p; b = brightness
        default: r = brightness; g = p; b = q
        }
    }

    func getHSB(_ hue: inout CGFloat, _ saturation: inout CGFloat, _ brightness: inout CGFloat) {
        let maxV = max(r, max(g, b))
        let minV = min(r, min(g, b))
        let delta = maxV - minV
        brightness = maxV
        saturation = maxV == 0 ? 0 : delta / maxV
        if delta == 0 {
            hue = 0
        } else if maxV == r {
            hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6.0) / 6.0
        } else if maxV == g {
            hue = ((b - r) / delta + 2.0) / 6.0
        } else {
            hue = ((r - g) / delta + 4.0) / 6.0
        }
        if hue < 0 { hue += 1 }
    }

    func rgbComponents() -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        (r, g, b)
    }
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(range.upperBound, Swift.max(range.lowerBound, self))
    }
}
