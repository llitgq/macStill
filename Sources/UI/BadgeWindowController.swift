// UI 锁定角标:锁定时主屏右下角「已锁定」小药丸,配置 badge 可关;sharingType=.none 不进截图;1 秒对账
import AppKit
import CoreGraphics

final class BadgeWindowController {
    static let shared = BadgeWindowController()
    private init() {}

    private var window: NSWindow?
    private var reconcileTimer: Timer?

    func start() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: .macStillLockChanged, object: nil, queue: .main) { [weak self] _ in
            self?.sync()   // 锁定/解锁即时切
        }
        nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.sync()   // 屏幕变化重新贴位
        }
        reconcileTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.sync()   // 配置开关/漂移 ≤1s 对账(免 force 通知打断浮层)
        }
    }

    private func sync() {
        if StatusStore.shared.locked, ConfigStore.current().badgeEnabled {
            show()
        } else {
            hide()
        }
    }

    private func show() {
        if window == nil { build() }
        guard let w = window else { return }
        position()
        if !w.isVisible {
            w.orderFrontRegardless()
            Log.info("锁定角标已显示")
        }
    }

    private func hide() {
        guard let w = window, w.isVisible else { return }
        w.orderOut(nil)
        Log.info("锁定角标已隐藏")
    }

    private func build() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 118, height: 30),
            styleMask: .borderless, backing: .buffered, defer: false)
        w.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))   // 与浮层同层,压常规窗
        w.sharingType = .none   // 不进截图(与浮层同一硬验收口径)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.ignoresMouseEvents = true
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        w.contentView = BadgeView(frame: NSRect(x: 0, y: 0, width: 118, height: 30))
        window = w
    }

    /// 贴主屏右下角:visibleFrame 避开 Dock
    private func position() {
        guard let w = window, let s = NSScreen.screens.first ?? NSScreen.main else { return }
        let vf = s.visibleFrame
        w.setFrame(NSRect(x: vf.maxX - 118 - 24, y: vf.minY + 20, width: 118, height: 30), display: true)
    }
}

/// 药丸底 + 文字,纯 AppKit 绘制,无素材文件
private final class BadgeView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let pill = bounds.insetBy(dx: 2, dy: 4)
        let path = NSBezierPath(roundedRect: pill, xRadius: 11, yRadius: 11)
        NSColor.black.withAlphaComponent(0.72).setFill()
        path.fill()
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.white,
            .paragraphStyle: para,
        ]
        ("🔒 已锁定" as NSString).draw(in: pill, withAttributes: attrs)
    }
}
