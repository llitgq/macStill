---
name: icloud-macctl
description: 操控本机 macOS 图形界面:按窗截图/逐屏截图、Vision OCR、AX 元素树感知(带快照 ref 寻址),以及点击/双击/右键/滚动/中文输入/快捷键/写值/拖窗等动作,动作前自动校验元素新鲜度(STALE_REF 防呆),键鼠事件全部走私有事件源。用于:本机 GUI 自动化、界面信息采集(读窗/OCR)、按窗截屏与坐标换算、无人值守前的权限自检。不用于:浏览器网页内的操控与抓取(用 icloud-cdp)、生成图片(用 icloud-cdp-imagehub)、推代码建仓(用 icloud-codehub)、跨机远程控制别的电脑。
---

# icloud-macctl — 操控本机 macOS

四拍走:**preflight 验能力 → state 拿地图 → ax_tree 照快照 → act 打目标 → 读回验证**。
全部脚本输出 JSON 信封(`{ok, cmd, data, error}`),stdout 只读信封,过程说明在 stderr。

## 0. 前置与授权

- 首次使用/换新机:**必须先跑一次 `${CLAUDE_SKILL_DIR}/scripts/preflight.sh`**(四层红绿灯:AX 读取/事件投递/按窗截图/功能实测)。verdict≠GO 时按输出里的修复指引处理,处理完重跑到 GO 才许继续。
- 操控一个**新 App**(本机从未被本技能操控过)之前,先把它的自动化授权一次点完(会弹一次系统窗,点允许),否则长链路会被弹窗卡住;完整模型与指纹速查见 `references/换机与授权.md`。
- macOS 15 Sequoia 每月会弹一次屏幕录制再确认:点允许即续期。

## 1. 感知(state / 截图 / OCR / AX 树)

```bash
uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa python3 "${CLAUDE_SKILL_DIR}/scripts/state.py"
```
```bash
uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa python3 "${CLAUDE_SKILL_DIR}/scripts/window_shot.py" --id <窗口id>
```
```bash
uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa --with pyobjc-framework-Vision python3 "${CLAUDE_SKILL_DIR}/scripts/vision_ocr.py" --image <图>
```
```bash
uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa --with pyobjc-framework-ApplicationServices python3 "${CLAUDE_SKILL_DIR}/scripts/ax_tree.py" --app <App名> --depth 8
```

- state 可加 `--all` 连离屏/其他空间窗口一起列;窗口枚举与 `screencapture -D N` 同序(displays 第 i 项 ↔ -D (i+1))。
- window_shot 三选一:`--id <窗口id>` / `--window 关键词` / `--display 2`(截整屏);离屏被遮挡窗口照样可截。
- vision_ocr 可加 `--word 关键词` 过滤;像素坐标,配 window_shot 信封里 `to_global` 换算成全局坐标。
- ax_tree 可加 `--window 关键词` 选窗、`--root eN` 下钻(生成新快照);快照落盘供 act 寻址。

选型:要知道「有什么窗口/在哪个屏」用 state;要「看」用 window_shot(+ocr);要「点/输」必先 ax_tree。

## 2. 动作(act)

```bash
uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa --with pyobjc-framework-ApplicationServices python3 "${CLAUDE_SKILL_DIR}/scripts/act.py" --snapshot <快照id> --ref eN click
```
```bash
uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa --with pyobjc-framework-ApplicationServices python3 "${CLAUDE_SKILL_DIR}/scripts/act.py" --snapshot <快照id> --ref eN type --text "中文英文123"
```
```bash
uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa --with pyobjc-framework-ApplicationServices python3 "${CLAUDE_SKILL_DIR}/scripts/act.py" --snapshot <快照id> --ref eN set --text "精确写入"
```
```bash
echo "密码内容" | uv run --no-project --with pyobjc-framework-Quartz --with pyobjc-framework-Cocoa --with pyobjc-framework-ApplicationServices python3 "${CLAUDE_SKILL_DIR}/scripts/act.py" --snapshot <快照id> --ref eN type --stdin
```

- 动作全家:click(AXPress 优先,无则定点)/dblclick/right/press/focus/type/set/scroll(--dy/--dx);独立形态 `--key "cmd+s"`、`--move --x --y`。
- 报 `STALE_REF`(disposition=re-snapshot)= 界面已变,**必须重照 ax_tree 拿新 ref**,禁止拿旧 ref 猜坐标硬打。
- 值敏感操作(写入/提交)后加 `--verify` 读回;同形界面替换(元素同形异主)只有读回能抓。
- 所有键鼠事件发自私有事件源并带 userData 魔数(0x6D6163746C)——这是给未来锁屏 APP 留的识别位:锁 APP 后物理键鼠被拦截,Agent 事件凭私有源+魔数照常放行;现在不影响任何行为。

