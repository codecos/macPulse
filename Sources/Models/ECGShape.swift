import Foundation

/// 正常心电（ECG）波形形态：小 P 波 → 窄 Q-R-S 复合波 → 圆 T 波，其余为平直基线。
/// 输入为一个心动周期内的归一化位置 t（0…1），返回 -1…1 的相对幅度。
enum ECGShape {
    static func value(at t: Double) -> Double {
        let wrapped = t - floor(t)
        var v = 0.0
        v += 0.13 * bump(wrapped, center: 0.17, width: 0.038)   // P 波：小而圆
        v -= 0.08 * bump(wrapped, center: 0.335, width: 0.016)  // Q 波：小下探
        v += 1.00 * bump(wrapped, center: 0.375, width: 0.024)  // R 波：主尖峰
        v -= 0.22 * bump(wrapped, center: 0.425, width: 0.020)  // S 波：小下探
        v += 0.22 * bump(wrapped, center: 0.66, width: 0.058)   // T 波：宽而圆
        return v
    }

    private static func bump(_ t: Double, center: Double, width: Double) -> Double {
        let d = (t - center) / width
        return exp(-0.5 * d * d)
    }
}
