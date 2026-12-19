import SwiftUI

enum DashboardMetrics {
    static let width: CGFloat = 500
    static let height: CGFloat = 696
    static let topRowContentHeight: CGFloat = 160
    static let bottomRowContentHeight: CGFloat = 174
    static let cardPadding: CGFloat = 12
}

enum Theme {
    static let accent = Color(red: 0.16, green: 0.47, blue: 0.98)
    static let cpuTint = Color(red: 0.96, green: 0.50, blue: 0.19)

    static let appMemory = Color(red: 0.25, green: 0.55, blue: 0.98)
    static let wiredMemory = Color(red: 0.98, green: 0.60, blue: 0.26)
    static let compressedMemory = Color(red: 0.64, green: 0.46, blue: 0.98)
    static let cachedMemory = Color(red: 0.20, green: 0.76, blue: 0.72)
    static let freeMemory = Color.gray.opacity(0.32)

    /// 0 → 青绿, 0.35 → 绿, 0.6 → 琥珀, 0.8 → 橙, 0.95 → 红
    static func usageColor(_ fraction: Double) -> Color {
        let clamped = min(1, max(0, fraction))
        let stops: [(pos: Double, r: Double, g: Double, b: Double)] = [
            (0.00, 0.13, 0.74, 0.69),
            (0.35, 0.23, 0.76, 0.49),
            (0.60, 0.95, 0.76, 0.22),
            (0.80, 0.97, 0.55, 0.20),
            (0.95, 0.92, 0.30, 0.30)
        ]
        if clamped <= stops[0].pos {
            return Color(red: stops[0].r, green: stops[0].g, blue: stops[0].b)
        }
        for index in 1..<stops.count {
            let lower = stops[index - 1]
            let upper = stops[index]
            if clamped <= upper.pos {
                let t = (clamped - lower.pos) / (upper.pos - lower.pos)
                return Color(
                    red: lower.r + (upper.r - lower.r) * t,
                    green: lower.g + (upper.g - lower.g) * t,
                    blue: lower.b + (upper.b - lower.b) * t
                )
            }
        }
        let last = stops[stops.count - 1]
        return Color(red: last.r, green: last.g, blue: last.b)
    }

    static func clusterColor(_ kind: CPUClusterKind) -> Color {
        switch kind {
        case .superCore: return Color(red: 0.97, green: 0.55, blue: 0.22)
        case .performance: return Color(red: 0.25, green: 0.55, blue: 0.98)
        case .efficiency: return Color(red: 0.20, green: 0.78, blue: 0.66)
        case .other: return Color(red: 0.60, green: 0.55, blue: 0.95)
        }
    }
}

extension PressureLevel {
    var title: String {
        switch self {
        case .normal: return "正常"
        case .warning: return "偏高"
        case .critical: return "紧张"
        }
    }

    var color: Color {
        switch self {
        case .normal: return Color(red: 0.16, green: 0.70, blue: 0.46)
        case .warning: return Color(red: 0.95, green: 0.66, blue: 0.12)
        case .critical: return Color(red: 0.92, green: 0.29, blue: 0.29)
        }
    }
}
