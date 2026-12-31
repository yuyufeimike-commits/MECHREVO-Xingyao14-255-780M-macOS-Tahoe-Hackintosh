# CHANGELOG

## v1.2 — 2026-12-28（AC 识别修复 / DPTC 功耗墙 / 星耀14Bar 1.2.0 功耗与噪音改版）

### 新增 / 完成

- **AC 适配器识别修复（ACAD._PSR ← ALIB → A026 无返回值）**：EFI `SSDT-ALIB.aml`（OEM `DRIP ALIBFIX`，rev5）+ config.plist ACPI Patch（固件 SSDT-1 `ALIB`→`XLIB`）。`pmset -g batt` 恢复 `AC Power`；相关脚本与说明在 `/Users/mike/RaccoonWork/acad-fix/`（本仓库未同步该目录）。
- **DPTC 功耗墙**：`ALIB(0x0C)` → `A032` 写 SPL/FPPT/SPPT（05/06/07）。rev4 直调 `\_SB.A018(0x14/0x15/0x16,…)` 写入 Performance 三档 28000/45000/35000 mW；16 线程 8 核由 2.87 GHz→3.68–3.82 GHz（socket 15W→~26W），`AE_AML_NO_RETURN_VALUE` 归零。rev5 起开机仍 28W，`Fn+X`（EC FTVL）切 Balance 15W ↔ Performance 28W。
- **星耀14Bar 1.2.0**：「一键场景切换」→「🔋 功耗与噪音（限功耗降噪 · 免输密码）」，三档预设重写（静音优先 epp 255 + 关睿频 + 核显 800MHz / 均衡 / 满血性能），新增只读「硬件功耗墙 DPTC」提示项；「CPU 调频」→「CPU 调频 / EPP（功耗偏好）」加提示（EPP/睿频只影响轻载；满载功耗墙由 DPTC 决定）；「780M 核显电源与频率」→「780M 核显频率上限」。
- **实测结论（Docs/11 §9）**：28W 档下 epp 0/128/255 满载 ≈3.7–3.86 GHz 同功耗（EPP 不改满载功耗墙）；`debug.phx_cppc_max/min` 不可写（读回 -2）；`gpu-cap=eco/silent` 空闲 socket 25–28W→23–24W。

## v1.1 — 2026-12-27（星耀14Bar 定制 + VCN 并发修复 + 调频实测）

### 新增 / 完成

- **星耀14Bar（定制版 WujieBar 1.1.0）**
  - 审计原版 WujieBar：S0i3/PhxS0ix 体检与睡眠菜单、运行时 60/120Hz 切换、`pmwatch` 对本机无效/危险，已删除；三档预设不再改刷新率。
  - 显示名/文案/图标改为 **星耀14Bar**（四角星+闪电）；bundle 路径、可执行名与 Bundle ID 保持兼容。
  - 健康检查精简为 6 项：Metal、VCN、零拷贝、GPU 内核稳定、刷新率（低于 100Hz 警告切回 120Hz）、Wi-Fi。
  - VCN 体检增强：卡死提示“需重启恢复硬解”；MMHUB 改为 `fault status != 0 || bad != 0` 报错并同时展示；识别 `phxva-no-enc` 显示“仅硬解（硬编已禁用，防并发卡死）”。
  - 源码、预编译 app、`build.sh`、说明放入 `Components/xingyao14bar/`；LaunchAgent 放入 `Components/LaunchAgents/com.wujie14.wujiebar.plist`；`Tools/install-gpu-stack.sh` 自动安装并备份旧版。

