import Foundation
import Darwin

final class ProcessSampler {
    private struct PreviousState {
        let cpuTimeNs: UInt64
        let startAbstime: UInt64
    }

    private struct RawProcess {
        let pid: Int32
        let key: String
        let name: String
        let bundlePath: String?
        let executablePath: String
        let cpuPercent: Double
        let memoryBytes: UInt64
    }

    private struct Aggregate {
        let key: String
        let name: String
        let bundlePath: String?
        let executablePath: String
        var pid: Int32
        var cpuPercent: Double
        var memoryBytes: UInt64
        var processCount: Int
        var primaryMemory: UInt64
    }

    private let activeCoreCount: Int
    private let excludedPIDs: Set<Int32>
    private var previous: [Int32: PreviousState] = [:]
    private var lastUptime: UInt64?
    private var bundleNameCache: [String: String] = [:]

    init(activeCoreCount: Int, excludedPIDs: Set<Int32> = []) {
        self.activeCoreCount = max(1, activeCoreCount)
        self.excludedPIDs = excludedPIDs
    }

    func sample(totalMemory: UInt64) -> TopProcesses {
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsedNs: UInt64? = lastUptime.map { now > $0 ? now - $0 : 0 }
        lastUptime = now

        let estimated = Int(proc_listallpids(nil, 0))
        let capacity = max(estimated + 64, 256)
        var pids = [pid_t](repeating: 0, count: capacity)
        let count = Int(proc_listallpids(&pids, Int32(capacity * MemoryLayout<pid_t>.stride)))
        guard count > 0 else {
            return TopProcesses(byCPU: [], byMemory: [], isCPUSampled: false)
        }

        let wallNs: UInt64? = elapsedNs.flatMap { $0 > 0 ? $0 : nil }
        let maxProcessCPU = Double(activeCoreCount) * 100.0
        var raw: [RawProcess] = []
        raw.reserveCapacity(count)
        var seen = Set<Int32>()
        seen.reserveCapacity(count)

        for index in 0..<min(count, pids.count) {
            let pid = pids[index]
            guard pid > 0, !excludedPIDs.contains(pid), let usage = Self.rusage(pid: pid) else { continue }
            seen.insert(pid)

            let cpuTime = usage.ri_user_time &+ usage.ri_system_time
            let startAbstime = usage.ri_proc_start_abstime
            let footprint = usage.ri_phys_footprint

            let execPath = Self.executablePath(pid: pid)
            let bundle = Self.appBundlePath(from: execPath)
            let name: String
            let key: String
            if let bundle {
                name = bundleDisplayName(bundle)
                key = bundle
            } else {
                name = execPath.isEmpty
                    ? (Self.processName(pid: pid) ?? "PID \(pid)")
                    : URL(fileURLWithPath: execPath).lastPathComponent
                key = "pid:\(pid)"
            }

            var cpuPercent = 0.0
            if let wallNs {
                if let old = previous[pid], old.startAbstime == startAbstime, cpuTime >= old.cpuTimeNs {
                    cpuPercent = Double(cpuTime - old.cpuTimeNs) / Double(wallNs) * 100.0
                } else {
                    cpuPercent = Double(cpuTime) / Double(wallNs) * 100.0
                }
                cpuPercent = max(0, min(cpuPercent, maxProcessCPU))
            }
            previous[pid] = PreviousState(cpuTimeNs: cpuTime, startAbstime: startAbstime)

            raw.append(
                RawProcess(
                    pid: pid,
                    key: key,
                    name: name,
                    bundlePath: bundle,
                    executablePath: execPath,
                    cpuPercent: cpuPercent,
                    memoryBytes: footprint
                )
            )
        }

        if previous.count > seen.count * 2 + 64 {
            previous = previous.filter { seen.contains($0.key) }
        }

        // 以应用为粒度聚合（例如浏览器、Electron 应用的 Helper 进程）
        var aggregates: [String: Aggregate] = [:]
        aggregates.reserveCapacity(raw.count)
        for proc in raw {
            if var group = aggregates[proc.key] {
                group.cpuPercent += proc.cpuPercent
                group.memoryBytes &+= proc.memoryBytes
                group.processCount += 1
                if proc.memoryBytes > group.primaryMemory {
                    group.primaryMemory = proc.memoryBytes
                    group.pid = proc.pid
                }
                aggregates[proc.key] = group
            } else {
                aggregates[proc.key] = Aggregate(
                    key: proc.key,
                    name: proc.name,
                    bundlePath: proc.bundlePath,
                    executablePath: proc.executablePath,
                    pid: proc.pid,
                    cpuPercent: proc.cpuPercent,
                    memoryBytes: proc.memoryBytes,
                    processCount: 1,
                    primaryMemory: proc.memoryBytes
                )
            }
        }

        let total = max(1.0, Double(totalMemory))
        let groups = Array(aggregates.values)

        let memoryTop: [ProcessStat] = groups
            .filter { $0.memoryBytes > 0 }
            .sorted { $0.memoryBytes > $1.memoryBytes }
            .prefix(5)
            .map { makeStat($0, totalMemory: total) }

        let cpuTop: [ProcessStat]
        if wallNs != nil {
            cpuTop = groups
                .filter { $0.cpuPercent > 0.05 }
                .sorted {
                    if abs($0.cpuPercent - $1.cpuPercent) > 0.0001 {
                        return $0.cpuPercent > $1.cpuPercent
                    }
                    return $0.memoryBytes > $1.memoryBytes
                }
                .prefix(5)
                .map { makeStat($0, totalMemory: total) }
        } else {
            cpuTop = []
        }

        return TopProcesses(byCPU: cpuTop, byMemory: memoryTop, isCPUSampled: wallNs != nil)
    }

    private func makeStat(_ group: Aggregate, totalMemory: Double) -> ProcessStat {
        ProcessStat(
            pid: group.pid,
            name: group.name,
            executablePath: group.executablePath,
            bundlePath: group.bundlePath,
            cpuPercent: group.cpuPercent,
            memoryBytes: group.memoryBytes,
            memoryPercent: Double(group.memoryBytes) / totalMemory,
            processCount: group.processCount
        )
    }

    private func bundleDisplayName(_ bundle: String) -> String {
        if let cached = bundleNameCache[bundle] { return cached }
        let name = URL(fileURLWithPath: bundle).deletingPathExtension().lastPathComponent
        bundleNameCache[bundle] = name
        return name
    }

    /// 取路径中第一个 `.app` 作为应用归属，这样嵌套的 Helper.app 会归并到外层应用。
    private static func appBundlePath(from path: String) -> String? {
        guard let range = path.range(of: ".app/") else { return nil }
        let end = path.index(range.lowerBound, offsetBy: 4)
        return String(path[..<end])
    }

    private static func executablePath(pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: 4096)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return "" }
        return String(cString: buffer)
    }

    private static func processName(pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 256)
        let length = proc_name(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return String(cString: buffer)
    }

    private static func rusage(pid: pid_t) -> rusage_info_current? {
        var info = rusage_info_current()
        let result: Int32 = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rebound in
                proc_pid_rusage(pid, RUSAGE_INFO_V6, rebound)
            }
        }
        return result == 0 ? info : nil
    }
}
