#!/usr/bin/env swift
import AppKit
import CoreGraphics

// Generates the MacPulse app icon set. Usage: swift Scripts/generate_icon.swift [outDir]

let defaultOut = "Sources/Resources/Assets.xcassets/AppIcon.appiconset"
let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : defaultOut)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func drawIcon(pixelSize: Int) -> CGImage {
    let s = CGFloat(pixelSize)
    let scale = s / 1024.0
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil, width: pixelSize, height: pixelSize,
        bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)

    // macOS icon grid: 824pt artwork centered on a 1024pt canvas.
    let rect = CGRect(x: 100 * scale, y: 100 * scale, width: 824 * scale, height: 824 * scale)
    let radius = 188 * scale
    let shape = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()

    // Base gradient: deep navy -> vivid blue -> teal.
    let base = CGGradient(
        colorsSpace: space,
        colors: [color(0.04, 0.10, 0.27), color(0.10, 0.36, 0.89), color(0.03, 0.62, 0.62)] as CFArray,
        locations: [0, 0.56, 1]
    )!
    ctx.drawLinearGradient(
        base,
        start: CGPoint(x: rect.minX, y: rect.maxY),
        end: CGPoint(x: rect.maxX, y: rect.minY),
        options: []
    )

    // Soft top-left glow.
    let glowCenter = CGPoint(x: rect.minX + 220 * scale, y: rect.maxY - 180 * scale)
    let glow = CGGradient(
        colorsSpace: space,
        colors: [color(0.45, 0.82, 1.0, 0.38), color(0.45, 0.82, 1.0, 0.0)] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawRadialGradient(glow, startCenter: glowCenter, startRadius: 0, endCenter: glowCenter, endRadius: 520 * scale, options: [])

    // Subtle bottom vignette.
    let vignette = CGGradient(
        colorsSpace: space,
        colors: [color(0.0, 0.03, 0.12, 0.0), color(0.0, 0.03, 0.12, 0.42)] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawLinearGradient(
        vignette,
        start: CGPoint(x: rect.midX, y: rect.midY + 80 * scale),
        end: CGPoint(x: rect.midX, y: rect.minY),
        options: []
    )

    // Pulse trace.
    let points: [(CGFloat, CGFloat)] = [
        (198, 512), (352, 512), (412, 512), (462, 382),
        (518, 656), (578, 408), (630, 512), (826, 512)
    ]
    let trace = points.map { CGPoint(x: $0.0 * scale, y: $0.1 * scale) }
    ctx.setLineJoin(.round)
    ctx.setLineCap(.round)

    // Glow pass.
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 42 * scale, color: color(0.38, 0.92, 1.0, 0.85))
    ctx.setStrokeColor(color(1, 1, 1, 1))
    ctx.setLineWidth(56 * scale)
    ctx.addLines(between: trace)
    ctx.strokePath()
    ctx.restoreGState()

    // Crisp pass with a tiny drop shadow.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -7 * scale), blur: 12 * scale, color: color(0.0, 0.08, 0.22, 0.40))
    ctx.setStrokeColor(color(1, 1, 1, 1))
    ctx.setLineWidth(50 * scale)
    ctx.addLines(between: trace)
    ctx.strokePath()
    ctx.restoreGState()

    // Bright inner highlight for a glassy edge.
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    ctx.setStrokeColor(color(1, 1, 1, 0.22))
    ctx.setLineWidth(7 * scale)
    ctx.addPath(CGPath(roundedRect: rect.insetBy(dx: 4 * scale, dy: 4 * scale), cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.strokePath()

    ctx.restoreGState()
    return ctx.makeImage()!
}

let outputs: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)
]

for (name, size) in outputs {
    let image = drawIcon(pixelSize: size)
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fputs("Failed to encode \(name)\n", stderr)
        exit(1)
    }
    try data.write(to: outDir.appendingPathComponent(name))
}
print("Generated \(outputs.count) icon files in \(outDir.path)")
