import SwiftUI

enum DashboardMetrics {
    static let width: CGFloat = 384
    static let height: CGFloat = 458
    static let horizontalPadding: CGFloat = 16
}

enum Theme {
    /// 单一强调色：系统蓝。界面其余部分使用系统语义色（primary / secondary / tertiary）。
    static let accent = Color(red: 0.0, green: 0.48, blue: 1.0)
    static let barTrack = Color.primary.opacity(0.09)
    static let hairline = Color.primary.opacity(0.08)

    static let appMemory = Color(red: 0.0, green: 0.48, blue: 1.0)
    static let wiredMemory = Color(red: 0.96, green: 0.58, blue: 0.20)
    static let compressedMemory = Color(red: 0.62, green: 0.44, blue: 0.93)
    static let cachedMemory = Color(red: 0.20, green: 0.72, blue: 0.68)
    static let freeMemory = Color.primary.opacity(0.10)

    /// 负载条颜色：低负载用强调色，高负载才转为系统警示色
    static func loadColor(_ fraction: Double) -> Color {
        let clamped = min(1, max(0, fraction))
        if clamped >= 0.95 { return Color(red: 0.90, green: 0.27, blue: 0.23) }
        if clamped >= 0.85 { return Color(red: 0.95, green: 0.58, blue: 0.10) }
        return accent
    }
}

extension PressureLevel {
    /// 内存水箱的水色：正常=强调蓝，压力偏高/紧张转系统警示色
    var waterColor: Color {
        switch self {
        case .normal: return Theme.accent
        case .warning: return Color(red: 0.95, green: 0.58, blue: 0.10)
        case .critical: return Color(red: 0.90, green: 0.27, blue: 0.23)
        }
    }

    var title: String {
        switch self {
        case .normal: return "正常"
        case .warning: return "偏高"
        case .critical: return "紧张"
        }
    }

    var color: Color {
        switch self {
        case .normal: return .secondary
        case .warning: return Color(red: 0.90, green: 0.56, blue: 0.05)
        case .critical: return Color(red: 0.88, green: 0.24, blue: 0.20)
        }
    }
}
