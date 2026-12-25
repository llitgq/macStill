# PROGRESS — macStill

> 唯一进度真源;新会话开工先读,收尾必更。

## 已完成

- 2026-12-25 M0a:git init、项目规则 CLAUDE.md、本文件、证书脚本
- 2026-12-25 M0b 完成:签名改道 **ad-hoc+固定 DR**(`=designated => identifier com.macstill.app`);实证重建后授权保留(新二进制启动即 listen=true 无重弹);gen_cert.sh/fix_identity.sh 删
- 2026-12-25 M1 完成:骨架冒烟 5 关绿灯;修 NSStatusItem 早建崩溃(AppDelegate 属性改 lazy);双授权落地 tap mounted;物理键盘+鼠标事件实收(keyDown src=1、鼠标 114 条/2s,观察模式只记录);smoke 启动改走 open(直接 exec 无 Aqua 引导必崩)
- 2026-12-25 M2-1 完成:lock/unlock 全链(LockEngine 新文件:密码仅内存/解锁即焚/--replace 换密/24h 上限;tap 物理吞/魔数放行/严格吞无标记;CLI 密码走 stdin);**真锁实证**:锁定中 Agent 魔数 keyDown 放行送达(magic=true 进日志)、无标记合成零日志被吞、解锁即焚 passwordSet=false;smoke 增锁链守卫(永不真锁)
- 2026-12-25 M2-2 完成:**超时自解**(epoch 防换锁竞态;12s 真锁到点自开+焚密,日志「超时自动解锁」)/**pkill 逃生**(真测:进程死=全解锁,重启后状态健康)/**心跳重挂**(模拟禁用→1.2s 自愈;进 smoke 常检闸门);`selftest --what tapdisable` 为自检专用命令

## 进行中

- M3 三种解锁:解锁词匹配(UCKeyTranslate+大小写不敏感+本地存储 0600);单次密码 stdin 校验即焚;fn×3 逃生;Secure Input 探测

## 下一步

- M3 第一片:解锁词全链(本地存储读写+tap 内逐键匹配+命中即解锁)
- M3 第二片:单次密码校验路径+fn×3 逃生+Secure Input 探测

## 已知坑

- ad-hoc+固定 DR 实证有效(2026-12-25 重建后授权保留无重弹);无证书路线已定,勿再走 gen_cert 回头路
- GUI App 二进制不能在无 Aqua 引导的 shell 里直接 exec(CGSConnectionByID 断言崩)——一律 `open`(LaunchServices)拉起;NSStatusItem 必须在 applicationDidFinishLaunching 里建(AppDelegate 属性 lazy)
- EventTap 需「输入监控 + 辅助功能」双授权;无权限时 tap 静默无效,启动即引导授权并心跳轮询补挂
