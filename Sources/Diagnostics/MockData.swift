import Foundation

enum MockData {
    private static let gib: UInt64 = 1_073_741_824
    private static let mib: UInt64 = 1_048_576

    static let systemInfo = SystemInfo(
        hostName: "Mac-mini",
        modelIdentifier: "Mac17,16",
        chipName: "Apple M5 Pro",
        osVersion: "27.3",
        osBuild: "26C62",
        coreCount: 18,
        memoryBytes: 64 * gib
    )

    static func snapshot(timestamp: Date = Date()) -> SystemSnapshot {
        let superUsage: [Double] = [0.72, 0.58, 0.44, 0.31, 0.18, 0.08]
        let perfUsage: [Double] = [0.36, 0.29, 0.24, 0.19, 0.15, 0.11, 0.08, 0.05, 0.03, 0.02, 0.01, 0.01]

        var cores: [CPUCore] = []
        for (offset, usage) in superUsage.enumerated() {
            cores.append(CPUCore(id: offset, index: offset, clusterID: "perflevel0", clusterKind: .superCore, clusterIndex: offset, usage: usage))
        }
        for (offset, usage) in perfUsage.enumerated() {
            let index = superUsage.count + offset
            cores.append(CPUCore(id: index, index: index, clusterID: "perflevel1", clusterKind: .performance, clusterIndex: offset, usage: usage))
        }
        let superAverage = superUsage.reduce(0, +) / Double(superUsage.count)
        let perfAverage = perfUsage.reduce(0, +) / Double(perfUsage.count)
        let total = (superUsage.reduce(0, +) + perfUsage.reduce(0, +)) / Double(cores.count)
        let clusters = [
            CPUCluster(id: "perflevel0", name: "Super", kind: .superCore, coreCount: superUsage.count, usage: superAverage),
            CPUCluster(id: "perflevel1", name: "Performance", kind: .performance, coreCount: perfUsage.count, usage: perfAverage)
        ]
        let cpu = CPUStats(
            totalUsage: total,
            userUsage: total * 0.72,
            systemUsage: total * 0.24,
            niceUsage: total * 0.04,
            idleUsage: 1 - total,
            clusters: clusters,
            cores: cores,
            loadAverages: [2.41, 1.92, 1.55],
            isWarmedUp: true
        )

        let totalMemory = systemInfo.memoryBytes
        let appBytes = UInt64(42.5 * Double(gib))
        let wiredBytes = UInt64(3.6 * Double(gib))
        let compressedBytes = UInt64(5.4 * Double(gib))
        let cachedBytes = UInt64(11.4 * Double(gib))
        let usedBytes = UInt64(51.5 * Double(gib))
        let freeBytes = totalMemory > usedBytes + cachedBytes ? totalMemory - usedBytes - cachedBytes : 0
        let memory = MemoryStats(
            totalBytes: totalMemory,
            usedBytes: usedBytes,
            appBytes: appBytes,
            wiredBytes: wiredBytes,
            compressedBytes: compressedBytes,
            cachedBytes: cachedBytes,
            freeBytes: freeBytes,
            swapTotalBytes: gib,
            swapUsedBytes: 5 * mib,
            freePercent: 85,
            pressureLevel: .normal
        )

        let fan = FanInfo(
            id: 0,
            name: "风扇 1",
            currentRPM: 1001,
            minRPM: 1000,
            maxRPM: 4900,
            targetRPM: 1000,
            mode: "自动",
            speedFraction: 1001 / FanSampler.scaleMaxRPM
        )
        let fans = FanStats(fans: [fan], isAvailable: true, status: "静音", note: nil)

        let cpuApps: [ProcessStat] = [
            makeApp(pid: 1319, name: "Google Chrome", bundle: "/Applications/Google Chrome.app", cpu: 68.4, memory: 3.42 * Double(gib), count: 12, totalMemory: totalMemory),
            makeApp(pid: 2044, name: "Xcode", bundle: "/Applications/Xcode.app", cpu: 34.2, memory: 1.86 * Double(gib), count: 6, totalMemory: totalMemory),
            makeApp(pid: 312, name: "WindowServer", bundle: nil, executable: "/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/Resources/WindowServer", cpu: 9.6, memory: 412 * Double(mib), count: 1, totalMemory: totalMemory),
            makeApp(pid: 1580, name: "终端", bundle: "/System/Applications/Utilities/Terminal.app", cpu: 6.8, memory: 96 * Double(mib), count: 1, totalMemory: totalMemory),
            makeApp(pid: 2210, name: "CodeBuddy CN", bundle: "/Applications/CodeBuddy CN.app", cpu: 4.1, memory: 980 * Double(mib), count: 7, totalMemory: totalMemory)
        ]
        let memoryApps: [ProcessStat] = [
            makeApp(pid: 1319, name: "Google Chrome", bundle: "/Applications/Google Chrome.app", cpu: 68.4, memory: 3.42 * Double(gib), count: 12, totalMemory: totalMemory),
            makeApp(pid: 2044, name: "Xcode", bundle: "/Applications/Xcode.app", cpu: 34.2, memory: 1.86 * Double(gib), count: 6, totalMemory: totalMemory),
            makeApp(pid: 880, name: "Docker Desktop", bundle: "/Applications/Docker.app", cpu: 1.2, memory: 1.21 * Double(gib), count: 4, totalMemory: totalMemory),
            makeApp(pid: 2210, name: "CodeBuddy CN", bundle: "/Applications/CodeBuddy CN.app", cpu: 4.1, memory: 980 * Double(mib), count: 7, totalMemory: totalMemory),
            makeApp(pid: 412, name: "访达", bundle: "/System/Library/CoreServices/Finder.app", cpu: 0.3, memory: 412 * Double(mib), count: 1, totalMemory: totalMemory)
        ]
        return SystemSnapshot(
            timestamp: timestamp,
            systemInfo: systemInfo,
            cpu: cpu,
            memory: memory,
            fans: fans,
            processes: TopProcesses(byCPU: cpuApps, byMemory: memoryApps, isCPUSampled: true)
        )
    }

