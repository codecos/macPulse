import SwiftUI
import AppKit

/// 原生风格的状态面板：毛玻璃底 + 细分隔线分区，无卡片、无彩色渐变。
struct DashboardView: View {
    @ObservedObject var store: MonitorStore
    var usesEffectBackdrop: Bool = true

    var body: some View {
        let snapshot = store.snapshot
        VStack(alignment: .leading, spacing: 0) {
            MetricsRow(cpu: snapshot.cpu, memory: snapshot.memory, fans: snapshot.fans, animation: store.panelAnimation)
                .padding(.horizontal, DashboardMetrics.horizontalPadding)
                .padding(.top, 14)
                .padding(.bottom, 12)

            Hairline()

            CoresSection(cpu: snapshot.cpu)
                .padding(.horizontal, DashboardMetrics.horizontalPadding)
                .padding(.vertical, 12)

            Hairline()

            MemorySection(memory: snapshot.memory)
                .padding(.horizontal, DashboardMetrics.horizontalPadding)
                .padding(.vertical, 12)

            Hairline()

            AppsSection(
                store: store,
                cpuApps: snapshot.processes.byCPU,
                memoryApps: snapshot.processes.byMemory,
                isWarm: snapshot.processes.isCPUSampled
            )
            .padding(.horizontal, DashboardMetrics.horizontalPadding)
            .padding(.top, 12)

            Spacer(minLength: 0)
            FooterBar(store: store)
        }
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

// MARK: - Top Metrics Row（点开面板后：CPU=心跳波形，内存=水箱，风扇=旋转扇叶）

private struct MetricsRow: View {
    let cpu: CPUStats
    let memory: MemoryStats
    let fans: FanStats
    @ObservedObject var animation: PanelAnimationModel

    private var isPassive: Bool { fans.status == FanSampler.passiveStatus }
    private var hasFan: Bool { fans.isAvailable && !isPassive }

    private var fanValue: String {
        guard fans.isAvailable else { return "--" }
        if isPassive { return "0" }
        return fans.fans.first?.currentRPM.map { String(format: "%.0f", $0) } ?? "--"
    }

    private var fanCaption: String {
        guard fans.isAvailable, let fan = fans.fans.first else { return fans.status }
        if isPassive { return FanSampler.passiveStatus }
        return "\(fan.mode) · \(fans.status)"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            column(title: "CPU") {
                Text(cpu.isWarmedUp ? Format.percent(cpu.totalUsage) : "--")
                    .font(.system(size: 16, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } visual: {
                HeartbeatTrace(animation: animation)
                    .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 52)
                    .clipped()
            } caption: {
                Text(cpuCaption)
                    .font(.system(size: 10, weight: .regular))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .help(cpuHelp)

            verticalRule

            column(title: "内存") {
                Text(Format.percent(memory.usedFraction))
                    .font(.system(size: 16, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } visual: {
                WaterTankView(animation: animation, color: memory.pressureLevel.waterColor)
                    .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 52, alignment: .leading)
            } caption: {
                Text("\(Format.bytesCompact(memory.usedBytes)) / \(Format.bytesCompact(memory.totalBytes))")
                    .font(.system(size: 10, weight: .regular))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .help("已用 \(Format.bytes(memory.usedBytes)) / \(Format.bytes(memory.totalBytes)) · 压力 \(memory.pressureLevel.title)")

            verticalRule

            column(title: "风扇") {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(fanValue)
                        .font(.system(size: 16, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("RPM")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            } visual: {
                SpinningFanView(animation: animation, spinning: hasFan)
                    .frame(width: 44, height: 44)
                    .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 52, alignment: .center)
            } caption: {
                Text(fanCaption)
                    .font(.system(size: 10, weight: .regular))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .help(fanHelp)
        }
    }

    private func column<Value: View, Visual: View, Caption: View>(
        title: String,
        @ViewBuilder value: () -> Value,
        @ViewBuilder visual: () -> Visual,
        @ViewBuilder caption: () -> Caption
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 2)
                value()
            }
            .frame(height: 18)
            visual()
            caption()
                .frame(height: 12, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var verticalRule: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(width: 1, height: 78)
            .padding(.horizontal, 12)
            .padding(.top, 2)
    }

    private var cpuCaption: String {
        guard cpu.isWarmedUp, cpu.loadAverages.count == 3 else { return "采样中" }
        return String(format: "负载 %.2f", cpu.loadAverages[0])
    }

    private var cpuHelp: String {
        guard cpu.loadAverages.count == 3 else { return "CPU 使用率" }
        return String(format: "负载：1 分钟 %.2f · 5 分钟 %.2f · 15 分钟 %.2f", cpu.loadAverages[0], cpu.loadAverages[1], cpu.loadAverages[2])
    }

    private var fanHelp: String {
        guard fans.isAvailable, let fan = fans.fans.first else { return "风扇不可用" }
        if isPassive { return "被动散热（无风扇）" }
        var parts: [String] = []
        if let rpm = fan.currentRPM { parts.append(String(format: "%.0f RPM", rpm)) }
        parts.append("模式 \(fan.mode)")
        if let target = fan.targetRPM { parts.append(String(format: "目标 %.0f RPM", target)) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Heartbeat Trace (CPU)

/// 平滑 ECG 波形（P-QRS-T）：相位由动画模型连续累积，CPU 越高心跳越快、振幅越大。
private struct HeartbeatTrace: View {
    @ObservedObject var animation: PanelAnimationModel

    /// 每个心动周期占用的宽度（pt）；固定宽度只改变心率，波形不会被拉伸抖动
    private static let beatWidth: CGFloat = 46

    var body: some View {
        let cpu = min(1, max(0, animation.state.cpu))
        let color = Theme.loadColor(cpu)
        Canvas { context, size in
            Self.draw(&context, size: size, cpu: cpu, phase: animation.state.beatPhase, color: color)
        }
    }

    private static func draw(_ context: inout GraphicsContext, size: CGSize, cpu: Double, phase: Double, color: Color) {
        guard size.width > 8, size.height > 8 else { return }
        let midY = size.height * 0.60
        let amplitude = size.height * 0.50 * CGFloat(0.55 + 0.45 * sqrt(cpu))
        let beatWidth = Self.beatWidth

        var path = Path()
        var x: CGFloat = 0
        var started = false
        while x <= size.width + 0.2 {
            let t = Double(x / beatWidth) + phase
            let y = midY - CGFloat(ECGShape.value(at: t)) * amplitude
            if started {
                path.addLine(to: CGPoint(x: x, y: y))
            } else {
                path.move(to: CGPoint(x: x, y: y))
                started = true
            }
            x += 0.35
        }
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
    }
}

// MARK: - Water Tank (Memory)

/// 水槽：占满整列的宽水槽（无外框），水位高度由平滑后的内存占用驱动，水面按随机波形起伏，颜色随内存压力变化。
private struct WaterTankView: View {
    @ObservedObject var animation: PanelAnimationModel
    let color: Color

    var body: some View {
        let fraction = min(1, max(0, animation.state.memory))
        let wavePhase = animation.state.wavePhase
        Canvas { context, size in
            Self.draw(&context, size: size, fraction: fraction, color: color, wavePhase: wavePhase)
        }
    }

    private static func draw(_ context: inout GraphicsContext, size: CGSize, fraction: Double, color: Color, wavePhase: Double) {
        guard size.height > 8, size.width > 8 else { return }
        // 水槽占满整列宽度：只画水体本身（无底槽填充、无外框），水面以上直接露出面板背景
        let tankRect = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        let corner: CGFloat = 6
        let shape = Path(roundedRect: tankRect, cornerRadius: corner)

        var waterContext = context
        waterContext.clip(to: shape)

        let clamped = CGFloat(fraction)
        let levelY = tankRect.maxY - tankRect.height * clamped

        if clamped > 0.002 {
            let waveAmplitude: CGFloat = 1.6
            // 水面沿随机波形起伏，水体填充跟随水面轮廓
            var surfaceLine = Path()
            var x = tankRect.minX
            surfaceLine.move(to: CGPoint(x: x, y: levelY + WaterWave.offset(x: 0, time: wavePhase, amplitude: waveAmplitude)))
            while x <= tankRect.maxX + 0.001 {
                let y = levelY + WaterWave.offset(x: x - tankRect.minX, time: wavePhase, amplitude: waveAmplitude)
                surfaceLine.addLine(to: CGPoint(x: x, y: y))
                x += 1
            }

            var waterBody = surfaceLine
            waterBody.addLine(to: CGPoint(x: tankRect.maxX, y: tankRect.maxY + 2))
            waterBody.addLine(to: CGPoint(x: tankRect.minX, y: tankRect.maxY + 2))
            waterBody.closeSubpath()
            waterContext.fill(
                waterBody,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.86), color.opacity(0.40)]),
                    startPoint: CGPoint(x: 0, y: levelY - waveAmplitude),
                    endPoint: CGPoint(x: 0, y: tankRect.maxY)
                )
            )
            waterContext.stroke(surfaceLine, with: .color(color), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        }
    }
}

// MARK: - Spinning Fan

/// 四叶风扇：几何严格 4 重对称，绕真实圆心旋转；角速度由动画模型平滑积分得到。
private struct SpinningFanView: View {
    @ObservedObject var animation: PanelAnimationModel
    let spinning: Bool

    private static let restingAngle: CGFloat = -0.60

    var body: some View {
        let fraction = min(1, max(0, animation.state.fan))
        FanBladeShape()
            .fill(spinning ? Theme.loadColor(fraction) : Color.secondary.opacity(0.55))
            .rotationEffect(.radians(spinning ? CGFloat(animation.state.fanAngle) : Self.restingAngle))
    }
}

/// 单个叶片绕圆心按 90° 复制 4 份，外加圆形轴心——严格 4 重对称，旋转不产生位移。
private struct FanBladeShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()

        func point(_ x: CGFloat, _ y: CGFloat, rotation: CGFloat) -> CGPoint {
            let cosA = cos(rotation)
            let sinA = sin(rotation)
            let rx = x * cosA - y * sinA
            let ry = x * sinA + y * cosA
            return CGPoint(x: center.x + rx * radius, y: center.y + ry * radius)
        }

        for index in 0..<4 {
            let rotation = CGFloat(index) * .pi / 2
            path.move(to: point(0.00, 0.26, rotation: rotation))
            path.addCurve(to: point(0.40, 0.62, rotation: rotation),
                          control1: point(0.28, 0.28, rotation: rotation),
                          control2: point(0.42, 0.44, rotation: rotation))
            path.addCurve(to: point(0.26, 0.98, rotation: rotation),
                          control1: point(0.39, 0.78, rotation: rotation),
                          control2: point(0.35, 0.94, rotation: rotation))
            path.addCurve(to: point(0.03, 0.82, rotation: rotation),
                          control1: point(0.16, 1.02, rotation: rotation),
                          control2: point(0.07, 0.93, rotation: rotation))
            path.addCurve(to: point(-0.06, 0.52, rotation: rotation),
                          control1: point(-0.02, 0.71, rotation: rotation),
                          control2: point(-0.07, 0.61, rotation: rotation))
            path.addCurve(to: point(0.00, 0.26, rotation: rotation),
                          control1: point(-0.05, 0.42, rotation: rotation),
                          control2: point(-0.03, 0.31, rotation: rotation))
            path.closeSubpath()
        }

        let hub = radius * 0.24
        path.addEllipse(in: CGRect(x: center.x - hub, y: center.y - hub, width: hub * 2, height: hub * 2))
        return path
    }
}

// MARK: - CPU Cores

private struct CoresSection: View {
    let cpu: CPUStats

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "处理器核心", trailing: "\(cpu.cores.count) 核")
            HStack(spacing: 2) {
                ForEach(Array(cpu.clusters.enumerated()), id: \.element.id) { index, cluster in
                    if index > 0 {
                        Color.clear.frame(width: 6)
                    }
                    ForEach(cpu.cores.filter { $0.clusterID == cluster.id }) { core in
                        CoreBar(core: core)
                    }
                }
            }
            .frame(height: 22)
        }
        .help("每个竖条对应一个核心，高度与颜色表示当前占用；悬停可查看具体数值")
    }
}

private struct CoreBar: View {
    let core: CPUCore

