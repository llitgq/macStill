// UI 菜单栏状态项帧动画器:splash.gif 同比缩到 18pt;常态静止显示第 0 帧,点击播完一轮 GIF 回正(用户拍板 2026-12-28「点击才播放,不一直循环」;交互同顺手 WaveAnimator:Timer 驱动预渲染帧轮换+播完回正位,帧缓存后 CPU 可忽略);三态角标逐帧合成;GIF 不可用时 bind 返回 false 由 MenuBarUI 降级静态 StatusIconFactory
import AppKit
import ImageIO

@MainActor
final class StatusIconAnimator {
    static let shared = StatusIconAnimator()
    private init() {}

    private weak var button: NSStatusBarButton?
    private var base: [CGImage] = []                     // splash.gif 缩帧原始数据(无角标)
    private var stateFrames: [String: [NSImage]] = [:]   // 状态键→预渲染帧组(含角标合成),按态惰性建
    private var frames: [NSImage] = []                   // 当前状态帧组
    private var stateKey = ""
    private var tickCount = 0
    private var timer: Timer?                            // nil=静止态;播放中再点击直接忽略不叠轮

    private let side: CGFloat = 18        // 菜单栏图标边长(pt),与 StatusIconFactory 一致
    private let playTick: TimeInterval = 0.02   // 源片自然节奏 20ms/帧(50fps),一轮 135 帧≈2.7s

    /// 状态栏就绪后调用一次:置静止第 0 帧;splash.gif 不可用返回 false,调用方走静态降级
    @discardableResult
    func bind(_ b: NSStatusBarButton) -> Bool {
        base = Self.loadFrames(side: side)
        guard !base.isEmpty else { return false }
        button = b
        applyState(key: "normal")
        return true
    }

    /// 状态对账(MenuBarUI 每 2s 调):键没变不动;静止态换帧组后立即落新正位帧,播放中只换组下一拍生效
    func setState(locked: Bool, healthy: Bool) {
        let key = !healthy ? "warn" : (locked ? "locked" : "normal")
        guard key != stateKey else { return }
        applyState(key: key)
    }

    /// 点击动效:从第 0 帧播完一轮回正(菜单 menuNeedsUpdate 触发;播放中再点忽略,仿顺手不叠轮)
    func pulse() {
        guard timer == nil, !frames.isEmpty else { return }
        tickCount = 0
        schedule(playTick)
    }

    private func applyState(key: String) {
        stateKey = key
        if let hit = stateFrames[key] {
            frames = hit
        } else {
            let built = base.map { Self.renderFrame(base: $0, key: key, side: side) }
            stateFrames[key] = built
            frames = built
        }
        if timer == nil { button?.image = frames.first }   // 静止态立即落新正位帧
    }

    private func schedule(_ interval: TimeInterval) {
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)   // .common:菜单展开追踪期间也照播,点击动效才看得见
        timer = t
    }

    private func tick() {
        tickCount += 1
        if tickCount >= frames.count { stop(); return }
        button?.image = frames[tickCount]
    }

    /// 播完一轮:停表回正位帧(顺手同款)
    private func stop() {
        timer?.invalidate()
        timer = nil
        button?.image = frames.first
    }

    /// GIF 逐帧提取缩到 2x 像素(18pt@2x=36px),预解码避免换帧时卡顿
    private static func loadFrames(side: CGFloat) -> [CGImage] {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("assets/splash.gif"),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return [] }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: side * 2,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return (0..<CGImageSourceGetCount(src)).compactMap {
            CGImageSourceCreateThumbnailAtIndex(src, $0, opts as CFDictionary)
        }
    }

    /// 单帧合成:缩帧铺底+按状态叠角标(角标画法与静态工厂同源)
    private static func renderFrame(base: CGImage, key: String, side: CGFloat) -> NSImage {
        let img = NSImage(size: NSSize(width: side, height: side))
        img.lockFocus()
        NSImage(cgImage: base, size: NSSize(width: side, height: side))
            .draw(in: NSRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .sourceOver, fraction: 1)
        if key == "warn" {
            StatusIconFactory.badge("exclamationmark.triangle.fill", tint: .systemRed, circle: false, side: side)
        } else if key == "locked" {
            StatusIconFactory.badge("lock.fill", tint: .black, circle: true, side: side)
        }
        img.unlockFocus()
        img.isTemplate = false   // 彩色 GIF,不跟单色模板染色
        img.accessibilityDescription = "macStill"
        return img
    }
}
