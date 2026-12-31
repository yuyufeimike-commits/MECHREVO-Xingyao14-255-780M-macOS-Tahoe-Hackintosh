# 22 · macOS 26.7.3 升级与上游作者栈移植（2026-12-31）

> v1.4 主题：系统 26.6.2 (25G83) → **26.7.3 (25G342)**，内核栈整体切换到上游 [`lhdswl/mechrevo-wujie14-macos-tahoe`](https://github.com/lhdswl/mechrevo-wujie14-macos-tahoe) `main @ ecebbb5` 在 25G342 上验收的最新版本，并把本机差异化成果以**源码级合并**方式保留。

## 1. 为什么升 26.7.3

- 上游 `ecebbb5` 全部证据（B85 / PhxS0ix v22.7 / NVMTL v79 / VCN 新插件）都以 **26.7.3 (25G342)** 为验收基线；留在 26.6.2 等于在错误基线上验证。
- 本机 27 条 OpenCore 内核补丁与上游 26.7.3 配置逐条一致；`ForbiddenItlwm 0.8.0-alpha.2` + `BTLEAdvFixup 0.9.15` 的构建表已含 25G342，**Wi-Fi/AirDrop 无需重做**。
- 安装方式：**完整安装器原地升级**（D 盘镜像内 `Install macOS Tahoe.app`，`.IAPhysicalMedia` 核验 26.7.3/25G342、SharedSupport 17,957,880 KiB 与 Apple 完整安装器一致），**不用**系统设置推送的 26.7.5 OTA。升级前移除 boot-args `-btleadv`、追加 `-lilubetaall`，升级稳定后再恢复。

## 2. 升级副作用与修复（实录）

| 问题 | 根因 | 修复 |
|---|---|---|
| 升级后驱动丢失、回落 GOP 2880×1800 1x、WindowServer 三连崩 | 26.7.3 更新替换 `CoreTypes.bundle`，Data 卷 `PhxGPU/` 整个消失，NVMTL/VCN 软链悬空；`phxboot.sh` M2 保护删 `phxboot-m2`/`phxfb-boot` | 从升级前备份恢复 PhxGPU 插件 → 重建 `phxboot-m2` → `nvram phxfb-boot=1` → 重启恢复 HiDPI |
| AuxKC 发布失败（`mv` 报 restricted） | 26.7.3 的 `AuxiliaryKernelExtensions.kc` 带 `restricted` 标志 | `chflags norestricted` 后发布；已修补 `kinst.sh`（发布前清标志），以后重建不再卡 |
| 分辨率恢复但只有 60Hz | 驱动实测 OTG0 120Hz 正常；26.7.3 把 WindowServer 保存模式改成 60Hz | `CGBeginDisplayConfiguration` + `CGConfigureDisplayWithDisplayMode(kCGConfigurePermanently)` 持久设回 2880×1800 像素 / 1440×900 UI @120Hz |

## 3. 当前内核栈（对齐上游 ecebbb5）

| 组件 | 版本 / UUID | 说明 |
|---|---|---|
| PhxBringup | **B85** `C23E3623-…` | 4,096 张非连续 4K 页表、VMID 池隔离、Race-to-Idle mode3、10ms GFXOFF 快速释放 + 防抖；接受 `1002:1900`、UMA 运行时探测 |
| PhxS0ix | **v22.7.0** `50E31010-…` | PhxCLPC（AC EPP 32/96/176/224，电池 48/136/184/192、`idle_epp=-1` 零 WRMSR）、`pmChooseCPU` 优选核、**v22.7 虚拟 E-Core 6P+2E**、电池 V/f 膝点 |
| PhxAccel | **合并版** `51CB6927-…`（本仓库构建） | 上游 ecebbb5（Issue #3 OTG 锁 + power-dirty CTX15 重装、Gamma LUT v2、DRR v2 默认关、Issue #4/#5）**+ 本机保留**：120Hz V_TOTAL、DPCD 0x320–0x323 OLED 亮度、300×190mm HiDPI、`systemWillShutdown` 关机灭背光。源码 `Patches/phxaccel-merged/` |
| NVMTLDriver | **v79** `4BF6DDCC-…` | v69–v79 全部上游修复（零 churn 缓存、ImageIO HDR/VFX、异步 DMA、Compute stage_in、zero-lock IOSurface、WindowServer 33-hang 修复） |
| VCN 插件 | 解码三件套 `8DF31570` / `560219AE` / AV1 decoder | 仍 `ctl/vcn=decode` + `phxva-no-enc`（本机硬解+硬编并发卡死未解除） |
| phxcppcd | 上游 `ecebbb5` 版 + **2 处本机安全门控** | ① `ctl/sleep-mode` 不存在不改 S0i3/pmset（本机无 `EC0.ECS3`，继续 S4 + `PhxSleepPolicy`，`hibernatemode=25`）；② 零拷贝冷启动 100s 门控 + fault 熔断重试（Docs/20）。见 `Patches/sched-ecebbb5/` |

## 4. 上游调度 vs 本机旧调度（结论）

上游 v22.7 在 **XNU `pmDispatch` 内核钩子**（`pmChooseCPU +0xB8`、`pmThreadTellUrgency +0xC8`、`pmActiveRTThreads +0xD0`、`pmThreadGoingOffCore +0xE0`）做每线程 QoS 五档 EPP、优选核、CC6 聚核，比本机旧版“用户态 2 秒轮询六态状态机”更接近苹果 XCPM/CLPC 模型，离电续航证据更强（上游电池 A/B +36.7%）。**已停用本机旧调度**（旧 WujieBar 1.3.6 与其三档功耗墙），改用作者默认策略；旧版成果保留在 `Components/xingyao14bar/`（1.3.6）与 `Patches/power-tiers/`，未删除。

## 5. 星耀14Bar 2.0（XingyaoBar）

基于上游 `apps/WujieBar @ ecebbb5` 移植（`Components/xingyao14bar-2.0/`）：保留遥测卡、6 项体检+一键修复、三档场景预设、CLPC/优选核/虚拟 E-Core、GFXOFF/race、120/60Hz+电池自动刷新、零拷贝、Gamma LUT 状态、VCN 观察与 decode 模式；**删除**本机不适用项（S0i3 睡眠、外接屏刷新率/亮度、硬件 DRR、软件 ProMotion、pmwatch）；S0i3 体检替换为**内屏 1440×900 HiDPI@120Hz 体检**；品牌全面改为星耀14（图标/BundleID `com.xingyao14.xingyaobar`）。

## 6. 升级后验收（12-31 实测）

- `sw_vers` 26.7.3 / 25G342；`kmutil showloaded` 全套 Phx 组件在列
- `debug.phxfb_zerocopy=1`、`zc_faults=0`、`zc_flips` 持续增长；`debug.phxvcn=1`
- `pm_mode=3`（race）、`ecore_cnt=2`（6P+2E）、`clpc=2`、`choose_cpu=2`
- 内屏 2880×1800 / 1440×900 UI @120Hz；`hibernatemode=25`（S4 未变）

## 7. 未完成 / 待验证

- 关机/开机白屏是否彻底消除：需完整关机重启验证（日志 `shutdown: blanking panel and draining zero-copy`）
- `-btleadv` 尚未加回（AirDrop 待验证）；DRR、VCN 硬编并发、上游 WujieBar 其余能力未启用
- 功耗墙三档（`Patches/power-tiers/`）当前停用；如需离电极限省电可按需重开 RSMU 三档
