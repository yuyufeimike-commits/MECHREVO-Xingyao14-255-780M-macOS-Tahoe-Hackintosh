# 机械革命 星耀14 255（Ryzen 7 H 255 / Radeon 780M）— macOS Tahoe 26.7.3 黑苹果整合包

<p align="center">
  <b>星耀14 255 · macOS Tahoe 26.7.3 (x86_64) · OpenCore 1.0.8</b><br>
  120Hz 原生刷新率 · 300×190 mm HiDPI · PhxNativeMetal v79（零 Vulkan）· PhxBringup B85 + PhxS0ix v22.7（CLPC / pmChooseCPU / 虚拟 E-Core）<br>
  VCN 4.0.2 AV1 硬解 · Wi-Fi / 隔空投送 · ALC256 耳机孔 · 零拷贝送显 · 合并版 PhxAccel（Gamma LUT）· 开机锁屏白屏已修复
</p>

<p align="center">
  <img alt="macOS Tahoe" src="https://img.shields.io/badge/macOS-Tahoe%2026.6.2%20(x86__64)-black?logo=apple&logoColor=white">
  <img alt="GPU" src="https://img.shields.io/badge/GPU-Radeon%20780M%20(RDNA3)-ED1C24?logo=amd&logoColor=white">
  <img alt="OpenCore" src="https://img.shields.io/badge/OpenCore-1.0.8-2ea44f">
  <img alt="Display" src="https://img.shields.io/badge/Display-2880%C3%971800%20%40120Hz%20%2F%20HiDPI-0969da">
  <img alt="Metal" src="https://img.shields.io/badge/Metal-PhxNativeMetal%20(Zero%20Vulkan)-ED1C24">
  <img alt="License" src="https://img.shields.io/badge/License-MIT%20%2F%20PolyForm--NC%201.0-blue">
</p>

> **一句话**：机械革命 星耀14 255（AMD Ryzen 7 H 255 / Radeon 780M）在 macOS Tahoe 26.7.3 上的黑苹果整合包 —— 内屏原生 **2880×1800 @ 120Hz**、HiDPI **1440×900**、原生亮度、零 Vulkan 的 **PhxNativeMetal**、**VCN 4.0.2** 硬解、Wi-Fi/隔空投送/蓝牙/音频/触控板/电池可用；**全程零修改 macOS 密封系统卷（SSV）**。
>
> 机型：**机械革命 星耀14 255 版本**（MECHREVO 星耀14，AMD Ryzen 7 H 255 + Radeon 780M）
> 系统：macOS Tahoe **26.7.3（25G342）** x86_64（v1.4 由 26.6.2/25G83 原地升级，历史记录见 Docs/22）· OpenCore **1.0.8（REL-108）** · SMBIOS `MacBookPro16,1`
> 状态：**已在本机实测可用**（内屏原生 **2880×1800 @ 120Hz**、HiDPI 1440×900、原生亮度调节、**开机锁屏白屏已修复（v1.3）**、Wi-Fi + 隔空投送 AWDL/BLE、蓝牙、音频、触控板、电池、原生 Metal 3（v62）、VCN 4.0.2 + AV1 硬解、星耀14Bar 定制菜单栏）

> 🆕 **v1.5 亮点**（详见 [Docs/23](Docs/23-省电调度与星耀14Bar2.1.md)）：**6/8/10/15/28W 五档 RSMU 软件功耗墙**、**超级省电续航（10W）/ 极限续航（8W）/ 极寒续航（6W）**（硬墙 + 白苹果内核 CLPC eco + 6 全速核 + 2 深闲 E 核 + 关睿频 + GPU 800MHz + C2/CC6 + 60Hz）、**开机加速序列**（WindowServer 满血 5s → 均衡 30s → 默认档）、daemon 自愈（60s 重申 + 退避）、**星耀14Bar 2.1**（库仑计电量 / 勾选全同步 / LaunchAgent Nice -20）、**S4 休眠已关闭**。

> ⚠️ **先读 [DISCLAIMER.md](DISCLAIMER.md)（免责声明）**。
> ⚠️ **本仓库的 `EFI/OC/config.plist` 已脱敏**：`SystemSerialNumber` / `MLB` / `SystemUUID` / `ROM` 全部是占位符，直接使用前必须生成自己的 MacBookPro16,1 三码并回填，否则 Apple 服务不可用或异常。本仓库不包含任何人的真实序列号、Apple ID、Wi-Fi 密码、蓝牙地址或日志。

---

## 1. 这台机器是什么

