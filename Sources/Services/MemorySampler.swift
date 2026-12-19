import Foundation
import Darwin

enum MemorySampler {
    static func sample() -> MemoryStats {
        let total = ProcessInfo.processInfo.physicalMemory

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }

        let page = UInt64(vm_kernel_page_size)
        var appBytes: UInt64 = 0
        var wiredBytes: UInt64 = 0
        var compressedBytes: UInt64 = 0
        var cachedBytes: UInt64 = 0
        var freeBytes: UInt64 = 0

        if result == KERN_SUCCESS {
            let internalPages = UInt64(stats.internal_page_count)
            let purgeablePages = min(UInt64(stats.purgeable_count), internalPages)
            let externalPages = UInt64(stats.external_page_count)
            appBytes = (internalPages - purgeablePages) * page
            wiredBytes = UInt64(stats.wire_count) * page
            compressedBytes = UInt64(stats.compressor_page_count) * page
            cachedBytes = (externalPages + purgeablePages) * page
            freeBytes = (UInt64(stats.free_count) + UInt64(stats.speculative_count)) * page
        }

        var usedBytes = appBytes + wiredBytes + compressedBytes
        if usedBytes > total { usedBytes = total }

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        var swapTotal: UInt64 = 0
        var swapUsed: UInt64 = 0
        if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 {
            swapTotal = swap.xsu_total
            swapUsed = min(swap.xsu_used, swap.xsu_total)
        }

        let pressureRaw = Sysctl.int32("kern.memorystatus_vm_pressure_level") ?? 1
        let pressure: PressureLevel
        if pressureRaw >= 4 {
            pressure = .critical
        } else if pressureRaw >= 2 {
            pressure = .warning
        } else {
            pressure = .normal
        }

        var freePercent = 0
        if let raw = Sysctl.int32("kern.memorystatus_level"), raw >= 0, raw <= 100 {
            freePercent = Int(raw)
        } else if total > 0 {
            freePercent = max(0, min(100, Int((100.0 * Double(total - usedBytes) / Double(total)).rounded())))
        }

        return MemoryStats(
            totalBytes: total,
            usedBytes: usedBytes,
            appBytes: appBytes,
            wiredBytes: wiredBytes,
            compressedBytes: compressedBytes,
            cachedBytes: cachedBytes,
            freeBytes: freeBytes,
            swapTotalBytes: swapTotal,
            swapUsedBytes: swapUsed,
            freePercent: freePercent,
            pressureLevel: pressure
        )
    }
}
