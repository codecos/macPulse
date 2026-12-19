import AppKit

let arguments = CommandLine.arguments

if arguments.contains("--help") || arguments.contains("-h") {
    print("""
    MacPulse — macOS 菜单栏工作状态监视器

    用法:
      MacPulse                                               启动菜单栏应用
      MacPulse --dump                                        采样 2 秒并打印状态摘要（自检）
      MacPulse --render DIR                                  用示例数据渲染亮/暗界面预览图
      MacPulse --render-variants DIR                         渲染双风扇与无风扇变体预览图
      MacPulse --render-live DIR                             用实时采集数据渲染界面图
      MacPulse --render-statusbar DIR                        渲染菜单栏心率/水位指示器预览图
    """)
    exit(0)
}

let application = NSApplication.shared

if arguments.contains("--dump") {
    Diagnostics.dump()
    exit(0)
}

if let index = arguments.firstIndex(of: "--render"), index + 1 < arguments.count {
    application.setActivationPolicy(.accessory)
    Diagnostics.renderPreview(to: arguments[index + 1])
    exit(Diagnostics.exitCode)
}

if let index = arguments.firstIndex(of: "--render-variants"), index + 1 < arguments.count {
    application.setActivationPolicy(.accessory)
    Diagnostics.renderVariants(to: arguments[index + 1])
    exit(Diagnostics.exitCode)
}

if let index = arguments.firstIndex(of: "--render-live"), index + 1 < arguments.count {
    application.setActivationPolicy(.accessory)
    Diagnostics.renderLive(to: arguments[index + 1])
    exit(Diagnostics.exitCode)
}

if let index = arguments.firstIndex(of: "--render-statusbar"), index + 1 < arguments.count {
    application.setActivationPolicy(.accessory)
    Diagnostics.renderStatusBar(to: arguments[index + 1])
    exit(Diagnostics.exitCode)
}

let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
