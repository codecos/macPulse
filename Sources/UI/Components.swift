import SwiftUI
import AppKit

/// 原生毛玻璃背景：直接透出桌面并跟随系统亮/暗外观。
struct PopoverEffectView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// 细分隔线（系统面板风格）
struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(height: 1)
    }
}

struct SectionTitle: View {
    let text: String
    var trailing: String?
    var trailingColor: Color = .secondary

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing)
                    .font(.system(size: 10.5, weight: .regular))
                    .monospacedDigit()
                    .foregroundStyle(trailingColor)
            }
        }
        .frame(height: 14)
    }
}

/// 自适应尺寸的迷你趋势线（由外层 frame 决定大小）。
struct SparklineView: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let points = makePoints(in: geo.size)
            if points.count > 1 {
                Path { path in
                    path.addLines(points)
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private func makePoints(in size: CGSize) -> [CGPoint] {
        guard values.count > 1, size.width > 0, size.height > 0 else { return [] }
        let step = size.width / CGFloat(values.count - 1)
        return values.enumerated().map { index, value in
            let clamped = min(1, max(0, value))
            return CGPoint(x: CGFloat(index) * step, y: size.height * (1 - CGFloat(clamped)))
        }
    }
}

final class ProcessIconCache {
    static let shared = ProcessIconCache()
    private var cache: [String: NSImage] = [:]

    func icon(for process: ProcessStat) -> NSImage {
        let path: String
        if let bundle = process.bundlePath {
            path = bundle
        } else if !process.executablePath.isEmpty {
            path = process.executablePath
        } else {
            path = "/"
        }
        if let cached = cache[path] { return cached }
        let image = NSWorkspace.shared.icon(forFile: path)
        image.size = NSSize(width: 40, height: 40)
        cache[path] = image
        return image
    }
}

struct ProcessIconView: View {
    let process: ProcessStat
    var size: CGFloat = 16

    var body: some View {
        Image(nsImage: ProcessIconCache.shared.icon(for: process))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }
}
