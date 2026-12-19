import Foundation

/// 随机水面波形：多个频率、相位、方向各不相同的正弦波叠加，
/// 参数在每次启动时随机生成，并叠加一个缓变的幅度调制，使水面起伏不规则、接近自然。
enum WaterWave {
    private struct Component {
        let amplitude: Double
        let frequency: Double   // 每 100pt 宽度内的周期数
        let phase: Double
        let speed: Double       // 相位推进速度（弧度/秒）
    }

    private static let components: [Component] = {
        var generator = SystemRandomNumberGenerator()
        let baseFrequencies: [Double] = [0.42, 0.78, 1.15, 1.6, 2.05]
        let baseSpeeds: [Double] = [1.15, 1.85, 2.6, 3.4, 4.1]
        var raw: [Component] = []
        var totalAmplitude = 0.0
        for (index, baseFreq) in baseFrequencies.enumerated() {
            let amplitude = Double.random(in: 0.55...1.0, using: &generator) / (1.0 + Double(index) * 0.35)
            let frequency = baseFreq * Double.random(in: 0.82...1.22, using: &generator)
            let phase = Double.random(in: 0...(2 * .pi), using: &generator)
            let direction: Double = index % 2 == 0 ? 1 : -1
            let speed = baseSpeeds[index] * direction * Double.random(in: 0.8...1.25, using: &generator)
            raw.append(Component(amplitude: amplitude, frequency: frequency, phase: phase, speed: speed))
            totalAmplitude += amplitude
        }
        return raw.map {
            Component(amplitude: $0.amplitude / totalAmplitude, frequency: $0.frequency, phase: $0.phase, speed: $0.speed)
        }
    }()

    /// 归一化水面偏移（约 -1…1）。x 为距水槽左侧的点数，100pt 对应基准波长。
    static func surface(x: Double, time: Double) -> Double {
        let normalized = x / 100.0
        var value = 0.0
        for component in components {
            value += component.amplitude * sin(normalized * component.frequency * 2 * .pi + component.phase + time * component.speed)
        }
        // 缓变幅度调制：让波峰高低随时间随机起伏，不呈现规则周期
        let modulation = 0.72 + 0.28 * sin(time * 0.63 + 1.7) * sin(time * 0.29 + 0.4)
        return value * modulation
    }

    /// 按给定振幅换算成垂直偏移（pt）
    static func offset(x: CGFloat, time: Double, amplitude: CGFloat) -> CGFloat {
        CGFloat(surface(x: Double(x), time: time)) * amplitude
    }
}
