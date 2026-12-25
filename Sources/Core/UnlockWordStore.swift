// Core 解锁词本地存储:App 本地文件 0600,不进系统钥匙串(用户 2026-12-25 拍死);出厂默认 mac
import Foundation

enum UnlockWordStore {
    static let file = IPCPath.dir.appendingPathComponent("unlock-word")
    static let fallback = "mac"

    static func load() -> String {
        guard let v = try? String(contentsOf: file, encoding: .utf8) else { return fallback }
        let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? fallback : t
    }

    @discardableResult
    static func save(_ word: String) -> Bool {
        let t = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, t.count <= 32 else { return false }
        try? FileManager.default.createDirectory(atPath: IPCPath.dir.path, withIntermediateDirectories: true)
        guard (try? t.write(to: file, atomically: true, encoding: .utf8)) != nil else { return false }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return true
    }
}
