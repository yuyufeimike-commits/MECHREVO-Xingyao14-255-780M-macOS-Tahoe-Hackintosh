#!/bin/bash
# 重建 PhxAccel.kext（在本机可用的配方）
# 用法：bash build_phxaccel.sh <nullarc-src目录> <MacKernelSDK目录> <全新输出目录>
# 例：  bash build_phxaccel.sh ~/Desktop/黑苹果/nullarc/src ~/WorkBuddy/2026-12-26-16-40-57/airdrop/tree/MacKernelSDK /tmp/phxbuild-$(date +%s)
set -euo pipefail
NULLARC="${1:?usage: build_phxaccel.sh <nullarc-src-dir> <MacKernelSDK-dir> <fresh-out-dir>}"
SDK="${2:?missing MacKernelSDK}"
OUT="${3:?missing fresh out dir}"
HERE="$(cd "$(dirname "$0")" && pwd)"
# v1.2: phxfb source = Patches/hidpi/phxfb_wujie14.cpp (120Hz + DPCD brightness + 300x190mm HiDPI)
PHXFB="$(cd "$HERE/../hidpi" && pwd)/phxfb_wujie14.cpp"

[ -d "$NULLARC/phxaccel" ] && [ -d "$NULLARC/amd" ] || { echo "ERROR: $NULLARC 下没有 phxaccel/ 与 amd/"; exit 1; }
[ -d "$SDK/Headers" ] || { echo "ERROR: $SDK 不是 MacKernelSDK（缺 Headers）"; exit 1; }
[ -f "$PHXFB" ] || { echo "ERROR: 找不到 $PHXFB"; exit 1; }
if [ -e "$OUT" ]; then echo "ERROR: 输出目录已存在：$OUT（请用全新目录）"; exit 1; fi

mkdir -p "$OUT/tree/src"
cp -R "$NULLARC/phxaccel" "$NULLARC/amd" "$OUT/tree/src/"
P="$OUT/tree/src/phxaccel"
cp "$PHXFB" "$P/accel/phxfb.cpp"
cp "$HERE/nvrm_accel_wujie14.cpp" "$P/accel/nvrm-accel.cpp"
cp "$HERE/phxagdc_wujie14.cpp" "$P/accel/phxagdc.cpp"
cp "$HERE/phxscale_tables_wujie14.h" "$HERE/phx_smu_pm.h" "$HERE/phx_panel_timing.h" "$P/accel/"
cp "$HERE/../120hz/phx_zc_sync_policy.h" "$P/accel/"
: > "$P/accel/nvkms-kapi.h"

(cd "$P" && sh build.sh "$SDK")
echo "BUILT: $P/build/PhxAccel.kext"
