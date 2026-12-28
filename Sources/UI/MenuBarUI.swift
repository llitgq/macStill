// UI 菜单栏常驻:状态项 splash.gif 帧动画常态循环+点击 pulse(三态角标逐帧合成;动画器不可用降级静态 logo 工厂)+菜单(状态/锁定子菜单/解锁/peek/设置/权限引导/退出)
import AppKit

final class MenuBarUI: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var refreshTimer: Timer?
    private var animatorActive = false   // splash.gif 动画器是否接管状态项(GIF 缺失=false 走静态降级)

    func install() {
        let m = NSMenu()
        m.delegate = self
        m.autoenablesItems = false
        item.menu = m
        if let b = item.button {
            animatorActive = MainActor.assumeIsolated { StatusIconAnimator.shared.bind(b) }
        }
        refreshIcon()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.refreshIcon()   // 图标每 2 秒对齐状态;菜单内容展开时重建(menuNeedsUpdate)
        }
    }

    /// 动画器接管时只对账状态(帧由 Timer 换,禁止直写 image 抢帧);降级态沿用静态三态工厂,SF Symbol 兜底
    private func refreshIcon() {
        let s = StatusStore.shared
        let healthy = s.tapMounted && s.listenGranted && s.axGranted
        if animatorActive {
            MainActor.assumeIsolated { StatusIconAnimator.shared.setState(locked: s.locked, healthy: healthy) }
            return
        }
        if let img = StatusIconFactory.icon(locked: s.locked, healthy: healthy) {
            item.button?.image = img
        } else {
            let name = !healthy ? "exclamationmark.triangle" : (s.locked ? "lock.fill" : "lock.open")
            item.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "macStill")
        }
    }

    /// 菜单每次展开时重建,标题/可用态与 StatusStore 对齐;点击动效=动画器 pulse 加速一轮
    func menuNeedsUpdate(_ menu: NSMenu) {
        if animatorActive { MainActor.assumeIsolated { StatusIconAnimator.shared.pulse() } }
        menu.removeAllItems()
        let s = StatusStore.shared
        let healthy = s.tapMounted && s.listenGranted && s.axGranted
        let statusText: String
        if !healthy {
            statusText = "权限缺失 · 输入监控 \(s.listenGranted ? "✓" : "✗") · 辅助功能 \(s.axGranted ? "✓" : "✗")"
        } else if s.locked {
            statusText = "已锁定 · \(s.mode)"
        } else {
            statusText = "未锁定 · tap 已挂载"
        }
        let st = NSMenuItem(title: statusText, action: nil, keyEquivalent: "")
        st.isEnabled = false
        menu.addItem(st)
        menu.addItem(.separator())
        if s.locked {
            let unlockItem = NSMenuItem(title: "解锁", action: #selector(doUnlock), keyEquivalent: "")
            unlockItem.target = self
            menu.addItem(unlockItem)
            let peekItem = NSMenuItem(title: "放亮 5 秒(peek)", action: #selector(doPeek), keyEquivalent: "")
            peekItem.target = self
            menu.addItem(peekItem)
        } else {
            let lockRoot = NSMenuItem(title: "锁定", action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for (mode, title) in [("normal", "正常画面"), ("dim", "变暗"), ("black", "全黑"), ("dimtext", "变暗+文字")] {
                let it = NSMenuItem(title: title, action: #selector(doLock(_:)), keyEquivalent: "")
                it.target = self
                it.representedObject = mode
                sub.addItem(it)
            }
            lockRoot.submenu = sub
            menu.addItem(lockRoot)
        }
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "设置…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let guide = NSMenuItem(title: "权限引导…", action: #selector(openGuide), keyEquivalent: "")
        guide.target = self
        menu.addItem(guide)
        menu.addItem(.separator())
        let about = NSMenuItem(title: "关于 macStill", action: #selector(openAbout), keyEquivalent: "")
        about.target = self
        menu.addItem(about)   // 用户拍板(2026-12-26):关于放菜单最底部,紧邻退出
        menu.addItem(NSMenuItem(title: "退出 macStill", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        refreshIcon()
    }

    /// 菜单锁定:统一走 LockPickerPanel 流程(password-required=on 先弹单次密码面板)
    @objc private func doLock(_ sender: NSMenuItem) {
        guard let mode = sender.representedObject as? String else { return }
        LockPickerPanel.startLock(mode: mode)
    }

    @objc private func doUnlock(_ sender: NSMenuItem) {
        _ = LockEngine.shared.unlock(reason: "菜单手动解锁")
    }

    @objc private func doPeek(_ sender: NSMenuItem) {
        NotificationCenter.default.post(name: .macStillPeek, object: nil, userInfo: ["seconds": 5])
    }

    @objc private func openSettings(_ sender: NSMenuItem) { SettingsWindowController.shared.show() }
    @objc private func openGuide(_ sender: NSMenuItem) { PermissionGuideController.shared.show() }
    @objc private func openAbout(_ sender: NSMenuItem) { AboutWindowController.shared.show() }
}
