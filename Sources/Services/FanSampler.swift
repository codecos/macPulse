import Foundation

final class FanSampler {
    /// 风扇统一量程：0–5000 RPM（被动散热机型为 0）。各机型实际转速上下限差异较大，
    /// 固定量程既能横向比较，也能正常展示被动散热机型的 0 转速。
    static let scaleMinRPM: Double = 0
    static let scaleMaxRPM: Double = 5000
    static let passiveStatus = "被动散热"

    private let smc: SMCService?

    init(smc: SMCService?) {
        self.smc = smc
    }

    func sample() -> FanStats {
        guard let smc else {
            return FanStats(fans: [], isAvailable: false, status: "不可用", note: "无法连接系统 SMC 服务")
        }

        let rawCount = smc.readNumber("FNum").map { Int($0.rounded()) } ?? 0
        let fanCount = max(0, min(rawCount, 8))
        if fanCount == 0 {
            // 被动散热机型：没有风扇，按 0 RPM 展示
            let passiveFan = FanInfo(
                id: 0,
                name: "被动散热",
                currentRPM: 0,
                minRPM: Self.scaleMinRPM,
                maxRPM: Self.scaleMaxRPM,
                targetRPM: nil,
                mode: Self.passiveStatus,
                speedFraction: 0
            )
            return FanStats(
                fans: [passiveFan],
                isAvailable: true,
                status: Self.passiveStatus,
                note: "此机型采用被动散热（无风扇）"
            )
        }

        var fans: [FanInfo] = []
        fans.reserveCapacity(fanCount)
        for index in 0..<fanCount {
            let current = validRPM(smc.readNumber("F\(index)Ac"))
            let minRPM = validRPM(smc.readNumber("F\(index)Mn"))
            let maxRPM = validRPM(smc.readNumber("F\(index)Mx"))
            let target = validRPM(smc.readNumber("F\(index)Tg"))
            let modeRaw = smc.readNumber("F\(index)md") ?? smc.readNumber("F\(index)Md")
            let mode: String
            switch modeRaw {
            case 0?: mode = "自动"
            case 1?: mode = "手动"
            case nil: mode = "自动"
            default: mode = "系统"
            }
            var fraction: Double?
            if let current {
                fraction = min(1, max(0, current / Self.scaleMaxRPM))
            }
            fans.append(
                FanInfo(
                    id: index,
                    name: "风扇 \(index + 1)",
                    currentRPM: current,
                    minRPM: minRPM,
                    maxRPM: maxRPM,
                    targetRPM: target,
                    mode: mode,
                    speedFraction: fraction
                )
            )
        }

        guard fans.contains(where: { $0.currentRPM != nil }) else {
            return FanStats(fans: fans, isAvailable: false, status: "未知", note: "未能读取风扇转速数据")
        }

        let overall = fans.compactMap { $0.speedFraction }.max() ?? 0
        let status: String
        switch overall {
        case ..<0.25: status = "静音"
        case ..<0.5: status = "低速"
        case ..<0.75: status = "中速"
        case ..<0.92: status = "高速"
        default: status = "满载"
        }
        return FanStats(fans: fans, isAvailable: true, status: status, note: nil)
    }

    private func validRPM(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value >= 0, value <= 20000 else { return nil }
        return value
    }
}
