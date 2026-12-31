#!/bin/bash
# Reproducible build of merged PhxAccel: upstream main (ecebbb5) + local 星耀14 features.
# Prereq: /tmp/wj_main worktree (upstream main), nullarc src, MacKernelSDK.
set -euo pipefail
W=/Users/mike/RaccoonWork/port-26.7.3/phxaccel-build
SDK=/Users/mike/RaccoonWork/sleep-fix/upstream/MacKernelSDK
U=/tmp/wj_main/scripts/macmini
rm -rf "$W"; mkdir -p "$W/tree/src"
cp -R "/Users/mike/Desktop/黑苹果/nullarc/src/phxaccel" "$W/tree/src/"
cp -R "/Users/mike/Desktop/黑苹果/nullarc/src/amd" "$W/tree/src/"
P="$W/tree/src/phxaccel"
cp "$U/phxaccel-harness/"*.h "$P/accel/"
cp "$U/phxaccel-harness/Info.plist" "$P/Info.plist"
cp /Users/mike/RaccoonWork/port-26.7.3/source/phxfb_wujie14_merged.cpp "$P/accel/phxfb.cpp"
cp "$U/nvrm_accel_wujie14.cpp" "$P/accel/nvrm-accel.cpp"
cp "$U/phxagdc_wujie14.cpp" "$P/accel/phxagdc.cpp"
cp "$U/phxscale_tables_wujie14.h" "$U/phx_smu_pm.h" "$U/phx_zc_sync_policy.h" "$U/phx_drr_policy.h" "$U/phx_gamma_policy.h" "$P/accel/"
cp "$U/phxaccel-harness/phx_panel_timing.h" "$P/accel/"
: > "$P/accel/nvkms-kapi.h"
(cd "$P" && sh build.sh "$SDK")
echo "OUT: $P/build/PhxAccel.kext"