    static func history(endingAt date: Date = Date()) -> [HistoryPoint] {
        let values: [Double] = [0.12, 0.16, 0.14, 0.19, 0.24, 0.21, 0.18, 0.23, 0.29, 0.26, 0.22, 0.19, 0.24, 0.31, 0.27, 0.23, 0.21, 0.25, 0.22, 0.18, 0.20, 0.24, 0.21, 0.17, 0.19, 0.23, 0.26, 0.22, 0.24, 0.21]
        return values.enumerated().map { index, value in
            HistoryPoint(
                timestamp: date.addingTimeInterval(Double(index - values.count + 1) * 2),
                cpu: value,
                memory: 0.8,
                fan: 0.0
            )
        }
    }

    static func variant(fans: [FanInfo], pressure: PressureLevel = .normal) -> SystemSnapshot {
        let base = snapshot()
        let maxFraction = fans.compactMap { $0.speedFraction }.max() ?? 0
        let status: String
        let fanStats: FanStats
        if fans.isEmpty {
            // 被动散热机型：无风扇，按 0 RPM 显示
            let passiveFan = FanInfo(
                id: 0,
                name: "被动散热",
                currentRPM: 0,
                minRPM: FanSampler.scaleMinRPM,
                maxRPM: FanSampler.scaleMaxRPM,
                targetRPM: nil,
                mode: FanSampler.passiveStatus,
                speedFraction: 0
            )
            fanStats = FanStats(
                fans: [passiveFan],
                isAvailable: true,
                status: FanSampler.passiveStatus,
                note: "此机型采用被动散热（无风扇）"
            )
        } else {
            switch maxFraction {
            case ..<0.25: status = "静音"
            case ..<0.5: status = "低速"
            case ..<0.75: status = "中速"
            case ..<0.92: status = "高速"
            default: status = "满载"
            }
            fanStats = FanStats(
                fans: fans,
                isAvailable: true,
                status: status,
                note: nil
            )
        }
        let memory = MemoryStats(
            totalBytes: base.memory.totalBytes,
            usedBytes: base.memory.usedBytes,
            appBytes: base.memory.appBytes,
            wiredBytes: base.memory.wiredBytes,
            compressedBytes: base.memory.compressedBytes,
            cachedBytes: base.memory.cachedBytes,
            freeBytes: base.memory.freeBytes,
            swapTotalBytes: base.memory.swapTotalBytes,
            swapUsedBytes: base.memory.swapUsedBytes,
            freePercent: base.memory.freePercent,
            pressureLevel: pressure
        )
        return SystemSnapshot(
            timestamp: base.timestamp,
            systemInfo: base.systemInfo,
            cpu: base.cpu,
            memory: memory,
            fans: fanStats,
            processes: base.processes
        )
    }

    private static func makeApp(pid: Int32, name: String, bundle: String?, executable: String = "", cpu: Double, memory: Double, count: Int, totalMemory: UInt64) -> ProcessStat {
        let bytes = UInt64(memory)
        let path = executable.isEmpty ? (bundle ?? "") + "/Contents/MacOS/" + name : executable
        return ProcessStat(
            pid: pid,
            name: name,
            executablePath: path,
            bundlePath: bundle,
            cpuPercent: cpu,
            memoryBytes: bytes,
            memoryPercent: Double(bytes) / Double(max(1, totalMemory)),
            processCount: count
        )
    }
}
