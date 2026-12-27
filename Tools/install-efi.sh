#!/bin/bash
# 将本仓库 EFI/ 安装到 ESP 分区（默认 /dev/disk0s5，卷名 ESP-MAC），先备份原 EFI。
# 用法：sudo bash Tools/install-efi.sh [esp设备，默认 /dev/disk0s5]
# 注意：安装前必须先把 EFI/OC/config.plist 里的 REPLACE_WITH_GENSMBIOS_* / SystemUUID / ROM 改成自己的值！
set -euo pipefail
if [ "$(id -u)" -ne 0 ]; then echo "请用 sudo 运行：sudo bash $0"; exit 1; fi
R="$(cd "$(dirname "$0")/.." && pwd)"
DEV="${1:-/dev/disk0s5}"
MNT=/Volumes/ESP-MAC
CFG="$R/EFI/OC/config.plist"

if grep -q "REPLACE_WITH_GENSMBIOS" "$CFG" || grep -q "00000000-0000-0000-0000-000000000000" "$CFG" || grep -q "112233445566" <(plutil -convert xml1 -o - "$CFG" 2>/dev/null | tr -d '\n' | grep -o "112233445566" || true); then
  echo "ERROR: $CFG 仍是占位符 SMBIOS（REPLACE_WITH_GENSMBIOS_* / 全零 UUID / 11:22:33:44:55:66 ROM）。"
  echo "       请先生成 MacBookPro16,1 三码并写入 PlatformInfo.Generic（ROM 用 Wi-Fi 硬件 MAC），再运行本脚本。"
  exit 2
fi
plutil -lint "$CFG" >/dev/null

mkdir -p "$MNT"
if ! mount | grep -q " on $MNT "; then
  diskutil mount -mountPoint "$MNT" "$DEV" >/dev/null
fi
[ -d "$MNT/EFI" ] || { echo "ERROR: $MNT/EFI 不存在，ESP 未挂载或设备错误"; exit 3; }
TS="$(date +%Y%m%d-%H%M%S)"
BK="/Users/Shared/gpu/backup-efi-$TS"
mkdir -p "$BK"
cp -Rp "$MNT/EFI" "$BK/"
echo "已备份原 EFI 到 $BK/EFI"

# 清理旧 EFI 后复制（保留 ESP 上其他目录）
rm -rf "$MNT/EFI"
ditto --norsrc --noextattr "$R/EFI" "$MNT/EFI"
sync
plutil -lint "$MNT/EFI/OC/config.plist"
echo "EFI 已写入 $DEV ($MNT/EFI)；备份：$BK/EFI"
diskutil unmount "$DEV" >/dev/null 2>&1 || true
echo "完成。请重启。"
