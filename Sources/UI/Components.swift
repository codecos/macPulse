import SwiftUI
import AppKit

struct CardModifier: ViewModifier {
    var height: CGFloat?
    var padding: CGFloat = DashboardMetrics.cardPadding
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: height, alignment: .topLeading)
            .padding(padding)
            .background(
                // 亮色玻璃：乳白半透明填充，既提亮卡片又不遮挡毛玻璃背景；不画描边线
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: scheme == .dark
                                ? [Color.white.opacity(0.10), Color.white.opacity(0.055)]
                                : [Color.white.opacity(0.55), Color.white.opacity(0.30)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
    }
}

extension View {
    func dashboardCard(height: CGFloat? = nil, padding: CGFloat = DashboardMetrics.cardPadding) -> some View {
        modifier(CardModifier(height: height, padding: padding))
    }
}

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

struct AppGlyph: View {
    var size: CGFloat = 34

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
        ZStack {
            shape.fill(
                LinearGradient(
                    colors: [Color(red: 0.10, green: 0.42, blue: 0.95), Color(red: 0.06, green: 0.68, blue: 0.72)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: size * 0.47, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: Color(red: 0.10, green: 0.42, blue: 0.95).opacity(0.32), radius: 6, x: 0, y: 3)
    }
}

struct StatusBadge: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 3) {
            Circle()
                .fill(color)
                .frame(width: 5, height: 5)
            Text(text)
                .font(.system(size: 9.5, weight: .semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(color.opacity(0.14)))
        .fixedSize()
    }
}

struct CoreTileView: View {
    let core: CPUCore

    var body: some View {
        let usage = min(1, max(0, core.usage))
        let color = Theme.usageColor(usage)
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(0.055))
            GeometryReader { geo in
                let barHeight = usage > 0.005 ? max(3, geo.size.height * CGFloat(usage)) : 0
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    LinearGradient(colors: [color.opacity(0.24), color.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                        .frame(height: barHeight)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            HStack(spacing: 2) {
                Text(core.shortLabel)
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Text("\(Int((usage * 100).rounded()))%")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary.opacity(0.92))
            }
            .padding(.horizontal, 6)
        }
        .frame(height: 28)
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(color.opacity(usage >= 0.85 ? 0.45 : 0), lineWidth: 1)
        )
    }
}

struct SparklineView: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let points = makePoints(in: geo.size)
            if points.count > 1 {
                ZStack {
                    Path { path in
                        path.move(to: CGPoint(x: points[0].x, y: geo.size.height))
                        for point in points { path.addLine(to: point) }
                        path.addLine(to: CGPoint(x: points[points.count - 1].x, y: geo.size.height))
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            colors: [color.opacity(0.30), color.opacity(0.0)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    Path { path in
                        path.addLines(points)
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .frame(width: 58, height: 18)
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

    var body: some View {
        Image(nsImage: ProcessIconCache.shared.icon(for: process))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: 18, height: 18)
    }
}

struct MemoryTile: View {
    let color: Color
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Circle()
                    .fill(color)
                    .frame(width: 5, height: 5)
                Text(title)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.045)))
    }
}
