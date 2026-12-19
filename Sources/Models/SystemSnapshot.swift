import Foundation

enum CPUClusterKind: String, Codable, Sendable {
    case superCore
    case performance
    case efficiency
    case other
}

struct CPUCluster: Identifiable, Codable, Sendable {
    let id: String
    let name: String
    let kind: CPUClusterKind
    let coreCount: Int
    let usage: Double

    var displayName: String {
        switch kind {
        case .superCore: return "超性能核"
        case .performance: return "性能核"
        case .efficiency: return "能效核"
        case .other: return name
        }
    }
}

struct CPUCore: Identifiable, Codable, Sendable {
    let id: Int
    let index: Int
    let clusterID: String
    let clusterKind: CPUClusterKind
    let clusterIndex: Int
    let usage: Double

    /// S1… 超性能核, P1… 性能核, E1… 能效核, C1… 其他
    var shortLabel: String {
        switch clusterKind {
        case .superCore: return "S\(clusterIndex + 1)"
        case .performance: return "P\(clusterIndex + 1)"
        case .efficiency: return "E\(clusterIndex + 1)"
        case .other: return "C\(index + 1)"
        }
    }
}

struct CPUStats: Codable, Sendable {
    let totalUsage: Double
    let userUsage: Double
    let systemUsage: Double
    let niceUsage: Double
    let idleUsage: Double
    let clusters: [CPUCluster]
    let cores: [CPUCore]
    let loadAverages: [Double]
    let isWarmedUp: Bool
}

struct ProcessStat: Identifiable, Codable, Sendable {
    let pid: Int32
    let name: String
    let executablePath: String
    let bundlePath: String?
    let cpuPercent: Double
    let memoryBytes: UInt64
    let memoryPercent: Double
    let processCount: Int

    var id: Int32 { pid }
    var isApp: Bool { bundlePath != nil }
}

struct TopProcesses: Codable, Sendable {
    let byCPU: [ProcessStat]
    let byMemory: [ProcessStat]
    let isCPUSampled: Bool

    static let empty = TopProcesses(byCPU: [], byMemory: [], isCPUSampled: false)
}

enum PressureLevel: String, Codable, Sendable {
    case normal
    case warning
    case critical
}

struct MemoryStats: Codable, Sendable {
    let totalBytes: UInt64
    let usedBytes: UInt64
    let appBytes: UInt64
    let wiredBytes: UInt64
    let compressedBytes: UInt64
    let cachedBytes: UInt64
    let freeBytes: UInt64
    let swapTotalBytes: UInt64
    let swapUsedBytes: UInt64
    let freePercent: Int
    let pressureLevel: PressureLevel

    var usedFraction: Double {
        totalBytes > 0 ? Double(usedBytes) / Double(totalBytes) : 0
    }

    var swapFraction: Double {
        swapTotalBytes > 0 ? min(1, Double(swapUsedBytes) / Double(swapTotalBytes)) : 0
    }
}

struct FanInfo: Identifiable, Codable, Sendable {
    let id: Int
    let name: String
    let currentRPM: Double?
    let minRPM: Double?
    let maxRPM: Double?
    let targetRPM: Double?
    let mode: String
    let speedFraction: Double?
}

struct FanStats: Codable, Sendable {
    let fans: [FanInfo]
    let isAvailable: Bool
    let status: String
    let note: String?

    static let unavailable = FanStats(fans: [], isAvailable: false, status: "不可用", note: "无法连接 SMC 服务")
}

struct SystemInfo: Codable, Sendable {
    let hostName: String
    let modelIdentifier: String
    let chipName: String
    let osVersion: String
    let osBuild: String
    let coreCount: Int
    let memoryBytes: UInt64
}

struct HistoryPoint: Codable, Sendable {
    let timestamp: Date
    let cpu: Double
    let memory: Double
    let fan: Double?
}

struct SystemSnapshot: Codable, Sendable {
    let timestamp: Date
    let systemInfo: SystemInfo
    let cpu: CPUStats
    let memory: MemoryStats
    let fans: FanStats
    let processes: TopProcesses

    static func empty(info: SystemInfo) -> SystemSnapshot {
        SystemSnapshot(
            timestamp: Date(),
            systemInfo: info,
            cpu: CPUStats(
                totalUsage: 0,
                userUsage: 0,
                systemUsage: 0,
                niceUsage: 0,
                idleUsage: 1,
                clusters: [],
                cores: [],
                loadAverages: [0, 0, 0],
                isWarmedUp: false
            ),
            memory: MemoryStats(
                totalBytes: info.memoryBytes,
                usedBytes: 0,
                appBytes: 0,
                wiredBytes: 0,
                compressedBytes: 0,
                cachedBytes: 0,
                freeBytes: info.memoryBytes,
                swapTotalBytes: 0,
                swapUsedBytes: 0,
                freePercent: 100,
                pressureLevel: .normal
            ),
            fans: .unavailable,
            processes: .empty
        )
    }
}
