// Engine 解锁词匹配:物理键码→字符(UCKeyTranslate 布局自适应+ANSI 兜底),环形缓冲命中即解锁
import Carbon.HIToolbox
import Foundation

enum KeyChar {
    /// ANSI 键码兜底表(仅字母数字;布局翻译失败时用)
    private static let ansi: [Int64: String] = [
        0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x", 8: "c", 9: "v",
        11: "b", 12: "q", 13: "w", 14: "e", 15: "r", 16: "y", 17: "t",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 25: "9", 26: "7", 28: "8", 29: "0",
        31: "o", 32: "u", 34: "i", 35: "p", 37: "l", 38: "j", 40: "k", 45: "n", 46: "m",
    ]

    /// 键码→小写字符(零修饰;Shift 也按基准字符算,匹配不分大小写);布局翻译失败走 ANSI 兜底
    static func translate(keyCode: Int64) -> String? {
        if let s = viaUCKey(keyCode: keyCode) { return s }
        return ansi[keyCode]
    }

    private static func viaUCKey(keyCode: Int64) -> String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let prop = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = unsafeBitCast(prop, to: CFData.self)
        guard let ptr = CFDataGetBytePtr(data) else { return nil }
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
    private var target: [Character] = []
    private var buffer: [Character] = []
    private let cap = 32

    func reset(word: String) {
        m.lock()
        target = Array(word.lowercased().filter { $0.isLetter || $0.isNumber })
        buffer = []
        m.unlock()
    }

    /// 喂入物理键码;命中解锁词返回 true
    func feed(keyCode: Int64) -> Bool {
        guard let ch = KeyChar.translate(keyCode: keyCode)?.first else { return false }
        m.lock()
        defer { m.unlock() }
        if target.isEmpty { return false }
        buffer.append(ch)
        if buffer.count > cap { buffer.removeFirst(buffer.count - cap) }
        if buffer.count >= target.count, Array(buffer.suffix(target.count)) == target {
            buffer = []
            return true
        }
        return false
    }
}
