#!/bin/bash
# M7 打发行 DMG:dist/macStill.app + /Applications 软链 → dist/macStill-<版本>.dmg(拖拽安装式;ad-hoc 签名无需证书)
set -euo pipefail
cd "$(dirname "$0")/.."
[ -d dist/macStill.app ] || { echo "先跑 build.sh"; exit 1; }
VER=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' resources/Info.plist)
STAGING=$(mktemp -d)
trap 'rm -rf "$STAGING"' EXIT
cp -R dist/macStill.app "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname macStill -srcfolder "$STAGING" -ov -format UDZO "dist/macStill-$VER.dmg" | tail -1
ls -lh "dist/macStill-$VER.dmg"
