// UI 菜单栏图标工厂:选定 GIF 截帧生成的 logo 为底(用户拍板 2026-12-26「标题栏图标用 logo」);三态区分=锁定右下白圆黑锁角标、异常红警示角标、正常纯 logo;logo 缺失返回 nil 由调用方降级 SF Symbol
import AppKit

enum StatusIconFactory {
    private static let side: CGFloat = 18          // 菜单栏图标边长(pt)
    private static var cache: [String: NSImage] = [:]   // 三态各合成一次,2s 对账复用

    private static let logo: NSImage? = {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("assets/logo.png"),
              let img = NSImage(contentsOf: url) else { return nil }
        return img
    }()

    /// 异常 > 锁定 > 正常;缓存键即状态名
    static func icon(locked: Bool, healthy: Bool) -> NSImage? {
        guard logo != nil else { return nil }
        let key = !healthy ? "warn" : (locked ? "locked" : "normal")
        if let hit = cache[key] { return hit }
        let img = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            logo?.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
            if !healthy {
                badge("exclamationmark.triangle.fill", tint: .systemRed, circle: false)
            } else if locked {
                badge("lock.fill", tint: .black, circle: true)
            }
            return true
        }
        img.isTemplate = false   // 彩色上栏:白底圆角方框明暗菜单栏都认得;模板化会糊成实心块
        img.accessibilityDescription = "macStill"
        cache[key] = img
        return img
    }

    /// 右下角角标:白圆衬底(跨过 logo 边缘时保对比)+ SF Symbol 染色;供动画器逐帧合成复用(side 由调用方传入)
    static func badge(_ symbol: String, tint: NSColor, circle: Bool, side: CGFloat = StatusIconFactory.side) {
        let s = side * 0.5
        let r = NSRect(x: side - s, y: 0, width: s, height: s)
        if circle {
            NSColor.white.withAlphaComponent(0.9).setFill()
            NSBezierPath(ovalIn: r).fill()
        }
        let sym = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [tint]))
        sym?.draw(in: r.insetBy(dx: 1, dy: 1), from: .zero, operation: .sourceOver, fraction: 1)
    }
}
