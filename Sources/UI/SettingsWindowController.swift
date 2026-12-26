// UI 设置窗:常驻密码/逃生(次数可设 2-9)/默认样式/锁定文字/超时/自启/角标/快捷键可视化;改动即存即生效;常驻密码明文存 0600 本地(用户拍板),面板不留明文
import AppKit

final class SettingsWindowController: NSObject, NSTextFieldDelegate {
    static let shared = SettingsWindowController()
    private var window: NSWindow?

    private var standingField: NSSecureTextField!
    private var standingStatus: NSTextField!
    private var keyCheck: NSButton!
    private var keyPopup: NSPopUpButton!
    private var keyCodeField: NSTextField!
    private var keyCountField: NSTextField!
    private var clickCheck: NSButton!
    private var clickPopup: NSPopUpButton!
    private var clickCountField: NSTextField!
    private var modePopup: NSPopUpButton!
    private var defaultModeCheck: NSButton!
    private var messageField: NSTextField!
    private var timeoutField: NSTextField!
    private var autostartCheck: NSButton!
    private var badgeCheck: NSButton!
    private var hotkeyCheck: NSButton!
    private var hotkeyRecorder: HotkeyRecorderControl!

    /// 逃生键常用键码;code<0 =「自定义」占位项(以键码输入框为准)
    private let knownKeys: [(name: String, code: Int)] =
        [("fn", 63), ("A", 0), ("Option", 58), ("Command", 55), ("自定义…", -1)]

