# 第三方组件声明与致谢（NOTICE）

本仓库整理自机械革命 星耀14 255（R7 H 255 / Radeon 780M）在 macOS Tahoe 26.6.2（25G83）上的个人实践，站在以下开源项目之上。各组件的许可证全文见 [LICENSES/](LICENSES/) 或各组件自带的 LICENSE 文件。

## 1. 上游核心项目

1. **lhdswl/mechrevo-wujie14-macos-tahoe** (https://github.com/lhdswl/mechrevo-wujie14-macos-tahoe)
   - 无界/星耀 14 的 `PhxBringup`、`PhxAccel`（`PhxAMDFB` / `NMXAccel`）、`PhxNativeMetal`（零 Vulkan Metal 3）、VCN 4.0.2 / AV1 方案、`WujieBar`、`PhxCPPC`、部署与验证脚本、自定义 SSDT。
   - 许可证：原创适配代码与 `PhxNativeMetal` 等为 MIT（或可选 GPL-2.0-only）；`PhxAccel` 等衍生自 NullMoth 的部分为 **PolyForm Noncommercial 1.0.0**；详见 `LICENSES/`。
   - 本仓库的 `Patches/120hz/phxfb_wujie14.cpp` 是在该项目 `9cf7cda` 版 `phxfb_wujie14.cpp` 基础上叠加 **120Hz 原生 V_TOTAL 减半** 与 **DPCD 亮度 / probe v2** 补丁而成；**v1.4（2026-12-31）起 `Components/PhxAccel.kext` 为「上游 `main @ ecebbb5` + 本机特性」的三方合并构建（`Patches/phxaccel-merged/`）**，保留本机 120Hz/DPCD 亮度/关机灭背光，纳入上游 Issue #3 OTG 锁、Gamma LUT v2、DRR（默认关）。内核栈 B85 / PhxS0ix v22.7 / NVMTL v79 / VCN 解码插件 / phxcppcd（含 2 处本机安全门控，`Patches/sched-ecebbb5/`）均来自该项目 `ecebbb5`；星耀14Bar 2.0 基于其 `apps/WujieBar` 移植。

2. **luuumi-dev/nullarc** (https://github.com/luuumi-dev/nullarc)
   - AMD RDNA 3 / Phoenix（Radeon 780M）macOS bring-up 架构、`PhxBringup`、`PhxAccel`、`PhxCPPC`、`dmubboot`、`ddcbb`、显示/电源 bring-up 基础。
   - 许可证：MIT / GPL-2.0-only（`PhxBringup` 及原始工具）；**PolyForm Noncommercial 1.0.0**（`PhxAccel` 与 `nmplugin` 衍生自 NullMoth）。

3. **QiRanChenk/nullarc** (https://github.com/QiRanChenk/nullarc)
   - VCN 4.0.2 Unified Ring 与 MMHUB 3.0.1 VM 支持参考。
   - 许可证：MIT / GPL-2.0-only。

4. **NullMoth Systems — nvidia-macos-driver** (https://github.com/nullmoth/nvidia-macos-driver)
   - `NVMTLDriver` 插件架构、`PhxAccel` 加速器基础与上游补丁。
   - **Required Notice: Copyright (c) 2026 NullMoth Systems (https://nullmothsystems.com)**
   - 许可证：**PolyForm Noncommercial 1.0.0**（`LICENSES/PolyForm-Noncommercial-1.0.0.txt`）。
   - 注：`libnvmtl_translate.dylib`（基于 metal2vulkan，Copyright (C) Anees Iqbal，LGPL-3.0-or-later）与 Mesa RADV（MIT）**未**打包在本仓库中；需要时请从上游获取。

5. **Mesa / ACO / NIR / Addrlib 与 AMD Linux `amdgpu` 头文件**
   - `PhxNativeMetal` 静态链接 Mesa NIR、ACO（GFX11.0.3 ISA 后端）与 Addrlib（MIT，Copyright (c) Valve Corporation / Advanced Micro Devices, Inc. / Mesa contributors），无 Vulkan/RADV/LLVM 依赖。
   - 寄存器定义、VCN 4.0.2 命令结构、AV1 CDF 表与 DCN 3.1.4 / GC 11.0.1 编程序列参考公开的 Linux `amdgpu` 与 Mesa 文档/头文件（MIT，Copyright (c) Advanced Micro Devices, Inc.）。

6. **UniXNU `air-to-nir`**（`native-metal/third_party/air-to-nir/`，未在本仓库单独打包，随 NVMTLDriver 构建）
   - Apple AIR bitcode / `MTLB` 解析与 AIR-to-NIR 转换（BSD-2-Clause-Patent，Copyright (c) 2026 UniXNU contributors）。

7. **AMD GPU & VCN 微码（`linux-firmware`）**
   - 未修改的二进制微码（`gc_11_0_1_*.bin`、`psp_13_0_*.bin`、`sdma_6_0_1.bin`、`dcn_3_1_4_dmcub.bin`、`vcn_4_0_2.bin`）来自 Linux `linux-firmware`，按 AMD Redistributable Firmware License 再分发（`LICENSES/LICENSE.amdgpu.txt`）。位于 `Components/firmware/`。

## 2. 网络 / 蓝牙 / 隔空投送

8. **retropineaple/ForbiddenItlwm** (https://github.com/retropineaple/ForbiddenItlwm)
   - `ForbiddenItlwm.kext 0.8.0-alpha.2` 与 `BTLEAdvFixup.kext 0.9.15`：Intel AX211 原生 Wi-Fi、AWDL 隔空投送、BLE 广播辅助。
   - 许可证：**GPL-2.0**（`Patches/wifi-airdrop/LICENSE-ForbiddenItlwm-GPL2.txt`）。
   - 本仓库包含其在 macOS 26.6.2（25G83）上的**本地适配补丁文件**（`Patches/wifi-airdrop/patches-25G83/`：`BTLEAdvPatches.hpp` 增加 2583 组、`AWDLBuildGuard.hpp` 增加 25G83 条目、重新生成的 `check-my-mac.pl`）及构建产物（EFI 内）。上游原项目不包含对本 build 的官方支持，补丁由本机实践整理。

9. **zxystd/IntelBluetoothFirmware** (https://github.com/OpenIntelWireless/IntelBluetoothFirmware)
   - `IntelBluetoothFirmware.kext 2.5.3`（以及 EFI 中保留但禁用的 `IntelBTPatcher.kext`）。许可证：GPL-2.0。
   - `itlwm.kext 2.3.0` 与旧 HeliPort 方案：EFI 中保留但**已禁用**，作为回退；许可证：GPL-2.0。

## 3. Acidanthera 与常用开源 kext（EFI 内打包）

10. **Acidanthera** (https://github.com/acidanthera)
    - OpenCore 1.0.8（BSD-3-Clause）、Lilu 1.7.3、VirtualSMC 1.3.8、AppleALC 1.9.9、RestrictEvents 1.1.7、AMFIPass 1.4.1、BrightnessKeys 1.0.3、BlueToolFixup 2.7.2、VoodooPS2Controller 2.3.8。
    - 许可证：各项目上游（多为 MIT / BSD-3-Clause / GPL-2.0）。
11. **其他 EFI 内 kext**
    - `SMCBatteryManager 1.3.8`（ru.usrsse2，VirtualSMC 插件）、`ECEnabler 1.0.6`（1Revenger1）、`RealtekRTL8111 3.0.4`（insanelymac）、`AppleMCEReporterDisabler 1.2`（xlnc）、`SimpleHDA 1.0.0`（cn.laobamac）、`USBPorts 1.0`（Disabled）、`PhxGpioProbe` / `PhxXhciKick` / `PhxCPPC 1.0.3` / `PhxBringup` 等，遵循各自上游许可证。**v1.3 起 `PhxBringup` 为上游 lhdswl `9cf7cda` 的 B79（`8BA4FC6A…`），`PhxS0ix` v22.3.0（`2CAA653D…`，仅用于 `PhxCLPC`/`pmChooseCPU`）与 `NVMTLDriver` v62（`B0357A13…`）同样来自 `lhdswl/mechrevo-wujie14-macos-tahoe`；v1.2 的 300×190 mm HiDPI 补丁来自其 `d20ee21`（Issue #4）。**
    - `VoodooI2C 2.9.1`、`VoodooI2CHID`、`VoodooGPIO 1.1`、`VoodooInput 1.1.7`：触控板；遵循上游许可证（GPL-2.0 等）。

## 4. 本仓库新增内容

- **120Hz 原生刷新率方案**（`Patches/120hz/`、`Docs/04-120Hz原生刷新率.md`）：在 `PhxAMDFB::start()` 内、`measureRefresh()` 之前将 OTG0 `V_TOTAL` 3840→1920（DCN 3.1.4 `0x34c0+0x1b2f`），不改像素时钟/DP 链路/M-N；配套验证工具 `otgrate`、`strobe` 等。
- **亮度调节修复**（`Patches/brightness/`、`Docs/05-亮度调节.md`）：AMD AUX DPCD `0x320..0x323` 毫尼特背光 + `brightness-probe` / `linear-brightness-probe`。
- **25G83 本地适配**（`Patches/wifi-airdrop/`）：ForbiddenItlwm / BTLEAdvFixup 的 25G83 补丁文件与验证记录。
- **星耀14Bar 定制**（`Components/xingyao14bar/`、`Docs/12-星耀14Bar定制与VCN并发修复.md`）：基于上游 `WujieBar`（MIT / GPL-2.0）修改，删除对本机无效的 S0i3 睡眠菜单/运行时 60Hz 切换/pmwatch，增强 VCN 体检（卡死、MMHUB fault/bad、仅硬解）并改为星耀14 品牌；仍按上游 MIT / GPL-2.0 分发。
- **VCN 并发卡死定位与 decode-only 方案**（`Patches/vcn-decode-only/`、`Docs/11`、`Docs/12`）：记录硬解+硬编并发卡死证据，默认 `ctl/vcn=decode`（`phxva-no-enc`）规避；附带 `vt_test` 与 `verify-vcn.sh` 验证工具。
- **调频 / 零拷贝实测报告**（`Docs/11-调频与零拷贝实测报告.md`）：EPP、Boost、GPU cap、零拷贝、GFXOFF、VCN 逐项实测记录。
- **整理、脱敏、文档、验证与安装脚本**（`Tools/`、`Docs/`、`README.md`、`DISCLAIMER.md`）。

## 5. 特别声明

- 本仓库不是官方项目；所有第三方组件的版权归其作者所有。
- `PhxAccel`、`NVMTLDriver` 等衍生自 NullMoth/nullarc 的组件受 **PolyForm Noncommercial 1.0.0** 约束，**禁止商业使用/商业分发**；如再分发，必须随附完整许可证文本与 Required Notice。
- 如你是某个组件的作者并认为本仓库的引用/再分发方式需要调整，请通过 GitHub Issue 联系，我们会及时处理。
