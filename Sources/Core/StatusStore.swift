// Core 锁定状态唯一真源(内存态):Engine 写、UI/IPC 读;跨线程访问经锁
import Foundation

/// 锁状态变化(UI 浮层消费)与 peek(UI 放亮消费)的跨层通知名
extension Notification.Name {
    static let macStillLockChanged = Notification.Name("macStillLockChanged")   // userInfo: locked, mode
    static let macStillPeek = Notification.Name("macStillPeek")                 // userInfo: seconds
}

final class StatusStore {
    static let shared = StatusStore()
    private let lock = NSLock()

    private var _locked = false
    private var _mode = ""
    private var _tapMounted = false
    private var _listenGranted = false
    private var _axGranted = false
    private var _passwordSet = false
    private var _strictMode = true     // 严格模式:锁定中无魔数合成事件也吞
    private var _deadline: Date?       // 锁定截止(超时自解,M2-2 消费)
    private var _secureInput = false   // 系统级 Secure Input 激活(物理键入可能收不到)

    var locked: Bool {
        get { lock.withLock { _locked } }
        set { lock.withLock { _locked = newValue } }
    }
    var mode: String {
        get { lock.withLock { _mode } }
        set { lock.withLock { _mode = newValue } }
    }
    var tapMounted: Bool {
        get { lock.withLock { _tapMounted } }
        set { lock.withLock { _tapMounted = newValue } }
    }
    var listenGranted: Bool {
        get { lock.withLock { _listenGranted } }
        set { lock.withLock { _listenGranted = newValue } }
    }
    var axGranted: Bool {
        get { lock.withLock { _axGranted } }
        set { lock.withLock { _axGranted = newValue } }
    }
    var passwordSet: Bool {
        get { lock.withLock { _passwordSet } }
        set { lock.withLock { _passwordSet = newValue } }
    }
    var strictMode: Bool {
        get { lock.withLock { _strictMode } }
        set { lock.withLock { _strictMode = newValue } }
    }
    var deadline: Date? {
        get { lock.withLock { _deadline } }
        set { lock.withLock { _deadline = newValue } }
    }
    var secureInput: Bool {
        get { lock.withLock { _secureInput } }
        set { lock.withLock { _secureInput = newValue } }
    }
}
