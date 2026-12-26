// Engine 连击逃生:配置键×N / 鼠标左或右键×N(N=2-9 可设),窗口=0.4s×次(3 次=1.2s);配置快照锁定时/变更后 refresh;命中即解锁
import Foundation

final class EscapeMatcher {
    static let shared = EscapeMatcher()
    private init() {}

    private let gate = NSLock()
    private var keyEnabled = true
    private var keyCode = 63              // 默认 fn
    private var keyNeeded = 3
    private var keyWindow = 1.2
    private var clickEnabled = true
    private var clickButton = "right"
    private var clickNeeded = 3
    private var clickWindow = 1.2
    private var keyIsDown = false         // flagsChanged down/up 交替翻转,down 才计数
    private var keyCount = 0
    private var keyLast = Date.distantPast
    private var clickCount = 0
    private var clickLast = Date.distantPast

    /// 读配置快照(LockEngine.lock 时/IPC config set 后调用)
    func refresh() {
        let c = ConfigStore.current()
        gate.lock()
        keyEnabled = c.escapeKeyEnabled
        keyCode = c.escapeKeyCode
        keyNeeded = max(2, min(9, c.escapeKeyCount))
        keyWindow = Double(keyNeeded) * 0.4
        clickEnabled = c.escapeClickEnabled
        clickButton = c.escapeClickButton
        clickNeeded = max(2, min(9, c.escapeClickCount))
        clickWindow = Double(clickNeeded) * 0.4
        gate.unlock()
    }

    /// flagsChanged 时喂入键码;是配置键且为 down 才计数,窗口内 N 次 down → true
    func recordKey(keyCode kc: Int) -> Bool {
        gate.lock()
        defer { gate.unlock() }
        guard keyEnabled, kc == keyCode else { return false }
        keyIsDown.toggle()
        guard keyIsDown else { return false }
        let now = Date()
        if now.timeIntervalSince(keyLast) > keyWindow { keyCount = 0 }
        keyLast = now
        keyCount += 1
        Log.info("escape key tap n=\(keyCount)/\(keyNeeded)")
        return keyCount >= keyNeeded
    }

    /// 鼠标 down 时喂入键名(left/right);是配置键则计数,窗口内 N 次 → true
    func recordClick(button: String) -> Bool {
        gate.lock()
        defer { gate.unlock() }
        guard clickEnabled, button == clickButton else { return false }
        let now = Date()
        if now.timeIntervalSince(clickLast) > clickWindow { clickCount = 0 }
        clickLast = now
        clickCount += 1
        Log.info("escape click tap n=\(clickCount)/\(clickNeeded)")
        return clickCount >= clickNeeded
    }
}
