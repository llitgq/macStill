<div align="center">

<img src="assets/logo.png" width="128" alt="macStill" align="middle">&nbsp;&nbsp;<img src="assets/divider.svg" height="112" alt="" align="middle">&nbsp;&nbsp;<img src="assets/lock.gif" width="132" alt="锁定" align="middle">

# macStill

**macOS 菜单栏物理锁 · Agent 友好**

锁人不锁机器 · Agent 穿透操控 · 浮层不进截图

[下载安装包](https://github.com/llitgq/macStill/releases/latest) · [Gitee 镜像](https://gitee.com/llitgq/macStill) · [配套 Agent 技能:icloud-macctl](https://github.com/llitgq/macStill#配套-agent-技能)

![macOS 14+](https://img.shields.io/badge/macOS-14+-black) ![Swift](https://img.shields.io/badge/Swift-原生%20AppKit-orange) ![License](https://img.shields.io/badge/License-MIT-green) ![平台](https://img.shields.io/badge/Agent-魔数穿透-blueviolet)

<img src="assets/hero.png" width="880" alt="macStill — 锁人不锁机器:键盘触板的光流被一把发光锁吞入">

</div>

---

macStill 是菜单栏常驻的「物理锁」:一条命令把这台 Mac 的**物理键盘、鼠标、触控板、滚轮全部锁死**(内置 + 外接 USB/蓝牙全吞)——人动不了了,但**机器照常跑**,你的 AI Agent 凭私有事件通道**照常点击、打字、滚动、截屏**。

它不是系统锁屏的替代品,而是另一种东西:**你离开座位时,给机器上一把只对人类生效的锁**。下载/编译/渲染/Agent 值守照常进行,路过的同事、家里的小孩、咖啡馆邻座,谁都插不了手。

## 为什么需要它

| 场景 | 系统锁屏 | macStill |
|---|---|---|
| 长任务(下载/编译/训练) | 锁屏联动睡眠,断网断流,任务全停 | 不动系统锁屏,机器满速照跑 |
| AI Agent 远程操控 | 锁屏即摸瞎:辅助功能/事件/截屏全被挡 | 合成事件凭魔数穿透,锁定中照常操作与截图 |
| 防别人乱动 | 锁屏挡得住,但解屏动作明显、观感像"关机走人" | 屏上只有一层锁定浮层,物理输入全吞,光标冻结回拉 |
| Agent 视角隐私 | — | 浮层**不进截图**:人眼看到锁定画面,Agent 截屏/OCR 拿到的永远是真实画面 |

> 一句话:**人走了,机器没停,Agent 没瞎,别人动不了。**

## 功能一览

| 功能 | 说明 |
|---|---|
| 🔒 物理锁死 | 键盘/鼠标/触控板/滚轮全吞(内置+外接 USB/蓝牙);光标锚点回拉+隐藏,拖不动也看不见乱飘 |
| 🤖 Agent 穿透 | 私有事件源 + 魔数 `0x6D6163746C` 的合成事件照常放行(click/type/`--key`/scroll);锁定中截屏亮度=解锁基线,零泄漏 |
| 🖥 四种锁定样式 | normal 画面不动 / dim 变暗 / black 全黑 / dimtext 变暗+居中文字(默认「勿动 · 机器锁定中」可改);⌘⇥ 切换器风格选样式 |
| 🔑 五路解锁 | 键入解锁词(逐键匹配)/ 单次密码 / 常驻密码 / fn 连击(次数 2-9 可设)/ `pkill` 一条命令;**进程死=tap 消失=自动全解锁**,永不死锁 |
| ⌨️ 全局快捷键 | 默认 ⌘⌥L 直锁(或弹样式切换器),组合键点击录入自定义 |
| 👀 人眼应急 | `peek` 浮层放亮 1-60s,人眼看一眼进度,Agent 截图不受任何影响 |
| 🧘 自愈 | 事件 tap 被系统禁用→心跳检测自动重挂;多屏/全屏空间全覆盖,睡眠唤醒浮层自归位 |
| 📊 菜单栏 | 状态项上锁 GIF:常态静止、**点击播放一轮锁定动画**;三态图标(正常/锁定加角标/异常红标),角标同样不进截图 |
| 🛡 权限引导 | 首启引导「输入监控+辅助功能」双授权,一键跳系统设置、状态灯复检 |

锁定样式动图(点选即锁):

| 正常画面 | 变暗 | 全黑 | 变暗+文字 |
|:---:|:---:|:---:|:---:|
| ![](assets/style-normal.gif) | ![](assets/style-dim.gif) | ![](assets/style-black.gif) | ![](assets/style-dimtext.gif) |

菜单栏三态与菜单(风格化示意,AI 生成,与顶部 hero 同一质感;真实菜单与角标装上即见——锁定角标同样不进截图):

| 菜单栏三态图标(正常/锁定角标/异常警示) | 菜单展开 | 锁定角标 |
|:---:|:---:|:---:|
| <img src="assets/feature-tristate.png" width="280" alt="三态图标"> | <img src="assets/feature-menu.png" width="240" alt="菜单展开"> | <img src="assets/feature-badge.png" width="240" alt="锁定角标"> |

## 人机协作方式

这是 macStill 的核心用法——**人锁机器,Agent 值守**:

1. **人**:离开前点菜单「锁定」、按 ⌘⌥L、或 `macstill lock`(常驻密码已设时可留空回车直锁)
2. **Agent**:锁定中照常干活——icloud-macctl 的事件自带魔数,点击/打字/截图与解锁状态完全一致
3. **人**:回来后 fn 键连击(默认 fn×3),或键入解锁词,或输密码——物理世界才有钥匙

```bash
macstill lock --mode dimtext --password-stdin    # 带 stdin 密码锁(密码不进 argv 不进日志)
echo "你的密码" | macstill lock --mode dim       # 常用形态
macstill status                                   # {locked, mode, tapHealthy, secureInput, passwordSet}
macstill unlock                                   # Agent 侧解锁(人侧走解锁词/fn×3/pkill)
macstill peek --seconds 5                         # 浮层临时放亮,人眼看一眼
macstill config get|set <key> [值]                # 解锁词/默认样式/自启/角标等
```

Agent 侧完整协议(icloud-macctl 技能「锁定模式」节):锁前必验 `status`;black 模式需预排步骤或定时 peek;密码一律 `--stdin`;锁定无时限——**不解锁就一直锁着**。

## 下载安装

从 [Releases](https://github.com/llitgq/macStill/releases/latest) 下载 dmg 安装包(如 `macStill-0.1.0.dmg`),要求 **macOS 14 及以上**。

1. 打开 dmg,把 macStill 拖进 Applications
2. 首次打开若提示「无法验证开发者」(未签名应用的标准拦截,只需一次):系统设置 → 隐私与安全性 → 拉到最下面 → 点「仍要打开」
3. 首启会引导开两个系统开关(都在「系统设置 → 隐私与安全性」里,各拨一次,App 内有一键跳转):

| 开关 | 谁要用它 |
|---|---|
| 输入监控 | 拦截物理键鼠事件、逐键匹配解锁词 |
| 辅助功能 | 光标冻结回拉、锁定浮层跨空间铺屏 |

> ⚠️ 隐私边界说实话:常驻密码按**明文**存本机 `config.json`(权限 0600,不进系统钥匙串,不进任何云)——本机 root/同用户进程可读,换来自便的留空回车解锁;介意就只用单次密码(仅内存,解锁即焚)。

## 设计理念

- 🔒 **锁人不锁机器** — 拦的是物理输入,不是系统会话;后台任务、Agent 通道一律不受影响
- 🚪 **故障方向永远朝解锁** — 进程死=拦截随进程消失=全解锁;tap 被系统禁用=心跳重挂;宁可失锁,不可死锁
- 🔑 **钥匙留在物理世界** — 解锁词/fn 连击/密码都只有人在机器前才给得出;Agent 靠协议解锁且全程留日志
- 📦 **单进程小而美** — 原生 Swift + AppKit,无三方依赖,菜单栏常驻不弹窗不通知

## 编译与冒烟

要求 macOS 14+ 与 Xcode Command Line Tools(无需完整 Xcode):

```bash
./build.sh              # 产出 dist/macStill.app + dist/macstill CLI
./scripts/smoke.sh      # 五关冒烟:构建→架构守护→进程→IPC/CLI/锁链守卫→退出干净
./scripts/make_dmg.sh   # 打发行 DMG
```

架构分层 `UI → Engine → Core` 单向依赖,`scripts/check_deps.sh` 守护(锁定语义在 Engine,配置在 Core,UI 不碰 socket)。

## 配套 Agent 技能

完整技能就在本仓 [`skill/`](skill/) 目录(icloud-macctl):操控 macOS 图形界面的全套感知与动作——按窗截图 / Vision OCR / AX 元素树 / 点击·输入·快捷键,键鼠事件走私有事件源+魔数 `0x6D6163746C`,天然穿透 macStill 锁定;其中「锁定模式」节就是与 macStill 配合的完整操作协议(锁前验 status、black 预排 / peek、密码 stdin、五路解锁说明)。安装到 Claude Code:

```bash
cp -r skill ~/.claude/skills/icloud-macctl
```

装好让 Agent 先跑一次 `preflight.sh`(四层红绿灯能力自检,GO 才开工);脚本零三方依赖(uv 现场拉 pyobjc),输出目录自动创建。

## 关于

- 作者:LLITGQ([github.com/llitgq](https://github.com/llitgq)) · 微信:SDCEWAN
- 姊妹作:[顺手 Shunshou](https://github.com/llitgq/shunshou) — macOS 菜单栏小工具箱
- 许可:[MIT](LICENSE)
