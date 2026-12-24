import Foundation
import Combine
import AppKit

enum TopAppsMetric: String, Hashable {
    case cpu
    case memory
}

final class MonitorStore: ObservableObject {
    @Published private(set) var snapshot: SystemSnapshot
    @Published private(set) var history: [HistoryPoint] = []
    @Published private(set) var isRefreshing = false
    @Published private(set) var refreshInterval: Double
    /// 面板「应用」卡片的当前指标（CPU / 内存）
    @Published var topAppsMetric: TopAppsMetric = .cpu
    /// 是否已开启开机自动启动（登录项）
    @Published private(set) var launchAtLogin: Bool = LaunchAtLogin.isEnabled
    /// 已注册但需要用户在系统设置里允许
    @Published private(set) var launchAtLoginNeedsApproval: Bool = LaunchAtLogin.requiresApproval
    /// 面板是否正在显示：用于开始/暂停面板内的动画
    @Published var isPanelOpen = false {
        didSet {
            guard !isPreview else { return }
            if isPanelOpen {
                // 重复置 true 也调用 begin（其内部在计时器已运行时直接返回）
                panelAnimation.begin(cpu: currentCPUFraction, memory: snapshot.memory.usedFraction, fan: currentFanFraction)
            } else if oldValue {
                panelAnimation.suspend()
            }
        }
    }

    /// 面板内动画（心跳 / 水箱 / 扇叶）共享模型
    let panelAnimation = PanelAnimationModel()

    let intervals: [Double] = [1, 2, 3, 5]

    private static let intervalDefaultsKey = "refreshInterval"
    private let engine: MonitorEngine?
    private let queue = DispatchQueue(label: "com.coo.macpulse.metrics", qos: .utility)
    private var timer: Timer?
    private var isSampling = false
    private var isPreview: Bool

    // MARK: - Live

    init() {
        let engine = MonitorEngine()
        self.engine = engine
        isPreview = false
        refreshInterval = Self.loadInterval()
        snapshot = engine.sample()
        panelAnimation.setTargets(cpu: currentCPUFraction, memory: snapshot.memory.usedFraction, fan: currentFanFraction)
        startTimer()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.refresh()
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    // MARK: - Preview / Diagnostics

    init(previewSnapshot: SystemSnapshot, history: [HistoryPoint] = [], interval: Double = 2) {
        engine = nil
        isPreview = true
        refreshInterval = interval
        snapshot = previewSnapshot
        self.history = history
        isPanelOpen = true
        panelAnimation.snap(cpu: previewCPUFraction, memory: previewSnapshot.memory.usedFraction, fan: previewFanFraction)
    }

    private var currentCPUFraction: Double {
        snapshot.cpu.isWarmedUp ? min(1, max(0, snapshot.cpu.totalUsage)) : 0
    }

    private var currentFanFraction: Double {
        guard snapshot.fans.isAvailable, snapshot.fans.status != FanSampler.passiveStatus else { return 0 }
        return min(1, max(0, snapshot.fans.fans.compactMap { $0.speedFraction }.max() ?? 0))
    }

    private var previewCPUFraction: Double {
        snapshot.cpu.isWarmedUp ? min(1, max(0, snapshot.cpu.totalUsage)) : 0
    }

    private var previewFanFraction: Double {
        guard snapshot.fans.isAvailable, snapshot.fans.status != FanSampler.passiveStatus else { return 0 }
        return min(1, max(0, snapshot.fans.fans.compactMap { $0.speedFraction }.max() ?? 0))
    }

    deinit {
        timer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    func refresh() {
        guard let engine, !isSampling else { return }
        isSampling = true
        isRefreshing = true
        queue.async { [weak self] in
            let next = engine.sample()
            DispatchQueue.main.async {
                guard let self else { return }
                self.isSampling = false
                self.isRefreshing = false
                self.apply(next)
            }
        }
    }

    func setInterval(_ seconds: Double) {
        guard seconds != refreshInterval else { return }
        refreshInterval = seconds
        UserDefaults.standard.set(seconds, forKey: Self.intervalDefaultsKey)
        if !isPreview {
            startTimer()
        }
    }

    @objc private func handleWake() {
        refresh()
    }

    /// 重新读取开机启动状态（系统设置可能被外部修改）
    func refreshLaunchAtLoginState() {
        launchAtLogin = LaunchAtLogin.isEnabled
        launchAtLoginNeedsApproval = LaunchAtLogin.requiresApproval
    }

    /// 切换开机自动启动
    func setLaunchAtLogin(_ enabled: Bool) {
        let error = LaunchAtLogin.setEnabled(enabled)
        refreshLaunchAtLoginState()
        guard let error else { return }
        let alert = NSAlert()
        alert.messageText = enabled ? "无法开启开机自动启动" : "无法关闭开机自动启动"
        alert.informativeText = error
        alert.alertStyle = .warning
        alert.addButton(withTitle: "好")
        alert.runModal()
    }

    private func apply(_ next: SystemSnapshot) {
        snapshot = next
        panelAnimation.setTargets(cpu: currentCPUFraction, memory: next.memory.usedFraction, fan: currentFanFraction)
        guard next.cpu.isWarmedUp else { return }
        let point = HistoryPoint(
            timestamp: next.timestamp,
            cpu: next.cpu.totalUsage,
            memory: next.memory.usedFraction,
            fan: next.fans.fans.first?.speedFraction
        )
        history.append(point)
        if history.count > 90 {
            history.removeFirst(history.count - 90)
        }
    }

    private func startTimer() {
        timer?.invalidate()
        let newTimer = Timer(timeInterval: refreshInterval, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        newTimer.tolerance = refreshInterval * 0.1
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private static func loadInterval() -> Double {
        let stored = UserDefaults.standard.double(forKey: intervalDefaultsKey)
        return [1.0, 2.0, 3.0, 5.0].contains(stored) ? stored : 2.0
    }
}
