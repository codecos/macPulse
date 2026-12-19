import Foundation

/// 采集引擎：持有各采样器的基线状态，必须在同一个串行队列上调用 `sample()`。
final class MonitorEngine {
    let systemInfo: SystemInfo

    private let cpuSampler: CPUSampler
    private let processSampler: ProcessSampler
    private let fanSampler: FanSampler
    private let smcService: SMCService?

    init() {
        let info = SystemInfoProvider.current()
        systemInfo = info
        cpuSampler = CPUSampler()
        // 排除监视器自身，避免采样开销进入排行榜
        processSampler = ProcessSampler(activeCoreCount: info.coreCount, excludedPIDs: [getpid()])
        let smc = SMCService()
        smcService = smc
        fanSampler = FanSampler(smc: smc)
    }

    func sample() -> SystemSnapshot {
        let cpu = cpuSampler.sample()
        let memory = MemorySampler.sample()
        let fans = fanSampler.sample()
        let processes = processSampler.sample(totalMemory: systemInfo.memoryBytes)
        return SystemSnapshot(
            timestamp: Date(),
            systemInfo: systemInfo,
            cpu: cpu,
            memory: memory,
            fans: fans,
            processes: processes
        )
    }
}
