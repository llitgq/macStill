// Core 配置仓:config.json(App 本地 0600,不进钥匙串);常驻密码按用户拍板(2026-12-26)明文存本文件,单次密码不落盘不进日志
import Foundation

struct StillConfig: Codable {
    var passwordRequired: Bool = true          // 每次锁定必须设一次性密码;off 时允许无密码锁定
    var standingPassword: String? = nil        // 常驻密码明文(0600 本地;用户拍板不存哈希);nil=未设
    var escapeKeyEnabled: Bool = true          // 连击逃生:配置键×3
    var escapeKeyCode: Int = 63                // 逃生键键码,63=fn
    var escapeClickEnabled: Bool = true        // 连击逃生:鼠标键×3
    var escapeClickButton: String = "right"    // left|right
    var escapeKeyCount: Int = 3                // 连击逃生次数(2-9);窗口=0.4s×次
    var escapeClickCount: Int = 3              // 鼠标连击逃生次数(2-9)
    var lockMessage: String = "勿动 · 机器锁定中"   // dimtext 样式居中文字(默认文案可改);空白=纯变暗不显示
    var defaultMode: String = "dim"            // 默认锁定样式(菜单锁定/CLI lock 未指定 mode 时用)
    var timeoutMinutes: Int = 120              // 默认超时(分钟,1-1440);CLI --timeout 可按次覆盖
    var badgeEnabled: Bool = true              // 锁定时屏幕右下角小角标(方案待确认①默认走,设置可关)
    var autostartEnabled: Bool = true          // 登录自启意图;实际注册状态以 SMAppService 为准
    var unlockWordEnabled: Bool = true         // 每次锁定需键入解锁词(关=锁定中打字不解锁词)
    var defaultModeEnabled: Bool = true        // 默认样式开关:开=快捷键直接按默认样式锁;关=弹样式选择器
    var hotkeyEnabled: Bool = true             // 锁定快捷键开关
    var hotkeyCode: Int = 37                   // 快捷键键码,37=L
    var hotkeyFlags: Int = 2304                // Carbon 修饰键:cmd(256)+option(2048)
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

    /// 常驻密码:明文经 stdin/IPC 进,0600 本地存明文(用户拍板);1-128 字符
    @discardableResult
    static func setStandingPassword(_ plain: String) -> Bool {
        let t = plain.trimmingCharacters(in: .newlines)
        guard !t.isEmpty, t.count <= 128 else { return false }
        return update { $0.standingPassword = t }
    }

    @discardableResult
    static func clearStandingPassword() -> Bool {
        update { $0.standingPassword = nil }
    }

    static func verifyStandingPassword(_ plain: String) -> Bool {
        current().standingPassword == plain
    }
}
