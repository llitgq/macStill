#!/bin/bash
# 固定构建命令(方式C Req-4):产出 dist/macStill.app + dist/macstill;签名身份不可用则降级 ad-hoc 并警告
set -euo pipefail
cd "$(dirname "$0")"

IDENT="${SIGN_IDENTITY:-$(cat scripts/signing-identity.txt 2>/dev/null || true)}"
if [ -n "${IDENT:-}" ] && [ "$IDENT" != "-" ]; then
  if ! security find-identity -v -p codesigning 2>/dev/null | grep -qF "$IDENT"; then
    echo "== 警告: 签名身份「$IDENT」不可用,降级 ad-hoc(TCC 授权会随重建失效) =="
    IDENT="-"
  fi
fi
echo "== 签名: ${IDENT:--} =="

APP="dist/macStill.app"
rm -rf dist
mkdir -p "$APP/Contents/MacOS"

swiftc -O -o "$APP/Contents/MacOS/macStill" \
  Sources/App/main.swift \
  Sources/App/AppDelegate.swift \
  Sources/UI/MenuBarUI.swift \
  Sources/Engine/EventTapController.swift \
  Sources/Engine/IPCServer.swift \
  Sources/Core/Log.swift \
  Sources/Core/StatusStore.swift \
  Sources/Core/IPCPath.swift

swiftc -O -o dist/macstill \
  Sources/CLI/main.swift \
  Sources/Core/IPCPath.swift

cp resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

codesign --force --sign "${IDENT:--}" "$APP"
codesign --force --sign "${IDENT:--}" dist/macstill
codesign --verify --strict "$APP"
codesign --verify --strict dist/macstill
echo "BUILD-OK"
