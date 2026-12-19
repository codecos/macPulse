import AppKit
import SwiftUI

enum PreviewRenderer {
    static func render(snapshot: SystemSnapshot, history: [HistoryPoint], to url: URL, colorScheme: ColorScheme) throws {
        let width = DashboardMetrics.width
        let height = DashboardMetrics.height
        let store = MonitorStore(previewSnapshot: snapshot, history: history)
        let root = ZStack {
            backdrop(for: colorScheme)
            DashboardView(store: store, usesEffectBackdrop: false)
        }
        .frame(width: width, height: height)
        .environment(\.colorScheme, colorScheme)

        let hosting = NSHostingView(rootView: root)
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
        let appearanceName: NSAppearance.Name = colorScheme == .dark ? .darkAqua : .aqua
        hosting.appearance = NSAppearance(named: appearanceName)

        let window = NSWindow(
            contentRect: hosting.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = hosting.appearance
        window.contentView = hosting
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.orderFront(nil)

        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()

        let scale: CGFloat = 2
        let pixelWidth = Int(width * scale)
        let pixelHeight = Int(height * scale)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelWidth,
            pixelsHigh: pixelHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw NSError(domain: "PreviewRenderer", code: 1, userInfo: [NSLocalizedDescriptionKey: "无法创建位图"])
        }
        rep.size = NSSize(width: width, height: height)
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        window.orderOut(nil)

        guard let data = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "PreviewRenderer", code: 2, userInfo: [NSLocalizedDescriptionKey: "PNG 编码失败"])
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    @ViewBuilder
    private static func backdrop(for scheme: ColorScheme) -> some View {
        if scheme == .dark {
            LinearGradient(
                colors: [Color(red: 0.17, green: 0.18, blue: 0.21), Color(red: 0.11, green: 0.12, blue: 0.14)],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            LinearGradient(
                colors: [Color(red: 0.91, green: 0.925, blue: 0.95), Color(red: 0.85, green: 0.87, blue: 0.91)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}
