// Engine 锁定状态机:lock/unlock 唯一入口;单次密码仅内存,解锁即焚;deadline 供 status 与 M2-2 超时自解
import Foundation

final class LockEngine {
    static let shared = LockEngine()
    private var password = ""          // 单次密码:仅内存,不落盘不进日志
    private let burnLock = NSLock()
    private var epoch = 0              // 锁代数:换锁使旧超时定时器作废
    private var timeoutTimer: DispatchSourceTimer?

    struct Reply {
        let ok: Bool
        let code: String
        let hint: String
        let data: [String: Any]
    }

    func lock(password pw: String, mode: String, timeoutSec: Double, replace: Bool) -> Reply {
        let s = StatusStore.shared
        let cfg = ConfigStore.current()
        if cfg.passwordRequired || !pw.isEmpty {
            guard pw.count <= 128, !pw.isEmpty || cfg.standingPassword != nil else {
                return Reply(ok: false, code: "password-required",
                    hint: "密码必填(1-128 字符,经 stdin);设定常驻密码后可留空回车直接走常驻密码,或 config set password-required off 关闭", data: [:])
            }
        }
        guard ["normal", "dim", "black", "dimtext"].contains(mode) else {
            return Reply(ok: false, code: "bad-mode", hint: "mode 仅 normal|dim|black|dimtext", data: [:])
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
        s.passwordSet = !pw.isEmpty || cfg.standingPassword != nil
        s.deadline = Date().addingTimeInterval(timeoutSec)
        epoch += 1
        armTimeout(timeoutSec, epoch: epoch)   // 到点超时自解锁
        UnlockMatcher.shared.reset(
            word: cfg.unlockWordEnabled ? UnlockWordStore.load() : "",
            password: pw, standing: cfg.standingPassword)
        EscapeMatcher.shared.refresh()
        EventTapController.shared.captureLockPoint()
        if s.secureInput { Log.info("注意:Secure Input 激活中,物理键入可能收不到") }
        Log.info("锁定 mode=\(mode) timeout=\(Int(timeoutSec))s replace=\(replace);解锁凭据=\(pw.isEmpty ? (cfg.standingPassword != nil ? "常驻密码(空输入)" : "解锁词/逃生") : "单次密码(仅内存)")")
        NotificationCenter.default.post(name: .macStillLockChanged, object: nil, userInfo: ["locked": true, "mode": mode])
        return Reply(ok: true, code: "", hint: "", data: ["locked": true, "mode": mode, "timeoutSec": Int(timeoutSec)])
    }

    func unlock(reason: String = "经 IPC") -> Reply {
        let s = StatusStore.shared
        guard s.locked else {
            return Reply(ok: false, code: "not-locked", hint: "当前未锁定", data: ["locked": false])
        }
        cancelTimeout()
        burnLock.lock()
        password = ""   // 用后即焚
        burnLock.unlock()
        UnlockMatcher.shared.clearPassword()   // 键入匹配侧同步焚毁
        s.locked = false
        s.mode = ""
        s.passwordSet = false
        s.deadline = nil
        EventTapController.shared.clearLockPoint()
        Log.info("解锁(\(reason));单次密码已焚毁")
        NotificationCenter.default.post(name: .macStillLockChanged, object: nil, userInfo: ["locked": false, "mode": ""])
        return Reply(ok: true, code: "", hint: "", data: ["locked": false])
    }

    /// 单次密码校验解锁:符即解锁并焚毁;不符保持锁定
    func unlock(password pw: String) -> Reply {
        guard StatusStore.shared.locked else {
            return Reply(ok: false, code: "not-locked", hint: "当前未锁定", data: ["locked": false])
        }
        if passwordMatches(pw) { return unlock(reason: "单次密码") }
        if ConfigStore.verifyStandingPassword(pw) { return unlock(reason: "常驻密码") }
        Log.info("密码解锁失败(密码不焚毁,锁定保持)")
        return Reply(ok: false, code: "wrong-password", hint: "单次密码/常驻密码均不符", data: ["locked": true])
    }

    private func passwordMatches(_ input: String) -> Bool {
        burnLock.lock()
        defer { burnLock.unlock() }
        return !password.isEmpty && input == password
    }

    // MARK: 超时自解锁(M2-2)

    private func armTimeout(_ seconds: Double, epoch e: Int) {
        timeoutTimer?.cancel()
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "com.macstill.timeout"))
        t.schedule(deadline: .now() + seconds)
        t.setEventHandler { [weak self] in self?.timeoutUnlock(epoch: e) }
        t.resume()
        timeoutTimer = t
    }

    private func cancelTimeout() {
        timeoutTimer?.cancel()
        timeoutTimer = nil
    }

    /// 到点自解;epoch 不符(已换新锁)或已手动解锁则跳过
    private func timeoutUnlock(epoch e: Int) {
        let s = StatusStore.shared
        guard s.locked, e == epoch else { return }
        burnLock.lock()
        password = ""
        burnLock.unlock()
        UnlockMatcher.shared.clearPassword()   // 键入匹配侧同步焚毁
        s.locked = false
        s.mode = ""
        s.passwordSet = false
        s.deadline = nil
        cancelTimeout()
        EventTapController.shared.clearLockPoint()
        Log.info("超时自动解锁;单次密码已焚毁")
        NotificationCenter.default.post(name: .macStillLockChanged, object: nil, userInfo: ["locked": false, "mode": ""])
    }
}