    var body: some View {
        let usage = min(1, max(0, core.usage))
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Theme.barTrack)
                if usage > 0.004 {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(Theme.loadColor(usage))
                        .frame(height: max(2, geo.size.height * CGFloat(usage)))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .help("\(core.shortLabel)  \(Int((usage * 100).rounded()))%")
    }
}

// MARK: - Memory

private struct MemorySection: View {
    let memory: MemoryStats

    private var legend: [(label: String, color: Color, value: String)] {
        [
            ("App", Theme.appMemory, Format.bytesCompact(memory.appBytes)),
            ("联动", Theme.wiredMemory, Format.bytesCompact(memory.wiredBytes)),
            ("压缩", Theme.compressedMemory, Format.bytesCompact(memory.compressedBytes)),
            ("缓存", Theme.cachedMemory, Format.bytesCompact(memory.cachedBytes))
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "内存分布", trailing: memory.pressureLevel.title, trailingColor: memory.pressureLevel.color)
            MemoryBar(memory: memory)
                .frame(height: 6)
            HStack(spacing: 0) {
                ForEach(Array(legend.enumerated()), id: \.offset) { _, item in
                    HStack(spacing: 4) {
                        Circle()
                            .fill(item.color)
                            .frame(width: 5, height: 5)
                        Text(item.label)
                            .foregroundStyle(.secondary)
                        Text(item.value)
                            .monospacedDigit()
                            .foregroundStyle(.primary.opacity(0.82))
                    }
                    .font(.system(size: 10, weight: .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(height: 12)
        }
        .help("交换空间 \(Format.bytes(memory.swapUsedBytes)) / \(Format.bytesCompact(memory.swapTotalBytes)) · 系统空闲 \(memory.freePercent)%")
    }
}

private struct MemoryBar: View {
    let memory: MemoryStats

    var body: some View {
        GeometryReader { geo in
            let total = max(1.0, Double(memory.totalBytes))
            let raw: [(color: Color, fraction: Double)] = [
                (Theme.appMemory, Double(memory.appBytes) / total),
                (Theme.wiredMemory, Double(memory.wiredBytes) / total),
                (Theme.compressedMemory, Double(memory.compressedBytes) / total),
                (Theme.cachedMemory, Double(memory.cachedBytes) / total)
            ]
            let used = raw.reduce(0.0) { $0 + $1.fraction }
            let segments = raw.filter { $0.fraction > 0.001 } + [(color: Theme.freeMemory, fraction: max(0, 1 - used))]
            let spacing: CGFloat = 1.5
            let gaps = CGFloat(max(0, segments.count - 1)) * spacing
            let available = max(0, geo.size.width - gaps)
            HStack(spacing: spacing) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(segment.color)
                        .frame(width: max(1.5, available * CGFloat(max(0, segment.fraction))))
                }
            }
            .frame(width: geo.size.width, alignment: .leading)
        }
    }
}

// MARK: - Apps

private struct AppsSection: View {
    @ObservedObject var store: MonitorStore
    let cpuApps: [ProcessStat]
    let memoryApps: [ProcessStat]
    let isWarm: Bool