| 项目 | 值 |
|---|---|
| 机型 | 机械革命 星耀14 **255 版本** |
| CPU | AMD Ryzen 7 H 255（8 核 16 线程，Zen4 Phoenix，与 R7 7840HS 同源；本机 `machdep.cpu.brand_string` = `AMD Ryzen 7 H 255 w/ Radeon 780M Graphics`） |
| iGPU | AMD Radeon 780M（`1002:1900`，rev BA，12 CU，GFX11.0.3） |
| 内存 / 显存 | 32 GB LPDDR5；BIOS UMA 显存 4 GB |
| 内屏 | Samsung ATNA40HQ01，2880×1800 OLED，原生 120Hz，eDP 4-lane HBR3（无 DSC/FEC） |
| 无线 / 蓝牙 | Intel AX211（Wi-Fi `8086:2725`，BT USB `8086:0032`） |
| 声卡 | **Realtek ALC256**（`0x10ec0256`，子系统 `1d05:e005`；AppleALC `layout-id=21` 含耳机孔补丁 + SimpleHDA） |
| 触控板 / 键盘 | VoodooI2C(HID) + VoodooGPIO + VoodooInput；VoodooPS2 |
| 存储 | 1 TB NVMe；macOS APFS `disk0s6`；独立 EFI 分区 `disk0s5`（卷名 `ESP-MAC`，314.6 MB）；Windows 分区未改动 |
| 系统 / 引导 | macOS 26.6.2（25G83）x86_64；OpenCore 1.0.8；SMBIOS MacBookPro16,1；`csr-active-config=0x087f`、`SecureBootModel=Disabled` |

### boot-args（本机实测）

```text
keepsyms=1 revpatch=sbvmm ipc_control_port_options=0 -amfipassbeta amfi=0x80 amfi_get_out_of_my_way=0x1 phxdebug=1 alcid=21 -nohe -ibtcompatbeta debug=0x100 -btleadv alcapplid=21 alcverbs=1
```

### 不要回退的关键不变量

- `revpatch=sbvmm` + `revcpu=0`：防止 AppleSystemInfo SIGBUS（`revpatch=cpuname` 会触发）。
- `-btleadv` + `BTLEAdvFixup.kext` + `IntelBTPatcher.kext=Disabled`：隔空投送 BLE 广播必需。
- `alcid=21`：AppleALC 扬声器/耳机布局。`alcapplid=21`：把 HDEF layout-id 7→21。`alcverbs=1`：注册 ALCUserClientProvider（调试工具 `alcverb` 用）。
- `debug=0x100` / `keepsyms=1`：便于排错。
- `amfi=0x80` 下**不要在系统设置里开启 FileVault**。
- 系统更新前先备份 ESP-MAC 与 `/Library/Extensions/PhxAccel.kext`，并查看 [Docs/09-已知问题与未启用项.md](Docs/09-已知问题与未启用项.md)。

---

## 2. 功能清单（全部为本机实测或明确标注）

