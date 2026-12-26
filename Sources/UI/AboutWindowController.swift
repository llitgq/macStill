// UI 关于页:AboutTemplate(V2)装配——macStill 接入件全字段 + 支持窗收款码;窗口缓存复用;素材 Bundle Resources/assets/
// AboutPage 显式 @MainActor,调用点恒在主线程(菜单动作/按钮动作),用 MainActor.assumeIsolated 进隔离
import AppKit
import SwiftUI

final class AboutWindowController {
    static let shared = AboutWindowController()
    private var window: NSWindow?

    func show() {
        MainActor.assumeIsolated {
            if window == nil { window = AboutPage.makeWindow(config: makeConfig()) }
            NSApp.activate(ignoringOtherApps: true)
            window?.makeKeyAndOrderFront(nil)
        }
    }

    // MARK: 装配(分段,守住装配 ≤80 行红线)

    /// AboutConfig 全字段:模板「跟着项目变」的接入件;版本号模板自动读 Info.plist
    private func makeConfig() -> AboutConfig {
        AboutConfig(
            appName: "macStill",
            appEnglish: "",
            appSlogan: "锁死物理键鼠/触控板的菜单栏哨兵:浮层三样式不进截屏,Agent 凭魔数 0x6D6163746C 照常操控。",
            fallbackLogo: asset("logo.png"),   // 选用 GIF(017-上锁🔐)截帧+圆角方框生成,进 Bundle;禁占位交付
            avatar: asset("avatar256.png"),
            authorName: "Shan Ding",
            authorBadge: "LLITGQ",
            contacts: contacts(),
            credits: [],             // 代码零第三方依赖;四张样式 GIF 版权归属 M7 发布前由用户决策,此处不写
            attribution: "",
            copyright: "© 2026 LLITGQ",
            coffeeAction: { [weak self] in self?.showSupport() },
            // M7 建仓前该地址 404;建仓后「给本项目点个赞」与支持窗点赞即直达
            projectURL: URL(string: "https://github.com/llitgq/macStill"),
            fallbackSnapshot: nil    // GitHubSweeper 缓存缺失时项目区整区隐藏(空则不显示)
        )
    }

    /// 作者联系方式(与启动页同源;图标走 Bundle assets)
    private func contacts() -> [ContactItem] {
        [
            ContactItem(label: "邮箱:llitgq@gmail.com", icon: nil, sfSymbol: "envelope",
                        kind: .url(URL(string: "mailto:llitgq@gmail.com")!)),
            ContactItem(label: "GitHub", icon: asset("github.png"), sfSymbol: nil,
                        kind: .url(URL(string: "https://github.com/llitgq/llitgq")!)),
            ContactItem(label: "微信:SDCEWAN", icon: asset("wechat.png"), sfSymbol: nil,
                        kind: .showQR("微信扫码加好友", asset("wechat-qr.jpg"))),
            ContactItem(label: "Bilibili", icon: asset("bilibili.png"), sfSymbol: nil,
                        kind: .url(URL(string: "https://space.bilibili.com/43323541")!)),
            ContactItem(label: "小红书", icon: asset("xhs.ico"), sfSymbol: nil,
                        kind: .url(URL(string: "https://www.xiaohongshu.com/user/profile/62b32ecc000000001b02aa61")!)),
        ]
    }

    /// 支持作者窗(400×470 定稿):两收款码并排 + 点赞(默认动作跳 projectURL)
    private func showSupport() {
        MainActor.assumeIsolated {
            AboutPage.showSupportPanel(
                avatar: asset("avatar256.png"),
                title: "请作者喝杯咖啡",
                subtitle: "本软件完全免费,不弹广告、不上架收费。\n如果你觉得它对你有帮助,请作者喝杯咖啡 ☕",
                qrItems: [
                    SupportQRItem(label: "微信收款", tint: Color(red: 0.20, green: 0.78, blue: 0.35),
                                  image: asset("support-wechat.png")),
                    SupportQRItem(label: "支付宝收款", tint: Color(red: 0.15, green: 0.50, blue: 0.90),
                                  image: asset("support-alipay.png")),
                ]
            )
        }
    }

    /// Bundle Resources/assets/ 下取素材(build.sh 拷入;缺失返回 nil,模板自带兜底)
    private func asset(_ name: String) -> NSImage? {
        guard let dir = Bundle.main.resourceURL?.appendingPathComponent("assets", isDirectory: true) else { return nil }
        return NSImage(contentsOf: dir.appendingPathComponent(name))
    }
}
