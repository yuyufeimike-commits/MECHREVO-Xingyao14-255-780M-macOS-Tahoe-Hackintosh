# Components 说明

本目录是 **EFI 之外** 需要安装到 macOS 系统层的组件，推荐直接运行 `sudo bash Tools/install-gpu-stack.sh` 自动安装。

| 路径 | 安装位置 | 说明 |
|---|---|---|
| `PhxAccel.kext/` | `/Library/Extensions/PhxAccel.kext` + AuxKC（`kinst.sh`） | **v1.4 合并版 PhxAccel**（UUID `51CB6927…`，430,288 B）：上游 ecebbb5（Issue #3 OTG 锁/power-dirty 重装 CTX15、Gamma LUT v2、DRR 默认关、Issue #4/#5）+ 本机 120Hz、DPCD 亮度、关机灭背光、300×190 mm HiDPI；源码 `Patches/phxaccel-merged/`（v1.2 `B36D8116…` 源码保留在 `Patches/hidpi/`） |
| `NVMTLDriver.bundle/` | `PhxGPU/Native/NVMTLDriver.bundle`，并让 `/Library/GPUBundles/NVMTLDriver.bundle` 指向它 | **v1.4 已同步上游 v79**（`4BF6DDCC…`，lhdswl ecebbb5，含 v69–v79 全部修复）；v1.3 系统层为 v62（`B0357A13`，见 Docs/17），v1.1 历史快照 M9E 已被 v79 取代 |
| `gpu-boot/` | `/Users/Shared/gpu/` | `phxboot.sh`、`kinst.sh`、`full.sh`、`bringup5.sh`、`phxcppcd.sh`（星耀14 定制：默认 `vcn=decode`、VCN 卡死 repair 报需重启；**v1.3 起 phxboot/full 用上游 9cf7cda 版、phxcppcd 用上游 9cf7cda + S0i3 opt-in 修订**）、`verify_native_metal_release.sh`、`phxctl/{mesboot,phxctl,phx_av1}` |
| `xingyao14bar/` | `/Applications/WujieBar.app` + 登录自启 | 定制版 **星耀14Bar 1.1.0**（迭代至 1.3.6）：`WujieBar.swift` 源码、`WujieBar.app`、`build.sh`、说明（删除 S0i3/60Hz/pmwatch，健康检查 6 项，VCN/MMHUB 增强）；**v1.4 起停用**（保留存档） |
| `xingyao14bar-2.0/` | `/Applications/XingyaoBar.app` + 登录自启 | **v1.5 星耀14Bar 2.1**（2.1.0 build 2）：基于上游 `apps/WujieBar @ ecebbb5` 移植定制（BundleID `com.xingyao14.xingyaobar`）；6W/8W/10W 超省电续航项、库仑计电量、勾选全同步、EPP=CLPC 遥测、LaunchAgent `Interactive + Nice -20`、持久化节流；删除 S0i3/外接屏/DRR/软件 ProMotion/pmwatch |
| `phxva/` | `PhxGPU/`（`PhxVADriver`、`AMDRadeonVADriver2`、`PhxAV1VideoDecoder`） | **v1.4 上游 ecebbb5 VCN 解码插件**（`8DF31570`/`560219AE`/AV1 decoder）；本机保持 `ctl/vcn=decode`（`phxva-no-enc` 门禁），硬编并发卡死未解除 |
| `LaunchDaemons/local.phxboot.plist` | `/Library/LaunchDaemons/` | 开机拉起 `phxboot.sh` |
| `LaunchDaemons/local.phxcppcd.plist` | `/Library/LaunchDaemons/` | 常驻 `phxcppcd.sh`（CPPC/EPP/GPU/GFXOFF/零拷贝/VCN 控制桥） |
| `LaunchAgents/local.phx.allow-nn.plist` | `~/Library/LaunchAgents/` | 登录设置 `PHX_NATIVE_ALLOW_NN=1`（Preview PDF / QQ 条码需要） |
| `LaunchAgents/com.wujie14.wujiebar.plist` | `~/Library/LaunchAgents/` | 登录启动星耀14Bar（`/Applications/WujieBar.app/Contents/MacOS/WujieBar`） |
| `firmware/` | `/Users/Shared/gpu/fw/`、`/Users/Shared/gpu/vcnup/` | linux-firmware 的 780M/VCN/DMCUB 微码（AMD 许可，仅二进制再分发） |

## 关键状态文件

- `/Users/Shared/gpu/phxboot-m2`：允许 PhxAMDFB 接管的“已验证可用”标记（存在才会重新武装 `nvram phxfb-boot=1`）。
- `/Users/Shared/gpu/phxboot-off`：熔断/关闭开关；存在时 `phxboot.sh` 不做任何 GPU 接管。
- `/var/db/phxboot.pending`：本次开机保护期标记；开机后 90–120 秒内消失，消失前不要重启/睡眠。
- `/Users/Shared/gpu/phx-native-windowserver`：WindowServer 使用原生 Metal 的 opt-in 标记。
- `/Users/Shared/gpu/ctl/`：星耀14Bar ↔ `phxcppcd` 免密控制桥（`cppc-mode`、`cppc-boost`、`gfxoff`、`gpu-cap`、`zerocopy`、`vcn`、`repair`、**v1.3 新增** `clpc` / `choose-cpu` / `irq-fence` / `rsmu-auto`）。`ctl/vcn` 缺失时 `phxcppcd` 默认写入 `decode`（仅硬解，规避并发卡死）；`vcn-live` 记录最近一次硬解/硬编信息；`repair-status` 记录一键修复结果。**v1.3 本机推荐值**：`gpu-cap=eco`、`zerocopy=0`、`irq-fence=1`、`clpc=auto`、`choose-cpu=auto`、`cppc-mode=auto`、`rsmu-auto=0`、`vcn=decode`。

## 回滚

见 [Docs/10-验证与回滚.md](../Docs/10-验证与回滚.md)。
