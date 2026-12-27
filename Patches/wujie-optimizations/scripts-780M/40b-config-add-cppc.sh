#!/bin/bash
# 40b-config-add-cppc.sh — 幂等地向 EFI/OC/config.plist 的 Kernel->Add 追加 PhxCPPC.kext
# 用法: sudo bash 40b-config-add-cppc.sh           # 追加
#       sudo bash 40b-config-add-cppc.sh --remove  # 移除
# 只处理 PhxCPPC（PhxS0ix/SSDT-DEEPIDLE 属现代待机方案：SSDT 自行注入 LPS0/LXEN，
# 但 PhxS0ix 依赖机型专属 EC0.ECS3，本机 DSDT 无此方法且 _S3 条件定义，故不启用睡眠）
set -euo pipefail
if [ "$(id -u)" -ne 0 ]; then echo "需要 root：sudo bash $0"; exit 1; fi
ACTION="${1:-add}"

DEV=disk0s5
VOL_NAME="$(diskutil info $DEV | awk -F: '/Volume Name:/{gsub(/^[ \t]+|[ \t]+$/,"",$2); print $2}')"
if [ "$VOL_NAME" != "ESP-MAC" ]; then echo "✗ $DEV 卷名 '$VOL_NAME'，预期 ESP-MAC"; exit 1; fi

MOUNTED_BY_US=0
if ! diskutil info $DEV | grep -q "Mounted:.*Yes"; then diskutil mount $DEV >/dev/null; MOUNTED_BY_US=1; fi
cleanup(){ [ "$MOUNTED_BY_US" -eq 1 ] && diskutil unmount $DEV >/dev/null 2>&1 || true; }
trap cleanup EXIT

MNT="$(diskutil info $DEV | awk -F: '/Mount Point:/{gsub(/^[ \t]+|[ \t]+$/,"",$2); print $2}')"
CFG="$MNT/EFI/OC/config.plist"
[ -f "$CFG" ] || { echo "✗ 找不到 $CFG"; exit 1; }

TS=$(date +%Y%m%d-%H%M%S)
cp -p "$CFG" "$MNT/EFI/OC/config.plist.bak-cppc-$TS"

TMP="$MNT/EFI/OC/.config.plist.tmp-$$"
MODE="$ACTION" python3 - "$CFG" "$TMP" <<'PYEOF'
import os, plistlib, sys
src, dst = sys.argv[1], sys.argv[2]
mode = os.environ.get('MODE', 'add')
with open(src, 'rb') as f:
    pl = plistlib.load(f)
ka = pl['Kernel']['Add']
has = any((k.get('BundlePath') == 'PhxCPPC.kext') for k in ka)
if mode == '--remove':
    if has:
        pl['Kernel']['Add'] = [k for k in ka if k.get('BundlePath') != 'PhxCPPC.kext']
        with open(dst, 'wb') as f:
            plistlib.dump(pl, f, sort_keys=False)
        print('已移除 PhxCPPC.kext 条目')
    else:
        print('PhxCPPC.kext 不在 Kernel->Add 中，跳过')
else:
    if has:
        print('PhxCPPC.kext 已在 Kernel->Add 中，跳过')
    else:
        ka.append({
            'Arch': 'x86_64',
            'BundlePath': 'PhxCPPC.kext',
            'Comment': 'PhxCPPC (AMD Zen 4 CPPC/EPP)',
            'Enabled': True,
            'ExecutablePath': 'Contents/MacOS/PhxCPPC',
            'MaxKernel': '',
            'MinKernel': '',
            'PlistPath': 'Contents/Info.plist',
        })
        with open(dst, 'wb') as f:
            plistlib.dump(pl, f, sort_keys=False)
        print('已追加 PhxCPPC.kext')
PYEOF

if [ -f "$TMP" ]; then
  plutil -lint "$TMP"
  mv "$TMP" "$CFG"
fi
plutil -lint "$CFG"
echo "✓ Kernel->Add 中的 Phx*："
plutil -p "$CFG" 2>/dev/null | grep -E '"(BundlePath|Comment)"' | grep -i -E "Phx" | tail -12 || true
