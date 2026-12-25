#!/bin/bash
# 固定构建命令(方式C Req-4):产出 dist/macStill.app + dist/macstill;签名=ad-hoc+固定 DR(无证书,重建授权保留)
set -euo pipefail
cd "$(dirname "$0")"

echo "== 签名: ad-hoc + 固定 Designated Requirement(重建不变,TCC 授权保留) =="

APP="dist/macStill.app"
rm -rf dist
mkdir -p "$APP/Contents/MacOS"

swiftc -O -o "$APP/Contents/MacOS/macStill" \
  Sources/App/main.swift \
  Sources/App/AppDelegate.swift \
  Sources/UI/MenuBarUI.swift \
  Sources/UI/OverlayWindowController.swift \
  Sources/Engine/EventTapController.swift \
  Sources/Engine/IPCServer.swift \
  Sources/Engine/LockEngine.swift \
  Sources/Core/Log.swift \
  Sources/Core/StatusStore.swift \
  Sources/Core/IPCPath.swift \
  Sources/Core/UnlockWordStore.swift \
  Sources/Core/ConfigStore.swift \
  Sources/Engine/UnlockMatcher.swift \
  Sources/Engine/EscapeMatcher.swift

swiftc -O -o dist/macstill \
  Sources/CLI/main.swift \
  Sources/Core/IPCPath.swift

cp resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

codesign --force --sign - --requirements '=designated => identifier com.macstill.app' "$APP"
codesign --force --sign - dist/macstill
codesign --verify --strict "$APP"
codesign --verify --strict dist/macstill
echo "BUILD-OK"
