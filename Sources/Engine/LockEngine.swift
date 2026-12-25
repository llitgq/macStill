// Engine 锁定状态机:lock/unlock 唯一入口;单次密码仅内存,解锁即焚;deadline 供 status 与 M2-2 超时自解
import Foundation

final class LockEngine {
    static let shared = LockEngine()
    private var password = ""          // 单次密码:仅内存,不落盘不进日志
    private let burnLock = NSLock()

    struct Reply {
        let ok: Bool
        let code: String
        let hint: String
        let data: [String: Any]
    }

    func lock(password pw: String, mode: String, timeoutSec: Double, replace: Bool) -> Reply {
        let s = StatusStore.shared
        guard !pw.isEmpty, pw.count <= 128 else {
            return Reply(ok: false, code: "password-required", hint: "密码必填(1-128 字符,经 stdin)", data: [:])
        }
        guard ["normal", "dim", "black"].contains(mode) else {
            return Reply(ok: false, code: "bad-mode", hint: "mode 仅 normal|dim|black", data: [:])
        }
        guard timeoutSec >= 10, timeoutSec <= 86_400 else {
            return Reply(ok: false, code: "bad-timeout", hint: "timeout 限 10s-24h", data: [:])
        }
        if s.locked, !replace {
            return Reply(ok: false, code: "already-locked", hint: "已锁定;换密加 --replace", data: ["locked": true])
        }
        burnLock.lock()
        password = pw
        burnLock.unlock()
        s.locked = true
        s.mode = mode
        s.passwordSet = true
        s.deadline = Date().addingTimeInterval(timeoutSec)   // M2-2 心跳据此超时自解锁
        Log.info("锁定 mode=\(mode) timeout=\(Int(timeoutSec))s replace=\(replace);单次密码已收(仅内存)")
        return Reply(ok: true, code: "", hint: "", data: ["locked": true, "mode": mode, "timeoutSec": Int(timeoutSec)])
    }

    func unlock() -> Reply {
        let s = StatusStore.shared
        guard s.locked else {
            return Reply(ok: false, code: "not-locked", hint: "当前未锁定", data: ["locked": false])
        }
        burnLock.lock()
        password = ""   // 用后即焚
        burnLock.unlock()
        s.locked = false
        s.mode = ""
        s.passwordSet = false
        s.deadline = nil
        Log.info("解锁(经 IPC);单次密码已焚毁")
        return Reply(ok: true, code: "", hint: "", data: ["locked": false])
    }
}
