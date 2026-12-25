# PROGRESS — macStill

> 唯一进度真源;新会话开工先读,收尾必更。

## 已完成

- 2026-12-25 M0a:git init、项目规则 CLAUDE.md、本文件、证书脚本
- 2026-12-25 M0b 完成:签名改道 **ad-hoc+固定 DR**(`=designated => identifier com.macstill.app`);实证重建后授权保留(新二进制启动即 listen=true 无重弹);gen_cert.sh/fix_identity.sh 删
- 2026-12-25 M1 完成:骨架冒烟 5 关绿灯;修 NSStatusItem 早建崩溃(AppDelegate 属性改 lazy);双授权落地 tap mounted;物理键盘+鼠标事件实收(keyDown src=1、鼠标 114 条/2s,观察模式只记录);smoke 启动改走 open(直接 exec 无 Aqua 引导必崩)

## 进行中

- M2 锁定核心:lock/unlock/status 全链;物理吞/魔数放行/严格模式;pkill 逃生;超时自解锁;心跳重挂

## 下一步

- M2 第一片:lock/unlock/status 全链路(物理事件吞掉,Agent 魔数事件放行)
- M2 第二片:逃生三重(fn×3/pkill/超时自解锁)+心跳重挂

## 已知坑

- ad-hoc+固定 DR 实证有效(2026-12-25 重建后授权保留无重弹);无证书路线已定,勿再走 gen_cert 回头路
- GUI App 二进制不能在无 Aqua 引导的 shell 里直接 exec(CGSConnectionByID 断言崩)——一律 `open`(LaunchServices)拉起;NSStatusItem 必须在 applicationDidFinishLaunching 里建(AppDelegate 属性 lazy)
- EventTap 需「输入监控 + 辅助功能」双授权;无权限时 tap 静默无效,启动即引导授权并心跳轮询补挂
