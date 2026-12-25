# PROGRESS — macStill

> 唯一进度真源;新会话开工先读,收尾必更。

## 已完成

- 2026-12-25 S0/S1:调研闭合(control-mac-调研报告 §九),一页纸批准并三度改道(浮层不进截图;启动页完整版;解锁词必须可设)
- 2026-12-25 M0a:git init、项目规则 CLAUDE.md、本文件、证书脚本

## 进行中

- M0b **受阻**:自签证书已进钥匙串(cert+key),但缺「信任设置」未成 identity——`security add-trusted-cert` 被自动安全策略拦下,等用户批准该调用,或手动在 钥匙串访问→证书→显示简介→信任→代码签名 设为始终信任
- M1 行走骨架:**代码全部就绪**,编译验证中;冒烟绿灯待证书就绪后跑(避免 ad-hoc 授权浪费)

## 下一步

- 证书 identity 就绪 → 用固定身份重建 → 首启引导双授权(输入监控+辅助功能)→ smoke.sh 绿灯 → commit M1
- M2 锁定核心:物理吞/魔数放行/严格模式/pkill 逃生/超时自解锁/心跳重挂

## 已知坑

- 本机仅 CommandLineTools(无 Xcode),openssl 为 LibreSSL(证书参数用 config 文件,不用 -addext)
- PATH 上的 openssl 是 miniconda 的 OpenSSL 3.x:默认 AES p12,`security import` 读不了(MAC verification failed)——gen_cert.sh 已固定用 -macalg sha1 + PBE-SHA1-3DES
- 自签证书走 CLI 导入后钥匙串里 cert+key 都在,但 `find-identity` 仍 0:缺信任设置;自签必须进信任才成可用 codesigning identity
- EventTap 需「输入监控 + 辅助功能」双授权;无权限时 tap 静默无效,M1 骨架启动即引导授权并心跳轮询补挂
