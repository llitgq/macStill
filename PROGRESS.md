# PROGRESS — macStill

> 唯一进度真源;新会话开工先读,收尾必更。

## 已完成

- 2026-12-25 S0/S1:调研闭合(control-mac-调研报告 §九),一页纸批准并三度改道(浮层不进截图;启动页完整版;解锁词必须可设)
- 2026-12-25 M0a:git init、项目规则 CLAUDE.md、本文件、证书脚本

## 进行中

- M0b:自签代码签名证书「macStill Dev」+ 签名链路验证
- M1 行走骨架:菜单栏 App + tap 注册(只记日志不拦)+ CLI status + smoke.sh

## 下一步

- M2 锁定核心:物理吞/魔数放行/严格模式/pkill 逃生/超时自解锁/心跳重挂

## 已知坑

- 本机仅 CommandLineTools(无 Xcode),openssl 为 LibreSSL(证书参数用 config 文件,不用 -addext)
- EventTap 需「输入监控 + 辅助功能」双授权;无权限时 tap 静默无效,M1 骨架启动即引导授权并心跳轮询补挂
