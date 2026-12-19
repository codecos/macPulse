import Foundation
import AppKit
import Combine
import QuartzCore

/// 风扇动画参数：扇叶角速度（弧度/秒）随风扇转速占量程的比例非线性增大，
/// 空闲（1000/5000）转得慢，转速越高区别越明显，高速时明显加速。
enum FanVisual {
    static func angularVelocity(fraction: Double) -> Double {
        let f = min(1, max(0, fraction))
        return 0.55 + 7.0 * pow(f, 1.2)
    }
}

/// 面板内动画状态：由定时间隔驱动，连续累积相位与角度，
/// 输入值只作为平滑后的目标，避免每次快照刷新时画面跳变。
struct PanelAnimationState {
    var beatPhase: Double = 0.10
    var fanAngle: Double = -0.60
    var wavePhase: Double = 0
    var cpu: Double = 0
    var memory: Double = 0
    var fan: Double = 0
}

final class PanelAnimationModel: ObservableObject {
    @Published private(set) var state = PanelAnimationState()

    private var timer: Timer?
    private var lastTimestamp: CFTimeInterval = 0

    private var targetCPU = 0.0
    private var targetMemory = 0.0
    private var targetFan = 0.0
    private var smoothedCPU = 0.0
    private var smoothedMemory = 0.0
    private var smoothedFan = 0.0
    private var fanOmega = 0.0

    private var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private func clamp(_ value: Double) -> Double {
        min(1, max(0, value))
    }

    /// 静态快照（预览渲染 / 无动画环境）
    func snap(cpu: Double, memory: Double, fan: Double) {
        targetCPU = clamp(cpu)
        targetMemory = clamp(memory)
        targetFan = clamp(fan)
        smoothedCPU = targetCPU
        smoothedMemory = targetMemory
        smoothedFan = targetFan
        fanOmega = FanVisual.angularVelocity(fraction: smoothedFan)
        state.cpu = smoothedCPU
        state.memory = smoothedMemory
        state.fan = smoothedFan
    }

    /// 每次采样刷新只更新目标值，由动画循环做平滑过渡
    func setTargets(cpu: Double, memory: Double, fan: Double) {
        targetCPU = clamp(cpu)
        targetMemory = clamp(memory)
        targetFan = clamp(fan)
    }

    /// 面板打开：从当前目标值起步并启动动画循环
    func begin(cpu: Double, memory: Double, fan: Double) {
        setTargets(cpu: cpu, memory: memory, fan: fan)
        smoothedCPU = targetCPU
        smoothedMemory = targetMemory
        smoothedFan = targetFan
        fanOmega = FanVisual.angularVelocity(fraction: smoothedFan)
        state.cpu = smoothedCPU
        state.memory = smoothedMemory
        state.fan = smoothedFan
        guard timer == nil, !reduceMotion else { return }

        let newTimer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.step(at: CACurrentMediaTime())
        }
        newTimer.tolerance = 0.004
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
        lastTimestamp = 0
    }

    /// 面板关闭：暂停动画
    func suspend() {
        timer?.invalidate()
        timer = nil
        lastTimestamp = 0
    }

    deinit {
        timer?.invalidate()
    }

    private func lowPass(_ current: Double, _ target: Double, dt: Double, tau: Double) -> Double {
        guard tau > 0, dt > 0 else { return current }
        let alpha = 1 - exp(-dt / tau)
        return current + (target - current) * alpha
    }

    private func step(at timestamp: CFTimeInterval) {
        let dt: Double
        if lastTimestamp > 0 {
            dt = min(max(timestamp - lastTimestamp, 0), 0.1)
        } else {
            dt = 1.0 / 60.0
        }
        lastTimestamp = timestamp

        // 平滑目标：CPU / 内存 / 风扇转速比例
        smoothedCPU = lowPass(smoothedCPU, targetCPU, dt: dt, tau: 1.3)
        smoothedMemory = lowPass(smoothedMemory, targetMemory, dt: dt, tau: 0.7)
        smoothedFan = lowPass(smoothedFan, targetFan, dt: dt, tau: 1.4)

        // 心跳：CPU 越高心跳越快（45 → 140 次/分）；相位累积推进，周期变化时不会跳变
        let bpm = 45.0 + 95.0 * smoothedCPU
        var beat = state.beatPhase + (bpm / 60.0) * dt
        beat.formTruncatingRemainder(dividingBy: 1.0)

        // 扇叶角速度再平滑一层，避免转速样本变化导致忽快忽慢
        let omegaTarget = FanVisual.angularVelocity(fraction: smoothedFan)
        fanOmega = lowPass(fanOmega, omegaTarget, dt: dt, tau: 0.6)
        var angle = state.fanAngle + fanOmega * dt
        angle.formTruncatingRemainder(dividingBy: 2 * Double.pi)
        if angle < 0 { angle += 2 * Double.pi }

        // 水面波动时间（秒）
        var wave = state.wavePhase + dt
        if wave > 3600 { wave.formTruncatingRemainder(dividingBy: 3600) }

        state = PanelAnimationState(
            beatPhase: beat,
            fanAngle: angle,
            wavePhase: wave,
            cpu: smoothedCPU,
            memory: smoothedMemory,
            fan: smoothedFan
        )
    }
}
