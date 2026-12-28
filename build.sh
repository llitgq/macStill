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
  Sources/UI/SettingsWindowController.swift \
  Sources/UI/PermissionGuideController.swift \
  Sources/UI/LockPromptController.swift \
  Sources/UI/BadgeWindowController.swift \
  Sources/UI/HotkeyController.swift \
  Sources/UI/HotkeyRecorderControl.swift \
  Sources/UI/LockPickerPanel.swift \
  Sources/UI/PickerCardView.swift \
  Sources/UI/SplashTemplate.swift \
  Sources/UI/AboutTemplate.swift \
  Sources/UI/AboutWindowController.swift \
  Sources/UI/StatusIconFactory.swift \
  Sources/UI/StatusIconAnimator.swift \
  Sources/Engine/EventTapController.swift \
  Sources/Engine/IPCServer.swift \
  Sources/Engine/LockEngine.swift \
  Sources/Core/Log.swift \
  Sources/Core/StatusStore.swift \
  Sources/Core/IPCPath.swift \
  Sources/Core/UnlockWordStore.swift \
  Sources/Core/ConfigStore.swift \
  Sources/Core/GitHubSweeper.swift \
  Sources/Core/Autostart.swift \
  Sources/Engine/UnlockMatcher.swift \
  Sources/Engine/EscapeMatcher.swift

swiftc -O -o dist/macstill \
  Sources/CLI/main.swift \
  Sources/Core/IPCPath.swift

cp resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
mkdir -p "$APP/Contents/Resources"
cp resources/style-*.gif "$APP/Contents/Resources/"
cp resources/AppIcon.icns "$APP/Contents/Resources/"   # M7:应用图标(选定 GIF 截帧 logo 生成)
mkdir -p "$APP/Contents/Resources/assets"
cp resources/assets/* "$APP/Contents/Resources/assets/"   # M6:启动页/关于页素材(头像/联系图标/收款码/样例动图)

codesign --force --sign - --requirements '=designated => identifier com.macstill.app' "$APP"
codesign --force --sign - dist/macstill
codesign --verify --strict "$APP"
codesign --verify --strict dist/macstill
echo "BUILD-OK"
