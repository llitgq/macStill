// UI 菜单栏常驻:三态图标 + 菜单(状态行/锁定占位/退出);锁定动作 M2 接入
import AppKit

final class MenuBarUI {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var statusLine: NSMenuItem?
    private var refreshTimer: Timer?

    func install() {
        let menu = NSMenu()
        statusLine = NSMenuItem(title: "状态获取中…", action: nil, keyEquivalent: "")
        menu.addItem(statusLine!)
        menu.addItem(.separator())
        let lockItem = NSMenuItem(title: "锁定…", action: nil, keyEquivalent: "")
        lockItem.isEnabled = false
        menu.addItem(lockItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "退出 macStill",
            action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        refresh()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    /// 图标与状态行每 2 秒对齐 StatusStore
    private func refresh() {
        let s = StatusStore.shared
        let symbol = s.locked ? "lock.fill" : "lock.open"
        item.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "macStill")
        statusLine?.title = "未锁定 · tap \(s.tapMounted ? "已挂载" : "未挂载") · 授权 listen=\(s.listenGranted) ax=\(s.axGranted)"
    }
}
