# macStill · 方案一页纸(S1)

> 2026-12-25 · 选线:**线2 高可用**(长期使用、坏了影响 Agent 干活)· 选方式:**方式C macOS App**
> S0 状态:**已闭合**——技术路线预研见 `000-通用任务/control-mac-调研报告.md` §九(2026-12-25,含 GitHub 同类扫描:macOS 上「物理锁死+Agent 专属放行+浮层」无同款产品);集成素材见 `通用素材/MacOS开发/` 各 V2-README(2026-12-24 定稿)。本页=开工唯一依据,批准后按切片动工,批准前零动手。
> 一句话:菜单栏常驻的锁定 App——锁死物理键鼠/触控板,浮层三样式,Agent(icloud-macctl)凭私有事件源+魔数照常操控,键入解锁词或单次密码解锁。

## 1. 目标(需求逐条对应)

| # | 需求(用户 2026-12-25 口述) | 落点 |
|---|---|---|
| 1 | 物理键盘/鼠标/触控板/滚轮全锁死;非系统锁屏,屏幕内容照常 | M2 tap 吞 HID 事件 |
| 2 | Agent 锁定中照常操作 | icloud-macctl 已预留私有源+魔数 0x6D6163746C(act.py 零改动);严格模式:无标记合成事件一律吞 |
| 3 | 永久有效解锁词:依次键入即解锁(如输入 mac);**必须可在设置窗里改,非写死**(用户 2026-12-25 拍死) | M3 词序列匹配 + App 本地存储(不进系统钥匙串);M5 设置窗改词 |
| 4 | 每次锁定必设单次密码,用后即焚 | M2/M3;密码走 stdin 不进 argv 不进日志 |
| 5 | 标题栏常驻 | 常驻菜单栏图标(三态);锁定时浮层角标可开关(待确认①) |
| 6 | 锁定三样式:①画面不动 ②变暗 ③全黑;**浮层不得进 Agent 截图**(锁定中截屏仍见真实桌面) | M4 浮层 `sharingType=.none`(硬验收:全屏+按窗截图均不受影响);降级线:gamma 表调暗/黑屏;peek 保留为人眼放亮 |
| 7 | icloud-macctl 预留协议落成实命令 | M7 SKILL.md 增「锁定模式」一节(命令见附录 A) |
| 8 | GitHub + Gitee 双平台收录 | M7 经 icloud-codehub 建仓推送 |

**逃生双重(高可用强制项)**:① fn 键连击自解锁(默认开,可关;次数 2-9 可设)② `pkill` 一条命令解锁;另有解锁词/单次密码/常驻密码凭据解锁;进程死=tap 消失=全解锁兜底(超时自解已拆,见改道记录)。
**自愈**:tap 被系统超时禁用(DisabledByTimeout)→ 心跳检测自动重挂——故障方向永远朝「解锁」;进程死=tap 随进程消失=全解锁。

## 2. 不做的事

- 不做远程/手机端解锁;不做多用户与快速用户切换;不做 Windows/Linux 端
- 不做 App Store 分发与公证(源码开源+本机构建;分发他人再谈,加戏禁令)
- 不做定时自动锁定计划任务;不含 V2支持提醒模块(未要求)
- 不改 icloud-macctl act.py(预留已就位,锁定下即用)
- 触控条/压感板等长尾输入不做专项(吞 HID 大类即止)

## 3. 贵决策(四类拍死,中途改=重新走确认)

| 类 | 决策 |
|---|---|
| 协议/接口 | 本机 Unix domain socket + JSON 信封 `{ok, cmd, data, error}`(对齐 macctl 惯例);入口=独立 CLI `macstill`(lock/unlock/status/peek/config,见附录 A);Bundle ID 冻结 `com.macstill.app`(TCC 归属锚点,永不改) |
| 数据存储 | 解锁词=App 本地文件(`~/Library/Application Support/macStill/unlock-word`,权限 0600,**不进系统钥匙串**,用户 2026-12-25 拍死);样式/自启等配置=UserDefaults;**单次密码仅内存不落盘**;日志=`~/Library/Logs/macStill/` |
| UI 框架 | AppKit(NSStatusItem+NSWindow)为主;启动页/关于页按通用素材 V2 模板**原样联编**(模板内部结构不动),启动页用**完整版** `SplashTemplate`(用户拍死,含右侧个人信息区) |
| 进程模型 | 单常驻进程(LSUIElement 菜单栏 App)独占 tap/浮层/socket;CLI 为独立薄二进制只连 socket;登录自启默认开(SMAppService,可在设置关);无 LaunchAgent 常驻 |