| 功能 | 状态 | 实现 / 验证 |
|---|---|---|
| **内屏 120Hz 原生刷新率** | ✅ 已实测 | 驱动 `PhxAMDFB::start()` 内把固件翻倍的 OTG0 `V_TOTAL 3840→1920`，`PhxFBRefreshMilliHz=120000`、`VTotal=1920`、`HTotal=3080`、`DualRefresh=Yes`；`system_profiler` 显示 `UI Looks like: 1440 x 900 @ 120.00Hz`；`laprobe` link/commit ≈120.0Hz；`vblrate` ≈119.6–120Hz；翻页计数约 120 帧/秒、96% 间隔为单刷新周期。详见 [Docs/04-120Hz原生刷新率.md](Docs/04-120Hz原生刷新率.md) |
| **HiDPI 1440×900 / 300×190 mm** | ✅ 已实测（v1.2 修复） | 2880×1800 像素 / UI 1440×900。v1.2：`PhxAMDFB` 上报 `imageWidth/Height=300/190 mm` + `kDisplayModeNativeFlag` + `PhxFBPanelDimsMM`，`measureRefresh` 改边沿同步快速测量（~108 ms），配套 `DisplayProductID-717` 覆盖、清理 WindowServer 1x 条目、EFI `UIScale=2`；`CGDisplayScreenSize ≈ 299.8×189.7 mm`，登录不再从 2880×1800 1x 切到 1440×900 2x（重配 9.78 s → 2.08 s）；v1.3 内核栈 B79 后重配再降到 **0.10 s**。见 [Docs/16](Docs/16-内屏HiDPI与分辨率修复.md)、[Docs/17](Docs/17-内核栈升级与锁屏白屏修复.md) |
| **开机首次锁屏白屏** | ✅ **已修复（v1.3，12-29 两次重启实测）** | 根因是三层错配：PhxBringup Build 68 × NVMTL v57 × `PhxS0ix` 在 EFI 但 `config.plist` 未启用 × `debug.phx_irq_fence=0`（轮询）。v1.3 对齐上游 `lhdswl/... @ 9cf7cda`：PhxBringup **B79**、PhxS0ix **v22.3.0**、NVMTL **v62**、`ctl/irq-fence=1`、`clpc/choose-cpu=auto`、`zerocopy=0`（A/B）。实测白屏消失、`callback delayed` 0、首次锁屏 2.03 s→**1.18 s**、重配 0.10 s；登录阶段仍有 22 次 CA `synchronize timed out`（不白屏，遗留观察）。见 [Docs/17](Docs/17-内核栈升级与锁屏白屏修复.md) |
| **亮度调节（硬件原生）** | ✅ 已实测 | 内屏 OLED 忽略 DCN PWM；改为 AMD AUX **DPCD 0x320–0x323 毫尼特**（0–400000），`0x32E=1`、`0x32F=1`；`brightness-probe` / `linear-brightness-probe` 两个 probe key 修复控制中心/系统设置滑块；`BrightnessKeys 1.0.3` 支持 F1/F2。详见 [Docs/05-亮度调节.md](Docs/05-亮度调节.md) |
| **Wi-Fi** | ✅ 已实测 | `ForbiddenItlwm 0.8.0-alpha.2`（retropineaple，本地适配 25G83）+ `BTLEAdvFixup 0.9.15`；原生 en0，`awdl0`/`llw0` UP；旧 `itlwm 2.3.0` 已禁用（保留作回退） |
| **隔空投送（AirDrop / AWDL / BLE）** | ✅ 驱动层已通 / ⚠️ 端到端需对端设备 | `ItlwmAWDLBuildCheck=verified`、`ITLAWDLSchedStatus=on`、`awdl0`+`llw0` UP、`BTLEAdvVerifyLookupMatch=1`；说明见 [Docs/06-Wi-Fi与隔空投送.md](Docs/06-Wi-Fi与隔空投送.md)（本机当时只有安卓手机，未做 iPhone 实传验收；如你手头有 iPhone/Mac 请按文档验证） |
| **蓝牙** | ✅ 已实测 | `IntelBluetoothFirmware 2.5.3` + `BlueToolFixup 2.7.2`；AirPods“一连就断”实为旧配对密钥不匹配（STATUS 705），忽略设备后重配对即恢复（`Patches/bluetooth/蓝牙-重配对.command`） |
| **原生 Metal 3（零 Vulkan）** | ✅ 已实测 | `PhxNativeMetal` / `NVMTLDriver` 系统层已升到 **v62**（`B0357A13`，v1.3；仓库 `Components/NVMTLDriver.bundle` 仍是 v1.1 的 M9E `35dae228…`，升级用 `Patches/sched-b79/install_sched_b79.sh` 调上游 `switch_metal_driver.sh --upgrade-ws`）；WindowServer 全接管；详见 [Docs/03-显卡与无界补丁优化.md](Docs/03-显卡与无界补丁优化.md)、[Docs/17](Docs/17-内核栈升级与锁屏白屏修复.md) |
| **VCN 4.0.2 硬解 + AV1（默认仅硬解）** | ✅ 已实测 | 固件 + `PhxVADriver` / `AMDRadeonVADriver2` / `PhxAV1VideoDecoder` + `phx_av1`；4K AV1 10bit 硬解正常（300 帧 2.833s）。**硬解+硬编并发会卡死 VCN**（Photos 导出 H.264 已复现，需重启恢复）；默认 `ctl/vcn=decode`（`/Library/GPUBundles/phxva-no-enc`），硬编自动回退软件编码，并发转码 60 帧实测成功、`stuck=0`。需要硬编可切 `full` 但避免并发。详见 [Docs/11](Docs/11-调频与零拷贝实测报告.md)、[Docs/12](Docs/12-星耀14Bar定制与VCN并发修复.md) |
| **星耀14Bar 菜单栏（定制 WujieBar）** | ✅ 已实测 | 显示名 **星耀14Bar**（1.1.0）；删除对本机无效/危险的 S0i3 睡眠菜单、运行时 60Hz 切换、pmwatch；健康检查 6 项（Metal/VCN/零拷贝/GPU 稳定/刷新率/Wi-Fi）；VCN 卡死/MMHUB fault+bad/仅硬解提示；通过 `ctl/` 免密切换 EPP/Boost/GPU/GFXOFF/零拷贝/VCN。见 [Components/xingyao14bar](Components/xingyao14bar/README.md) |
| **音频（含耳机孔）** | ✅ 已实测 | AppleALC 1.9.9（layout-id 21，**Info.plist ConfigData 已打 ALC256 耳机孔补丁，无启动项**）+ SimpleHDA 1.0.0；插拔自动切耳机/外放（[Docs/14](Docs/14-耳机孔与第二组扬声器.md)）。第二组扬声器 0x1b 暂不自动启用 |
| **电源适配器 / 功耗墙** | ✅ 已实测 | `ACPI → Patch` ALIB→XLIB + `SSDT-ALIB.aml` ALIBFIX rev5：修复 `ACAD._PSR`（`pmset = AC Power`）与 `AE_AML_NO_RETURN_VALUE`；Fn+X 切 15W（平衡）/28W（性能），开机默认 28W（[Docs/13](Docs/13-电源适配器与功耗墙-ALIB.md)） |
| **触控板 / 键盘 / 电池 / 有线网卡** | ✅ 已实测 | VoodooI2C 2.9.1 / I2CHID / GPIO 1.1 / Input 1.1.7；VoodooPS2 2.3.8；SMCBatteryManager 1.3.8 + ECEnabler 1.0.6；RealtekRTL8111 3.0.4 |
| **外接显示（HDMI / USB-C DP）** | ⚠️ 未在本机完成 | 上游 PhxAccel 支持 4 头，但本机脚本需要 `vbios.bin`（需从本机 VFCT 提取），未启用 |
| **睡眠** | ⚠️ S4 休眠已部署、**未实测** | S0i3 睡眠不启用（无 `EC0.ECS3` / 无 S3）；v1.3 起 `PhxS0ix v22.3.0` 已加载但只用于 `PhxCLPC`/`pmChooseCPU`（S0i3 策略 gate 到 `ctl/sleep-mode`，本机不建该文件）。睡眠走 v1.2 的 S4：`SSDT-S3-FAKE` + `PhxSleepPolicy.kext` + `HibernateMode=Auto` + `DiscardHibernateMap=true` + `hibernatemode 25`，开机加载、静态验证 PASS=17 WARN=1，**还没做过真实睡眠→唤醒**（[Docs/15](Docs/15-睡眠S4方案-已部署待实测.md)） |
| **Apple ID / App Store** | ⚠️ 风险自担 | 黑苹果登录 Apple ID 存在风控/封号风险；建议只用 App Store、不要开 iMessage/FaceTime/Find My/Apple Pay；详见免责声明 |

