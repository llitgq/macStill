# PROGRESS — macStill

> 唯一进度真源;新会话开工先读,收尾必更。

## 已完成

- 2026-12-25 M0a:git init、项目规则 CLAUDE.md、本文件、证书脚本
- 2026-12-25 M0b 完成:签名改道 **ad-hoc+固定 DR**(`=designated => identifier com.macstill.app`);实证重建后授权保留(新二进制启动即 listen=true 无重弹);gen_cert.sh/fix_identity.sh 删
- 2026-12-25 M1 完成:骨架冒烟 5 关绿灯;修 NSStatusItem 早建崩溃(AppDelegate 属性改 lazy);双授权落地 tap mounted;物理键盘+鼠标事件实收(keyDown src=1、鼠标 114 条/2s,观察模式只记录);smoke 启动改走 open(直接 exec 无 Aqua 引导必崩)
- 2026-12-25 M2-1 完成:lock/unlock 全链(LockEngine 新文件:密码仅内存/解锁即焚/--replace 换密/24h 上限;tap 物理吞/魔数放行/严格吞无标记;CLI 密码走 stdin);**真锁实证**:锁定中 Agent 魔数 keyDown 放行送达(magic=true 进日志)、无标记合成零日志被吞、解锁即焚 passwordSet=false;smoke 增锁链守卫(永不真锁)
- 2026-12-25 M2-2 完成:**超时自解**(epoch 防换锁竞态;12s 真锁到点自开+焚密,日志「超时自动解锁」)/**pkill 逃生**(真测:进程死=全解锁,重启后状态健康)/**心跳重挂**(模拟禁用→1.2s 自愈;进 smoke 常检闸门);`selftest --what tapdisable` 为自检专用命令
- 2026-12-25 M3 完成:**解锁词全链**(UnlockWordStore 本地文件 0600+UnlockMatcher UCKeyTranslate 逐键匹配;config set/get 回读;真测:物理键入 mac 命中解锁,全程 12s)/单次密码 stdin 校验即焚(错拒保持锁定不焚毁,真测)/**光标冻结真洞修复**:Sequoia 光标由 WindowServer 直驱,吞 mouseMoved 拦不住位移→锁定瞬间记锚点+每条移动/拖拽事件 CGWarpMouseCursorPosition 回拉+锁定中隐藏光标(残动不可见)+心跳兜底恢复;吞事件分类计数 key/mouse/click/scroll;tap 挪后台 RunLoop(鼠标洪峰不再卡主线程,用户确认卡顿消失);Secure Input 探测字段(dlsym);真测:鼠标拖不动/一动不动,人验通过
- 2026-12-25 设置块完成(用户 2026-12-25 提需求):Core/ConfigStore.swift(config.json 0600 不进钥匙串;常驻密码仅存 SHA-256)+Engine/EscapeMatcher.swift(键×3/鼠标左或右键×3,1.2s 窗口,可开关可换键码);password-required 开关(off 允许无密码锁定);解锁校验顺序 单次密码→常驻密码;IPC/CLI config 扩展(get all/…,set/clear standing-password 走 --password-stdin);smoke 增 config 六项回读;**真测三场全过**:fn×3(8s,escape key tap n=1,2,3)/右键三连(10s,escape click tap n=1,2,3)/错密码拒+常驻密码开;测后配置还原默认
- 2026-12-26 M4 完成(验收通过):样式四种(用户拍死)normal 画面不动/dim 变暗/black 全黑/**dimtext 变暗+桌面居中文字**(默认「勿动 · 机器锁定中」,config set lock-message 可改,空白=纯变暗,锁定中改字 force 重铺即刷);浮层=per-screen 无边框窗 CGShieldingWindowLevel+sharingType=.none+全空间/全屏Aux+ignoresMouseEvents;**硬验收**:锁定中全屏截图亮度 46.4≈基线 44.1(若泄漏应≈7)、按窗截图被系统拒「could not create image from window」——浮层不进 Agent 截图 ✓;peek --seconds 1-60(人眼放亮,浮层临时全透明,tap 仍锁);睡眠唤醒/热插拔 didChangeScreenParameters+2s 对账自愈;四样式连播各 10s 人眼验收(black 场用户键入解锁词提前解,日志为证非 bug);测试裁剪(用户拍死):锁解链路已三轮真测,M4 起不再重复测

## 进行中

- M5 已实现待验收(2026-12-25):三态图标(正常开锁/锁定闭锁/异常警示)+菜单全接真(状态行/锁定子菜单四样式/解锁/peek/设置/权限引导/退出;锁定未开时正确隐藏解锁项);设置窗 9 项可视化即时生效(解锁词/密码策略/常驻密码/键×3+键码/鼠标×3+左右/默认样式/锁定文字/超时分钟/自启/角标);权限引导页(双状态灯+一键跳系统设置+复检+2s 轮询);角标(锁定时主屏右下角,1s 对账,不进截图);SMAppService 登录自启(系统通知实证「登录项已添加」);config 新键 default-mode/timeout-minutes/badge/autostart(IPC+CLI 回读);菜单锁定 password-required=on 弹单次密码面板;smoke 五关绿(新增四键回读+lock-message 默认文案还原守卫);设置窗/菜单/引导页三截图已验
- M5 期间闪退修复(2026-12-26,用户批准):锁屏一晚后键入解锁词进程死(SIGTRAP,根因=tap 线程直调 TIS 撞 macOS 15.3 主队列断言,详见已知坑)→KeyChar 改主线程缓存+通知刷新,smoke 五关绿,启动日志见布局缓存行;待短锁实测键入解锁词不崩+角标人眼验收→ 还原 timeout-minutes 120 → commit
- M5-2 已实现待验收(2026-12-26,用户 5 条意见逐条落):①全局锁定快捷键(Carbon RegisterEventHotKey,默认 ⌘⌥L,可开关/换 ⌃⌥L|⌘⇧L,UI/HotkeyController.swift,改配置 2s 对账幂等重注册,日志实证「锁定快捷键已注册:⌘⌥L」)②锁定中键入密码解锁:单次密码+常驻密码 SHA-256 后缀比对,与解锁词同缓冲三类匹配(UnlockMatcher 重写,焚毁时 clearPassword 同步)③样式选择器面板 2×2 SF Symbol 图示按钮(UI/LockPickerPanel.swift,快捷键触发且默认样式开关关时弹)④默认样式开关 default-mode-enabled(开=快捷键直锁走默认,关=弹选择器)⑤常驻密码框回车=保存(原回车无绑定动作=「没保存成功」根因)⑥解锁词改「每次锁定需键入」复选框 unlock-word-enabled;IPC/CLI 新键 unlock-word-enabled|default-mode-enabled|hotkey(get/set/all);build.sh 补两新文件;smoke 增三键守卫五关绿;2026-12-26 01:07-01:32 实测取证(用户要求 verify):密码三链全过(错密拒解 wrong-password 信封/正确单次密码解锁+焚毁/常驻密码设置→哈希解锁→清除)、快捷键直锁两场实证(角标窗 window-server 层级 2147483628+锁定日志;注册唯一无注销线;判定真人按键才触发——合成裸 flags 事件与 AX 键序均触发不了 Carbon 热键,属测试手段限制非产品缺陷)、合成 HID 键入 mac→「解锁(键入解锁词)」+进程存活(闪退修复在新匹配器下复验)、合成键入单次密码→「解锁(键入单次密码)」;3 屏浮层铺满实证(屏数=3);配置还原默认+timeout 120(用户自改 defaultMode=normal 保留);待用户真人一眼验:默认样式开关关→按 ⌘⌥L 弹 2×2 选择器→点选即锁
- M5-3 已实现待验收(2026-12-26,用户拍板「点击录入」):快捷键设置从三预设下拉换 HotkeyRecorderControl 录入控件(UI/HotkeyRecorderControl.swift,点击进录入态 keyDown 捕获,Esc 取消,无 ⌘/⌃/⌥ 提示拒绝防单键全局劫持,显示 ⌃⌥⇧⌘+KeyChar 布局翻译键名);HotkeyController 删 presets 改 comboName 引用;用户实测录入 ⌥⌘P 生效(日志「设置窗:快捷键=⌥⌘P」+「已注册:⌥⌘P」)✓
- M5-4 已实现待验收(2026-12-26,用户点名四张 Telegram 动图表情+两轮样式意见):选择器卡片 SF Symbol(顶部裁切缺陷)换 GIF 动图——normal=月亮脸🌝/dim=隐形🫥/black=黑月脸🌚/dimtext=身份证🪪(用户映射:正常/变暗/全黑/变暗+文字);最终形态=⌘⇥ 切换器风格(用户拍板「呈现效果那种」):无边框 hud 暗圆角浮窗(SwitcherPanelWindow 可成 key+Esc 关闭)、四枚 GIF 卡横排一行、悬停=白框高亮+GIF 放大 1.25× 动画(PickerCardView,tracking area+NSAnimationContext 隐式动画+zPosition 置顶)、底部文字随悬停项切换、点选即锁;UI/PickerCardView.swift(替死代码 CardOverlayView 已删);build.sh 换文件+Resources 打包(4 gif 共 ~13MB 进包已核);smoke 五关绿;新包 PID 20637;待用户眼验:⌥⌘P 弹选择器看切换器效果+悬停放大+点选即锁;首验发现「右侧三卡点击无反应」bug:hitTest 直接拿父视图坐标系 point 比自身 bounds,四卡声称同一区域+最上层卡抢命中(点「正常画面」实际触发「变暗+文字」)→改 convert(point,from:superview) 换算后判断,冒烟绿(首跑第4关 IPC 探活瞬时竞争红,复跑绿)
- 2026-12-26 三修复已实现待验收(用户三反馈):①dim 浮层 alphaValue 0.85→0.5(「变暗太黑」,peek 恢复值同改)②smoke 守卫改「快照→测→经 IPC 还原」(根因=旧守卫停在测试值:三键 enabled 强制 on、default-mode 强制 dim、timeout 强制 120、常驻密码测试清掉用户哈希——用户感知「每次重启都默认勾选」即此;BEFORE/AFTER 九键快照对比实证还原;常驻密码已设时跳过设/清测试防抹)③常驻密码改道存明文(用户拍板「验证太麻烦」,config.json 0600 本地仍不进钥匙串;standingPasswordHash→standingPassword 字段,UnlockMatcher SHA-256 后缀比对改明文后缀比对,reset 参数 standingHash→standing,CryptoKit 引用全清,IPC 日志/设置窗文案同步;改道记录已入方案一页纸;取证:stdin 设 omega→get true→盘上明文字段长度 5 非哈希→清 false;注:明文本地可被同用户进程读,用户知情拍板)
- 2026-12-26 锁前密码流改道已实现待验收(用户拍板「留空回车走常驻密码」):①LockEngine.lock 空密码+已设常驻密码=放行(解锁凭据=常驻密码,reason「常驻密码」;空+未设+required 仍拒,hint 文案更新)②密码面板占位文案动态化(已设常驻=「留空回车=走常驻密码」)③选择器条内嵌密码框(LockPickerPanel 392×150:四卡下方 NSSecureTextField,点卡片/回车(悬停项)即提交不再二次弹框,空=引擎判常驻兜底,面板不留明文;输入框内 Esc 关选择器=delegate cancelOperation);④smoke 真锁守卫适配:空密码+已设常驻会过密码关,守卫 lock 改 fakemode(必停在 mode 关,永不真锁,两分支 password-required/bad-mode 都接);实证:用户已重设常驻密码→smoke 跳过分支未动用户密码+lock fakemode 报 bad-mode(空密码过密码关实证)+status locked:false
- 2026-12-26 设置窗精简+逃生次数可设已实现待验收(用户拍板「改完这些就OK」):①设置窗删「解锁词」行(含每次锁定需键入开关/词编辑框)与「密码策略」行——功能不动:解锁词仍 mac 常驻生效、password-required 仍 true(配置值原样保留,CLI/IPC 仍可改),UI 不再暴露②连击逃生次数可设:ConfigStore +escapeKeyCount/escapeClickCount(默认 3,限 2-9)、EscapeMatcher 窗口改 0.4s×次(3 次=1.2s 与旧值一致,次数加窗口自动放宽)、设置窗「按键×3/鼠标×3」改「按键/鼠标」+次数输入框(回车存)、IPC get escape-key 附 count+新键 escape-key-count/escape-click-count(get/set/all)+CLI usage③smoke 快照/守卫/还原补两次数键;踩坑:python join 混入 int 炸→SNAP 空还原段写空值坏用户配置(密码策略/角标/解锁词开关/快捷键/锁定文字被写空)→str() 包裹修复+IPC 逐项修回用户配置(实证:冒烟前后 11 键全等);待用户眼验设置窗
- 2026-12-26 skill 配合实测全过(用户指令「锁定状态配合 SKILL 实验」):三态真锁(dim/black/dimtext,normal 按用户指示跳过)×icloud-macctl 矩阵,每态五项全绿——①act magic 穿透:锁定中 --key cmd+m 真把 TextEdit 最小化(信封 source=private magic=0x6d6163746c)②锁定中 state.py 感知正常(窗枚举/前台可读)③整屏截图亮度探针=36 与解锁基线分毫不差(dim/black/dimtext 全部零泄漏,再证 sharingType=.none 不进截图硬验收)④vision_ocr 找「勿动」零命中(dim/dimtext,浮层文字不进图)⑤最小化窗口离屏截图可截(7962 离屏 1172×952)+IPC 解锁恢复;基线探针 /tmp/locktest-bright.py;preflight D4 拖动红=skill 已知 CGEvent 拖动不可靠项(档案明载),本轮未用拖动,A/B/C/D1 全绿照常作业;坑:常驻密码被坏快照冒烟二次清空(SP0 空→跳过分支失效→设/清测试跑掉),脚本 str() 已修+用户配置逐项修回,常驻密码待用户第三次重设

## 下一步

- M5 设置窗 UI(解锁词/常驻密码/password-required/逃生开关/lockMessage/默认样式可视化)
- M6 启动页(完整版 SplashTemplate)+关于页(AboutTemplate)三件联编
- M7 发布:README/LICENSE/截图、GitHub+Gitee(icloud-codehub)、icloud-macctl SKILL.md 落「锁定模式」协议节

## 已知坑

- ad-hoc+固定 DR 实证有效(2026-12-25 重建后授权保留无重弹);无证书路线已定,勿再走 gen_cert 回头路
- GUI App 二进制不能在无 Aqua 引导的 shell 里直接 exec(CGSConnectionByID 断言崩)——一律 `open`(LaunchServices)拉起;NSStatusItem 必须在 applicationDidFinishLaunching 里建(AppDelegate 属性 lazy);2026-12-25 23:42 用户连点裸二进制三连崩再证
- **TIS 键盘布局调用 macOS 15.3 起有主队列断言**:tap 线程直取 TISCopyCurrentKeyboardInputSource/TISGetInputSourceProperty=SIGTRAP 闪退(2026-12-26 08:07 实证:锁定中键入解锁词→进程死→自动解锁);修复=布局数据主线程缓存+输入源变更通知(AppleSelectedInputSourceChangedNotification)刷新,tap 线程只跑纯函数 UCKeyTranslate,缓存缺失走 ANSI 兜底(拼音等输入型源无布局数据属正常,字母数字兜底全覆盖)
- EventTap 需「输入监控 + 辅助功能」双授权;无权限时 tap 静默无效,启动即引导授权并心跳轮询补挂
