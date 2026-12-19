import SwiftUI

struct MemoryCardView: View {
    let memory: MemoryStats

    private let tileColumns = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "memorychip")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.appMemory)
                Text("内存")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                StatusBadge(text: memory.pressureLevel.title, color: memory.pressureLevel.color)
            }
            .frame(height: 18)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Format.percent(memory.usedFraction))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(memory.pressureLevel.color)
                Text(usageText)
                    .help("已用内存 / 物理内存总量")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(.top, 3)
            .frame(height: 28)

            MemoryBarView(memory: memory)
                .frame(height: 8)
                .padding(.top, 3)

            LazyVGrid(columns: tileColumns, spacing: 5) {
                MemoryTile(color: Theme.appMemory, title: "App", value: Format.bytes(memory.appBytes))
                MemoryTile(color: Theme.wiredMemory, title: "联动", value: Format.bytes(memory.wiredBytes))
                MemoryTile(color: Theme.compressedMemory, title: "压缩", value: Format.bytes(memory.compressedBytes))
                MemoryTile(color: Theme.cachedMemory, title: "缓存", value: Format.bytes(memory.cachedBytes))
            }
            .padding(.top, 8)

            Spacer(minLength: 0)

            swapRow
                .frame(height: 14)
        }
    }

    private var usageText: String {
        "\(Format.bytesCompact(memory.usedBytes)) / \(Format.bytesCompact(memory.totalBytes))"
    }

    private var swapRow: some View {
        HStack(spacing: 5) {
            Text("交换")
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.secondary)
                .fixedSize()
            GeometryReader { geo in
                let fraction = memory.swapFraction
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(fraction > 0.6 ? Theme.usageColor(fraction) : Theme.compressedMemory)
                        .frame(width: max(fraction > 0.001 ? 2 : 0, geo.size.width * CGFloat(fraction)))
                }
            }
            .frame(height: 3.5)
            Text(swapText)
                .font(.system(size: 9.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .help("交换空间（Swap）已使用 / 总量")
    }

    private var swapText: String {
        if memory.swapTotalBytes == 0 { return "无" }
        return "\(Format.bytes(memory.swapUsedBytes)) / \(Format.bytesCompact(memory.swapTotalBytes))"
    }
}

struct MemoryBarView: View {
    let memory: MemoryStats

    var body: some View {
        GeometryReader { geo in
            let total = max(1.0, Double(memory.totalBytes))
            let rawSegments: [(color: Color, fraction: Double, opacity: Double)] = [
                (Theme.appMemory, Double(memory.appBytes) / total, 0.95),
                (Theme.wiredMemory, Double(memory.wiredBytes) / total, 0.95),
                (Theme.compressedMemory, Double(memory.compressedBytes) / total, 0.95),
                (Theme.cachedMemory, Double(memory.cachedBytes) / total, 0.85)
            ]
            let usedFractions = rawSegments.reduce(0.0) { $0 + $1.fraction }
            let segments = rawSegments.filter { $0.fraction > 0.001 }
                + [(color: Theme.freeMemory, fraction: max(0, 1 - usedFractions), opacity: 1.0)]
            let spacing: CGFloat = 2
            let gaps = CGFloat(max(0, segments.count - 1)) * spacing
            let available = max(0, geo.size.width - gaps)
            HStack(spacing: spacing) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    Capsule()
                        .fill(segment.color.opacity(segment.opacity))
                        .frame(width: max(1.5, available * CGFloat(max(0, segment.fraction))))
                }
            }
            .frame(width: geo.size.width, alignment: .leading)
        }
    }
}
