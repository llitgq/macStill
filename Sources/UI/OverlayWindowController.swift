// UI 锁定浮层:per-screen 无边框窗;sharingType=.none 不进任何截图(硬验收主案);dim/black/dimtext 可见,normal 画面不动;dimtext 底部文字提示;peek 人眼放亮;睡眠唤醒/热插拔 2s 对账自愈
import AppKit
import CoreGraphics

final class OverlayWindowController {
    static let shared = OverlayWindowController()
    private init() {}

    private static let visibleModes = ["dim", "black", "dimtext"]
    private var windows: [NSWindow] = []
    private var currentMode = ""
    private var peekTimer: Timer?
    private var reconcileTimer: Timer?

    func start() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: .macStillLockChanged, object: nil, queue: .main) { [weak self] note in
            self?.rebuild(force: (note.userInfo?["force"] as? Bool) ?? false)
        }
        nc.addObserver(forName: .macStillPeek, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?["seconds"]
            let sec = (raw as? NSNumber)?.doubleValue ?? Double((raw as? String) ?? "") ?? 5
            self?.peek(seconds: min(max(sec, 1), 60))
        }
        nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.rebuild()   // 睡眠唤醒/热插拔:重建浮层不错位
        }
        reconcileTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.rebuild()   // 对账自愈:窗口丢失/漂移 2s 内纠正
        }
        rebuild()
    }

    /// 与 StatusStore 对齐;样式或屏帧不符才拆重铺(force=true 无条件重铺,dimtext 改字即刷)
    private func rebuild(force: Bool = false) {
        let s = StatusStore.shared
        let want = s.locked ? s.mode : ""   // "" = 无浮层(normal 画面不动也归此)
        if !force, want == currentMode, framesMatch() { return }
        teardown()
        currentMode = want
        guard Self.visibleModes.contains(want) else { return }
        for screen in NSScreen.screens { windows.append(makeWindow(screen: screen, mode: want)) }
        Log.info("浮层已铺 mode=\(want) 屏数=\(windows.count)")
    }

    private func framesMatch() -> Bool {
        let expect = Self.visibleModes.contains(currentMode) ? NSScreen.screens.count : 0
        guard windows.count == expect else { return false }
        for (i, sc) in NSScreen.screens.enumerated()
        where Self.visibleModes.contains(currentMode) && windows[i].frame != sc.frame { return false }
        return true
    }

    private func teardown() {
        peekTimer?.invalidate()
        peekTimer = nil
        for w in windows { w.orderOut(nil) }
        windows.removeAll()
    }

    private func makeWindow(screen: NSScreen, mode: String) -> NSWindow {
        let w = NSWindow(contentRect: screen.frame, styleMask: .borderless,
            backing: .buffered, defer: false)
        w.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))   // 遮罩层:压过一切常规窗
        w.sharingType = .none        // 不进任何进程的截图/录屏(硬验收主案;降级线=gamma 表,未启用)
        w.isOpaque = false
        w.backgroundColor = .black
        w.alphaValue = mode == "black" ? 1.0 : 0.85
        if mode == "dimtext" { installLabels(on: w, screen: screen) }
        w.ignoresMouseEvents = true  // 物理输入本就被 tap 吞,浮层再让路,魔数合成点击不落浮层
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]   // 全空间+全屏 App 之上
        w.setFrame(screen.frame, display: true)
        w.orderFrontRegardless()
        return w
    }

    /// dimtext 样式:桌面居中一行自定义文字(ConfigStore.lockMessage,设置可改);空白=纯变暗无文字
    private func installLabels(on w: NSWindow, screen: NSScreen) {
        let msg = ConfigStore.current().lockMessage
        guard !msg.isEmpty else { return }
        let host = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        let label = NSTextField(labelWithString: msg)
        label.font = .systemFont(ofSize: 34, weight: .semibold)
        label.textColor = .white
        label.alignment = .center
        label.frame = NSRect(x: 0, y: (screen.frame.height - 48) / 2, width: screen.frame.width, height: 48)
        host.addSubview(label)
        w.contentView = host
    }

    /// peek 人眼放亮:浮层临时全透明 N 秒(人眼应急);tap 仍锁;Agent 截图本就不受浮层影响
    private func peek(seconds: Double) {
        guard StatusStore.shared.locked, !windows.isEmpty else { return }
        peekTimer?.invalidate()
        for w in windows { w.alphaValue = 0 }
        Log.info("peek \(Int(seconds))s 浮层放亮")
        peekTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            guard let self, StatusStore.shared.locked else { return }
            let a = self.currentMode == "black" ? 1.0 : 0.85
            for w in self.windows { w.alphaValue = a }
            Log.info("peek 结束,浮层恢复 mode=\(self.currentMode)")
        }
    }
}
