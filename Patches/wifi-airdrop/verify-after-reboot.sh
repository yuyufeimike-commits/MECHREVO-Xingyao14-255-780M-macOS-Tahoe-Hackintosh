#!/bin/bash
# 重启后验证 ForbiddenItlwm + BTLEAdvFixup（25G83 本地构建）
echo "== OS =="; sw_vers; sysctl -n kern.bootargs
echo; echo "== loaded kexts =="
kmutil showloaded --list-only 2>/dev/null | grep -iE 'ForbiddenItlwm|BTLEAdvFixup|IntelBTPatcher|BlueToolFixup|IntelBluetoothFirmware|itlwm|Lilu' || true
echo; echo "== AWDL state =="
ioreg -l -w0 | grep -E '"ItlwmAWDL(InterfaceBuild|BuildCheck)"|"ITLAWDLCoex(Added|Channel|CountryLearned)"|"ITLAWDLSchedStatus"' | head -12 || true
echo; echo "== BTLEAdv state =="
ioreg -l -w0 -d1 | grep '"BTLEAdv' | head -12 || true
echo; echo "== awdl0 =="; ifconfig awdl0 2>&1 | head -8
echo; echo "== wi-fi =="; networksetup -getairportnetwork en0 2>&1; networksetup -getairportpower en0 2>&1
echo; echo "== helper log greps =="
/usr/bin/log show --last 5m --style compact --predicate 'eventMessage CONTAINS "ForbiddenItlwm" OR eventMessage CONTAINS "BTLEAdv"' 2>/dev/null | tail -15 || true
