import AppKit
import QuartzCore

/// 菜单栏可视化视图：
/// - CPU：滚动的心电波形，使用率越高心跳越频繁（BPM 42→140）、振幅越大
/// - 内存：与面板一致的水槽（圆角水体 + 随机波面，无水槽框线），水位高度表示内存占用，颜色随压力变化
/// - 风扇：旋转的扇叶，转速随风扇转速比例加快
final class StatusBarMetricsView: NSView {
    static let preferredWidth: CGFloat = 94

    private var cpuUsage: Double = 0
    private var memoryUsage: Double = 0
    private var pressure: PressureLevel = .normal
    private var isWarmedUp = false
    private var fanFraction: Double = 0
    private var fanAvailable = false
    private var fanRPM: Double?

    // 低通滤波后的显示值（一阶指数平滑，时间常数与帧率无关）
    private var smoothedCPU: Double = 0
    private var smoothedMemory: Double = 0
    private var smoothedFan: Double = 0
    private var fanAngularVelocity: CGFloat = 0

    private var frameLink: CADisplayLink?
    private var activityToken: NSObjectProtocol?
    private var lastTimestamp: CFTimeInterval = 0
    private var beatPhase: CGFloat = 0
    private var fanAngle: CGFloat = 0
    private var waveTime: Double = 0
    private var isAnimating = false
    private var wantsAnimation = false

