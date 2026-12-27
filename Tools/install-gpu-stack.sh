#!/bin/bash
# 安装 GPU 栈：PhxAccel.kext + /Users/Shared/gpu 启动脚本 + LaunchDaemons + NVMTLDriver(M9E) + AuxKC
# 用法：sudo bash Tools/install-gpu-stack.sh
# 前提：已把本仓库的 EFI 放到 ESP 分区并用本机三码重新生成 SMBIOS（见 README）。
set -euo pipefail
if [ "$(id -u)" -ne 0 ]; then echo "请用 sudo 运行：sudo bash $0"; exit 1; fi
R="$(cd "$(dirname "$0")/.." && pwd)"
G=/Users/Shared/gpu
TS="$(date +%Y%m%d-%H%M%S)"
BK="$G/backup-pre-repo-install-$TS"
mkdir -p "$G" "$BK"

echo "== 1) 备份现有 PhxAccel 与启动脚本 =="
[ -d /Library/Extensions/PhxAccel.kext ] && cp -Rp /Library/Extensions/PhxAccel.kext "$BK/"
cp -p "$G/phxboot.sh" "$BK/" 2>/dev/null || true

echo "== 2) 安装 PhxAccel.kext =="
rm -rf /Library/Extensions/PhxAccel.kext
ditto --norsrc --noextattr "$R/Components/PhxAccel.kext" /Library/Extensions/PhxAccel.kext
chown -R root:wheel /Library/Extensions/PhxAccel.kext
chmod 0755 /Library/Extensions/PhxAccel.kext/Contents/MacOS/PhxAccel
codesign --verify --strict /Library/Extensions/PhxAccel.kext
echo "   PhxAccel.kext 已安装并通过签名校验"

