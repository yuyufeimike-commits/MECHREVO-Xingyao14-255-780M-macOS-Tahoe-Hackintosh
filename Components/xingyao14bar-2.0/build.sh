#!/bin/bash
# 重新编译星耀14Bar（基于上游 WujieBar ecebbb5 适配星耀14 255）
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE"
swiftc -O -framework Cocoa -framework CoreGraphics -framework IOKit XingyaoBar.swift -o XingyaoBar
rm -rf XingyaoBar.app
mkdir -p XingyaoBar.app/Contents/MacOS XingyaoBar.app/Contents/Resources
cp Info.plist XingyaoBar.app/Contents/Info.plist
cp AppIcon.upstream.icns XingyaoBar.app/Contents/Resources/AppIcon.icns
cp XingyaoBar XingyaoBar.app/Contents/MacOS/XingyaoBar
chmod 0755 XingyaoBar.app/Contents/MacOS/XingyaoBar
codesign --force --sign - XingyaoBar.app
codesign --verify --strict XingyaoBar.app
plutil -lint XingyaoBar.app/Contents/Info.plist
echo "已生成：$HERE/XingyaoBar.app（显示名：星耀14Bar）"
