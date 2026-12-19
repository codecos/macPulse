import SwiftUI

struct CPUCardView: View {
    let cpu: CPUStats
    let history: [HistoryPoint]

    private let columns = Array(repeating: GridItem(.flexible(minimum: 30), spacing: 5), count: 6)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ForEach(Array(cpu.clusters.enumerated()), id: \.element.id) { index, cluster in
                VStack(alignment: .leading, spacing: 5) {
                    clusterHeader(cluster)
                    LazyVGrid(columns: columns, spacing: 5) {
                        ForEach(cores(for: cluster)) { core in
                            CoreTileView(core: core)
                        }
                    }
                }
                .padding(.top, index == 0 ? 6 : 9)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "cpu")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.accent)
            Text("CPU")
                .font(.system(size: 12.5, weight: .semibold))
            if cpu.isWarmedUp {
                Text(Format.percent(cpu.totalUsage))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.usageColor(cpu.totalUsage))
                    .contentTransition(.numericText())
                if history.count > 1 {
                    SparklineView(values: history.map { $0.cpu }, color: Theme.usageColor(cpu.totalUsage))
                        .padding(.leading, 4)
                        .offset(y: 3)
                }
            } else {
                Text("采样中…")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if cpu.loadAverages.count == 3 {
                Text(String(format: "负载 %.2f", cpu.loadAverages[0]))
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .help(String(format: "系统平均负载：1 分钟 %.2f · 5 分钟 %.2f · 15 分钟 %.2f", cpu.loadAverages[0], cpu.loadAverages[1], cpu.loadAverages[2]))
            }
        }
        .frame(height: 24)
    }

    private func clusterHeader(_ cluster: CPUCluster) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(Theme.clusterColor(cluster.kind))
                .frame(width: 6, height: 6)
            Text(cluster.displayName)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.85))
            Text("\(cluster.coreCount) 核")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.tertiary)
            Spacer(minLength: 4)
            Text("\(Int((cluster.usage * 100).rounded()))%")
                .font(.system(size: 10, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.usageColor(cluster.usage))
        }
        .frame(height: 13)
    }

    private func cores(for cluster: CPUCluster) -> [CPUCore] {
        cpu.cores.filter { $0.clusterID == cluster.id }
    }
}
