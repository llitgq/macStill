// Core 配置仓:config.json(App 本地 0600,不进钥匙串);常驻密码只存 SHA-256,明文不落盘不进日志
import CryptoKit
import Foundation

struct StillConfig: Codable {
    var passwordRequired: Bool = true          // 每次锁定必须设一次性密码;off 时允许无密码锁定
    var standingPasswordHash: String? = nil    // 常驻密码 SHA-256(十六进制);nil=未设
    var escapeKeyEnabled: Bool = true          // 连击逃生:配置键×3
    var escapeKeyCode: Int = 63                // 逃生键键码,63=fn
    var escapeClickEnabled: Bool = true        // 连击逃生:鼠标键×3
    var escapeClickButton: String = "right"    // left|right
    var lockMessage: String = "勿动 · 机器锁定中"   // dimtext 样式居中文字(默认文案可改);空白=纯变暗不显示
}

enum ConfigStore {
    static let file = IPCPath.dir.appendingPathComponent("config.json")

    static func current() -> StillConfig {
        guard let d = try? Data(contentsOf: file),
              let c = try? JSONDecoder().decode(StillConfig.self, from: d) else { return StillConfig() }
        return c
    }

    @discardableResult
    static func update(_ mutate: (inout StillConfig) -> Void) -> Bool {
        var c = current()
        mutate(&c)
        try? FileManager.default.createDirectory(atPath: IPCPath.dir.path, withIntermediateDirectories: true)
        guard let d = try? JSONEncoder().encode(c) else { return false }
        guard (try? d.write(to: file, options: .atomic)) != nil else { return false }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return true
    }

    /// 常驻密码:明文经 stdin/IPC 进,只留哈希;1-128 字符
    @discardableResult
    static func setStandingPassword(_ plain: String) -> Bool {
        let t = plain.trimmingCharacters(in: .newlines)
        guard !t.isEmpty, t.count <= 128 else { return false }
        return update { $0.standingPasswordHash = Self.sha256Hex(t) }
    }

    @discardableResult
    static func clearStandingPassword() -> Bool {
        update { $0.standingPasswordHash = nil }
    }

    static func verifyStandingPassword(_ plain: String) -> Bool {
        guard let h = current().standingPasswordHash else { return false }
        return h == sha256Hex(plain)
    }

    private static func sha256Hex(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