    func show() {
        if window == nil { build() }
        reload()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    // MARK: 装配(分四段各成函数,守住装配 ≤80 行红线)

    private func build() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 480),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "macStill 设置"
        w.isReleasedWhenClosed = false
        w.center()
        let grid = NSGridView(numberOfColumns: 3, rows: 0)
        grid.rowSpacing = 9
        grid.columnSpacing = 10
        grid.rowAlignment = .firstBaseline
        buildUnlockSection(grid)
        buildEscapeSection(grid)
        buildStyleSection(grid)
        buildOtherSection(grid)
        let fit = grid.fittingSize
        w.setContentSize(NSSize(width: max(560, fit.width + 44), height: fit.height + 28))
        let host = NSView(frame: NSRect(x: 0, y: 0, width: fit.width + 44, height: fit.height + 28))
        grid.frame = NSRect(x: 22, y: 14, width: fit.width, height: fit.height)
        host.addSubview(grid)
        w.contentView = host
        window = w
    }

    private func buildUnlockSection(_ grid: NSGridView) {
        grid.addRow(with: [sectionLabel("解锁")])
        standingField = NSSecureTextField(string: "")
        standingField.placeholderString = "新密码"
        standingField.widthAnchor.constraint(equalToConstant: 140).isActive = true
        standingField.target = self
        standingField.action = #selector(standingSet)   // 回车=保存(2026-12-26 用户反馈补)
        standingStatus = hintLabel("")
        grid.addRow(with: [fieldLabel("常驻密码"),
            NSStackView(views: [standingField, roundedButton("设置", #selector(standingSet)), roundedButton("清除", #selector(standingClear))]),
            standingStatus])
    }

    private func buildEscapeSection(_ grid: NSGridView) {
        grid.addRow(with: [sectionLabel("连击逃生")])
        keyCheck = NSButton(checkboxWithTitle: "开启", target: self, action: #selector(toggleKeyEscape))
        keyCountField = NSTextField(string: "")
        keyCountField.widthAnchor.constraint(equalToConstant: 44).isActive = true
        keyCountField.delegate = self
        grid.addRow(with: [fieldLabel("按键"), NSStackView(views: [keyCheck, keyCountField]),
            hintLabel("连按配置键 N 次即解锁;次数 2-9,窗口=0.4s×次")])
        keyPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        for k in knownKeys { keyPopup.addItem(withTitle: k.name) }
        keyPopup.target = self
        keyPopup.action = #selector(pickKey)
        keyCodeField = NSTextField(string: "")
        keyCodeField.widthAnchor.constraint(equalToConstant: 64).isActive = true
        keyCodeField.delegate = self
        grid.addRow(with: [fieldLabel("逃生键"), NSStackView(views: [keyPopup, keyCodeField]),
            hintLabel("键码 0-255:fn=63 A=0 Option=58 Command=55")])
        clickCheck = NSButton(checkboxWithTitle: "开启", target: self, action: #selector(toggleClickEscape))
        clickPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        clickPopup.addItems(withTitles: ["左键", "右键"])
        clickPopup.target = self
        clickPopup.action = #selector(pickClick)
        clickCountField = NSTextField(string: "")
        clickCountField.widthAnchor.constraint(equalToConstant: 44).isActive = true
        clickCountField.delegate = self
        grid.addRow(with: [fieldLabel("鼠标"), NSStackView(views: [clickCheck, clickPopup, clickCountField]),
            hintLabel("连点配置键 N 次即解锁;次数 2-9")])
    }

    private func buildStyleSection(_ grid: NSGridView) {
        grid.addRow(with: [sectionLabel("锁定样式")])
        modePopup = NSPopUpButton(frame: .zero, pullsDown: false)
        for (_, title) in [("normal", "normal · 画面不动"), ("dim", "dim · 变暗"),
            ("black", "black · 全黑"), ("dimtext", "dimtext · 变暗+文字")] {
            modePopup.addItem(withTitle: title)
        }
        modePopup.target = self
        modePopup.action = #selector(pickMode)
        defaultModeCheck = NSButton(checkboxWithTitle: "启用", target: self, action: #selector(toggleDefaultMode))
        grid.addRow(with: [fieldLabel("默认样式"), NSStackView(views: [defaultModeCheck, modePopup]),
            hintLabel("开=快捷键直锁走默认;关=快捷键先弹样式选择器")])
        messageField = NSTextField(string: "")
        messageField.widthAnchor.constraint(equalToConstant: 200).isActive = true
        messageField.delegate = self
        grid.addRow(with: [fieldLabel("锁定文字"), messageField,
            hintLabel("dimtext 样式居中显示;空白=纯变暗(≤64 字)")])
    }

    private func buildOtherSection(_ grid: NSGridView) {
        grid.addRow(with: [sectionLabel("其他")])
        timeoutField = NSTextField(string: "")
        timeoutField.widthAnchor.constraint(equalToConstant: 64).isActive = true
        timeoutField.delegate = self
        grid.addRow(with: [fieldLabel("超时自动解锁"), timeoutField,
            hintLabel("分钟数 1-1440(上限 24h);到点自解并焚密")])
        autostartCheck = NSButton(checkboxWithTitle: "登录时自动启动(SMAppService)", target: self, action: #selector(toggleAutostart))
        grid.addRow(with: [fieldLabel("登录自启"), autostartCheck, hintLabel("进程模型默认开;实际状态以系统为准")])
        badgeCheck = NSButton(checkboxWithTitle: "锁定时显示右下角「已锁定」角标", target: self, action: #selector(toggleBadge))
        grid.addRow(with: [fieldLabel("锁定角标"), badgeCheck, hintLabel("不进截图;与浮层同层")])
        hotkeyCheck = NSButton(checkboxWithTitle: "启用", target: self, action: #selector(toggleHotkey))
        hotkeyRecorder = HotkeyRecorderControl()
        hotkeyRecorder.onRecord = { [weak self] code, flags in
            ConfigStore.update {
                $0.hotkeyCode = code
                $0.hotkeyFlags = flags
            }
            HotkeyController.shared.apply()
            self?.hotkeyRecorder.display(code: code, flags: flags)
            Log.info("设置窗:快捷键=\(HotkeyRecorderControl.comboName(code: code, flags: flags))")
        }
        grid.addRow(with: [fieldLabel("锁定快捷键"), NSStackView(views: [hotkeyCheck, hotkeyRecorder]),
            hintLabel("点击后按下新组合键(需含 ⌘/⌃/⌥);系统级触发;锁定中按下忽略")])
    }

    // MARK: 控件小工厂

    private func fieldLabel(_ s: String) -> NSTextField {
        let l = NSTextField(labelWithString: s)
        l.alignment = .right
        return l
    }
    private func hintLabel(_ s: String) -> NSTextField {
        let l = NSTextField(labelWithString: s)
        l.font = .systemFont(ofSize: 11)
        l.textColor = .secondaryLabelColor
        return l
    }
    private func sectionLabel(_ s: String) -> NSTextField {
        let l = NSTextField(labelWithString: s)
        l.font = .systemFont(ofSize: 13, weight: .semibold)
        return l
    }
    private func roundedButton(_ title: String, _ sel: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: sel)
        b.bezelStyle = .rounded
        return b
    }

    // MARK: 读配置铺控件

    private func reload() {
        let c = ConfigStore.current()
        standingField.stringValue = ""
        refreshStandingStatus()
        keyCheck.state = c.escapeKeyEnabled ? .on : .off
        keyCountField.stringValue = String(c.escapeKeyCount)
        keyCodeField.stringValue = String(c.escapeKeyCode)
        syncKeyPopup(code: c.escapeKeyCode)
        clickCheck.state = c.escapeClickEnabled ? .on : .off
        clickCountField.stringValue = String(c.escapeClickCount)
        clickPopup.selectItem(at: c.escapeClickButton == "left" ? 0 : 1)
        let modes = ["normal", "dim", "black", "dimtext"]
        if let i = modes.firstIndex(of: c.defaultMode) { modePopup.selectItem(at: i) }
        defaultModeCheck.state = c.defaultModeEnabled ? .on : .off
        messageField.stringValue = c.lockMessage
        timeoutField.stringValue = String(c.timeoutMinutes)
        autostartCheck.state = Autostart.isEnabled() ? .on : .off
        badgeCheck.state = c.badgeEnabled ? .on : .off
        hotkeyCheck.state = c.hotkeyEnabled ? .on : .off
        hotkeyRecorder.display(code: c.hotkeyCode, flags: c.hotkeyFlags)
    }

    // MARK: 保存(文本类在编辑结束触发;其余即时)

    func controlTextDidEndEditing(_ obj: Notification) {
        guard let f = obj.object as? NSTextField else { return }
        if f === keyCodeField { saveKeyCode() }
        else if f === keyCountField { saveKeyCount() }
        else if f === clickCountField { saveClickCount() }
        else if f === messageField { saveMessage() }
        else if f === timeoutField { saveTimeout() }
    }

    private func saveKeyCount() {
        guard let n = Int(keyCountField.stringValue), (2...9).contains(n) else { alert("次数须 2-9"); return }
        ConfigStore.update { $0.escapeKeyCount = n }
        EscapeMatcher.shared.refresh()
        Log.info("设置窗:逃生键次数=\(n)")
    }

    private func saveClickCount() {
        guard let n = Int(clickCountField.stringValue), (2...9).contains(n) else { alert("次数须 2-9"); return }
        ConfigStore.update { $0.escapeClickCount = n }
        EscapeMatcher.shared.refresh()
        Log.info("设置窗:逃生鼠标次数=\(n)")
    }

    private func saveKeyCode() {
        guard let n = Int(keyCodeField.stringValue), n >= 0, n <= 255 else { alert("键码须 0-255(63=fn)"); return }
        ConfigStore.update { $0.escapeKeyCode = n }
        EscapeMatcher.shared.refresh()
        syncKeyPopup(code: n)
        Log.info("设置窗:逃生键码=\(n)")
    }

    private func saveMessage() {
        let t = String(messageField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
        ConfigStore.update { $0.lockMessage = t }   // 空串=纯变暗
        NotificationCenter.default.post(name: .macStillLockChanged, object: nil,
            userInfo: ["locked": StatusStore.shared.locked, "mode": StatusStore.shared.mode, "force": true])
        Log.info("设置窗:锁定文字已更新(\(t.isEmpty ? "空" : "\(t.count) 字"))")
    }

    private func saveTimeout() {
        guard let n = Int(timeoutField.stringValue), n >= 1, n <= 1440 else { alert("超时须 1-1440 分钟"); return }
        ConfigStore.update { $0.timeoutMinutes = n }
        Log.info("设置窗:默认超时=\(n) 分钟")
    }

    // MARK: 开关/弹选即时保存

    @objc private func toggleDefaultMode() {
        ConfigStore.update { $0.defaultModeEnabled = defaultModeCheck.state == .on }
        Log.info("设置窗:默认样式开关=\(defaultModeCheck.state == .on)")
    }

    @objc private func toggleHotkey() {
        ConfigStore.update { $0.hotkeyEnabled = hotkeyCheck.state == .on }
        HotkeyController.shared.apply()
        Log.info("设置窗:锁定快捷键=\(hotkeyCheck.state == .on)")
    }

    private func refreshStandingStatus() {
        let set = ConfigStore.current().standingPassword != nil
        standingStatus.stringValue = set ? "已设置" : "未设置"
    }

    @objc private func standingSet() {
        let pw = standingField.stringValue
        standingField.stringValue = ""   // 面板不留明文
        guard ConfigStore.setStandingPassword(pw) else { alert("常驻密码 1-128 字符"); return }
        Log.info("设置窗:常驻密码已更新(仅存 SHA-256)")
        refreshStandingStatus()
    }

    @objc private func standingClear() {
        _ = ConfigStore.clearStandingPassword()
        Log.info("设置窗:常驻密码已清除")
        refreshStandingStatus()
    }

    private func syncKeyPopup(code: Int) {
        if let i = knownKeys.firstIndex(where: { $0.code == code }) {
            keyPopup.selectItem(at: i)
        } else {
            keyPopup.selectItem(at: knownKeys.count - 1)   // 自定义…
        }
    }

    @objc private func toggleKeyEscape() {
        ConfigStore.update { $0.escapeKeyEnabled = keyCheck.state == .on }
        EscapeMatcher.shared.refresh()
        Log.info("设置窗:逃生键开关=\(keyCheck.state == .on)")
    }

    @objc private func pickKey() {
        let k = knownKeys[keyPopup.indexOfSelectedItem]
        guard k.code >= 0 else { return }   // 自定义…:以键码输入框为准
        ConfigStore.update { $0.escapeKeyCode = k.code }
        EscapeMatcher.shared.refresh()
        keyCodeField.stringValue = String(k.code)
        Log.info("设置窗:逃生键=\(k.name)(\(k.code))")
    }

    @objc private func toggleClickEscape() {
        ConfigStore.update { $0.escapeClickEnabled = clickCheck.state == .on }
        EscapeMatcher.shared.refresh()
        Log.info("设置窗:鼠标逃生开关=\(clickCheck.state == .on)")
    }

    @objc private func pickClick() {
        let b = clickPopup.indexOfSelectedItem == 0 ? "left" : "right"
        ConfigStore.update { $0.escapeClickButton = b }
        EscapeMatcher.shared.refresh()
        Log.info("设置窗:逃生鼠标键=\(b)")
    }

    @objc private func pickMode() {
        let modes = ["normal", "dim", "black", "dimtext"]
        let m = modes[min(modePopup.indexOfSelectedItem, modes.count - 1)]
        ConfigStore.update { $0.defaultMode = m }
        Log.info("设置窗:默认样式=\(m)")
    }

    @objc private func toggleAutostart() {
        guard Autostart.setEnabled(autostartCheck.state == .on) else {
            alert("登录自启设置失败,详见日志")
            return
        }
    }

    @objc private func toggleBadge() {
        ConfigStore.update { $0.badgeEnabled = badgeCheck.state == .on }
        Log.info("设置窗:角标=\(badgeCheck.state == .on)")
    }

    private func alert(_ msg: String) {
        let a = NSAlert()
        a.messageText = msg
        a.runModal()
        reload()
    }
}
