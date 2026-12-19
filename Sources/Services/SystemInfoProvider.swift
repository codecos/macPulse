import Foundation

enum SystemInfoProvider {
    static func current() -> SystemInfo {
        let rawHost = ProcessInfo.processInfo.hostName
        let hostName = rawHost.hasSuffix(".local") ? String(rawHost.dropLast(6)) : rawHost
        let chip = Sysctl.string("machdep.cpu.brand_string") ?? "Apple Silicon"
        let osVersion = Sysctl.string("kern.osproductversion") ?? "\(ProcessInfo.processInfo.operatingSystemVersion.majorVersion).\(ProcessInfo.processInfo.operatingSystemVersion.minorVersion)"
        let build = Sysctl.string("kern.osversion") ?? ""
        let model = Sysctl.string("hw.model") ?? ""
        return SystemInfo(
            hostName: hostName,
            modelIdentifier: model,
            chipName: chip,
            osVersion: osVersion,
            osBuild: build,
            coreCount: ProcessInfo.processInfo.processorCount,
            memoryBytes: ProcessInfo.processInfo.physicalMemory
        )
    }
}
