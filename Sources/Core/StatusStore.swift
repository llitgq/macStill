// Core 锁定状态唯一真源(内存态):Engine 写、UI/IPC 读;跨线程访问经锁
import Foundation

final class StatusStore {
    static let shared = StatusStore()
    private let lock = NSLock()

    private var _locked = false
    private var _mode = ""
    private var _tapMounted = false
    private var _listenGranted = false
    private var _axGranted = false
    private var _passwordSet = false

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
}