    private static let staticFanAngle: CGFloat = 0.55

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        frameLink?.invalidate()
        if let token = activityToken {
            ProcessInfo.processInfo.endActivity(token)
        }
    }

    /// 让鼠标事件穿透到状态栏按钮，保留原有的点击弹出/右键菜单行为。
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopDisplayLink()
        } else if wantsAnimation, frameLink == nil {
            startAnimating()
        }
    }

    func update(
        cpuUsage: Double,
        memoryUsage: Double,
        pressure: PressureLevel,
        isWarmedUp: Bool,
        fanFraction: Double,
        fanAvailable: Bool,
        fanRPM: Double?
    ) {
        self.cpuUsage = min(1, max(0, cpuUsage))
        self.memoryUsage = min(1, max(0, memoryUsage))
        self.pressure = pressure
        self.isWarmedUp = isWarmedUp
        self.fanFraction = min(1, max(0, fanFraction))
        self.fanAvailable = fanAvailable
        self.fanRPM = fanRPM
        updateAccessibility()
        needsDisplay = true
    }

    func startAnimating() {
        wantsAnimation = true
        guard frameLink == nil, window != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        // 与屏幕刷新同步，避免固定帧率定时器在 60/120Hz 屏幕上的不均匀抖动
        let link = displayLink(target: self, selector: #selector(handleDisplayLink(_:)))
        link.add(to: .main, forMode: .common)
        frameLink = link
        lastTimestamp = 0
        isAnimating = true
        // 防止 App Nap 在后台抑制动画刷新
        if activityToken == nil {
            activityToken = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep,
                reason: "MacPulse menu bar animation"
            )
        }
        needsDisplay = true
    }

    func stopAnimating() {
        wantsAnimation = false
        stopDisplayLink()
    }

    private func stopDisplayLink() {
        frameLink?.invalidate()
        frameLink = nil
        isAnimating = false
        if let token = activityToken {
            ProcessInfo.processInfo.endActivity(token)
            activityToken = nil
        }
    }

    @objc private func handleDisplayLink(_ link: CADisplayLink) {
        let now = link.timestamp > 0 ? link.timestamp : CACurrentMediaTime()
        let dt: Double
        if lastTimestamp > 0 {
            // 休眠唤醒或主线程卡顿后限制最大步长，避免动画跳变
            dt = max(0, min(now - lastTimestamp, 0.25))
        } else {
            dt = 1.0 / 60.0
        }
        lastTimestamp = now
        step(dt: dt)
        needsDisplay = true
    }

    /// 一阶低通滤波：alpha = 1 - e^(-dt/τ)，结果与刷新率无关
    private func lowPass(_ current: Double, _ target: Double, dt: Double, timeConstant: Double) -> Double {
        guard timeConstant > 0, dt > 0 else { return current }
        let alpha = 1 - exp(-dt / timeConstant)
        return current + (target - current) * alpha
    }

    private func lowPass(_ current: CGFloat, _ target: CGFloat, dt: Double, timeConstant: Double) -> CGFloat {
        CGFloat(lowPass(Double(current), Double(target), dt: dt, timeConstant: timeConstant))
    }

    /// 每帧按经过的时间推进：先对输入信号做低通滤波，再更新心跳相位与扇叶角度。
    private func step(dt: Double) {
        let dtf = CGFloat(dt)

        // 输入信号平滑：CPU / 内存 / 风扇转速比例
        smoothedCPU = lowPass(smoothedCPU, min(1, max(0, cpuUsage)), dt: dt, timeConstant: 0.9)
        smoothedMemory = lowPass(smoothedMemory, min(1, max(0, memoryUsage)), dt: dt, timeConstant: 0.45)
        let targetFan = fanAvailable ? min(1, max(0, fanFraction)) : 0
        smoothedFan = lowPass(smoothedFan, targetFan, dt: dt, timeConstant: 1.4)

        // 心跳相位：BPM 由滤波后的 CPU 决定，加速/减速都是渐变的
        let bpm = 42.0 + 98.0 * smoothedCPU
        beatPhase += CGFloat(bpm / 60.0) * dtf
        if beatPhase >= 1 {
            beatPhase.formTruncatingRemainder(dividingBy: 1)
        }

        // 扇叶角速度再经过一层低通，限制角加速度，避免转速样本变化引起抽搐
        let targetOmega: CGFloat = fanAvailable ? CGFloat(FanVisual.angularVelocity(fraction: smoothedFan)) : 0
        fanAngularVelocity = lowPass(fanAngularVelocity, targetOmega, dt: dt, timeConstant: 0.6)
        fanAngle += fanAngularVelocity * dtf
        fanAngle.formTruncatingRemainder(dividingBy: 2 * .pi)
        if fanAngle < 0 { fanAngle += 2 * .pi }

        // 水面波动时间
        waveTime += dt
        if waveTime > 3600 { waveTime.formTruncatingRemainder(dividingBy: 3600) }
    }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let cpu = isAnimating ? smoothedCPU : cpuUsage
        let memory = isAnimating ? smoothedMemory : memoryUsage
        let fan = isAnimating ? (fanAvailable ? smoothedFan : 0) : fanFraction
        Self.drawMetrics(
            in: bounds,
            cpu: cpu,
            memory: memory,
            pressure: pressure,
            isWarmedUp: isWarmedUp,
            beatPhase: isAnimating ? beatPhase : 0,
            fanFraction: fan,
            fanAvailable: fanAvailable,
            fanAngle: isAnimating ? fanAngle : Self.staticFanAngle,
            waveTime: isAnimating ? waveTime : 0,
            dark: dark
        )
    }

    private func updateAccessibility() {
        guard isWarmedUp else {
            setAccessibilityLabel("MacPulse：正在采样")
            return
        }
        var text = String(format: "MacPulse：CPU %.1f%%，内存 %.1f%%", cpuUsage * 100, memoryUsage * 100)
        if fanAvailable, let rpm = fanRPM {
            text += String(format: "，风扇 %.0f RPM", rpm)
        }
        setAccessibilityLabel(text)
    }

    // MARK: - Drawing

    private struct RGB {
        let r: CGFloat
        let g: CGFloat
        let b: CGFloat
    }

    private static let traceWidth: CGFloat = 32
    private static let gap: CGFloat = 7
    private static let levelWidth: CGFloat = 26
    private static let fanSize: CGFloat = 18

    static func drawMetrics(
        in bounds: CGRect,
        cpu: Double,
        memory: Double,
        pressure: PressureLevel,
        isWarmedUp: Bool,
        beatPhase: CGFloat,
        fanFraction: Double,
        fanAvailable: Bool,
        fanAngle: CGFloat,
        waveTime: Double,
        dark: Bool
    ) {
        guard bounds.width > 0, bounds.height > 0 else { return }

        let contentWidth = traceWidth + gap + levelWidth + gap + fanSize
        let startX = bounds.midX - contentWidth / 2
        let centerY = bounds.midY

        let clampedCPU = min(1, max(0, cpu))
        let clampedMemory = min(1, max(0, memory))
        let clampedFan = min(1, max(0, fanFraction))
        let label = dark ? RGB(r: 1, g: 1, b: 1) : RGB(r: 0, g: 0, b: 0)

        // MARK: CPU 心跳波形（滚动 ECG）

        let traceBounds = CGRect(
            x: startX,
            y: centerY - 10,
            width: traceWidth,
            height: 20
        )
        // 使用率越高：心跳越频繁（周期固定宽度，避免波形被压扁）；相位连续累积，不随刷新跳动
        let spacing: CGFloat = 26.0
        // 静态兜底时把一次心跳摆到波形正中间
        let staticScroll = spacing * 0.5 - traceBounds.width * 0.5
        let scroll = staticScroll + beatPhase * spacing

        let amplitudeFactor: CGFloat = isWarmedUp ? 0.55 + 0.45 * CGFloat(sqrt(clampedCPU)) : 0.40
        let amplitude = traceBounds.height * 0.45 * amplitudeFactor

        let trace = NSBezierPath()
        trace.lineWidth = 1.6
        trace.lineCapStyle = .round
        trace.lineJoinStyle = .round
        let step: CGFloat = 0.2
        var x: CGFloat = 0
        var started = false
        while x <= traceBounds.width + 0.001 {
            let value = waveform(at: x, scroll: scroll, spacing: spacing)
            let point = CGPoint(x: traceBounds.minX + x, y: centerY + value * amplitude)
            if started {
                trace.line(to: point)
            } else {
                trace.move(to: point)
                started = true
            }
            x += step
        }
        let cpuRGB = heatColor(clampedCPU, dark: dark)
        NSColor(
            srgbRed: cpuRGB.r,
            green: cpuRGB.g,
            blue: cpuRGB.b,
            alpha: isWarmedUp ? 0.96 : 0.34
        ).setStroke()
        trace.stroke()

        // MARK: 内存水位横线

        // 内存水槽：与面板同款——圆角水体 + 随机波面，无外框
        let tankRect = CGRect(
            x: startX + traceWidth + gap,
            y: centerY - 8,
            width: levelWidth,
            height: 16
        )
        let memRGB = memoryColor(pressure, dark: dark)
        let memColor = NSColor(srgbRed: memRGB.r, green: memRGB.g, blue: memRGB.b, alpha: 1)
        let fraction: CGFloat = isWarmedUp ? CGFloat(clampedMemory) : 0
        if fraction > 0.002 {
            let corner: CGFloat = 4
            let tankShape = NSBezierPath(roundedRect: tankRect, xRadius: corner, yRadius: corner)
            let inner = tankRect.insetBy(dx: 2.0, dy: 2.0)
            let levelY = inner.minY + inner.height * fraction
            let waveAmplitude: CGFloat = 1.3

            var surfacePoints: [CGPoint] = []
            var x = inner.minX
            while x <= inner.maxX + 0.001 {
                let pointX = min(x, inner.maxX)
                let offset = WaterWave.offset(x: pointX - tankRect.minX, time: waveTime, amplitude: waveAmplitude)
                surfacePoints.append(CGPoint(x: pointX, y: levelY + offset))
                x += 0.75
            }

            let surface = NSBezierPath()
            if let first = surfacePoints.first {
                surface.move(to: first)
                for point in surfacePoints.dropFirst() { surface.line(to: point) }
            }

            let body = NSBezierPath()
            if let first = surfacePoints.first {
                body.move(to: first)
                for point in surfacePoints.dropFirst() { body.line(to: point) }
                body.line(to: CGPoint(x: inner.maxX, y: tankRect.minY - 1))
                body.line(to: CGPoint(x: inner.minX, y: tankRect.minY - 1))
                body.close()
            }

            NSGraphicsContext.saveGraphicsState()
            tankShape.addClip()
            if let gradient = NSGradient(
                starting: memColor.withAlphaComponent(0.90),
                ending: memColor.withAlphaComponent(0.42)
            ) {
                gradient.draw(in: body, angle: -90)
            }
            surface.lineWidth = 1.4
            surface.lineJoinStyle = .round
            surface.lineCapStyle = .round
            memColor.setStroke()
            surface.stroke()
            NSGraphicsContext.restoreGraphicsState()
        } else if !isWarmedUp {
            // 采样预热阶段：显示空槽底色，不画框线
            let tankShape = NSBezierPath(roundedRect: tankRect, xRadius: 4, yRadius: 4)
            NSColor(srgbRed: label.r, green: label.g, blue: label.b, alpha: 0.08).setFill()
            tankShape.fill()
        }

        // MARK: 风扇（旋转扇叶）

        let fanCenter = CGPoint(
            x: startX + traceWidth + gap + levelWidth + gap + fanSize / 2,
            y: centerY
        )
        let fanColor: NSColor
        if fanAvailable {
            let fanRGB = heatColor(clampedFan, dark: dark)
            fanColor = NSColor(srgbRed: fanRGB.r, green: fanRGB.g, blue: fanRGB.b, alpha: 0.96)
        } else {
            fanColor = NSColor(srgbRed: label.r, green: label.g, blue: label.b, alpha: 0.36)
        }
        drawFan(in: fanCenter, radius: fanSize / 2, angle: fanAngle, color: fanColor)
    }

    /// 手绘 4 叶风扇：叶片绕圆心严格 4 重对称，旋转时不会因图标边界不对称而上下晃动。
    private static func drawFan(in center: CGPoint, radius: CGFloat, angle: CGFloat, color: NSColor) {
        guard radius > 0 else { return }
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.translateBy(x: center.x, y: center.y)
        context.rotate(by: angle)

        // 单个叶片（局部坐标：+y 朝外，0…1 为半径比例）
        func bladePath() -> CGPath {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 0.00, y: 0.26))
            p.addCurve(
                to: CGPoint(x: 0.40, y: 0.62),
                control1: CGPoint(x: 0.28, y: 0.28),
                control2: CGPoint(x: 0.42, y: 0.44)
            )
            p.addCurve(
                to: CGPoint(x: 0.26, y: 0.98),
                control1: CGPoint(x: 0.39, y: 0.78),
                control2: CGPoint(x: 0.35, y: 0.94)
            )
            p.addCurve(
                to: CGPoint(x: 0.03, y: 0.82),
                control1: CGPoint(x: 0.16, y: 1.02),
                control2: CGPoint(x: 0.07, y: 0.93)
            )
            p.addCurve(
                to: CGPoint(x: -0.06, y: 0.52),
                control1: CGPoint(x: -0.02, y: 0.71),
                control2: CGPoint(x: -0.07, y: 0.61)
            )
            p.addCurve(
                to: CGPoint(x: 0.00, y: 0.26),
                control1: CGPoint(x: -0.05, y: 0.42),
                control2: CGPoint(x: -0.03, y: 0.31)
            )
            p.closeSubpath()
            return p
        }

        context.setFillColor(color.cgColor)
        for index in 0..<4 {
            context.saveGState()
            context.rotate(by: CGFloat(index) * .pi / 2)
            context.scaleBy(x: radius, y: radius)
            context.addPath(bladePath())
            context.fillPath()
            context.restoreGState()
        }
        // 中心轴心
        let hub = radius * 0.24
        context.fillEllipse(in: CGRect(x: -hub, y: -hub, width: hub * 2, height: hub * 2))
        context.restoreGState()
    }

    /// 滚动 ECG：x 为波形内位置，scroll 为已滚过的距离，spacing 为一次心动周期的宽度
    private static func waveform(at x: CGFloat, scroll: CGFloat, spacing: CGFloat) -> CGFloat {
        guard spacing > 0 else { return 0 }
        var u = (x + scroll).truncatingRemainder(dividingBy: spacing)
        if u < 0 { u += spacing }
        let position = u / spacing
        return CGFloat(ECGShape.value(at: Double(position)))
    }

    private static func interpolate(_ stops: [(Double, RGB)], at value: Double) -> RGB {
        let t = min(1, max(0, value))
        if t <= stops[0].0 { return stops[0].1 }
        for index in 1..<stops.count {
            let lower = stops[index - 1]
            let upper = stops[index]
            if t <= upper.0 {
                let ratio = CGFloat((t - lower.0) / (upper.0 - lower.0))
                return RGB(
                    r: lower.1.r + (upper.1.r - lower.1.r) * ratio,
                    g: lower.1.g + (upper.1.g - lower.1.g) * ratio,
                    b: lower.1.b + (upper.1.b - lower.1.b) * ratio
                )
            }
        }
        return stops[stops.count - 1].1
    }

    /// CPU 负载与风扇转速共用的冷暖色阶：低=绿，高=橙/红
    private static func heatColor(_ fraction: Double, dark: Bool) -> RGB {
        let stops: [(Double, RGB)] = dark
            ? [
                (0.00, RGB(r: 0.25, g: 0.86, b: 0.58)),
                (0.45, RGB(r: 0.32, g: 0.88, b: 0.50)),
                (0.65, RGB(r: 0.98, g: 0.76, b: 0.26)),
                (0.82, RGB(r: 1.00, g: 0.63, b: 0.28)),
                (1.00, RGB(r: 1.00, g: 0.38, b: 0.36))
            ]
            : [
                (0.00, RGB(r: 0.05, g: 0.63, b: 0.39)),
                (0.45, RGB(r: 0.06, g: 0.66, b: 0.34)),
                (0.65, RGB(r: 0.85, g: 0.55, b: 0.04)),
                (0.82, RGB(r: 0.91, g: 0.42, b: 0.05)),
                (1.00, RGB(r: 0.85, g: 0.20, b: 0.20))
            ]
        return interpolate(stops, at: fraction)
    }

    private static func memoryColor(_ pressure: PressureLevel, dark: Bool) -> RGB {
        switch pressure {
        case .normal:
            return dark ? RGB(r: 0.36, g: 0.64, b: 1.00) : RGB(r: 0.00, g: 0.48, b: 0.96)
        case .warning:
            return dark ? RGB(r: 0.99, g: 0.76, b: 0.26) : RGB(r: 0.88, g: 0.56, b: 0.03)
        case .critical:
            return dark ? RGB(r: 1.00, g: 0.40, b: 0.38) : RGB(r: 0.86, g: 0.20, b: 0.20)
        }
    }

    // MARK: - Offscreen Rendering (Diagnostics)

    static func renderImage(
        width: CGFloat = preferredWidth,
        height: CGFloat = 24,
        cpu: Double,
        memory: Double,
        pressure: PressureLevel,
        isWarmedUp: Bool = true,
        beatPhase: CGFloat = 0,
        fanFraction: Double = 0,
        fanAvailable: Bool = true,
        fanAngle: CGFloat = staticFanAngle,
        waveTime: Double = 0.9,
        dark: Bool
    ) -> NSImage? {
        let size = CGSize(width: width, height: height)
        let scale: CGFloat = 2
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * scale),
            pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        if let context = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = context
            context.cgContext.clear(CGRect(origin: .zero, size: size))
            drawMetrics(
                in: CGRect(origin: .zero, size: size),
                cpu: cpu,
                memory: memory,
                pressure: pressure,
                isWarmedUp: isWarmedUp,
                beatPhase: beatPhase,
                fanFraction: fanFraction,
                fanAvailable: fanAvailable,
                fanAngle: fanAngle,
                waveTime: waveTime,
                dark: dark
            )
            context.flushGraphics()
        }
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: size)
        image.addRepresentation(rep)
        return image
    }
}