分层单向依赖:UI(菜单栏/设置窗/浮层/启动页关于页模板)→ Engine(tap 管理/词匹配/状态机/心跳)→ Core(IPC/配置/本地存储/日志);Utilities 横切。新功能一律加新文件;单文件 ≤500 行、装配函数 ≤80 行。

## 4. 切片顺序(每片:冒烟绿灯 → 停 → 人验收 → commit)

| 切片 | 一句话 | 内容 |
|---|---|---|
| M0 | 「签名与权限的地基先打好」 | git init;`build.sh` 固定构建命令;签名=ad-hoc+固定 DR 锚定 identifier(无证书,重建授权不失效);权限探测脚本(CGPreflightListenEventAccess/输入监控红绿灯) |
| M1 | 「骨架能跑通看得见」 | 菜单栏 App 骨架+tap 注册收事件(只记日志不吞)+CLI `status` ping+smoke.sh 红绿灯(**冒烟永不触发真锁**) |
| M2 | 「一锁一解锁全链路」 | lock/unlock/status 全链;物理吞/魔数放行/严格模式;pkill 逃生;超时自解锁;心跳重挂 |
| M3 | 「三种解锁方式都能用」 | 解锁词匹配(UCKeyTranslate 布局处理+大小写不敏感+本地存储);单次密码(stdin);fn×3;Secure Input 探测与提示 |
| M4 | 「三种样式看得对,且截图里没有浮层」 | normal/dim/black;浮层 `sharingType=.none` 让截屏照常见真实桌面(全屏+按窗双实证);多屏+全空间+睡眠唤醒重建;peek(人眼放亮);浮层自愈 |
| M5 | 「菜单栏和设置能用」 | 三态图标+菜单;设置窗(解锁词/默认样式/超时/自启/角标);权限引导页 |
| M6 | 「启动页与关于页上线」 | V2 模块联编(SplashTemplate **完整版**+AboutTemplate+GitHubSweeper 必须三件齐);AboutConfig 接入;素材进 Bundle;按 V2 逐项验证清单过 |
| M7 | 「开源收录与协议落地」 | README/LICENSE/截图;icloud-codehub 建 GitHub+Gitee 仓库推送;icloud-macctl SKILL.md 落「锁定模式」协议节;PROGRESS.md 收尾;双机授权清单归档 |

切片粒度自检:每片=「同事能描述的一句话」,与最终交付逐条对得上。

## 5. 验收标准

**机检(每片必绿,没跑冒烟不说「完成」)**:smoke.sh=构建→启动→日志见 tap 注册→CLI status ok→退出无 crash;源文件 >8 后依赖方向检查并入冒烟。

**人验(发布前全绿;每 3-5 片全量过一遍)**:
1. 锁定后物理键鼠/触控板/滚轮全失效(内置+外接 USB/蓝牙);
2. 锁定中 icloud-macctl 五件套照常(click/type/set/`--key`/scroll);
3. 键入解锁词解锁;无标记合成事件(osascript keystroke 实测)确认被吞;
4. 单次密码解锁一次即失效;fn×3 逃生;`pkill` 逃生;
5. 三样式视觉正确;**锁定中 `screencapture -x` 与按窗截图均为未变暗真实画面**(dim/black 两种都验);peek 生效;多屏+全屏空间全覆盖;睡眠唤醒浮层不错位;
6. 菜单栏三态正确;设置项改了就生效;启动页/关于页按 V2 逐项验证清单全过;
7. GitHub/Gitee 仓库可访问且 README 完整;Mac mini 照授权清单一次做通。

## 附录 A · 协议命令草案(M7 落进 SKILL.md,此处定契约)

```bash
macstill lock --mode normal|dim|black --password-stdin              # 密码必带,stdin 传入
macstill unlock                    # Agent 侧解锁(记日志);人侧走解锁词/fn×3/pkill
macstill status                    # {locked, mode, tapHealthy, secureInput, passwordSet}
macstill peek --seconds 5          # 浮层临时放亮(人眼应急);Agent 截图默认不受浮层影响,无需 peek
macstill config get|set <key> ...  # 解锁词/默认样式/自启/角标
```