echo "== 3) 安装 /Users/Shared/gpu 启动脚本与工具 =="
cp -p "$R"/Components/gpu-boot/*.sh "$G/"
chmod +x "$G"/*.sh
mkdir -p "$G/phxctl"
cp -p "$R"/Components/gpu-boot/phxctl/* "$G/phxctl/"
chmod +x "$G"/phxctl/*
mkdir -p "$G/fw" "$G/vcnup"
[ -f "$G/phxboot-m2" ] || touch "$G/phxboot-m2"
chown -R root:wheel "$G/phxctl" "$G/phxboot.sh" "$G/kinst.sh" "$G/full.sh" "$G/bringup5.sh" "$G/phxcppcd.sh" "$G/verify_native_metal_release.sh" 2>/dev/null || true
# 固件：仅在目标目录缺少文件时复制，避免覆盖用户已有文件
for f in "$R"/Components/firmware/*.bin; do
  b="$(basename "$f")"
  [ -f "$G/fw/$b" ] || cp -p "$f" "$G/fw/$b"
  [ -f "$G/vcnup/$b" ] || cp -p "$f" "$G/vcnup/$b"
done
echo "   启动脚本与固件已放入 $G"

echo "== 4) 安装 LaunchDaemons / LaunchAgent =="
cp -p "$R"/Components/LaunchDaemons/local.phxboot.plist /Library/LaunchDaemons/
cp -p "$R"/Components/LaunchDaemons/local.phxcppcd.plist /Library/LaunchDaemons/
chown root:wheel /Library/LaunchDaemons/local.phxboot.plist /Library/LaunchDaemons/local.phxcppcd.plist
chmod 0644 /Library/LaunchDaemons/local.phxboot.plist /Library/LaunchDaemons/local.phxcppcd.plist
U="${SUDO_USER:-$(stat -f%Su /dev/console)}"
if [ -n "$U" ] && [ "$U" != "root" ] && [ -d "/Users/$U" ]; then
  mkdir -p "/Users/$U/Library/LaunchAgents"
  cp -p "$R/Components/LaunchAgents/local.phx.allow-nn.plist" "/Users/$U/Library/LaunchAgents/"
  chown "$U":staff "/Users/$U/Library/LaunchAgents/local.phx.allow-nn.plist"
  echo "   已为用户 $U 安装 local.phx.allow-nn（PHX_NATIVE_ALLOW_NN=1，Preview PDF / QQ 条码需要）"
fi

echo "== 4b) 安装星耀14Bar（定制版 WujieBar）=="
if [ -d "$R/Components/xingyao14bar/WujieBar.app" ] && [ -n "$U" ] && [ "$U" != "root" ] && [ -d "/Users/$U" ]; then
  pkill -x WujieBar 2>/dev/null || true
  if [ -d /Applications/WujieBar.app ]; then cp -Rp /Applications/WujieBar.app "$BK/WujieBar.app.old"; fi
  rm -rf /Applications/WujieBar.app
  ditto --norsrc --noextattr "$R/Components/xingyao14bar/WujieBar.app" /Applications/WujieBar.app
  chown -R "$U":staff /Applications/WujieBar.app
  codesign --verify --strict /Applications/WujieBar.app
  mkdir -p "/Users/$U/Library/LaunchAgents"
  cp -p "$R/Components/LaunchAgents/com.wujie14.wujiebar.plist" "/Users/$U/Library/LaunchAgents/"
  chown "$U":staff "/Users/$U/Library/LaunchAgents/com.wujie14.wujiebar.plist"
  chmod 644 "/Users/$U/Library/LaunchAgents/com.wujie14.wujiebar.plist"
  launchctl asuser "$(id -u "$U")" /usr/bin/open -a /Applications/WujieBar.app 2>/dev/null || true
  echo "   星耀14Bar 已安装到 /Applications/WujieBar.app 并设置登录自启"
else
  echo "   [WARN] 未找到 GUI 用户或 Components/xingyao14bar/WujieBar.app，跳过"
fi

echo "== 5) 安装 NVMTLDriver（PhxNativeMetal M9E）=="
PHXGPU="/System/Library/CoreServices/CoreTypes.bundle/Contents/Library/PhxGPU"
NATIVE_DIR="$PHXGPU/Native"
NATIVE="$NATIVE_DIR/NVMTLDriver.bundle"
LINK="/Library/GPUBundles/NVMTLDriver.bundle"
mkdir -p "$NATIVE_DIR" /Library/GPUBundles
if [ -d "$NATIVE" ]; then cp -Rp "$NATIVE" "$BK/NVMTLDriver.bundle.native-old"; fi
TMP="$NATIVE_DIR/.NVMTLDriver.bundle.new.$$"
rm -rf "$TMP"
ditto --norsrc --noextattr "$R/Components/NVMTLDriver.bundle" "$TMP"
chown -R root:wheel "$TMP"
chmod 0755 "$TMP" "$TMP/Contents" "$TMP/Contents/MacOS" "$TMP/Contents/MacOS/NVMTLDriver"
codesign --verify --strict "$TMP"
rm -rf "$NATIVE"
mv "$TMP" "$NATIVE"
if [ -L "$LINK" ] || [ ! -e "$LINK" ]; then
  ln -sfn "$NATIVE" "$LINK"
else
  mv "$LINK" "$BK/NVMTLDriver.bundle.link-old"
  ln -s "$NATIVE" "$LINK"
fi
touch "$G/phx-native-windowserver"
echo "   NVMTLDriver 已更新，/Library/GPUBundles/NVMTLDriver.bundle -> $NATIVE"

echo "== 6) 重建 AuxKC 并武装 PhxAMDFB =="
"$G/kinst.sh"
nvram phxfb-boot=1
nvram IONVRAM-FORCESYNCNOW-PROPERTY=phxfb >/dev/null 2>&1 || true
echo
echo "完成。请重启；开机后等待 90~120 秒再重启/睡眠（phxboot 保护期）。"
echo "备份目录：$BK"
