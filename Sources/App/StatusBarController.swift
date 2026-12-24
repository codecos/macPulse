import AppKit
import Combine
import SwiftUI

final class StatusBarController: NSObject, NSPopoverDelegate {
    private let store: MonitorStore
    private let statusItem: NSStatusItem
    private let metricsView = StatusBarMetricsView(
        frame: NSRect(x: 0, y: 0, width: StatusBarMetricsView.preferredWidth, height: NSStatusBar.system.thickness)
    )
    private let popover = NSPopover()
    private var cancellables = Set<AnyCancellable>()
    private var eventMonitors: [Any] = []
    private var resignObserver: NSObjectProtocol?
    private var isPopoverVisible = false
    private var isClosing = false
    private var pendingShow = false

    init(store: MonitorStore) {
        self.store = store
        statusItem = NSStatusBar.system.statusItem(withLength: StatusBarMetricsView.preferredWidth)
        super.init()
        configureButton()
        configurePopover()
        store.$snapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] snapshot in
                self?.updateButton(snapshot)
            }
            .store(in: &cancellables)
        updateButton(store.snapshot)
        metricsView.startAnimating()
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(handleClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.title = ""
        button.image = nil
        button.toolTip = "MacPulse — 本机工作状态"
        button.addSubview(metricsView)
        metricsView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            metricsView.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            metricsView.trailingAnchor.constraint(equalTo: button.trailingAnchor),
            metricsView.topAnchor.constraint(equalTo: button.topAnchor),
            metricsView.bottomAnchor.constraint(equalTo: button.bottomAnchor)
        ])
    }

    private func configurePopover() {
        let root = DashboardView(store: store)
            .frame(width: DashboardMetrics.width, height: DashboardMetrics.height)
        let controller = NSHostingController(rootView: root)
        controller.view.frame = NSRect(x: 0, y: 0, width: DashboardMetrics.width, height: DashboardMetrics.height)
        popover.contentViewController = controller
        popover.contentSize = NSSize(width: DashboardMetrics.width, height: DashboardMetrics.height)
        // 不使用 .transient：它会在点击状态栏图标时先于按钮动作关闭弹窗并吞掉点击，
        // 导致“显示/隐藏”切换错位。改为 .applicationDefined 并由事件监听负责点击外部关闭。
        popover.behavior = .applicationDefined
        popover.animates = true
        popover.delegate = self
    }

    private func updateButton(_ snapshot: SystemSnapshot) {
        let activeFan = snapshot.fans.fans.max { ($0.speedFraction ?? 0) < ($1.speedFraction ?? 0) }
        let isPassive = snapshot.fans.status == FanSampler.passiveStatus
        // 被动散热机型（0 RPM）不转动扇叶，显示为灰色静止图标
        let fanAvailable = snapshot.fans.isAvailable && activeFan != nil && !isPassive
        metricsView.update(
            cpuUsage: snapshot.cpu.totalUsage,
            memoryUsage: snapshot.memory.usedFraction,
            pressure: snapshot.memory.pressureLevel,
            isWarmedUp: snapshot.cpu.isWarmedUp,
            fanFraction: activeFan?.speedFraction ?? 0,
            fanAvailable: fanAvailable,
            fanRPM: activeFan?.currentRPM
        )
        guard let button = statusItem.button else { return }
        if snapshot.cpu.isWarmedUp {
            let cpu = Int((snapshot.cpu.totalUsage * 100).rounded())
            let memory = Int((snapshot.memory.usedFraction * 100).rounded())
            let fanText: String
            if isPassive {
                fanText = "被动散热（无风扇）"
            } else if let fan = snapshot.fans.fans.first, let rpm = fan.currentRPM {
                fanText = "风扇 \(Int(rpm.rounded())) RPM"
            } else {
                fanText = "风扇\(snapshot.fans.status)"
            }
            let summary = "MacPulse — CPU \(cpu)% · 内存 \(memory)% · \(fanText)"
            button.toolTip = summary
            button.setAccessibilityLabel(summary)
        } else {
            button.toolTip = "MacPulse — 正在采样…"
            button.setAccessibilityLabel("MacPulse — 正在采样")
        }
    }

    @objc private func handleClick(_ sender: Any?) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            closePopover()
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    func togglePopover() {
        if isPopoverVisible {
            closePopover()
        } else {
            showPopover()
        }
    }

    /// isPopoverVisible 表示逻辑上的“面板应显示”状态（含正在关闭动画中又重新打开的过渡态）。
    func showPopover() {
        guard let button = statusItem.button else { return }
        isPopoverVisible = true
        store.isPanelOpen = true
        store.refresh()
        if isClosing {
            // 上一次关闭动画尚未结束：等 didClose 到达后再真正 show，期间动画计时器保持运行
            pendingShow = true
            return
        }
        if popover.isShown {
            installEventMonitors()
            return
        }
        pendingShow = false
        presentPopover(button)
    }

    private func presentPopover(_ button: NSStatusBarButton) {
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
        installEventMonitors()
    }

    private func closePopover() {
        pendingShow = false
        isPopoverVisible = false
        store.isPanelOpen = false
        removeEventMonitors()
        if popover.isShown || isClosing {
            isClosing = true
            popover.performClose(nil)
        }
    }

    func popoverWillClose(_ notification: Notification) {
        isClosing = true
    }

    func popoverDidClose(_ notification: Notification) {
        isClosing = false
        // 关闭动画期间用户又点了打开：等这次关闭完成后重新显示，动画逻辑保持为打开
        if pendingShow, isPopoverVisible, let button = statusItem.button {
            pendingShow = false
            store.isPanelOpen = true
            presentPopover(button)
            return
        }
        pendingShow = false
        if !isPopoverVisible {
            store.isPanelOpen = false
            removeEventMonitors()
        }
    }

    /// 监听弹窗外部点击 / Esc，实现与 transient 相同的“点击外部自动收起”，
    /// 但不会干扰状态栏按钮自身的切换动作。
    private func installEventMonitors() {
        removeEventMonitors()

        let globalMouse = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            DispatchQueue.main.async { self?.closePopover() }
        }
        if let globalMouse {
            eventMonitors.append(globalMouse)
        }

        let localEvents = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 {
                    self.closePopover()
                    return nil
                }
                return event
            }
            if let popWindow = self.popover.contentViewController?.view.window, event.window === popWindow {
                return event
            }
            if let button = self.statusItem.button, let buttonWindow = button.window, event.window === buttonWindow {
                let location = button.convert(event.locationInWindow, from: nil)
                if button.bounds.contains(location) {
                    // 交给状态栏按钮的 action 处理切换，不在这里关闭
                    return event
                }
            }
            self.closePopover()
            return event
        }
        if let localEvents {
            eventMonitors.append(localEvents)
        }

        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async { self?.closePopover() }
        }
    }

    private func removeEventMonitors() {
        for monitor in eventMonitors {
            NSEvent.removeMonitor(monitor)
        }
        eventMonitors.removeAll()
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
            self.resignObserver = nil
        }
    }

    private func showContextMenu() {
        guard let button = statusItem.button else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        // 菜单从状态栏按钮弹出时会继承菜单栏的深色外观，这里显式跟随系统外观（浅色/深色）
        let systemAppearance = NSApp.effectiveAppearance
        menu.appearance = systemAppearance

        let open = NSMenuItem(title: "打开状态面板", action: #selector(menuOpen), keyEquivalent: "")
        open.target = self
        menu.addItem(open)

        let refresh = NSMenuItem(title: "立即刷新", action: #selector(menuRefresh), keyEquivalent: "")
        refresh.target = self
        menu.addItem(refresh)

        menu.addItem(.separator())

        let intervalRoot = NSMenuItem(title: "刷新间隔", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        submenu.appearance = systemAppearance
        for seconds in store.intervals {
            let item = NSMenuItem(title: "每 \(Int(seconds)) 秒", action: #selector(menuSetInterval(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = NSNumber(value: seconds)
            item.state = abs(store.refreshInterval - seconds) < 0.01 ? .on : .off
            submenu.addItem(item)
        }
        intervalRoot.submenu = submenu
        menu.addItem(intervalRoot)

        store.refreshLaunchAtLoginState()
        let launch = NSMenuItem(
            title: store.launchAtLoginNeedsApproval ? "开机自动启动（需在系统设置中允许）" : "开机自动启动",
            action: #selector(menuToggleLaunchAtLogin(_:)),
            keyEquivalent: ""
        )
        launch.target = self
        launch.state = store.launchAtLogin ? .on : .off
        menu.addItem(launch)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "退出 MacPulse", action: #selector(menuQuit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func menuOpen() { showPopover() }

    @objc private func menuRefresh() { store.refresh() }

    @objc private func menuSetInterval(_ sender: NSMenuItem) {
        if let number = sender.representedObject as? NSNumber {
            store.setInterval(number.doubleValue)
        }
    }

    @objc private func menuToggleLaunchAtLogin(_ sender: NSMenuItem) {
        if store.launchAtLoginNeedsApproval {
            // 系统要求用户手动确认：打开登录项设置页面
            LaunchAtLogin.openLoginItemsSettings()
            return
        }
        store.setLaunchAtLogin(!store.launchAtLogin)
    }

    @objc private func menuQuit() { NSApp.terminate(nil) }
}