---

## 3. 目录结构

```text
MECHREVO-Xingyao14-255-Hackintosh/
├── README.md                     ← 本文件
├── DISCLAIMER.md                 ← 免责声明 / 使用条款（必读）
├── NOTICE.md                     ← 第三方组件来源与许可证
├── LICENSE                       ← 本仓库原创部分（MIT / GPL-2.0 可选）与第三方许可说明
├── CHANGELOG.md                  ← 变更记录
├── EFI/                          ← 当前实测可用的 OpenCore EFI（已脱敏 SMBIOS、已去备份文件）
│   ├── BOOT/
│   └── OC/
│       ├── ACPI/ Drivers/ Kexts/ Resources/ Tools/
│       ├── OpenCore.efi
│       └── config.plist          ← ⚠️ 三码是占位符，必须替换
├── Components/                   ← 系统层组件（不在 EFI 里）
│   ├── PhxAccel.kext/            ← 本仓库最终版（v1.2 UUID B36D8116…：120Hz + DPCD 亮度 + probe v2 + reprobe + 300×190 mm HiDPI/快速刷新率）
│   ├── NVMTLDriver.bundle/       ← PhxNativeMetal M9E（17.7 MB；v1.3 系统层用上游 v62，见 Docs/17）
│   ├── gpu-boot/                 ← phxboot.sh / kinst.sh / full.sh / phxcppcd.sh / phxctl 工具
│   ├── LaunchDaemons/            ← local.phxboot.plist / local.phxcppcd.plist
│   ├── LaunchAgents/             ← local.phx.allow-nn.plist（PHX_NATIVE_ALLOW_NN=1）、com.wujie14.wujiebar.plist（星耀14Bar 登录自启）
│   ├── xingyao14bar/             ← 定制版星耀14Bar：WujieBar.swift 源码、WujieBar.app、build.sh、说明
│   └── firmware/                 ← linux-firmware 的 780M/VCN/DMCUB 微码（AMD 许可）
├── Patches/
│   ├── 120hz/                    ← 120Hz 源码快照、上游 diff、验证工具（含 otgrate/strobe/laprobe）
│   ├── brightness/               ← 亮度 v5 源码快照、dpcddump、验证/回滚脚本
│   ├── hidpi/                    ← v1.2 300×190 mm HiDPI：phxfb 源码/diff、DisplayProductID-717、安装/回滚/验证脚本
│   ├── sched-b79/                ← v1.3 内核栈升级（B79 + PhxS0ix v22.3 + NVMTL v62）：安装/回滚/验证脚本 + phxcppcd.sh
│   ├── wifi-airdrop/             ← 25G83 本地补丁文件、check-my-mac 输出、verify-after-reboot.sh
│   ├── bluetooth/                ← 蓝牙重配对工具
│   ├── vcn-decode-only/          ← VCN 并发卡死说明、vt_test 工具、verify-vcn.sh
│   ├── wujie-optimizations/      ← 无界补丁优化一键脚本（10–95）+ 适配后的上游脚本
│   └── phxaccel-build/           ← 重建 PhxAccel 所需源码/许可证（配合 nullarc + MacKernelSDK）
├── Tools/
│   ├── verify-system.command     ← 一键验证（无需密码，约 8 秒，含 VCN/MMHUB/星耀14Bar 检查）
│   ├── verify-120hz-deep.command ← 120Hz 深度验证（硬件 OTG0 帧计数 + 翻页节奏 + 频闪方法）
│   ├── install-efi.sh            ← 把 EFI 写入 ESP（先备份）
│   └── install-gpu-stack.sh      ← 安装 PhxAccel + 启动脚本 + 星耀14Bar + NVMTLDriver + AuxKC
├── Docs/                         ← 每个子系统的原理、验证、回滚文档（01–19；17=内核栈/白屏修复，18=归属与功劳矩阵，19=GitHub 机制）
├── LICENSES/                     ← 各许可证全文
└── scripts/macos/                ← switch_metal_driver.sh 等上游适配脚本
```

