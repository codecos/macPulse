import SwiftUI
import AppKit

struct DashboardView: View {
    @ObservedObject var store: MonitorStore
    var usesEffectBackdrop: Bool = true

    var body: some View {
        let snapshot = store.snapshot
        VStack(spacing: 0) {
            HeaderView(snapshot: snapshot)
            Spacer().frame(height: 10)

            CPUCardView(cpu: snapshot.cpu, history: store.history)
                .dashboardCard()

            Spacer().frame(height: 10)

            HStack(alignment: .top, spacing: 10) {
                TopAppsCardView(
                    title: "CPU 前 5",
                    icon: "flame.fill",
                    tint: Theme.cpuTint,
                    processes: snapshot.processes.byCPU,
                    metric: .cpu,
                    isWarm: snapshot.processes.isCPUSampled
                )
                .dashboardCard(height: DashboardMetrics.topRowContentHeight)

                TopAppsCardView(
                    title: "内存前 5",
                    icon: "square.stack.3d.up.fill",
                    tint: Theme.appMemory,
                    processes: snapshot.processes.byMemory,
                    metric: .memory,
                    isWarm: true
                )
                .dashboardCard(height: DashboardMetrics.topRowContentHeight)
            }

            Spacer().frame(height: 10)

            HStack(alignment: .top, spacing: 10) {
                MemoryCardView(memory: snapshot.memory)
                    .dashboardCard(height: DashboardMetrics.bottomRowContentHeight)
                FanCardView(fans: snapshot.fans)
                    .dashboardCard(height: DashboardMetrics.bottomRowContentHeight)
            }

            Spacer(minLength: 6)
            FooterView(store: store)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .frame(width: DashboardMetrics.width, height: DashboardMetrics.height, alignment: .top)
        .background(backdrop)
    }

    @ViewBuilder
    private var backdrop: some View {
        if usesEffectBackdrop {
            PopoverEffectView()
                .ignoresSafeArea()
        } else {
            Color.clear
        }
    }
}

struct HeaderView: View {
    let snapshot: SystemSnapshot

    var body: some View {
        HStack(spacing: 10) {
            AppGlyph()
            VStack(alignment: .leading, spacing: 2) {
                Text("MacPulse")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
        }
        .frame(height: 36)
    }

    private var subtitle: String {
        let info = snapshot.systemInfo
        let chip = info.chipName.replacingOccurrences(of: "Apple ", with: "")
        return "\(chip) · \(info.coreCount) 核 · macOS \(info.osVersion)"
    }
}

struct FooterView: View {
    @ObservedObject var store: MonitorStore

    var body: some View {
        HStack(spacing: 6) {
            Menu {
                ForEach(store.intervals, id: \.self) { seconds in
                    Button {
                        store.setInterval(seconds)
                    } label: {
                        if abs(store.refreshInterval - seconds) < 0.01 {
                            Label("每 \(Int(seconds)) 秒", systemImage: "checkmark")
                        } else {
                            Text("每 \(Int(seconds)) 秒")
                        }
                    }
                }
            } label: {
                chipLabel(icon: "clock.arrow.circlepath", text: "每 \(Int(store.refreshInterval)) 秒")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()

            Spacer(minLength: 4)

            Button {
                store.refresh()
            } label: {
                chipLabel(icon: "arrow.clockwise", text: "刷新")
            }
            .buttonStyle(.plain)
            .help("立即刷新（⌘R）")
            .keyboardShortcut("r", modifiers: .command)

            Button {
                NSApp.terminate(nil)
            } label: {
                chipLabel(icon: "power", text: "退出")
            }
            .buttonStyle(.plain)
            .help("退出 MacPulse（⌘Q）")
            .keyboardShortcut("q", modifiers: .command)
        }
        .frame(height: 22)
    }

    private func chipLabel(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .font(.system(size: 10.5, weight: .medium))
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.primary.opacity(0.055)))
        .contentShape(Capsule())
    }
}
