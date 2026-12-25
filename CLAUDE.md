# macStill · 项目规则(线2 高可用 × 方式C macOS App)

- 技术栈:Swift + AppKit,swiftc 直编(本机仅 CommandLineTools,无 Xcode 工程);LSUIElement 菜单栏 App + 独立 CLI `macstill`
- 构建:`./build.sh` → dist/macStill.app + dist/macstill;签名身份读 scripts/signing-identity.txt(本机 gen_cert.sh 生成,gitignored;无则 ad-hoc,TCC 会不稳)
- 分层铁律:UI → Engine → Core 单向依赖;UI 不碰 IPC/socket/事件层;Engine/Core 不 import AppKit;新功能一律加新文件
- 红线:单文件 ≤500 行,装配函数 ≤80 行,文件头一行注释管什么;死代码见即删
- 验收:每片 `./scripts/smoke.sh` 红绿灯 → 停 → 人验收 → commit;没跑冒烟不说「完成」;源文件 >8 由 smoke 跑 scripts/check_deps.sh 守护依赖方向
- 状态外置:PROGRESS.md 唯一进度真源,收尾必更、开工必读;方案唯一依据 = macStill-方案一页纸.md(改道写「改道记录」)
- 锁定安全:冒烟/测试永不真锁;密码只走 stdin,单次密码不落盘;日志在 ~/Library/Logs/macStill/
- 魔数:0x6D6163746C(mactl)与 icloud-macctl act.py 的约定识别位,勿改
- Bundle ID 冻结:com.macstill.app(TCC 归属锚点,永不改)
