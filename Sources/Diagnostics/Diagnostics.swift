import Foundation
import AppKit

enum Diagnostics {
    // MARK: - Dump

    static func dump() {
        let engine = MonitorEngine()
        _ = engine.sample()
        Thread.sleep(forTimeInterval: 2.0)
        let snapshot = engine.sample()
        printSummary(snapshot)
    }

    static func printSummary(_ snapshot: SystemSnapshot) {
        let info = snapshot.systemInfo
        print("== MacPulse 采集自检 ==")
        print("系统: \(info.hostName) · \(info.chipName) · \(info.modelIdentifier) · macOS \(info.osVersion) (\(info.osBuild)) · \(info.coreCount) 核 · \(Format.bytesCompact(info.memoryBytes)) 内存")
        print(String(
            format: "CPU: 总计 %.1f%% (user %.1f%% sys %.1f%% nice %.1f%% idle %.1f%%) 负载 %.2f/%.2f/%.2f 预热=%@",
            snapshot.cpu.totalUsage * 100,
            snapshot.cpu.userUsage * 100,
            snapshot.cpu.systemUsage * 100,
            snapshot.cpu.niceUsage * 100,
            snapshot.cpu.idleUsage * 100,
            snapshot.cpu.loadAverages[0],
            snapshot.cpu.loadAverages[1],
            snapshot.cpu.loadAverages[2],
            snapshot.cpu.isWarmedUp ? "是" : "否"
        ))
        for cluster in snapshot.cpu.clusters {
            let cores = snapshot.cpu.cores
                .filter { $0.clusterID == cluster.id }
                .map { "\($0.shortLabel) \(Int(($0.usage * 100).rounded()))%" }
                .joined(separator: " ")
            print(String(format: "  簇 %@ %@: %d 核 平均 %.1f%% | %@", cluster.displayName, cluster.name, cluster.coreCount, cluster.usage * 100, cores))
        }
        let memory = snapshot.memory
        print("内存: 已用 \(Format.bytes(memory.usedBytes)) / \(Format.bytes(memory.totalBytes)) (\(Format.percent(memory.usedFraction))) · App \(Format.bytes(memory.appBytes)) · 联动 \(Format.bytes(memory.wiredBytes)) · 压缩 \(Format.bytes(memory.compressedBytes)) · 缓存 \(Format.bytes(memory.cachedBytes)) · 空闲 \(Format.bytes(memory.freeBytes)) · 压力 \(memory.pressureLevel.rawValue) (系统空闲 \(memory.freePercent)%)")
        print("交换: \(Format.bytes(memory.swapUsedBytes)) / \(Format.bytesCompact(memory.swapTotalBytes))")
        print("风扇: 可用=\(snapshot.fans.isAvailable ? "是" : "否") 状态=\(snapshot.fans.status) 备注=\(snapshot.fans.note ?? "-") 量程=\(Int(FanSampler.scaleMinRPM))-\(Int(FanSampler.scaleMaxRPM)) RPM")
        for fan in snapshot.fans.fans {
            let current = fan.currentRPM.map { String(format: "%.0f", $0) } ?? "--"
            let low = fan.minRPM.map { String(format: "%.0f", $0) } ?? "--"
            let high = fan.maxRPM.map { String(format: "%.0f", $0) } ?? "--"
            let target = fan.targetRPM.map { String(format: "%.0f", $0) } ?? "--"
            let fraction = fan.speedFraction.map { String(format: "%.1f%%", $0 * 100) } ?? "--"
            print("  \(fan.name): 当前 \(current) RPM · 硬件范围 \(low)-\(high) · 目标 \(target) · 模式 \(fan.mode) · 0-5000 占比 \(fraction)")
        }
        print("CPU 前 5 应用 (100% = 1 核心):")
        if snapshot.processes.byCPU.isEmpty {
            print("  （尚无 CPU 采样）")
        }
        for (index, proc) in snapshot.processes.byCPU.enumerated() {
            print(String(
                format: "  %d. %@ [pid %d, %d 进程, app=%@] CPU %.1f%% · 内存 %@",
                index + 1, proc.name, proc.pid, proc.processCount, proc.bundlePath ?? "-", proc.cpuPercent, Format.bytes(proc.memoryBytes)
            ))
        }
        print("内存前 5 应用:")
        for (index, proc) in snapshot.processes.byMemory.enumerated() {
            print(String(
                format: "  %d. %@ [pid %d, %d 进程] 内存 %@ (%.2f%%) · CPU %.1f%%",
                index + 1, proc.name, proc.pid, proc.processCount, Format.bytes(proc.memoryBytes), proc.memoryPercent * 100, proc.cpuPercent
            ))
        }
    }

