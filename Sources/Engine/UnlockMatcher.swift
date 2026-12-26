// Engine 解锁词匹配:物理键码→字符;布局数据主线程缓存+输入源变更通知刷新(macOS 15.3 TIS 有主队列断言,tap 线程禁碰);同一缓冲对 解锁词/单次密码/常驻密码(明文) 逐键后缀匹配
import Carbon.HIToolbox
import Foundation

enum KeyChar {
    /// ANSI 键码兜底表(仅字母数字;布局缓存缺失/翻译失败时用)
    private static let ansi: [Int64: String] = [
        0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x", 8: "c", 9: "v",
        11: "b", 12: "q", 13: "w", 14: "e", 15: "r", 16: "y", 17: "t",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 25: "9", 26: "7", 28: "8", 29: "0",
        31: "o", 32: "u", 34: "i", 35: "p", 37: "l", 38: "j", 40: "k", 45: "n", 46: "m",
    ]

    private static let cacheLock = NSLock()
    private static var cachedLayout: CFData?       // 布局数据(持有保活,字节指针随活)
    private static var cachedSource: TISInputSource? // 连同输入源一起持有,防属性数据被释放
    private static var observerInstalled = false
    private static var lastReprime = Date.distantPast

    /// 主线程专用:预热布局缓存+装输入源变更监听(EventTapController.start 在主线程调);幂等
    static func primeMainThreadCache() {
        if !observerInstalled {
            observerInstalled = true
            DistributedNotificationCenter.default().addObserver(
                forName: NSNotification.Name("AppleSelectedInputSourceChangedNotification"),
                object: nil, queue: .main) { _ in refreshLayoutCache() }
        }
        refreshLayoutCache()
    }

    /// 取当前输入源布局数据(必须主线程;拿不到如拼音等输入型源则留空,匹配走 ANSI 兜底)
    private static func refreshLayoutCache() {
        guard let src = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let prop = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else {
            cacheLock.lock()
            cachedSource = nil
            cachedLayout = nil
            cacheLock.unlock()
            Log.info("键盘布局缓存:当前输入源无 Unicode 布局数据(走 ANSI 兜底)")
            return
        }
        cacheLock.lock()
        cachedSource = src
        cachedLayout = unsafeBitCast(prop, to: CFData.self)
        cacheLock.unlock()
        Log.info("键盘布局缓存已就绪")
    }

    /// 键码→小写字符(零修饰;Shift 也按基准字符算,匹配不分大小写);布局翻译失败走 ANSI 兜底
    static func translate(keyCode: Int64) -> String? {
        if let s = viaUCKey(keyCode: keyCode) { return s }
        if cacheLock.withLock({ cachedLayout == nil }),
           Date().timeIntervalSince(lastReprime) > 2 {
            lastReprime = Date()   // tap 线程写此一处,重复取=幂等,竞态无害
            DispatchQueue.main.async { Self.refreshLayoutCache() }   // 缓存缺失:异步补取,本键先走兜底
        }
        return ansi[keyCode]
    }

    /// tap 线程热路径:只跑纯函数 UCKeyTranslate,不碰任何 TIS 调用
    private static func viaUCKey(keyCode: Int64) -> String? {
        cacheLock.lock()
        let data = cachedLayout
        cacheLock.unlock()
        guard let data, let ptr = CFDataGetBytePtr(data) else { return nil }
        let layout = unsafeBitCast(ptr, to: UnsafePointer<UCKeyboardLayout>.self)
        var deadKey: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 8)
        var len: Int = 0
        let st = UCKeyTranslate(layout, UInt16(truncatingIfNeeded: keyCode), UInt16(kUCKeyActionDown), 0,
            UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKey,
            chars.count, &len, &chars)
        guard st == noErr, len > 0 else { return nil }
        return String(utf16CodeUnits: chars, count: Int(len)).lowercased()
    }
}

final class UnlockMatcher {
    static let shared = UnlockMatcher()
    private let m = NSLock()
    private var wordTarget: [Character] = []   // 解锁词(小写字母数字)
    private var pwTarget: String = ""          // 单次密码(仅本次锁定;焚后清空),不分大小写
    private var standingPW: String?            // 常驻密码明文(来自 ConfigStore,用户拍板不哈希)
    private var buffer: [Character] = []
    private let cap = 128                      // 覆盖常驻密码最长 128

    /// 锁定时全量重置(LockEngine.lock 调)
    func reset(word: String, password: String, standing: String?) {
        m.lock()
        wordTarget = Array(word.lowercased().filter { $0.isLetter || $0.isNumber })
        pwTarget = password.lowercased()
        self.standingPW = standing?.lowercased()
        buffer = []
        m.unlock()
    }

    /// 仅换解锁词(设置窗/IPC 改词时调;密码目标不动)
    func resetWord(_ word: String) {
        m.lock()
        wordTarget = Array(word.lowercased().filter { $0.isLetter || $0.isNumber })
        buffer = []
        m.unlock()
    }

    /// 单次密码焚毁时清目标(LockEngine unlock/timeoutUnlock 调)
    func clearPassword() {
        m.lock()
        pwTarget = ""
        buffer = []
        m.unlock()
    }

    /// 喂入物理键码;命中返回解锁来源("解锁词"/"单次密码"/"常驻密码"),未命中 nil
    func feed(keyCode: Int64) -> String? {
        guard let ch = KeyChar.translate(keyCode: keyCode)?.first else { return nil }
        m.lock()
        defer { m.unlock() }
        if wordTarget.isEmpty, pwTarget.isEmpty, standingPW == nil { return nil }
        buffer.append(ch)
        if buffer.count > cap { buffer.removeFirst(buffer.count - cap) }
        if !wordTarget.isEmpty, buffer.count >= wordTarget.count,
           Array(buffer.suffix(wordTarget.count)) == wordTarget {
            buffer = []
            return "解锁词"
        }
        if !pwTarget.isEmpty, buffer.count >= pwTarget.count,
           String(buffer.suffix(pwTarget.count)) == pwTarget {
            buffer = []
            return "单次密码"
        }
        if let p = standingPW {
            let maxK = min(cap, buffer.count)
            for k in 1...max(1, maxK) {
                if String(buffer.suffix(k)) == p {
                    buffer = []
                    return "常驻密码"
                }
            }
        }
        return nil
    }
}
