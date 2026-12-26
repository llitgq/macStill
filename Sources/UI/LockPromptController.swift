// UI 菜单锁定的单次密码面板(password-required=on 时弹):密码经回调进 LockEngine,关窗即弃,不留存不进日志
import AppKit

final class LockPromptController: NSObject {
    static let shared = LockPromptController()
    private var window: NSWindow?
    private var modeLabel: NSTextField?
    private var field: NSSecureTextField?
    private var onConfirm: ((String) -> Void)?

    /// 弹出面板;确认回调带回密码(可为空串=用户想直接锁,是否放行由 LockEngine 校验)
    func prompt(mode: String, onConfirm cb: @escaping (String) -> Void) {
        buildIfNeeded()
        modeLabel?.stringValue = "锁定样式:\(Self.modeName(mode)) · 单次密码用后即焚"
        field?.stringValue = ""
        field?.placeholderString = ConfigStore.current().standingPassword != nil
            ? "单次密码(留空回车=走常驻密码)" : "单次密码(1-128 字符)"
        onConfirm = cb
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        field?.becomeFirstResponder()
    }

    static func modeName(_ mode: String) -> String {
        ["normal": "正常画面", "dim": "变暗", "black": "全黑", "dimtext": "变暗+文字"][mode] ?? mode
    }

    /// 装配一次性建好,复用
    private func buildIfNeeded() {
        guard window == nil else { return }
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 118),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "macStill 锁定"
        w.isReleasedWhenClosed = false
        let label = NSTextField(labelWithString: "")
        label.frame = NSRect(x: 16, y: 82, width: 328, height: 20)
        let f = NSSecureTextField(frame: NSRect(x: 16, y: 48, width: 328, height: 24))
        f.placeholderString = "单次密码(1-128 字符,留空则锁定会被拒绝)"
        f.target = self
        f.action = #selector(confirm)
        let ok = NSButton(title: "锁定", target: self, action: #selector(confirm))
        ok.bezelStyle = .rounded
        ok.keyEquivalent = "\r"
        ok.frame = NSRect(x: 260, y: 12, width: 84, height: 28)
        let cancel = NSButton(title: "取消", target: self, action: #selector(cancel))
        cancel.bezelStyle = .rounded
        cancel.frame = NSRect(x: 168, y: 12, width: 84, height: 28)
        let host = NSView(frame: NSRect(origin: .zero, size: w.frame.size))
        host.addSubview(label)
        host.addSubview(f)
        host.addSubview(ok)
        host.addSubview(cancel)
        w.contentView = host
        window = w
        modeLabel = label
        field = f
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
            self?.onConfirm = nil   // 关窗即弃回调,不残留
        }
    }

    @objc private func confirm() {
        guard let f = field else { return }
        let pw = f.stringValue
        f.stringValue = ""   // 面板不留明文
        let cb = onConfirm
        onConfirm = nil
        window?.orderOut(nil)
        cb?(pw)
    }

    @objc private func cancel() {
        field?.stringValue = ""
        onConfirm = nil
        window?.orderOut(nil)
    }
}