信封:`{ok, cmd, data, error}`;重复 lock 报错,`--replace` 才换密;SKILL.md 安全铁律增补:锁定前必验 status、black 模式需预排步骤或定时 peek。

## 附录 B · 风险档案(S0 结论+新识别)

| # | 风险 | 应对 | 落点 |
|---|---|---|---|
| 1 | 无权限时 tap **静默无效**(注册成功回调不触发) | preflight 探测+红绿灯引导,输入监控+辅助功能双权限 | M0/M1 |
| 2 | ad-hoc 签名重建即失 TCC 授权 | ad-hoc+固定 DR(identifier 锚点)+Bundle ID 冻结——重建授权保留(M1 实证;若个别系统版本仍重置,退路=开发期重建后重授) | M0/M1 |
| 3 | Secure Input(密码框)期间 tap 可能收不到键 | 检测 IsSecureEventInputEnabled,status 标红+协议提示走 CLI/pkill | M3 |
| 4 | 中文输入法干扰匹配 | tap 层收原始键码,ASCII 词匹配理论可行,M3 实证 | M3 |
| 5 | tap 超时被系统禁用 | 心跳+CGEventTapEnable 重挂;故障方向=放行(安全) | M2 |
| 6 | 显示器热插拔/睡眠唤醒浮层错位 | didChangeScreenParameters 重建浮层 | M4 |
| 7 | 变暗/全黑浮层进截图,致 Agent 视野失真 | 主案:浮层 `sharingType=.none`(M4 硬验收);降级:gamma 表调暗/黑(截图预期不受影响,M4 实证)或 displaysleepnow(black);peek 转为人眼放亮 | M4 |
| 8 | 双机权限(Mac mini 未授) | 每机各授一次;授权清单随仓库归档 | M7 |

## 待确认(默认值已给,批准即按默认走)

1. 「标题栏常驻」按 **菜单栏图标常驻** 理解,锁定时浮层右下角加小状态角标(设置可关)——对吗?
2. ~~启动页版本~~ 已拍死(2026-12-25):**完整版 SplashTemplate**;解锁词可在设置窗修改也已拍死为硬要求。
3. 默认值:解锁词 `mac`(不分大小写)/默认样式 `dim`——OK?(超时默认值已随超时自解拆除)
4. fn×3 逃生 **默认开**(防锁死优先于防误解)——OK?

## 改道记录

- 2026-12-25 用户批准规划时补充:dim/black 下 Agent 截图不得全黑/变暗 → M4 增「浮层不进截图」硬验收(sharingType=.none 主案,gamma 表降级案);peek 定位改为「人眼放亮」。
- 2026-12-25 用户拍死:启动页用**完整版 SplashTemplate**(不用精简版);解锁词必须可在设置窗修改(默认 mac 仅为出厂值)。
- 2026-12-25 用户拍死:密码类数据**不进 macOS 系统钥匙串**——解锁词只存 App 本地(数据存储决策 Keychain→App 本地文件 0600);单次密码本就仅内存,不变。
- 2026-12-25 用户拍死:**不搞证书**(自签 cert/key 在钥匙串反复配不上对、信任设置也落不稳)→ 签名改道 **ad-hoc+固定 Designated Requirement**(锚 identifier com.macstill.app);gen_cert.sh/fix_identity.sh 已删。
- 2026-12-26 用户拍死:样式四种 normal/dim/black/**dimtext(变暗+桌面居中文字)**,默认文案「勿动 · 机器锁定中」(config 可改,空白=纯变暗);锁解链路已三轮真测,M4 起不再重复锁解测试,样式连播人眼验收即可。
- 2026-12-26 用户拍死:常驻密码**改存明文**(config.json 0600 本地,仍不进钥匙串)——「哈希后缀比对验证太麻烦」;单次密码仍仅内存,解锁词仍本地明文。同日 dim 浮层 0.85→0.5(用户反馈太黑);smoke 守卫改「快照→测→还原」(旧守卫停在测试值,每轮冒烟顶掉用户配置)。
- 2026-12-26 用户拍死:**拆除超时自动解锁**——「不解锁就要一直锁着」(到点自解=锁定方不知情时机器敞开,是安全洞)。锁定无时限,CLI `--timeout`、config `timeout-minutes`、status `remainingSec`、菜单剩余时长一并移除;逃生剩 fn×N/pkill/解锁词/密码,进程死=全解锁兜底不变。