    private var metric: TopAppsMetric { store.topAppsMetric }

    private var processes: [ProcessStat] {
        metric == .cpu ? cpuApps : memoryApps
    }

    private var maxValue: Double {
        switch metric {
        case .cpu: return processes.map { $0.cpuPercent }.max() ?? 1
        case .memory: return processes.map { Double($0.memoryBytes) }.max() ?? 1
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Text("应用")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                metricControl
            }
            .frame(height: 18)

            if processes.isEmpty {
                Text(isWarm ? "暂无活动" : "正在采样…")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 72)
            } else {
                VStack(spacing: 1) {
                    ForEach(Array(processes.enumerated()), id: \.element.id) { _, process in
                        AppRow(process: process, metric: metric, maxValue: maxValue)
                    }
                }
                .padding(.top, 6)
            }
        }
    }

    private var metricControl: some View {
        HStack(spacing: 1) {
            ForEach([TopAppsMetric.cpu, TopAppsMetric.memory], id: \.self) { item in
                let selected = metric == item
                Button {
                    store.topAppsMetric = item
                } label: {
                    Text(item == .cpu ? "CPU" : "内存")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(selected ? Color.primary : Color.secondary)
                        .padding(.horizontal, 8)
                        .frame(height: 18)
                        .background(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .fill(selected ? Color.primary.opacity(0.11) : Color.clear)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(1.5)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.055))
        )
    }
}

private struct AppRow: View {
    let process: ProcessStat
    let metric: TopAppsMetric
    let maxValue: Double

