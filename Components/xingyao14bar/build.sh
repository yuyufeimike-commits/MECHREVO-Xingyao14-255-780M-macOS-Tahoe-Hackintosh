#!/bin/bash
# 重新编译星耀14Bar（需要 Xcode Command Line Tools 的 swiftc）
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE"
swiftc -O -framework Cocoa -framework CoreGraphics -framework IOKit WujieBar.swift -o WujieBar
cp WujieBar WujieBar.app/Contents/MacOS/WujieBar
chmod 0755 WujieBar.app/Contents/MacOS/WujieBar
codesign --force --sign - WujieBar.app
codesign --verify --strict WujieBar.app
echo "已生成：$HERE/WujieBar.app（显示名：星耀14Bar）"
