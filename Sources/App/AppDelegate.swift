// App 装配根:日志→IPC→tap→菜单栏;只做装配,不含业务
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let ipc = IPCServer()
    private let tap = EventTapController.shared
    private lazy var bar = MenuBarUI()  // lazy:NSStatusItem 必须等 App 连上 WindowServer 再建(didFinishLaunching 首次取用)
    private let overlays = OverlayWindowController.shared
    private let badge = BadgeWindowController.shared
    private let hotkey = HotkeyController.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.boot()
        Log.info("macStill 启动 v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")
        ipc.start()
        tap.start()
        bar.install()
        overlays.start()
        badge.start()
        hotkey.start()
        Autostart.syncAtLaunch()
    }

    func applicationWillTerminate(_ notification: Notification) {
        Log.info("macStill 退出")
    }
}