    private var rawValue: Double {
        switch metric {
        case .cpu: return process.cpuPercent
        case .memory: return Double(process.memoryBytes)
        }
    }

    private var fraction: Double {
        maxValue > 0 ? min(1, max(0, rawValue / maxValue)) : 0
    }

    private var valueText: String {
        switch metric {
        case .cpu: return String(format: "%.1f%%", process.cpuPercent)
        case .memory: return Format.bytes(process.memoryBytes)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                ProcessIconView(process: process, size: 16)
                Text(process.name)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.primary.opacity(0.92))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 6)
                Text(valueText)
                    .font(.system(size: 11.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.primary.opacity(0.9))
                    .fixedSize()
            }
            .frame(height: 23)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.05))
                    Capsule()
                        .fill(Theme.accent.opacity(0.85))
                        .frame(width: max(fraction > 0.001 ? 2 : 0, geo.size.width * CGFloat(fraction)))
                }
            }
            .frame(height: 2)
            .padding(.leading, 24)
        }
        .help(tooltip)
    }

    private var tooltip: String {
        switch metric {
        case .cpu:
            return String(format: "%@ · CPU %.1f%%（100%% = 1 核心）· 内存 %@ · %d 进程", process.name, process.cpuPercent, Format.bytes(process.memoryBytes), process.processCount)
        case .memory:
            return String(format: "%@ · 内存 %@（%.2f%%）· CPU %.1f%% · %d 进程", process.name, Format.bytes(process.memoryBytes), process.memoryPercent * 100, process.cpuPercent, process.processCount)
        }
    }
}

