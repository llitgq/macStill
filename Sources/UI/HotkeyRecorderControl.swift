// UI 快捷键录入控件:点击进入录入态,按任意含 ⌘/⌃/⌥ 的组合即录入(Esc 取消);修饰键映射 Carbon 供 RegisterEventHotKey;键名用 KeyChar 布局翻译
import AppKit

final class HotkeyRecorderControl: NSButton {
    /// 录入完成回调(键码,Carbon 修饰键);设置窗接线写配置+apply
    var onRecord: ((_ code: Int, _ flags: Int) -> Void)?
    private var recording = false
    private var lastCode = 37
    private var lastFlags = 256 + 2048

    // Carbon 修饰键位(与 HotkeyController/RegisterEventHotKey 同一套)
    private static let cmdKey = 256, shiftKey = 512, optionKey = 2048, controlKey = 4096

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 130, height: 24))
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(beginRecording)
        widthAnchor.constraint(equalToConstant: 130).isActive = true
        display(code: lastCode, flags: lastFlags)
    }

    required init?(coder: NSCoder) { fatalError("不用 IB") }

    /// 按当前配置铺显示(设置窗 reload 调)
    func display(code: Int, flags: Int) {
        lastCode = code
        lastFlags = flags
        title = recording ? "按下组合键…" : Self.comboName(code: code, flags: flags)
    }

    @objc private func beginRecording() {
        guard !recording else { return }
        recording = true
        title = "按下组合键…"
        window?.makeFirstResponder(self)
    }

    /// Esc 取消恢复显示
    private func cancelRecording() {
        recording = false
        display(code: lastCode, flags: lastFlags)
    }

    override var acceptsFirstResponder: Bool { recording }

    override func keyDown(with event: NSEvent) {
        guard recording else { super.keyDown(with: event); return }
        if event.keyCode == 53 { cancelRecording(); return }   // kVK_Escape
        let mf = event.modifierFlags
        guard mf.contains(.command) || mf.contains(.control) || mf.contains(.option) else {
            title = "需含 ⌘/⌃/⌥"   // 单键不留:防全局劫持打字
            return
        }
        let carbon = (mf.contains(.command) ? Self.cmdKey : 0)
            | (mf.contains(.shift) ? Self.shiftKey : 0)
            | (mf.contains(.option) ? Self.optionKey : 0)
            | (mf.contains(.control) ? Self.controlKey : 0)
        recording = false
        onRecord?(Int(event.keyCode), carbon)
    }

    /// 键码+Carbon 修饰键 → 「⌘⌥L」式显示;翻译不出(如 F 键)回退键码
    static func comboName(code: Int, flags: Int) -> String {
        var s = ""
        if flags & controlKey != 0 { s += "⌃" }
        if flags & optionKey != 0 { s += "⌥" }
        if flags & shiftKey != 0 { s += "⇧" }
        if flags & cmdKey != 0 { s += "⌘" }
        if let ch = KeyChar.translate(keyCode: Int64(code)), !ch.isEmpty {
            return s + ch.uppercased()
        }
        return s + "键码\(code)"
    }
}