---

## 4. 从零安装（简要步骤）

> 详细说明见 [Docs/02-EFI与OpenCore说明.md](Docs/02-EFI与OpenCore说明.md) 与 [Docs/10-验证与回滚.md](Docs/10-验证与回滚.md)。**先备份 ESP-MAC 与现有系统。**

1. **准备 EFI**
   - 复制 `EFI/` 到你的 ESP 分区（本机为 `/dev/disk0s5`，卷名 `ESP-MAC`）。
   - 编辑 `EFI/OC/config.plist` → `PlatformInfo → Generic`：
     - `SystemProductName = MacBookPro16,1`
     - `SystemSerialNumber` / `MLB`：用 GenSMBIOS 等工具生成自己的 MacBookPro16,1 三码（不要用别人的、不要用本仓库占位符）。
     - `SystemUUID`：生成新的 UUID（不要全零）。
     - `ROM`：设为 **Wi-Fi 网卡的硬件 MAC**（`networksetup -getmacaddress Wi-Fi`，6 字节），不要用 `ifconfig en0` 里的私有地址。
   - 或直接运行：`sudo bash Tools/install-efi.sh /dev/disk0s5`（脚本会拒绝占位符配置并先备份原 EFI）。
2. **安装系统层 GPU 栈**（需已进入 macOS）
   - `sudo bash Tools/install-gpu-stack.sh`
   - 它会：备份并安装 `Components/PhxAccel.kext` → `/Library/Extensions/`；把 `phxboot.sh` 等放入 `/Users/Shared/gpu/`；安装 LaunchDaemons；安装 `星耀14Bar` 到 `/Applications/WujieBar.app` 与登录自启；把 `NVMTLDriver` M9E 放到 `PhxGPU/Native/` 并重链 `/Library/GPUBundles/NVMTLDriver.bundle`；运行 `kinst.sh` 重建 AuxKC；写 `nvram phxfb-boot=1`。
   - 新版 `phxcppcd.sh` 在 `ctl/vcn` 缺失时默认写入 `decode`（仅硬解，规避并发卡死）；如已有 `ctl/vcn` 文件则保持你的设置。
   - **v1.3 内核栈**：`sudo bash Patches/sched-b79/install_sched_b79.sh /path/to/lhdswl-upstream`（会换 EFI `PhxBringup` B79 / `PhxS0ix` v22.3、插入 `config.plist` 条目、升 NVMTL v62、写 `ctl/irq-fence=1` 等；详见 [Docs/17](Docs/17-内核栈升级与锁屏白屏修复.md)）。
3. **重启**
   - 首次启动后**等待 90–120 秒**（`/var/db/phxboot.pending` 消失）再重启/睡眠；这是 `phxboot.sh` 的安全保护期。
   - 如果黑屏/掉驱动：`phxboot.sh` 有熔断与自愈（见 [Docs/10-验证与回滚.md](Docs/10-验证与回滚.md)）。
4. **验证**
   - 双击 `Tools/verify-system.command`（全部项目一键检查）。
   - 双击 `Tools/verify-120hz-deep.command`（输入密码，硬件 OTG0 帧计数 + 翻页节奏 + 频闪拍摄方法）。
5. **可选：原生 Metal / VCN / 优化脚本**
   - 本机已包含在 `Components/` 与 EFI 中；如需重装或回滚，参考 `Patches/wujie-optimizations/` 与 [Docs/03-显卡与无界补丁优化.md](Docs/03-显卡与无界补丁优化.md)。

---

## 5. 本机实测数据（2026-12-27，macOS 26.6.2 25G83）