// MARK: - Footer

private struct FooterBar: View {
    @ObservedObject var store: MonitorStore

    var body: some View {
        HStack(spacing: 2) {
            Text("MacPulse")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.tertiary)
            Spacer(minLength: 4)

            Menu {
                ForEach(store.intervals, id: \.self) { seconds in
                    Toggle("每 \(Int(seconds)) 秒", isOn: Binding(
                        get: { abs(store.refreshInterval - seconds) < 0.01 },
                        set: { enabled in
                            if enabled { store.setInterval(seconds) }
                        }
                    ))
                }
                Divider()
                Toggle("开机自动启动", isOn: Binding(
                    get: { store.launchAtLogin },
                    set: { enabled in
                        if store.launchAtLoginNeedsApproval {
                            LaunchAtLogin.openLoginItemsSettings()
                        } else {
                            store.setLaunchAtLogin(enabled)
                        }
                    }
                ))
            } label: {
                icon("clock")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("刷新间隔：每 \(Int(store.refreshInterval)) 秒 · 开机自动启动：\(store.launchAtLogin ? "已开启" : "未开启")")

            Button {
                store.refresh()
            } label: {
                icon("arrow.clockwise")
            }
            .buttonStyle(.plain)
            .help("立即刷新（⌘R）")
            .keyboardShortcut("r", modifiers: .command)

            Button {
                NSApp.terminate(nil)
            } label: {
                icon("power")
            }
            .buttonStyle(.plain)
            .help("退出 MacPulse（⌘Q）")
            .keyboardShortcut("q", modifiers: .command)
        }
        .padding(.leading, DashboardMetrics.horizontalPadding)
        .padding(.trailing, 10)
        .padding(.bottom, 8)
        .padding(.top, 4)
        .frame(height: 34)
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 11, weight: .regular))
            .foregroundStyle(.secondary)
            .frame(width: 26, height: 22)
            .contentShape(Rectangle())
    }
}
