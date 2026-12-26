// UI 权限引导页:输入监控+辅助功能双授权状态灯、一键跳系统设置、复检;授权齐后心跳 2 秒内自动挂 tap
import AppKit

final class PermissionGuideController: NSObject {
    static let shared = PermissionGuideController()
    private var window: NSWindow?
    private var listenDot: NSTextField?
    private var listenState: NSTextField?
    private var axDot: NSTextField?
    private var axState: NSTextField?
    private var statusLine: NSTextField?
    private var timer: Timer?

    func show() {
        if window == nil { build() }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                self?.refresh()
            }
        }
        refresh()
    }

    private func build() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 240),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "macStill 权限引导"
        w.isReleasedWhenClosed = false
        w.center()
        let host = NSView(frame: NSRect(x: 0, y: 0, width: 520, height: 240))

        let intro = NSTextField(wrappingLabelWithString:
            "macStill 拦截物理键鼠需要两项系统授权。两项都打开后,tap 会在心跳 2 秒内自动挂载;本窗口保持打开就持续复检。")
        intro.frame = NSRect(x: 20, y: 172, width: 480, height: 52)
        host.addSubview(intro)

        listenDot = dot(at: NSRect(x: 24, y: 146, width: 16, height: 16))
        let ln = NSTextField(labelWithString: "输入监控")
        ln.frame = NSRect(x: 46, y: 144, width: 90, height: 20)
        listenState = NSTextField(labelWithString: "")
        listenState?.frame = NSRect(x: 140, y: 144, width: 200, height: 20)
        let b1 = NSButton(title: "打开系统设置", target: self, action: #selector(openInputMonitoring))
        b1.bezelStyle = .rounded
        b1.frame = NSRect(x: 376, y: 140, width: 124, height: 28)
        host.addSubview(listenDot!)
        host.addSubview(ln)
        host.addSubview(listenState!)
        host.addSubview(b1)

        axDot = dot(at: NSRect(x: 24, y: 108, width: 16, height: 16))
        let ax = NSTextField(labelWithString: "辅助功能")
        ax.frame = NSRect(x: 46, y: 106, width: 90, height: 20)
        axState = NSTextField(labelWithString: "")
        axState?.frame = NSRect(x: 140, y: 106, width: 200, height: 20)
        let b2 = NSButton(title: "打开系统设置", target: self, action: #selector(openAccessibility))
        b2.bezelStyle = .rounded
        b2.frame = NSRect(x: 376, y: 102, width: 124, height: 28)
        host.addSubview(axDot!)
        host.addSubview(ax)
        host.addSubview(axState!)
        host.addSubview(b2)

        statusLine = NSTextField(labelWithString: "")
        statusLine?.frame = NSRect(x: 20, y: 66, width: 480, height: 20)
        host.addSubview(statusLine!)

        let re = NSButton(title: "复检", target: self, action: #selector(recheck))
        re.bezelStyle = .rounded
        re.frame = NSRect(x: 20, y: 22, width: 80, height: 28)
        host.addSubview(re)

        w.contentView = host
        window = w
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
            self?.timer?.invalidate()   // 关窗停轮询
            self?.timer = nil
        }
    }

    private func dot(at rect: NSRect) -> NSTextField {
        let d = NSTextField(labelWithString: "●")
        d.frame = rect
        return d
    }

    private func refresh() {
        EventTapController.shared.refreshGrants()
        let s = StatusStore.shared
        setDot(listenDot, state: listenState, ok: s.listenGranted)
        setDot(axDot, state: axState, ok: s.axGranted)
        let both = s.listenGranted && s.axGranted
        statusLine?.stringValue = both
            ? "两项授权齐了 · tap \(s.tapMounted ? "已挂载" : "心跳 2 秒内自动挂载")"
            : "还差打叉的项目;授权后保持本窗口打开会自动复检"
    }

    private func setDot(_ dot: NSTextField?, state: NSTextField?, ok: Bool) {
        dot?.textColor = ok ? NSColor.systemGreen : NSColor.systemRed
        state?.stringValue = ok ? "已授权 ✓" : "未授权 ✗"
    }

    @objc private func recheck() { refresh() }

    @objc private func openInputMonitoring() {
        openPane("x-apple.systempreferences:com.apple.preference.security?Privacy_InputMonitoring")
    }
    @objc private func openAccessibility() {
        openPane("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }
    private func openPane(_ urlStr: String) {
        if let u = URL(string: urlStr) { NSWorkspace.shared.open(u) }
    }
}
