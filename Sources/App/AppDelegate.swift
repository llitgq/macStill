// App 装配根:日志→IPC→tap→菜单栏;只做装配,不含业务
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let ipc = IPCServer()
    private let tap = EventTapController.shared
    private lazy var bar = MenuBarUI()  // lazy:NSStatusItem 必须等 App 连上 WindowServer 再建(didFinishLaunching 首次取用)
    private let overlays = OverlayWindowController.shared
    private let badge = BadgeWindowController.shared
    private let hotkey = HotkeyController.shared
    private var splash: SplashController?   // 启动页(M6,V2 完整版):动画走完 onFinish 自关,nil 释放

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
        Log.info("启动页:开始播放(3s 进度条+2s 停留;GitHubSweeper 后台抓取随 play() 扳机)")
        splash = SplashController()
        splash?.onFinish = { [weak self] in self?.splashDone() }
        splash?.play()
    }

    /// 启动页动画走完(3s+2s):窗口已 orderOut,这里释放控制器
    private func splashDone() {
        Log.info("启动页:动画走完已收尾")
        splash = nil
    }

    func applicationWillTerminate(_ notification: Notification) {
        Log.info("macStill 退出")
    }
}
