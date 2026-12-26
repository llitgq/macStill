// CLI macstill:连接 App 的 UDS,发一行 JSON,打印信封;App 未运行时给明确错误
import Foundation
import Darwin

let args = Array(CommandLine.arguments.dropFirst())

func envelopeFail(_ cmd: String, _ code: String, _ hint: String) -> Never {
    var obj: [String: Any] = ["ok": false, "cmd": cmd, "data": NSNull()]
    obj["error"] = ["code": code, "hint": hint]
    let d = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys])
    print(String(data: d ?? Data("{}".utf8), encoding: .utf8) ?? "{}")
    exit(1)
}

guard let cmd = args.first, !cmd.hasPrefix("--") else {
    envelopeFail("", "usage",
        "用法: macstill lock [--mode normal|dim|black|dimtext] [--timeout 30m] --password-stdin | unlock [--password-stdin] | peek --seconds 5 | status | config get|set|clear <key> [值];key: unlock-word|unlock-word-enabled|password-required|standing-password(密码走 --password-stdin)|escape-key|escape-key-code|escape-click|escape-click-button|escape-key-count|escape-click-count|lock-message|default-mode|default-mode-enabled|timeout-minutes|badge|autostart|hotkey(lock 未指定 mode/timeout 取配置默认)")
}

var flags: [String: Any] = [:]
var i = 1
while i < args.count {
    if args[i] == "--password-stdin" {
        let raw = String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8) ?? ""
        flags["password"] = raw.trimmingCharacters(in: .newlines)   // 只去换行,保留密码本身字符
        i += 1
    } else if args[i] == "--replace" {
        flags["replace"] = "true"
        i += 1
    } else if args[i].hasPrefix("--"), i + 1 < args.count {
        flags[String(args[i].dropFirst(2))] = args[i + 1]
        i += 2
    } else {
        i += 1
    }
}

// lock 本地预处理:--timeout 90s|30m|2h → timeoutSec(秒数);密码可不带,是否必填由 App 侧 password-required 决定
if cmd == "lock" {
    let tv = (flags["timeout"] as? String) ?? "2h"
    let digits = tv.prefix(while: { $0.isNumber })
    let unit = String(tv.dropFirst(digits.count))
    guard let v = Double(digits), !digits.isEmpty, ["s", "m", "h", ""].contains(unit), v > 0 else {
        envelopeFail("lock", "bad-timeout", "--timeout 形如 90s|30m|2h")
    }
    flags["timeoutSec"] = Int(v * (unit == "m" ? 60 : unit == "h" ? 3600 : 1))
    flags.removeValue(forKey: "timeout")
}

// config 本地预处理:位置参数 op/key/value → flags(config get unlock-word | config set unlock-word mac)
if cmd == "config" {
    let rest = Array(args.dropFirst())
    flags["op"] = rest.first ?? ""
    flags["key"] = rest.count > 1 ? rest[1] : ""
    if rest.count > 2 { flags["value"] = rest[2] }
}

let fd = socket(AF_UNIX, SOCK_STREAM, 0)
guard fd >= 0 else { envelopeFail(cmd, "socket-failed", "errno=\(errno)") }
defer { close(fd) }

var addr = sockaddr_un()
addr.sun_family = sa_family_t(AF_UNIX)
let pathBytes = Array(IPCPath.socket.utf8)
guard pathBytes.count < MemoryLayout.size(ofValue: addr.sun_path) else {
    envelopeFail(cmd, "path-too-long", "socket 路径过长")
}
withUnsafeMutablePointer(to: &addr.sun_path) { dst in
    pathBytes.withUnsafeBufferPointer { s in memcpy(dst, s.baseAddress!, pathBytes.count) }
}
let connectOK = withUnsafePointer(to: &addr) { p in
    p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sp in
        connect(fd, sp, socklen_t(MemoryLayout<sockaddr_un>.size))
    }
}
guard connectOK == 0 else {
    envelopeFail(cmd, "app-not-running", "连不上 \(IPCPath.socket);macStill App 未运行?")
}

var timeout = timeval(tv_sec: 2, tv_usec: 0)
setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

var req = flags
req["cmd"] = cmd
var payload = (try? JSONSerialization.data(withJSONObject: req)) ?? Data()
payload.append(0x0A)
payload.withUnsafeBytes { raw in
    var off = 0
    while off < raw.count {
        let n = send(fd, raw.baseAddress!.advanced(by: off), raw.count - off, 0)
        if n <= 0 { break }
        off += n
    }
}

var buf = [UInt8]()
var chunk = [UInt8](repeating: 0, count: 4096)
while buf.count < 65536 {
    let n = recv(fd, &chunk, chunk.count, 0)
    if n <= 0 { break }
    buf.append(contentsOf: chunk[0..<n])
    if buf.last == 0x0A { break }
}
guard let out = String(bytes: buf, encoding: .utf8), !buf.isEmpty else {
    envelopeFail(cmd, "empty-reply", "App 无响应")
}
print(out, terminator: "")
exit(0)
