import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: MonitorStore?
    private var statusBar: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let store = MonitorStore()
        self.store = store
        statusBar = StatusBarController(store: store)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
