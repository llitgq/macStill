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

    /// lock 分发:参数校验在 LockEngine;密码永不进日志
    private static func lockReply(cmd: String, flags: [String: Any]) -> Data {
        let r = LockEngine.shared.lock(
            password: flags["password"] as? String ?? "",
            mode: flags["mode"] as? String ?? "dim",
            timeoutSec: (flags["timeoutSec"] as? NSNumber)?.doubleValue ?? 7200,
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
                 "standingPasswordSet": c.standingPasswordHash != nil,
                 "escapeKeyEnabled": c.escapeKeyEnabled,
                 "escapeKeyCode": c.escapeKeyCode,
                 "escapeClickEnabled": c.escapeClickEnabled,
                 "escapeClickButton": c.escapeClickButton,
                 "lockMessage": c.lockMessage]
        case "password-required":
            d = ["key": key, "value": c.passwordRequired]
        case "standing-password":
            d = ["key": key, "value": c.standingPasswordHash != nil]
        case "escape-key":
            d = ["key": key, "enabled": c.escapeKeyEnabled, "keyCode": c.escapeKeyCode]
        case "escape-click":
            d = ["key": key, "enabled": c.escapeClickEnabled, "button": c.escapeClickButton]
        case "lock-message":
            d = ["key": key, "value": c.lockMessage]
        default:
            return Envelope.build(ok: false, cmd: cmd, data: nil,
                error: ["code": "bad-key",
                    "hint": "get 支持 all|unlock-word|password-required|standing-password|escape-key|escape-click|lock-message"])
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
            UnlockMatcher.shared.reset(word: UnlockWordStore.load())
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
            Log.info("常驻密码已更新(仅存 SHA-256)")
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
        case "lock-message":
            let t = String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
            ConfigStore.update { $0.lockMessage = t }   // 空串=清空(纯变暗)
            NotificationCenter.default.post(name: .macStillLockChanged, object: nil,
                userInfo: ["locked": StatusStore.shared.locked, "mode": StatusStore.shared.mode, "force": true])
            return Envelope.build(ok: true, cmd: cmd, data: ["key": key, "value": t], error: nil)
        default:
            return Envelope.build(ok: false, cmd: cmd, data: nil,
                error: ["code": "bad-key",
                    "hint": "set 支持 unlock-word|password-required|standing-password|escape-key|escape-key-code|escape-click|escape-click-button|lock-message"])
        }
    }
}
