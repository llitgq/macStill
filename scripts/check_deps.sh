#!/bin/bash
# 架构守护(门禁5):依赖只许 UI→Engine→Core;UI 不碰 IPC/socket/事件层,Engine/Core 不 import AppKit
set -u
cd "$(dirname "$0")/.."
bad=0
grep -l "IPCPath\|IPCServer\|sock" Sources/UI/*.swift 2>/dev/null && { echo "红灯:UI 层不得碰 IPC/socket"; bad=1; }
grep -l "import AppKit" Sources/Engine/*.swift Sources/Core/*.swift 2>/dev/null && { echo "红灯:Engine/Core 不得 import AppKit"; bad=1; }
grep -l "NSStatusItem\|NSWindow" Sources/Engine/*.swift Sources/Core/*.swift 2>/dev/null && { echo "红灯:Engine/Core 不得碰 UI 组件"; bad=1; }
grep -l "CGEventTap\|CGEvent" Sources/UI/*.swift 2>/dev/null && { echo "红灯:UI 层不得碰事件层"; bad=1; }
if [ "$bad" -eq 0 ]; then echo "DEPS-GREEN"; exit 0; fi
exit 1