```text
ioreg PhxAMDFB:
  PhxFBRefreshMilliHz = 120000
  PhxFBHTotal = 3080
  PhxFBVTotal = 1920
  PhxFBDualRefreshEnabled = Yes
  PhxFBHiResModeFlag = Yes
system_profiler SPDisplaysDataType:
  Resolution: 2880 x 1800
  UI Looks like: 1440 x 900 @ 120.00Hz
modeprobe:
  2880x1800 px (UI 1440x900), CGDisplayModeGetRefreshRate=120.000 Hz
  NSScreen.maximumFramesPerSecond=119~120
vblrate:   ~119.6–120.0 Hz (interval ≈ 8.34 ms)
laprobe:   link=120.0 Hz  commit=120.0/s  refreshPeriod=8.33 ms
翻页计数:  laprobe 10 秒期间实际翻页约 120 帧/秒，gap1（单刷新周期间隔）占 96%
硬件 OTG0: sudo otgrate 5 → 599 frames / 5.000 s = 119.789 Hz（H_TOTAL=3080, V_TOTAL=1920, blank 120,
           HUBP/OPTC/STEER/DIG 全 0，DPCD 77 77 01）→ RESULT: PASS
亮度:      DPCD 0x320 毫尼特随滑块变化（0..400000），0x326/0x32A 回读面板值
Wi-Fi:     ForbiddenItlwm 0.8.0 / BuildCheck=verified / awdl0 & llw0 UP
隔空投送:  BTLEAdvVerifyLookupMatch=1 / EventPipes=1 / ITLAWDLSchedStatus=on
蓝牙:      IntelBluetoothFirmware 2.5.3 + BlueToolFixup 2.7.2，控制器 On
```

> 说明：之前另一轮 120Hz 尝试（运行时/开机钩子切 V_TOTAL）在最小化窗口时出现过整机冻结；根因是切换发生在 `PhxAMDFB::start()` 之后，驱动仍按 60Hz 上报模式导致软硬节拍错位。本仓库版本把切换放进 `start()` 内、`measureRefresh()` 之前，开机即 120Hz 上报，实测翻页节奏与面板扫描一致。复盘见 [Docs/04-120Hz原生刷新率.md](Docs/04-120Hz原生刷新率.md)。

调频 / 零拷贝 / VCN 实测（2026-12-27，电池，详见 [Docs/11](Docs/11-调频与零拷贝实测报告.md)）：

```text
CPU EPP:  epp 255 → 0.969s / 6.61 Gops/s / 峰值 APU 15101mW；epp 0 → 0.691s / 9.26 Gops/s / 22226mW
CPU Boost: 单线程开 0.542–0.550s（0.73–0.74 Gops/s）vs 关 0.679–0.697s（0.58 Gops/s，约 +26%）
GPU cap:  silent 800MHz / 695.5 GFLOPS；auto & eco 1200MHz / 1041.1 GFLOPS；max 2600MHz / 1646.2 GFLOPS
零拷贝:   关 → 3s 内 zc_flips 增量 0；开 → +362（约 120.7fps）、平均 13µs、faults=0
VCN:      decode 模式 4K AV1 10bit 硬解 300 帧 2.833s；并发转码 60 帧成功（硬解走 VCN + 编码软件回退）、stuck=0
          full 模式同一并发转码 → 立刻 stuck=1、MMHUB fault status=0x00e43b5d、输出 0 字节（已复现）
GFXOFF:   开关与 SMU 握手有效（allows/wakes 各约 550 次）；120Hz 桌面常驻负载下 busy=99%，未观察到空闲 state=1
```

---

## 6. 回滚速查

| 场景 | 做法 |
|---|---|
| 保留新驱动但回到固件 60Hz | `nvram boot-args="$(nvram boot-args | sed 's/$/ -phxvtotal120off/')"` 后重启 |
| 完全关闭 PhxAMDFB（回固件帧缓冲） | `sudo touch /Users/Shared/gpu/phxboot-off && sudo nvram -d phxfb-boot && sudo reboot`（或启动参数 `-phxfboff`） |
| 恢复旧 PhxAccel | `sudo cp -Rp /Users/Shared/gpu/backup-pre-repo-install-*/PhxAccel.kext /Library/Extensions/PhxAccel.kext && sudo /Users/Shared/gpu/kinst.sh`（备份目录名按实际时间戳） |
| 回滚 HiDPI / 分辨率修复（v1.2） | `sudo bash Patches/hidpi/rollback_hidpi_fix.sh` → 重启（或 boot-args 加 `-phxnodims` 仅关尺寸上报） |
| 回滚内核栈升级（v1.3） | `sudo bash Patches/sched-b79/rollback_sched_b79.sh` → 重启（备份 `/Users/Shared/gpu/backup-pre-sched-v22_3-b79-latest`） |
| 恢复旧 EFI | `install-efi.sh` 的备份在 `/Users/Shared/gpu/backup-efi-*/EFI`，或手动拷回 ESP |
| 回退 NVMTLDriver 到 RADV | `sudo bash scripts/macos/switch_metal_driver.sh --radv` |
| 关闭 PHX_NATIVE_ALLOW_NN | `launchctl unsetenv PHX_NATIVE_ALLOW_NN` 并删除 `~/Library/LaunchAgents/local.phx.allow-nn.plist` |
| 关闭 Wi-Fi/AWDL（回 itlwm+HeliPort） | 用 ESP 备份的 `config.plist.bak-itlwm-*` 恢复，启用 itlwm、禁用 ForbiddenItlwm/BTLEAdvFixup 并去掉 `-btleadv` |
| VCN 恢复硬编（注意并发风险） | `echo full > /Users/Shared/gpu/ctl/vcn`（删除 `phxva-no-enc`；避免同时硬解+硬编） |
| VCN 回到仅硬解（推荐） | `echo decode > /Users/Shared/gpu/ctl/vcn`（生成 `phxva-no-enc`，约 2 秒生效） |
| VCN 暂停（纯软解） | `echo off > /Users/Shared/gpu/ctl/vcn`（生成 `phxva-off`） |
| 回退原版 WujieBar | 恢复 `/Applications/.WujieBar.app.orig`（或备份 `WujieBar.app.old`）到 `/Applications/WujieBar.app`；不推荐（原版含无效 S0i3/60Hz 菜单） |
| 关闭 GFXOFF / 零拷贝 | `echo 0 > /Users/Shared/gpu/ctl/gfxoff` / `echo 0 > /Users/Shared/gpu/ctl/zerocopy` |

