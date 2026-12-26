// UI 样式选择器:快捷键触发且默认样式关时弹出;⌘⇥ 切换器风格横排条+底部密码框(空=走常驻密码),点卡片即锁,Esc 关
import AppKit

final class LockPickerPanel: NSObject, NSTextFieldDelegate {
    static let shared = LockPickerPanel()
    private var window: NSWindow?
    private var nameLabel: NSTextField?
    private var pwField: NSSecureTextField?
    private var hoverMode: String?

    private static let styles: [(mode: String, gif: String, title: String)] = [
        ("normal", "style-normal", "正常画面"),
        ("dim", "style-dim", "变暗"),
        ("black", "style-black", "全黑"),
        ("dimtext", "style-dimtext", "变暗+文字"),
    ]

    /// 统一入口:mode 为空=弹选择器;有值=直接走该样式(需密码照弹面板)
    func triggerLock(mode: String) {
        if mode.isEmpty {
            show()
        } else {
            Self.startLock(mode: mode)
        }
    }

    func show() {
        if window == nil { build() }
        pwField?.stringValue = ""
        pwField?.placeholderString = ConfigStore.current().standingPassword != nil
            ? "密码(留空=走常驻密码;点卡片即锁)" : "一次性密码(可留空;点卡片即锁)"
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        pwField?.becomeFirstResponder()
    }

    /// 菜单/快捷键直锁共用的锁定流程:password-required=on 先收单次密码
    static func startLock(mode: String) {
        if ConfigStore.current().passwordRequired {
            LockPromptController.shared.prompt(mode: mode) { pw in
                lockNow(mode: mode, password: pw)
            }
        } else {
            lockNow(mode: mode, password: "")
        }
    }

    private static func lockNow(mode: String, password: String) {
        LockPickerPanel.shared.close()
        let cfg = ConfigStore.current()
        let minutes = max(1, min(cfg.timeoutMinutes, 1440))
        let r = LockEngine.shared.lock(password: password, mode: mode,
            timeoutSec: Double(minutes * 60), replace: false)
        if !r.ok {
            let a = NSAlert()
            a.messageText = "锁定失败"
            a.informativeText = r.hint
            a.runModal()
        }
    }

    /// 选择器内提交:字段即密码(空=由引擎判常驻密码兜底),不二次弹框;面板不留明文
    private func submit(mode: String) {
        let pw = pwField?.stringValue ?? ""
        pwField?.stringValue = ""
        close()
        Self.lockNow(mode: mode, password: pw)
    }

    @objc private func fieldGo() {
        if let m = hoverMode { submit(mode: m) }
    }

    /// 输入框内 Esc=关选择器(无边框窗没有关闭钮,必须保这条路)
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            pwField?.stringValue = ""
            close()
            return true
        }
        return false
    }

    private func close() {
        window?.orderOut(nil)
    }

    /// 装配:⌘⇥ 切换器风格——hud 暗圆角条,四枚 GIF 卡横排,下方密码框,底部文字随悬停项切换
    private func build() {
        let w = SwitcherPanelWindow(contentRect: NSRect(x: 0, y: 0, width: 392, height: 150),
            backing: .buffered, defer: false) { [weak self] in self?.close() }
        let strip = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 392, height: 150))
        strip.material = .hudWindow
        strip.state = .active
        strip.wantsLayer = true
        strip.layer?.cornerRadius = 14
        strip.layer?.masksToBounds = true
        strip.layer?.borderWidth = 1
        strip.layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
        let f = NSSecureTextField(frame: NSRect(x: 16, y: 100, width: 360, height: 22))
        f.target = self
        f.action = #selector(fieldGo)
        f.delegate = self
        strip.addSubview(f)
        pwField = f
        let label = NSTextField(labelWithString: "选择锁定样式")
        label.font = NSFont.systemFont(ofSize: 12)
        label.textColor = .white
        label.alignment = .center
        label.frame = NSRect(x: 16, y: 126, width: 360, height: 16)
        strip.addSubview(label)
        nameLabel = label
        for (idx, s) in Self.styles.enumerated() {
            let mode = s.mode
            let card = PickerCardView(gif: s.gif, title: s.title,
                frame: NSRect(x: 18 + idx * 92, y: 10, width: 90, height: 88),
                onHover: { [weak self] h in
                    self?.hoverMode = h ? mode : nil
                    self?.nameLabel?.stringValue = h ? s.title : "选择锁定样式"
                },
                onSelect: { [weak self] in self?.submit(mode: mode) })
            strip.addSubview(card)
        }
        w.contentView = strip
        window = w
    }
}
