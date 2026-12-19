import SwiftUI

struct TopAppsCardView: View {
    enum Metric {
        case cpu
        case memory
    }

    let title: String
    let icon: String
    let tint: Color
    let processes: [ProcessStat]
    let metric: Metric
    let isWarm: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: 4)
            }
            .frame(height: 18)
            .help(metric == .cpu ? "按应用聚合，100% = 1 个核心" : "按应用聚合的物理内存占用，占总物理内存比例")

            if processes.isEmpty {
                emptyState
            } else {
                VStack(spacing: 7) {
                    ForEach(Array(processes.enumerated()), id: \.element.id) { index, process in
                        ProcessRow(
                            rank: index + 1,
                            process: process,
                            metric: metric,
                            maxValue: topValue,
                            tint: tint
                        )
                    }
                }
                .padding(.top, 8)
                Spacer(minLength: 0)
            }
        }
    }

    private var topValue: Double {
        switch metric {
        case .cpu:
            return processes.map { $0.cpuPercent }.max() ?? 1
        case .memory:
            return processes.map { Double($0.memoryBytes) }.max() ?? 1
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Spacer(minLength: 0)
            if isWarm {
                Text("暂无活动")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
                    .controlSize(.small)
                Text("正在采样…")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }
}

struct ProcessRow: View {
    let rank: Int
    let process: ProcessStat
    let metric: TopAppsCardView.Metric
    let maxValue: Double
    let tint: Color

    var body: some View {
        let value = rawValue
        let fraction = maxValue > 0 ? min(1, max(0, value / maxValue)) : 0
        HStack(spacing: 6) {
            Text("\(rank)")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(rank == 1 ? tint : Color.secondary)
                .frame(width: 10, alignment: .center)
            ProcessIconView(process: process)
                .frame(width: 18, height: 18)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(process.name)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(1)
                    if process.processCount > 1 {
                        Text("×\(process.processCount)")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .fixedSize()
                    }
                    Spacer(minLength: 2)
                    Text(valueText)
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary.opacity(0.92))
                        .fixedSize()
                }
                .frame(height: 14)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.07))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [tint.opacity(0.5), tint],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(fraction > 0.001 ? 3 : 0, geo.size.width * CGFloat(fraction)))
                    }
                }
                .frame(height: 3.5)
            }
        }
        .help(tooltip)
    }

    private var rawValue: Double {
        switch metric {
        case .cpu: return process.cpuPercent
        case .memory: return Double(process.memoryBytes)
        }
    }

    private var valueText: String {
        switch metric {
        case .cpu:
            return String(format: "%.1f%%", process.cpuPercent)
        case .memory:
            return Format.bytes(process.memoryBytes)
        }
    }

    private var tooltip: String {
        switch metric {
        case .cpu:
            return String(format: "%@ · CPU %.1f%%（100%% = 1 个核心）· 内存 %@", process.name, process.cpuPercent, Format.bytes(process.memoryBytes))
        case .memory:
            return String(format: "%@ · 内存 %@（%.2f%%）· CPU %.1f%%", process.name, Format.bytes(process.memoryBytes), process.memoryPercent * 100, process.cpuPercent)
        }
    }
}