    // MARK: - Render

    static func renderPreview(to directory: String) {
        let dir = URL(fileURLWithPath: directory)
        do {
            let snapshot = MockData.snapshot()
            let history = MockData.history()
            try PreviewRenderer.render(snapshot: snapshot, history: history, to: dir.appendingPathComponent("preview-light.png"), colorScheme: .light)
            try PreviewRenderer.render(snapshot: snapshot, history: history, to: dir.appendingPathComponent("preview-dark.png"), colorScheme: .dark)
            print("已生成预览图: \(dir.path)/preview-light.png, preview-dark.png")
        } catch {
            fputs("渲染预览失败: \(error)\n", stderr)
            exitCode = 1
        }
    }

    static func renderVariants(to directory: String) {
        let dir = URL(fileURLWithPath: directory)
        do {
            let history = MockData.history()
            let dualFans = [
                FanInfo(id: 0, name: "风扇 1", currentRPM: 2640, minRPM: 1350, maxRPM: 5349, targetRPM: 2600, mode: "自动", speedFraction: 2640 / FanSampler.scaleMaxRPM),
                FanInfo(id: 1, name: "风扇 2", currentRPM: 3980, minRPM: 1350, maxRPM: 5777, targetRPM: 4000, mode: "手动", speedFraction: 3980 / FanSampler.scaleMaxRPM)
            ]
            let dualSnapshot = MockData.variant(fans: dualFans, pressure: .warning)
            try PreviewRenderer.render(snapshot: dualSnapshot, history: history, to: dir.appendingPathComponent("variant-dual-fan-dark.png"), colorScheme: .dark)
            let noFanSnapshot = MockData.variant(fans: [], pressure: .normal)
            try PreviewRenderer.render(snapshot: noFanSnapshot, history: history, to: dir.appendingPathComponent("variant-nofan-light.png"), colorScheme: .light)
            print("已生成变体预览图: \(dir.path)/variant-dual-fan-dark.png, variant-nofan-light.png")
        } catch {
            fputs("渲染变体失败: \(error)\n", stderr)
            exitCode = 1
        }
    }

    static func renderLive(to directory: String) {
        let dir = URL(fileURLWithPath: directory)
        let engine = MonitorEngine()
        _ = engine.sample()
        Thread.sleep(forTimeInterval: 2.2)
        let first = engine.sample()
        Thread.sleep(forTimeInterval: 1.0)
        let snapshot = engine.sample()
        let history = [
            HistoryPoint(timestamp: first.timestamp, cpu: first.cpu.totalUsage, memory: first.memory.usedFraction, fan: first.fans.fans.first?.speedFraction),
            HistoryPoint(timestamp: snapshot.timestamp, cpu: snapshot.cpu.totalUsage, memory: snapshot.memory.usedFraction, fan: snapshot.fans.fans.first?.speedFraction)
        ]
        do {
            try PreviewRenderer.render(snapshot: snapshot, history: history, to: dir.appendingPathComponent("live-dark.png"), colorScheme: .dark)
            try PreviewRenderer.render(snapshot: snapshot, history: history, to: dir.appendingPathComponent("live-light.png"), colorScheme: .light)
            print("已生成实时界面图: \(dir.path)/live-dark.png, live-light.png")
        } catch {
            fputs("渲染实时界面图失败: \(error)\n", stderr)
            exitCode = 1
        }
    }

    // MARK: - Render Status Bar

