import Foundation
import Darwin

final class CPUSampler {
    private struct ClusterSpec {
        let id: String
        let name: String
        let kind: CPUClusterKind
        let start: Int
        let count: Int
    }

    private let coreCount: Int
    private let specs: [ClusterSpec]
    private var previousTicks: [[UInt64]]?
    private var lastSampleUptime: UInt64?

    init() {
        let count = Sysctl.int("hw.logicalcpu") ?? ProcessInfo.processInfo.processorCount
        coreCount = max(1, count)
        specs = Self.readClusterSpecs(coreCount: coreCount)
    }

    func sample() -> CPUStats {
        lastSampleUptime = DispatchTime.now().uptimeNanoseconds
        let load = Self.loadAverages()

        guard let ticks = Self.readTicks(coreCount: coreCount), ticks.count == coreCount else {
            return makeStats(usages: [Double](repeating: 0, count: coreCount), load: load, user: 0, system: 0, nice: 0, idle: 1, warmed: false)
        }
        defer { previousTicks = ticks }

        guard let previous = previousTicks, previous.count == ticks.count else {
            return makeStats(usages: [Double](repeating: 0, count: coreCount), load: load, user: 0, system: 0, nice: 0, idle: 1, warmed: false)
        }

        var usages = [Double](repeating: 0, count: coreCount)
        var sumUser = 0.0
        var sumSystem = 0.0
        var sumNice = 0.0
        var sumIdle = 0.0

        for index in 0..<coreCount {
            let current = ticks[index]
            let old = previous[index]
            // 顺序: [user, system, idle, nice]
            let dUser = Double(current[0] &- old[0])
            let dSystem = Double(current[1] &- old[1])
            let dIdle = Double(current[2] &- old[2])
            let dNice = Double(current[3] &- old[3])
            let total = dUser + dSystem + dIdle + dNice
            if total > 0 {
                usages[index] = min(1, max(0, (dUser + dSystem + dNice) / total))
                sumUser += dUser
                sumSystem += dSystem
                sumNice += dNice
                sumIdle += dIdle
            }
        }

        return makeStats(usages: usages, load: load, user: sumUser, system: sumSystem, nice: sumNice, idle: sumIdle, warmed: true)
    }

    private func makeStats(usages: [Double], load: [Double], user: Double, system: Double, nice: Double, idle: Double, warmed: Bool) -> CPUStats {
        let cores = makeCores(usage: usages)
        let clusters = makeClusters(usage: usages)
        let sum = user + system + nice + idle
        func fraction(_ value: Double) -> Double { sum > 0 ? value / sum : 0 }
        let total = fraction(user + system + nice)
        return CPUStats(
            totalUsage: total,
            userUsage: fraction(user),
            systemUsage: fraction(system),
            niceUsage: fraction(nice),
            idleUsage: fraction(idle),
            clusters: clusters,
            cores: cores,
            loadAverages: load,
            isWarmedUp: warmed
        )
    }

    private func makeCores(usage: [Double]) -> [CPUCore] {
        var cores: [CPUCore] = []
        cores.reserveCapacity(coreCount)
        for spec in specs {
            for offset in 0..<spec.count {
                let index = spec.start + offset
                guard index < usage.count else { continue }
                cores.append(
                    CPUCore(
                        id: index,
                        index: index,
                        clusterID: spec.id,
                        clusterKind: spec.kind,
                        clusterIndex: offset,
                        usage: usage[index]
                    )
                )
            }
        }
        return cores
    }

    private func makeClusters(usage: [Double]) -> [CPUCluster] {
        specs.map { spec in
            let lower = spec.start
            let upper = min(spec.start + spec.count, usage.count)
            let average: Double
            if upper > lower {
                var sum = 0.0
                for index in lower..<upper { sum += usage[index] }
                average = sum / Double(upper - lower)
            } else {
                average = 0
            }
            return CPUCluster(id: spec.id, name: spec.name, kind: spec.kind, coreCount: spec.count, usage: average)
        }
    }

    private static func readClusterSpecs(coreCount: Int) -> [ClusterSpec] {
        var specs: [ClusterSpec] = []
        var start = 0
        for level in 0..<3 {
            guard let name = Sysctl.string("hw.perflevel\(level).name") else { continue }
            let count = Sysctl.int("hw.perflevel\(level).logicalcpu") ?? 0
            guard count > 0, start + count <= coreCount else { continue }
            let lower = name.lowercased()
            let kind: CPUClusterKind
            if lower.contains("super") {
                kind = .superCore
            } else if lower.contains("performance") {
                kind = .performance
            } else if lower.contains("efficiency") {
                kind = .efficiency
            } else {
                kind = .other
            }
            specs.append(ClusterSpec(id: "perflevel\(level)", name: name, kind: kind, start: start, count: count))
            start += count
        }
        if specs.isEmpty {
            specs.append(ClusterSpec(id: "all", name: "Core", kind: .other, start: 0, count: coreCount))
        } else if start < coreCount {
            specs.append(ClusterSpec(id: "extra", name: "Core", kind: .other, start: start, count: coreCount - start))
        }
        return specs
    }

    private static func readTicks(coreCount: Int) -> [[UInt64]]? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard result == KERN_SUCCESS, let info else { return nil }
        defer {
            vm_deallocate(
                mach_task_self_,
                vm_address_t(bitPattern: info),
                vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            )
        }

        let available = Int(cpuCount)
        var ticks: [[UInt64]] = []
        ticks.reserveCapacity(max(available, coreCount))
        let stride = Int(CPU_STATE_MAX)
        for index in 0..<min(available, coreCount) {
            let base = index * stride
            let user = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            let system = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            let idle = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
            let nice = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
            ticks.append([user, system, idle, nice])
        }
        if ticks.count < coreCount {
            ticks.append(contentsOf: Array(repeating: [0, 0, 0, 0], count: coreCount - ticks.count))
        }
        return ticks
    }

    private static func loadAverages() -> [Double] {
        var loads = [Double](repeating: 0, count: 3)
        let count = getloadavg(&loads, 3)
        return count == 3 ? loads : [0, 0, 0]
    }
}
