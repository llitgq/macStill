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

- (无——设置块已验收 commit;下一片 M4 待开工)

## 下一步

- M5 设置窗 UI(解锁词/常驻密码/password-required/逃生开关/lockMessage/默认样式可视化)
- M6 启动页(完整版 SplashTemplate)+关于页(AboutTemplate)三件联编
- M7 发布:README/LICENSE/截图、GitHub+Gitee(icloud-codehub)、icloud-macctl SKILL.md 落「锁定模式」协议节

## 已知坑

- ad-hoc+固定 DR 实证有效(2026-12-25 重建后授权保留无重弹);无证书路线已定,勿再走 gen_cert 回头路
- GUI App 二进制不能在无 Aqua 引导的 shell 里直接 exec(CGSConnectionByID 断言崩)——一律 `open`(LaunchServices)拉起;NSStatusItem 必须在 applicationDidFinishLaunching 里建(AppDelegate 属性 lazy)
- EventTap 需「输入监控 + 辅助功能」双授权;无权限时 tap 静默无效,启动即引导授权并心跳轮询补挂
