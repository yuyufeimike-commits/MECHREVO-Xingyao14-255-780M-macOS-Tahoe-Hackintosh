# CHANGELOG

## v1.0 — 2026-12-27（首个整合发布）

### 新增 / 完成

- **内屏 120Hz 原生刷新率**
  - 在 `PhxAMDFB::start()` 内、`measureRefresh()` 之前把固件翻倍的 OTG0 `V_TOTAL` 3840→1920（寄存器 `0x34c0+0x1b2f`），保持像素时钟 ~709.6MHz 与 4-lane HBR3 链路不变，帧率 60→120Hz。
  - 启动参数 `-phxvtotal120off` 可关闭该行为（保留新驱动但回到固件 60Hz）。
  - 开机即上报 `PhxFBRefreshMilliHz=120000`、`fNativeRefreshMilliHz=120000`、`fDualRefresh=Yes`，避免之前“运行后切 V_TOTAL”导致的软硬节拍错位与冻结问题。
  - 移除本地 `getTimingInfoForDisplayMode` 的详细时序补丁：该补丁在 120Hz 下会让 WindowServer 把模式识别为 2880×1800 1x 并丢失 HiDPI/隐藏部分缩放模式（BetterDisplay 也不可用）；移除后恢复 `UI 1440×900 @ 120.00Hz` 与 HiDPI。
  - 实测：`vblrate ≈119.6–120Hz`、`laprobe link/commit ≈120Hz`、10 秒连续动画实际翻页约 120 帧/秒、96% 帧间隔为单刷新周期。

- **亮度调节（DPCD AUX 原生背光）**
  - 确认 ATNA40HQ01 OLED 忽略 DCN PWM（DPCD `0x702` bit0=0），亮度走 AMD AUX DPCD `0x320..0x323`（毫尼特 0..400000），`0x32E=1`、`0x32F=1`。
  - 新增 `brightness-probe` 与 `linear-brightness-probe` 两个 probe key，修复控制中心/系统设置亮度滑块；启动时应用 NVRAM 保存的亮度值。
  - EFI 增加 `BrightnessKeys.kext 1.0.3`，支持 F1/F2 亮度键。

- **Wi-Fi 与隔空投送（Intel AX211 / 25G83 本地适配）**
  - 用 `ForbiddenItlwm.kext 0.8.0-alpha.2` + `BTLEAdvFixup.kext 0.9.15` 替换 `itlwm 2.3.0`（禁用并保留回退），获得原生 Wi-Fi、`awdl0`/`llw0` 与 BLE 广播。
  - 本地补齐 macOS 26.6.2（25G83）支持：`BTLEAdvPatches.hpp` 增加 2583 组（randomAddress `0x510cce`、extendedConnection `0x5108fc`）、`AWDLBuildGuard.hpp` 增加 25G83 条目、重新生成 `check-my-mac.pl`；`RESULT` 全部匹配。
  - `config.plist`：禁用 `IntelBTPatcher`/`itlwm`，新增 `BTLEAdvFixup` + `ForbiddenItlwm`（MinKernel 25.0.0 / MaxKernel 25.99.99），boot-args 增加 `-btleadv`。
  - 验证：`ItlwmAWDLBuildCheck=verified`、`ITLAWDLSchedStatus=on`、`awdl0`/`llw0` UP、`BTLEAdvVerifyLookupMatch=1`。

- **蓝牙**
  - 保持 `IntelBluetoothFirmware 2.5.3` + `BlueToolFixup 2.7.2`；定位 AirPods“一连就断”为旧配对密钥不匹配（`STATUS 705 / BT_ERROR_AUTHENTICATION_FAILURE / NO_KEYS_FOR_PEER`），忽略设备后重配对恢复。

- **最新无界（Wujie）补丁优化**
  - 整理并包含：PhxBringup B68、PhxAccel、PhxCPPC 1.0.3、PhxGpioProbe、PhxXhciKick、PhxNativeMetal（NVMTLDriver M9E，修复 CoreImage 反射，Preview 图片恢复）、`PHX_NATIVE_ALLOW_NN=1`（Preview PDF / QQ 条码）、VCN 4.0.2 + AV1、WujieBar、Tier1 `revpatch=sbvmm`/`revcpu=0`、Tier2 用户态性能包、`phxboot.sh` 启动/熔断/自愈与 90 秒保护期。
  - 保留 EFI 的 Aurora/Moden26 OpenCore 主题（PickerMode=External、PickerAttributes=0x91、Timeout=5）。

- **EFI 与交付整理**
  - 从 ESP-MAC 导出当前实际可用的 EFI，移除 `config.plist.bak-*`、`Kexts-Backup-PreHardening` 等备份文件。
  - **脱敏**：`SystemSerialNumber` / `MLB` / `SystemUUID` / `ROM` 全部替换为占位符；`revcpuname` 更新为 `AMD Ryzen 7 H 255`。
  - 新增 `Tools/verify-system.command`、`Tools/verify-120hz-deep.command`、`Tools/install-efi.sh`、`Tools/install-gpu-stack.sh`；新增硬件只读工具 `otgrate`（OTG0 帧计数/链路状态）与全屏频闪工具 `strobe`（配合 iPhone 240fps 慢动作做物理验证）。
  - 新增完整文档 `Docs/01..10`、`DISCLAIMER.md`、`NOTICE.md`、许可证整理。

### 已知未完成 / 不启用

- 外接 HDMI / USB-C DP：需要从本机 VFCT 提取 `vbios.bin`，未启用。
- S0i3 睡眠：本机 DSDT 无 `EC0.ECS3`、无 S3，`PhxS0ix.kext` 未加载。
- 隔空投送端到端传输：驱动层/AWDL/BLE 已就绪，当时没有 iPhone/Mac 对端做最终实传验收。
- 控制中心 Wi-Fi 面板不显示当前 SSID：请用系统设置或菜单栏 Wi-Fi 连接。