更完整的回滚与验证见 [Docs/10-验证与回滚.md](Docs/10-验证与回滚.md)。

---

## 7. 来源与致谢

本整合包站在以下开源项目肩上（详见 [NOTICE.md](NOTICE.md) 与 [LICENSES/](LICENSES/)）：

- **[lhdswl/mechrevo-wujie14-macos-tahoe](https://github.com/lhdswl/mechrevo-wujie14-macos-tahoe)**（同机型上游）— 无界/星耀 14 的 PhxBringup / PhxAccel / PhxNativeMetal / VCN / 脚本基础；本仓库的 PhxAccel 在其 `phxfb_wujie14.cpp` 上叠加了 **120Hz 原生切换**与 **DPCD 亮度/probe** 补丁；v1.3 的 **B79 / PhxS0ix v22.3 / NVMTL v62 / phxcppcd（9cf7cda）**、v1.4 的 **B85 / PhxS0ix v22.7 / NVMTL v79 / VCN 新解码插件 / phxcppcd（ecebbb5）**、**300×190 mm HiDPI（`d20ee21`，Issue #4）**、**Issue #3 零拷贝 OTG 锁与 Gamma LUT/DRR** 全部来自该仓库；星耀14Bar 2.0 基于其 `apps/WujieBar` 移植。逐项归属与功劳见 [Docs/18](Docs/18-项目归属与贡献矩阵.md)。
- **[luuumi-dev/nullarc](https://github.com/luuumi-dev/nullarc)** 与 **[QiRanChenk/nullarc](https://github.com/QiRanChenk/nullarc)** — PhxBringup、PhxAccel 架构与构建骨架。
- **NullMoth Systems — [nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver)** — `PhxAccel` / `NVMTLDriver` 基础（PolyForm Noncommercial 1.0.0）。
- **[retropineaple/ForbiddenItlwm](https://github.com/retropineaple/ForbiddenItlwm)** — Intel AX211 原生 Wi-Fi + AWDL 隔空投送 + `BTLEAdvFixup`（GPL-2.0）；本仓库附带了 **25G83（26.6.2）本地适配补丁文件**。
- **Acidanthera** — OpenCore、Lilu、VirtualSMC、AppleALC、RestrictEvents、AMFIPass、BrightnessKeys、BlueToolFixup、VoodooPS2 等。
- **zxystd** — IntelBluetoothFirmware（及旧 itlwm 回退）、**VoodooI2C**、**RealtekRTL8111**、**ECEnabler**、**SMCBatteryManager**、**SimpleHDA** 等。
- **miluSam / nullarc PR #72** — 120Hz 详细时序与 reprobe 思路（本仓库最终采用驱动内 V_TOTAL 减半方案，未使用其 2ppc 重训路线）。

### 7.1 GPU 驱动栈出处（版本 / 来源项目）

| 组件（本仓库或系统层） | 版本 / UUID | 来源项目 | 署名 / 许可 |
|---|---|---|---|
| `EFI/OC/Kexts/PhxBringup.kext` | **B85** `C23E3623…`（v1.3 为 B79 `8BA4FC6A…`） | [lhdswl/mechrevo-wujie14-macos-tahoe](https://github.com/lhdswl/mechrevo-wujie14-macos-tahoe) `ecebbb5`（基础来自 [luuumi-dev/nullarc](https://github.com/luuumi-dev/nullarc)） | lhdswl；MIT / GPL-2.0（可选） |
| `EFI/OC/Kexts/PhxS0ix.kext` | **v22.7.0** `50E31010…`（v1.3 为 v22.3.0 `2CAA653D…`） | lhdswl `ecebbb5`（PhxCLPC + pmChooseCPU + 虚拟 E-Core 6P+2E；基础 `nullarc`） | lhdswl；MIT / GPL-2.0（可选） |
| `EFI/OC/Kexts/PhxCPPC.kext` | 1.0.3 `DC01E5A8…` | `nullarc` 体系 / lhdswl | MIT / GPL-2.0（可选） |
| `/Library/GPUBundles/NVMTLDriver.bundle`（系统层 v1.4；仓库 `Components/` 快照同步） | **v79** `4BF6DDCC…` | **lhdswl** PhxNativeMetal（零 Vulkan）；基础 [nullmoth/nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver) + `nullarc` + [air-to-nir](https://github.com/UniXNU) + 静态链接 Mesa | **PolyForm Noncommercial 1.0.0**（NullMoth Systems）+ BSD-2-Clause-Patent + MIT |
| `Components/PhxAccel.kext`（+ `Patches/phxaccel-merged/phxfb_wujie14.cpp` 合并源码；历史 v1.2 源码在 `Patches/hidpi/`） | **合并版** `51CB6927…`（v1.2 为 `B36D8116…`） | 本仓库**源码级三方合并**：上游 `ecebbb5`（Issue #3 OTG 锁/power-dirty 重装 CTX15、Gamma LUT v2、DRR 默认关、Issue #4/#5）+ 本仓库 120Hz / DPCD 亮度 / 关机灭背光 / 300×190 mm；基础 `nullmoth/nvidia-macos-driver` + `nullarc` | **PolyForm Noncommercial 1.0.0** + 本仓库 MIT |
| `phxboot.sh` / `full.sh` / `phxcppcd.sh`（`/Users/Shared/gpu/`） | 上游 `ecebbb5`（v1.3 为 `9cf7cda`）+ 本仓库 phxcppcd **2 处安全门控**（S0i3 opt-in、零拷贝冷启动熔断，见 `Patches/sched-ecebbb5/`） | lhdswl（基础 `nullarc` 运行时脚本） | MIT |
| `Components/phxva/`（VCN 解码插件） | `8DF31570…` / `560219AE…` / AV1 decoder | lhdswl `ecebbb5`（VCN 4.0.2 + Zero-Copy v2.1） | MIT；本机默认 `ctl/vcn=decode` |
| `Components/xingyao14bar-2.0/`（星耀14Bar 2.0） | 2.0.0 `com.xingyao14.xingyaobar` | 基于上游 `apps/WujieBar`（lhdswl）移植定制 | MIT（上游衍生） |

> 逐项“谁修的、功劳归谁”的完整表见 [Docs/18](Docs/18-项目归属与贡献矩阵.md)；许可证全文见 [LICENSES/](LICENSES/) 与 [NOTICE.md](NOTICE.md)。

---

## 8. 许可证

- 本仓库**原创的文档、脚本、补丁**：MIT（或由你选择 GPL-2.0-only），见 [LICENSE](LICENSE)。
- `PhxAccel` / `NVMTLDriver` 等衍生自 NullMoth/nullarc 的部分：**PolyForm Noncommercial 1.0.0**（仅限非商业用途），必须保留 `LICENSES/PolyForm-Noncommercial-1.0.0.txt` 与 `NOTICE.md` 中的 Required Notice。
- `ForbiddenItlwm` / `BTLEAdvFixup`：GPL-2.0（见 `Patches/wifi-airdrop/LICENSE-ForbiddenItlwm-GPL2.txt`）。
- AMD 微码：AMD Redistributable Firmware License（`LICENSES/LICENSE.amdgpu.txt`，仅二进制再分发）。
- 其余第三方 kext 遵循各自上游许可证（见 `NOTICE.md`）。

**商业用途请注意**：包含 PolyForm Noncommercial 组件的整包不得用于商业分发/商业产品；如需商业使用请自行替换为合规组件或联系相应作者。

---

## 9. 版本与下载

- 当前版本：**v1.5**（2027-01-02）—— 见 [CHANGELOG.md](CHANGELOG.md)；发布包与源码快照见 [Releases](https://github.com/yuyufeimike-commits/MECHREVO-Xingyao14-255-780M-macOS-Tahoe-Hackintosh/releases)。
- 历史：v1.0（首个整合发布）→ v1.1（星耀14Bar 定制 + VCN decode-only）→ v1.2（AC 功耗墙 + ALC256 耳机孔 + S4 部署 + 内屏 HiDPI）→ v1.3（B79 + PhxS0ix v22.3 + NVMTL v62 修复锁屏白屏 / CLPC+chooseCPU）→ v1.4（macOS 26.7.3/25G342 原地升级 + 上游 ecebbb5 全栈：B85/v22.7/v79 + 合并版 PhxAccel + 星耀14Bar 2.0）→ **v1.5（5 档 RSMU 功耗墙 6/8/10/15/28W + 超省电续航三档 + 开机加速序列 + daemon 自愈 + 星耀14Bar 2.1 + 关闭 S4 休眠）**。
- 安装与回滚按功能分脚本：`Tools/install-efi.sh`、`Tools/install-gpu-stack.sh`、`Patches/hidpi/`、`Patches/sched-b79/`；验证用 `Tools/verify-system.command` 或各 `Patches/*/verify-*.sh`。
