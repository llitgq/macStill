// Core 登录自启:SMAppService 包装(服务框架,非 AppKit);配置存意图,实际注册状态以系统为准
import Foundation
import ServiceManagement

enum Autostart {
    /// 启动时对齐:配置为开而系统未注册则补注册(登录自启默认开,进程模型决策)
    static func syncAtLaunch() {
        guard ConfigStore.current().autostartEnabled else { return }
        guard SMAppService.mainApp.status != .enabled else { return }
        do {
            try SMAppService.mainApp.register()
            Log.info("登录自启已注册(SMAppService)")
        } catch {
            Log.error("登录自启注册失败: \(error.localizedDescription)")
        }
    }

    /// 实际生效状态:已注册或仅待批准都算开
    static func isEnabled() -> Bool {
        SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval
    }

    @discardableResult
    static func setEnabled(_ on: Bool) -> Bool {
        do {
            if on {
                if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
            } else {
                if SMAppService.mainApp.status != .notRegistered { try SMAppService.mainApp.unregister() }
            }
            ConfigStore.update { $0.autostartEnabled = on }
            Log.info("登录自启=\(on ? "on" : "off")")
            return true
        } catch {
            Log.error("登录自启设置失败(\(on ? "开" : "关")): \(error.localizedDescription)")
            return false
        }
    }
}
