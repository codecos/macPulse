import AppKit
import Foundation
import ServiceManagement

/// 开机自动启动（登录项）管理：使用 macOS 13+ 的 SMAppService.mainApp，
/// 无需 LaunchAgent 辅助程序或额外权限。
enum LaunchAtLogin {
    /// 当前是否已开启开机启动
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// 已注册但需要用户在「系统设置 → 登录项」中允许
    static var requiresApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    /// 切换开机启动状态；返回错误信息，成功返回 nil
    @discardableResult
    static func setEnabled(_ enabled: Bool) -> String? {
        do {
            let service = SMAppService.mainApp
            if enabled {
                if service.status != .enabled {
                    try service.register()
                }
            } else {
                if service.status == .enabled || service.status == .requiresApproval {
                    try service.unregister()
                }
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// 打开系统设置的登录项页面（当系统要求用户手动允许时使用）
    static func openLoginItemsSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }
}
