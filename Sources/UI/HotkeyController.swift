// UI 全局锁定快捷键:Carbon RegisterEventHotKey 系统级注册;默认 ⌘⌥L,设置可开关/换预设;触发走默认样式直锁或弹选择器;锁定中忽略;2s 对账让 IPC/CLI 改配置生效
import AppKit
import Carbon.HIToolbox

final class HotkeyController {
    static let shared = HotkeyController()
    private init() {}

    private var hotRef: EventHotKeyRef?
    private var handlerInstalled = false
    private var appliedKey: (enabled: Bool, code: Int, flags: Int)?

    func start() {
        apply()
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.apply()   // 对账:设置窗/IPC/CLI 改配置 ≤2s 生效
        }
    }

    /// 与配置对齐:变了才拆旧注册(幂等)
    func apply() {
        let cfg = ConfigStore.current()
        let key = (cfg.hotkeyEnabled, cfg.hotkeyCode, cfg.hotkeyFlags)
        if let a = appliedKey, a == key { return }
        unregister()
        appliedKey = key
        guard cfg.hotkeyEnabled else {
            Log.info("锁定快捷键=off,未注册")
            return
        }
        if !handlerInstalled {
            handlerInstalled = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                HotkeyController.shared.fired()
                return noErr
            }, 1, &spec, nil, nil)
        }
        let hotID = EventHotKeyID(signature: OSType(0x68_6F_74_6B) /* 'hotk' */, id: 1)
        guard RegisterEventHotKey(UInt32(cfg.hotkeyCode), UInt32(cfg.hotkeyFlags), hotID,
            GetApplicationEventTarget(), 0, &hotRef) == noErr else {
            Log.error("锁定快捷键注册失败 code=\(cfg.hotkeyCode) flags=\(cfg.hotkeyFlags)")
            return
        }
        Log.info("锁定快捷键已注册:\(Self.displayName(code: cfg.hotkeyCode, flags: cfg.hotkeyFlags))")
    }

    private func unregister() {
        if let r = hotRef {
            UnregisterEventHotKey(r)
            hotRef = nil
        }
    }

    /// 触发:默认样式开=直锁;关=弹样式选择器;锁定中忽略
    private func fired() {
        guard !StatusStore.shared.locked else { return }
        let cfg = ConfigStore.current()
        LockPickerPanel.shared.triggerLock(mode: cfg.defaultModeEnabled ? cfg.defaultMode : "")
    }

    static func displayName(code: Int, flags: Int) -> String {
        HotkeyRecorderControl.comboName(code: code, flags: flags)
    }
}