- **VCN 硬解+硬编并发卡死定位与 decode-only 方案**
  - 复现：Photos 导出 H.264（`VideoConversionService`）及 `AVAssetReader` 硬解 + `AVAssetWriter` 硬编并发转码 60 帧 → VCN 卡死（`stuck=1`、`UVD_POWER_STATUS 0x104`、`UVD_STATUS 0x46`、`H264 VCN encode err rc=-536870184`、MMHUB `fault status=0x00e43b5d`），只能重启恢复；单独硬解/硬编均正常。
  - 默认 `ctl/vcn=decode`（`/Library/GPUBundles/phxva-no-enc`）：保留 4K AV1 10bit / H.264 硬解，硬编由 VideoToolbox 自动回退软件编码；重启后验证并发转码 60 帧成功、输出 921,730 字节、`stuck=0`、MMHUB `fault status=0x0`；4K AV1 硬解 300 帧 2.833s 仍走 VCN。
  - 仓库版 `phxcppcd.sh`：`ctl/vcn` 缺失/为空时默认写入 `decode`；`repair-vcn`/`repair-all` 检测 `stuck>0` 时报告“需重启恢复（无法热复位）”不再误报 ok；`daemon-state` 的 `sleep=` 缺省改为 `off`。
  - 新增 `Patches/vcn-decode-only/`：`vt_test.swift` / `vt_test`（decode/encode/transcode）、`verify-vcn.sh`（自动识别模式，full 模式跳过并发转码避免测卡死）、根因与用法说明。

- **调频 / 零拷贝 / GFXOFF 逐项实测**（详见 `Docs/11-调频与零拷贝实测报告.md`）
  - EPP：`auto` 电池→208；`epp 0/128/192/224/255` 16/16 CPU 回读一致；epp255 0.969s/6.61 Gops/s/15101mW vs epp0 0.691s/9.26 Gops/s/22226mW。
  - Boost：16/16 位切换；单线程开 0.542–0.550s（0.73–0.74 Gops/s）vs 关 0.679–0.697s（0.58 Gops/s，约 +26%）；多线程 8.55 vs 9.2 Gops/s。
  - GPU cap：silent 实测 800MHz/695.5 GFLOPS；auto/eco 1200MHz/1041.1 GFLOPS；max 2600MHz/1646.2 GFLOPS（均为电池供电，AC auto 未测）。
  - 零拷贝：关 3s `zc_flips` 增量 0；开 +362（约 120.7fps）、13µs、faults=0。
  - GFXOFF：开关与 SMU 握手有效（本轮 allows/wakes 各约 550 次）；120Hz 桌面常驻负载下 `debug.phx_pm_busy=99`，未观察到空闲 `state=1`，实际省电效果待息屏/低负载复测（不宣称已实测生效）。
  - 新增 `Docs/12-星耀14Bar定制与VCN并发修复.md`；`Tools/verify-system.command` 新增【7】VCN/MMHUB/星耀14Bar 检查（本机 PASS=40 WARN=0 FAIL=0）。

- **清理**
  - 仓库 EFI 移除未启用且本机不支持的 `EFI/OC/Kexts/PhxS0ix.kext`（Kexts 数量 26→25），更新 `EFI/README-EFI.md`、`Docs/02`、`Docs/03`。
  - `Docs/09`、`Docs/10`、`Docs/04`、`Components/README.md`、`NOTICE.md` 同步更新（VCN decode-only、60Hz 切换警告、星耀14Bar、回滚矩阵）。

### 已知未完成 / 不启用

- 外接 HDMI / USB-C DP：需要从本机 VFCT 提取 `vbios.bin`，未启用。
- S0i3 睡眠：本机 DSDT 无 `EC0.ECS3`、无 S3，`PhxS0ix.kext` 未加载（仓库 EFI 已移除）；睡眠修复方案仍在调研，尚未实施。
- GFXOFF 空闲断电：控制/握手已验证，但 120Hz 桌面持续合成下 GPU 忙，实际进入 `state=1` 的省电效果尚未在息屏/低负载下实测。
- 已安装系统的 `/Users/Shared/gpu/phxcppcd.sh` 仍为旧版（root 所有）；仓库版已更新，需管理员权限重装后生效（当前系统通过已有 `ctl/vcn=decode` 已处于安全模式）。
- 隔空投送端到端传输：驱动层/AWDL/BLE 已就绪，当时没有 iPhone/Mac 对端做最终实传验收。
- 控制中心 Wi-Fi 面板不显示当前 SSID：请用系统设置或菜单栏 Wi-Fi 连接。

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
