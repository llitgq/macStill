// Core IPC 契约:socket 路径与 JSON 信封构造,App 与 CLI 共用;不引入 UI/Engine
import Foundation

enum IPCPath {
    static let dir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/macStill", isDirectory: true)
    static let socket = dir.appendingPathComponent("macstill.sock").path
}

enum Envelope {
    /// 构造信封 {ok, cmd, data, error}:一行 JSON + 换行
    static func build(ok: Bool, cmd: String, data: Any?, error: Any?) -> Data {
        var obj: [String: Any] = ["ok": ok, "cmd": cmd]
        obj["data"] = data ?? NSNull()
        obj["error"] = error ?? NSNull()
        var out = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data("{}".utf8)
        out.append(0x0A)
        return out
    }

    /// 解析一行请求 {cmd, ...flags}
    static func parse(_ data: Data) -> (cmd: String, flags: [String: Any])? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cmd = obj["cmd"] as? String else { return nil }
        var flags = obj
        flags.removeValue(forKey: "cmd")
        return (cmd, flags)
    }
}