    static func renderStatusBar(to directory: String) {
        let dir = URL(fileURLWithPath: directory)
        do {
            try renderStatusBarStrip(dark: false, url: dir.appendingPathComponent("statusbar-light.png"))
            try renderStatusBarStrip(dark: true, url: dir.appendingPathComponent("statusbar-dark.png"))
            print("已生成菜单栏预览图: \(dir.path)/statusbar-light.png, statusbar-dark.png")
        } catch {
            fputs("渲染菜单栏预览失败: \(error)\n", stderr)
            exitCode = 1
        }
    }

    private static func renderStatusBarStrip(dark: Bool, url: URL) throws {
        let samples: [(cpu: Double, memory: Double, pressure: PressureLevel, fan: Double)] = [
            (0.06, 0.30, .normal, 0.00),
            (0.42, 0.62, .normal, 0.38),
            (0.78, 0.82, .warning, 0.70),
            (0.96, 0.94, .critical, 1.00)
        ]
        let itemWidth = StatusBarMetricsView.preferredWidth
        let itemHeight: CGFloat = 24
        let padding: CGFloat = 14
        let top: CGFloat = 12
        let captionHeight: CGFloat = 15
        let captionAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .medium)
        ]
        let captions: [String] = samples.map { sample in
            var caption = String(format: "CPU %.0f%% · 内存 %.0f%% · 风扇 %.0f%%", sample.cpu * 100, sample.memory * 100, sample.fan * 100)
            if sample.pressure != .normal {
                caption += " · \(sample.pressure.title)"
            }
            return caption
        }
        let captionSizes = captions.map { ($0 as NSString).size(withAttributes: captionAttributes) }
        let columnWidth = max(itemWidth + 28, (captionSizes.map { $0.width }.max() ?? 0) + 22)
        let width = padding * 2 + columnWidth * CGFloat(samples.count)
        let height = top * 2 + itemHeight + 4 + captionHeight
        let scale: CGFloat = 2
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(width * scale),
            pixelsHigh: Int(height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw NSError(domain: "Diagnostics", code: 11, userInfo: [NSLocalizedDescriptionKey: "无法创建位图"])
        }
        rep.size = CGSize(width: width, height: height)

        NSGraphicsContext.saveGraphicsState()
        if let context = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = context
            let background = dark
                ? NSColor(srgbRed: 0.145, green: 0.15, blue: 0.16, alpha: 1)
                : NSColor(srgbRed: 0.92, green: 0.92, blue: 0.935, alpha: 1)
            background.setFill()
            NSBezierPath(rect: CGRect(x: 0, y: 0, width: width, height: height)).fill()

            let captionColor = dark
                ? NSColor.white.withAlphaComponent(0.62)
                : NSColor.black.withAlphaComponent(0.62)

            for (index, sample) in samples.enumerated() {
                let columnX = padding + CGFloat(index) * columnWidth
                let itemX = columnX + (columnWidth - itemWidth) / 2
                let itemY = top + captionHeight + 4
                if let image = StatusBarMetricsView.renderImage(
                    width: itemWidth,
                    height: itemHeight,
                    cpu: sample.cpu,
                    memory: sample.memory,
                    pressure: sample.pressure,
                    beatPhase: 0,
                    fanFraction: sample.fan,
                    fanAvailable: true,
                    fanAngle: 0.35 + CGFloat(index) * 0.42,
                    dark: dark
                ) {
                    image.draw(in: NSRect(x: itemX, y: itemY, width: itemWidth, height: itemHeight))
                }
                var attributes = captionAttributes
                attributes[.foregroundColor] = captionColor
                let attributed = NSAttributedString(string: captions[index], attributes: attributes)
                let textSize = captionSizes[index]
                attributed.draw(at: NSPoint(x: columnX + (columnWidth - textSize.width) / 2, y: top + 2))
            }
            context.flushGraphics()
        }
        NSGraphicsContext.restoreGraphicsState()

        guard let data = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "Diagnostics", code: 12, userInfo: [NSLocalizedDescriptionKey: "PNG 编码失败"])
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    static var exitCode: Int32 = 0
}