## 3. 安全铁律(逐条照办,违者即停)

1. 动 `cmd+q`/关窗/删数据前,先 state+快照确认前台与目标,杀错 App 不许发生;不可逆操作必须先向用户复述待执行内容。
2. 密码/密钥一律 `--stdin`,不进 argv、不进日志、不进快照。
3. 同一坐标连续失败 2 次=停:环境已变,回 step 1 重感知,不要硬试第三下。
4. 操作完恢复现场(关开的窗、清的输入、退临时启动的 App)。
5. 每步动作后用信封 data 判断成败,不靠截图肉眼猜。

## 4. 陷阱档案(浓缩;血换来的,别再踩)

- App 名给英文:`open -a Notes` 不是 `备忘录`;但 ax_tree 的 `--app` 中英文都可匹配。
- 双击前必须激活目标 App(act 的 dblclick 已内置激活;自己写 CGEvent 时别忘)。
- 部分控件 Qt 式 AXPress 无效 → 用 click(自动降级 CGEvent 定点)。
- **CGEvent 拖回原位不可靠(实测稳定偏 -386px)**:移动窗口一律 AXPosition 写回,拖动只用于验证或用户要求的真拖。
- TextEdit 等有智能纠错:type 注入会被首字母大写/自动改字;要精确内容用 `set`(AXValue)。
- 点击空白扫描避开菜单栏:刘海屏菜单栏约 37px,扫描起点 ≥60px。
- 窗口 title 全空 = 屏幕录制权限指纹;state 的 title_available=false 即先去修权限。
- pyobjc 3.x:VNRecognizedText 的 string/confidence 要调用式访问;无 kCGWindowNull 用 kCGNullWindowID。
- 其他空间的窗口:CGWindowList 照样枚举,`screencapture -l` 照样能截(不受空间/遮挡限制),但全屏 `screencapture -x` 只截当前空间。
- **有窗无黄点先查聚焦**:窗口未聚焦时 AX 树常不暴露三色按钮(2026-12-25 访达实测);先激活 App 再重拍快照,无黄点 ≠ 不能最小化。
- 点被遮挡窗的黄点=点到遮挡者(实测 12 连点全打在盖着的 Claude 上):先对目标窗 AXRaise 提前再点;ax_tree 500 元素截断可把大窗按钮挤出树,改用 AXWindows→直接子元素定点查询。

## 5. 完工自检链

改了脚本或环境后按序:`preflight.sh`(GO)→ `selftest.sh`(沙箱闭环,机器判分)→ 真实小场景冒烟。评测记录在安装机的 `evals/`(仓内未带,能力判定以 preflight/selftest 实跑为准)。

## 6. 方向预留(本阶段不开发)

两处零成本预留(私有事件源+魔数 `0x6D6163746C`;按窗截图天然免疫全屏遮罩)均已落地为 macStill——act.py 无需改动即可在锁定中工作,配合协议见 §7。

## 7. 锁定模式 — macStill 物理锁配合协议

本机装了 macStill(菜单栏物理锁:锁死物理键鼠/触控板/滚轮,锁定浮层不进截图,本技能事件凭私有源+魔数穿透)时,按此协议配合:

1. **锁前必验**:`macstill status` 确认 `"locked":false` 才许 lock;返回 `{locked, mode, tapHealthy, secureInput, passwordSet}` 四项全健康再动手。
2. **锁**:`macstill lock --mode <normal|dim|black|dimtext> [--password-stdin]`;密码只走 stdin(不进 argv 不进日志不进快照),常驻密码已设时交互留空回车即直锁。
3. **锁定中干活**:act 四拍全照常(合成事件魔数穿透);window_shot/OCR 拿到的永远是真实画面(浮层不进截图);**black 全黑样式人眼不可见**——步骤先预排好,人眼要看进度用 `macstill peek --seconds N` 放亮,Agent 截图不受任何影响。
4. **解锁**:`macstill unlock`(Agent 侧协议解锁,全程留日志);人侧五路=解锁词(逐键匹配)/单次密码/常驻密码/fn 连击(2-9 可设)/`pkill macstill`。**锁定无时限——不解锁就一直锁着**;进程死=tap 消失=全解锁兜底,永不死锁。
5. **红线**:`pkill macstill` 仅限用户明示逃生;绝不替用户设置/修改常驻密码与解锁词;锁定期内不做用户未批准的破坏性操作(锁着=用户不在场,无人复核兜底)。
