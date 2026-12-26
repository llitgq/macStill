// Engine 本机 IPC:Unix domain socket 服务端,一行 JSON 进、一行信封 JSON 出
import Foundation

final class IPCServer {
    private var listenFD: Int32 = -1
    private let queue = DispatchQueue(label: "com.macstill.ipc")
    private var readSource: DispatchSourceRead?

    func start() {
        try? FileManager.default.createDirectory(atPath: IPCPath.dir.path, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(atPath: IPCPath.socket)   // 清陈旧 socket 文件

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { Log.error("IPC socket() 失败 errno=\(errno)"); return }
        guard bindUnix(fd, path: IPCPath.socket) else { close(fd); return }
        guard listen(fd, 8) == 0 else { Log.error("IPC listen 失败 errno=\(errno)"); close(fd); return }
        listenFD = fd
        chmod(IPCPath.socket, 0o600)                                  // 仅本用户可用
        let src = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        src.setEventHandler { [weak self] in self?.acceptOne() }
        src.resume()
        readSource = src
        Log.info("IPC listening \(IPCPath.socket)")
    }

    private func bindUnix(_ fd: Int32, path: String) -> Bool {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        let cap = MemoryLayout.size(ofValue: addr.sun_path)
        guard bytes.count < cap else { Log.error("IPC 路径过长"); return false }
        withUnsafeMutablePointer(to: &addr.sun_path) { dst in
            bytes.withUnsafeBufferPointer { srcBuf in
                memcpy(dst, srcBuf.baseAddress!, bytes.count)
            }
        }
        let r = withUnsafePointer(to: &addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sp in
                bind(fd, sp, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        if r != 0 { Log.error("IPC bind 失败 errno=\(errno)"); return false }
        return true
    }

    private func acceptOne() {
        let fd = accept(listenFD, nil, nil)
        guard fd >= 0 else { return }
        defer { close(fd) }
        var buf = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while buf.count < 65536 {
            let n = recv(fd, &chunk, chunk.count, 0)
            if n <= 0 { break }
            buf.append(contentsOf: chunk[0..<n])
            if buf.contains(0x0A) { break }
        }
        guard let nl = buf.firstIndex(of: 0x0A) else { return }
        guard let req = Envelope.parse(buf[buf.startIndex..<nl]) else {
            respond(fd, Envelope.build(ok: false, cmd: "", data: nil,
                error: ["code": "bad-request", "hint": "请求须为一行 JSON {cmd,...}"]))
            return
        }
        respond(fd, Self.dispatch(cmd: req.cmd, flags: req.flags))
    }

    private func respond(_ fd: Int32, _ data: Data) {
        data.withUnsafeBytes { raw in
            var off = 0
            while off < raw.count {
                let n = send(fd, raw.baseAddress!.advanced(by: off), raw.count - off, 0)
                if n <= 0 { break }
                off += n
            }
        }
    }

    /// 命令分发:M1 只通 status,其余 not-implemented
    static func dispatch(cmd: String, flags: [String: Any]) -> Data {
        switch cmd {
        case "status":
            let s = StatusStore.shared
            return Envelope.build(ok: true, cmd: cmd, data: [
                "locked": s.locked, "mode": s.mode,
                "tapMounted": s.tapMounted,
                "listenGranted": s.listenGranted,
                "axGranted": s.axGranted,
                "passwordSet": s.passwordSet,
                "remainingSec": s.deadline.map { max(0, Int($0.timeIntervalSinceNow)) } ?? NSNull(),
                "strictMode": s.strictMode,
                "secureInput": s.secureInput,
                "version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0",
            ], error: nil)
        case "lock":
            return lockReply(cmd: cmd, flags: flags)
        case "unlock":
            return unlockReply(cmd: cmd, flags: flags)
        case "peek":
            return peekReply(cmd: cmd, flags: flags)
        case "config":
            return configReply(cmd: cmd, flags: flags)
        case "selftest":
            guard (flags["what"] as? String) == "tapdisable" else {
                return Envelope.build(ok: false, cmd: cmd, data: nil,
                    error: ["code": "bad-what", "hint": "selftest 仅支持 what=tapdisable"])
            }
            EventTapController.shared.simulateDisable()
            return Envelope.build(ok: true, cmd: cmd, data: ["scheduled": true], error: nil)
        default:
            return Envelope.build(ok: false, cmd: cmd, data: nil,
                error: ["code": "not-implemented", "hint": "支持 status|lock|unlock"])
        }
    }

    /// lock 分发:参数校验在 LockEngine;mode/timeout 未给时取配置默认(默认样式/超时);密码永不进日志
    private static func lockReply(cmd: String, flags: [String: Any]) -> Data {
        let cfg = ConfigStore.current()
        let minutes = max(1, min(cfg.timeoutMinutes, 1440))
        let r = LockEngine.shared.lock(
            password: flags["password"] as? String ?? "",
            mode: flags["mode"] as? String ?? cfg.defaultMode,
            timeoutSec: (flags["timeoutSec"] as? NSNumber)?.doubleValue ?? Double(minutes * 60),
            replace: flags["replace"] != nil)
        if r.ok { return Envelope.build(ok: true, cmd: cmd, data: r.data, error: nil) }
        return Envelope.build(ok: false, cmd: cmd, data: nil, error: ["code": r.code, "hint": r.hint])
    }

    private static func unlockReply(cmd: String, flags: [String: Any]) -> Data {
        let pw = flags["password"] as? String ?? ""
        let r = pw.isEmpty ? LockEngine.shared.unlock() : LockEngine.shared.unlock(password: pw)
        if r.ok { return Envelope.build(ok: true, cmd: cmd, data: r.data, error: nil) }
        return Envelope.build(ok: false, cmd: cmd, data: nil, error: ["code": r.code, "hint": r.hint])
    }

    /// peek:浮层临时放亮(人眼应急,1-60s);未锁定报 not-locked
    private static func peekReply(cmd: String, flags: [String: Any]) -> Data {
        guard StatusStore.shared.locked else {
            return Envelope.build(ok: false, cmd: cmd, data: nil,
                error: ["code": "not-locked", "hint": "未锁定,peek 无意义"])
        }
        let raw = flags["seconds"]
        var sec = 5.0
        if let n = raw as? NSNumber { sec = n.doubleValue }
        if let s = raw as? String, let v = Double(s) { sec = v }
        sec = min(max(sec, 1), 60)
        NotificationCenter.default.post(name: .macStillPeek, object: nil, userInfo: ["seconds": Int(sec)])
        Log.info("peek 请求 \(Int(sec))s")
        return Envelope.build(ok: true, cmd: cmd, data: ["peekSeconds": Int(sec)], error: nil)
    }

    /// config:get/set/clear — all|unlock-word|password-required|standing-password|escape-key|escape-click(设置块)
    private static func configReply(cmd: String, flags: [String: Any]) -> Data {
        let op = flags["op"] as? String ?? ""
        let key = flags["key"] as? String ?? ""
        if op == "get" { return configGet(cmd: cmd, key: key) }
        if op == "clear", key == "standing-password" {
            _ = ConfigStore.clearStandingPassword()
            Log.info("常驻密码已清除")
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "set": false], error: nil)
        }
        if op == "set" { return configSet(cmd: cmd, key: key, flags: flags) }
        return Envelope.build(ok: false, cmd: cmd, data: nil, error: ["code": "bad-op", "hint": "op=get|set|clear"])
    }

    private static func configGet(cmd: String, key: String) -> Data {
        let c = ConfigStore.current()
        let d: [String: Any]
        switch key {
        case "unlock-word":
            d = ["key": key, "value": UnlockWordStore.load()]
        case "all":
            d = ["passwordRequired": c.passwordRequired,
                 "standingPasswordSet": c.standingPassword != nil,
                 "escapeKeyEnabled": c.escapeKeyEnabled,
                 "escapeKeyCode": c.escapeKeyCode,
                 "escapeClickEnabled": c.escapeClickEnabled,
                 "escapeClickButton": c.escapeClickButton,
                 "escapeKeyCount": c.escapeKeyCount,
                 "escapeClickCount": c.escapeClickCount,
                 "lockMessage": c.lockMessage,
                 "defaultMode": c.defaultMode,
                 "timeoutMinutes": c.timeoutMinutes,
                 "badgeEnabled": c.badgeEnabled,
                 "autostart": Autostart.isEnabled(),
                 "unlockWordEnabled": c.unlockWordEnabled,
                 "defaultModeEnabled": c.defaultModeEnabled,
                 "hotkeyEnabled": c.hotkeyEnabled]
        case "password-required":
            d = ["key": key, "value": c.passwordRequired]
        case "standing-password":
            d = ["key": key, "value": c.standingPassword != nil]
        case "escape-key":
            d = ["key": key, "enabled": c.escapeKeyEnabled, "keyCode": c.escapeKeyCode, "count": c.escapeKeyCount]
        case "escape-key-count":
            d = ["key": key, "value": c.escapeKeyCount]
        case "escape-click":
            d = ["key": key, "enabled": c.escapeClickEnabled, "button": c.escapeClickButton, "count": c.escapeClickCount]
        case "escape-click-count":
            d = ["key": key, "value": c.escapeClickCount]
        case "lock-message":
            d = ["key": key, "value": c.lockMessage]
        case "default-mode":
            d = ["key": key, "value": c.defaultMode]
        case "timeout-minutes":
            d = ["key": key, "value": c.timeoutMinutes]
        case "badge":
            d = ["key": key, "value": c.badgeEnabled]
        case "autostart":
            d = ["key": key, "value": Autostart.isEnabled()]
        case "unlock-word-enabled":
            d = ["key": key, "value": c.unlockWordEnabled]
        case "default-mode-enabled":
            d = ["key": key, "value": c.defaultModeEnabled]
        case "hotkey":
            d = ["key": key, "enabled": c.hotkeyEnabled, "code": c.hotkeyCode, "flags": c.hotkeyFlags]
        default:
            return Envelope.build(ok: false, cmd: cmd, data: nil,
                error: ["code": "bad-key",
                    "hint": "get 支持 all|unlock-word|unlock-word-enabled|password-required|standing-password|escape-key|escape-key-count|escape-click|escape-click-count|lock-message|default-mode|default-mode-enabled|timeout-minutes|badge|autostart|hotkey"])
        }
        return Envelope.build(ok: true, cmd: cmd, data: d, error: nil)
    }

    private static func configSet(cmd: String, key: String, flags: [String: Any]) -> Data {
        let value = flags["value"] as? String ?? ""
        func bad(_ hint: String) -> Data {
            Envelope.build(ok: false, cmd: cmd, data: nil, error: ["code": "bad-value", "hint": hint])
        }
        switch key {
        case "unlock-word":
            guard UnlockWordStore.save(value) else { return bad("解锁词须 1-32 字符") }
            UnlockMatcher.shared.resetWord(UnlockWordStore.load())
            Log.info("解锁词已更新(本地 0600)")
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": UnlockWordStore.load()], error: nil)
        case "password-required":
            guard ["on", "off"].contains(value) else { return bad("值须 on|off") }
            ConfigStore.update { $0.passwordRequired = value == "on" }
            Log.info("password-required=\(value)")
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": value == "on"], error: nil)
        case "standing-password":
            guard let pw = flags["password"] as? String, !pw.isEmpty else {
                return Envelope.build(ok: false, cmd: cmd, data: nil,
                    error: ["code": "password-required", "hint": "常驻密码经 --password-stdin 给出(1-128 字符)"])
            }
            guard ConfigStore.setStandingPassword(pw) else { return bad("常驻密码 1-128 字符") }
            Log.info("常驻密码已更新(明文存本地 0600)")
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "set": true], error: nil)
        case "escape-key":
            guard ["on", "off"].contains(value) else { return bad("值须 on|off") }
            ConfigStore.update { $0.escapeKeyEnabled = value == "on" }
            EscapeMatcher.shared.refresh()
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": value == "on"], error: nil)
        case "escape-key-code":
            guard let n = Int(value), n >= 0, n <= 255 else { return bad("键码须 0-255(63=fn)") }
            ConfigStore.update { $0.escapeKeyCode = n }
            EscapeMatcher.shared.refresh()
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": n], error: nil)
        case "escape-click":
            guard ["on", "off"].contains(value) else { return bad("值须 on|off") }
            ConfigStore.update { $0.escapeClickEnabled = value == "on" }
            EscapeMatcher.shared.refresh()
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": value == "on"], error: nil)
        case "escape-click-button":
            guard ["left", "right"].contains(value) else { return bad("值须 left|right") }
            ConfigStore.update { $0.escapeClickButton = value }
            EscapeMatcher.shared.refresh()
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": value], error: nil)
        case "escape-key-count":
            guard let n = Int(value), (2...9).contains(n) else { return bad("次数须 2-9") }
            ConfigStore.update { $0.escapeKeyCount = n }
            EscapeMatcher.shared.refresh()
            Log.info("逃生键次数=\(n)")
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": n], error: nil)
        case "escape-click-count":
            guard let n = Int(value), (2...9).contains(n) else { return bad("次数须 2-9") }
            ConfigStore.update { $0.escapeClickCount = n }
            EscapeMatcher.shared.refresh()
            Log.info("逃生鼠标次数=\(n)")
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": n], error: nil)
        case "lock-message":
            let t = String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
            ConfigStore.update { $0.lockMessage = t }   // 空串=清空(纯变暗)
            NotificationCenter.default.post(name: .macStillLockChanged, object: nil,
                userInfo: ["locked": StatusStore.shared.locked, "mode": StatusStore.shared.mode, "force": true])
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": t], error: nil)
        case "default-mode":
            guard ["normal", "dim", "black", "dimtext"].contains(value) else { return bad("值须 normal|dim|black|dimtext") }
            ConfigStore.update { $0.defaultMode = value }
            Log.info("默认样式=\(value)")
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": value], error: nil)
        case "timeout-minutes":
            guard let n = Int(value), n >= 1, n <= 1440 else { return bad("分钟须 1-1440(上限 24h)") }
            ConfigStore.update { $0.timeoutMinutes = n }
            Log.info("默认超时=\(n) 分钟")
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": n], error: nil)
        case "badge":
            guard ["on", "off"].contains(value) else { return bad("值须 on|off") }
            ConfigStore.update { $0.badgeEnabled = value == "on" }   // 角标控制器 1s 对账生效
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": value == "on"], error: nil)
        case "autostart":
            guard ["on", "off"].contains(value) else { return bad("值须 on|off") }
            guard Autostart.setEnabled(value == "on") else {
                return Envelope.build(ok: false, cmd: cmd, data: nil,
                    error: ["code": "autostart-failed", "hint": "SMAppService 注册/注销失败,详见日志"])
            }
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": value == "on"], error: nil)
        case "unlock-word-enabled":
            guard ["on", "off"].contains(value) else { return bad("值须 on|off") }
            ConfigStore.update { $0.unlockWordEnabled = value == "on" }
            UnlockMatcher.shared.resetWord(value == "on" ? UnlockWordStore.load() : "")   // 锁定中即时生效
            Log.info("解锁词开关=\(value)")
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": value == "on"], error: nil)
        case "default-mode-enabled":
            guard ["on", "off"].contains(value) else { return bad("值须 on|off") }
            ConfigStore.update { $0.defaultModeEnabled = value == "on" }
            Log.info("默认样式开关=\(value)")
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": value == "on"], error: nil)
        case "hotkey":
            guard ["on", "off"].contains(value) else { return bad("值须 on|off") }
            ConfigStore.update { $0.hotkeyEnabled = value == "on" }   // 热键控制器 2s 对账生效
            Log.info("锁定快捷键=\(value)")
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": value == "on"], error: nil)
        default:
            return Envelope.build(ok: false, cmd: cmd, data: nil,
                error: ["code": "bad-key",
                    "hint": "set 支持 unlock-word|unlock-word-enabled|password-required|standing-password|escape-key|escape-key-code|escape-key-count|escape-click|escape-click-button|escape-click-count|lock-message|default-mode|default-mode-enabled|timeout-minutes|badge|autostart|hotkey"])
        }
    }
}
