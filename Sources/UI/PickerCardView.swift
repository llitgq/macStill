// UI 选择器 ⌘⇥ 切换器风格件:卡片=悬停底色高亮框+GIF 放大动画+整卡点击;窗=无边框圆角浮窗可成 key,Esc 关闭
import AppKit

/// 无边框窗但可成 key(为收 Esc);Esc 回调关闭
final class SwitcherPanelWindow: NSWindow {
    private let onEscape: () -> Void

    init(contentRect: NSRect, backing: NSWindow.BackingStoreType, defer flag: Bool,
         onEscape: @escaping () -> Void) {
        self.onEscape = onEscape
        super.init(contentRect: contentRect, styleMask: [.borderless], backing: backing, defer: flag)
        isOpaque = false
        backgroundColor = .clear
        level = .floating
    }

    override var canBecomeKey: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onEscape() } else { super.keyDown(with: event) }
    }
}

/// 卡片:GIF 图标(NSImageView 原生循环播放)+悬停白框高亮+放大动画(仿切换器选中项);hitTest 收敛到自身=整卡可点
final class PickerCardView: NSView {
    private static let zoom: CGFloat = 1.25
    private let icon = NSImageView()
    private let iconNormal: NSRect
    private var onSelect: (() -> Void)?
    private var onHover: ((Bool) -> Void)?
    private var hovered = false
    private var tracking: NSTrackingArea?

    init(gif: String, title: String, frame: NSRect,
         onHover: @escaping (Bool) -> Void, onSelect: @escaping () -> Void) {
        self.onHover = onHover
        self.onSelect = onSelect
        iconNormal = NSRect(x: 5, y: 4, width: frame.width - 10, height: frame.height - 8)
        super.init(frame: frame)
        icon.frame = iconNormal
        if let p = Bundle.main.path(forResource: gif, ofType: "gif"), let img = NSImage(contentsOfFile: p) {
            icon.image = img
            icon.imageScaling = .scaleProportionallyUpOrDown
            icon.animates = true
        }
        icon.wantsLayer = true
        addSubview(icon)
        wantsLayer = true
        setAccessibilityLabel(title)
    }

    required init?(coder: NSCoder) { fatalError("unsupported") }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let sup = superview else { return bounds.contains(point) ? self : nil }
        return bounds.contains(convert(point, from: sup)) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self)
        addTrackingArea(t)
        tracking = t
    }

    override func mouseEntered(with event: NSEvent) { setHovered(true) }
    override func mouseExited(with event: NSEvent) { setHovered(false) }
    override func mouseDown(with event: NSEvent) { onSelect?() }

    private func setHovered(_ h: Bool) {
        guard hovered != h else { return }
        hovered = h
        needsDisplay = true
        layer?.zPosition = h ? 1 : 0
        let c = NSPoint(x: iconNormal.midX, y: iconNormal.midY)
        let target = h
            ? NSRect(x: c.x - iconNormal.width * Self.zoom / 2, y: c.y - iconNormal.height * Self.zoom / 2,
                width: iconNormal.width * Self.zoom, height: iconNormal.height * Self.zoom)
            : iconNormal
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            ctx.allowsImplicitAnimation = true
            icon.frame = target
        }
        onHover?(h)
    }

    /// 悬停高亮:图标外扩 5pt 圆角白框(切换器选中框样式);平时不画
    override func draw(_ dirtyRect: NSRect) {
        guard hovered else { return }
        NSColor.white.withAlphaComponent(0.18).setFill()
        NSBezierPath(roundedRect: iconNormal.insetBy(dx: -5, dy: -5), xRadius: 12, yRadius: 12).fill()
    }
}
