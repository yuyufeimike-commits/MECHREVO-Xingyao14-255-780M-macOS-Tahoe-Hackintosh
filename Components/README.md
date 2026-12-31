# Components 说明

本目录是 **EFI 之外** 需要安装到 macOS 系统层的组件，推荐直接运行 `sudo bash Tools/install-gpu-stack.sh` 自动安装。

| 路径 | 安装位置 | 说明 |
|---|---|---|
| `PhxAccel.kext/` | `/Library/Extensions/PhxAccel.kext` + AuxKC（`kinst.sh`） | 最终版 PhxAccel（v1.2 UUID `B36D8116…`，410,528 B）：`PhxAMDFB` + `NMXAccel`，含 120Hz、DPCD 亮度、probe v2、reprobe、**300×190 mm HiDPI/NativeFlag、快速刷新率测量**（见 Docs/16；v1.1 为 UUID `540D196C…`） |
| `NVMTLDriver.bundle/` | `PhxGPU/Native/NVMTLDriver.bundle`，并让 `/Library/GPUBundles/NVMTLDriver.bundle` 指向它 | 仓库内仍为 v1.1 的 PhxNativeMetal **M9E**（17.7 MB，sha256 `35dae228…031a`）；**v1.3 系统层已用上游 v62（`B0357A13`）**，升级走 `Patches/sched-b79/install_sched_b79.sh`（调上游 `switch_metal_driver.sh --upgrade-ws`），见 Docs/17 |
| `gpu-boot/` | `/Users/Shared/gpu/` | `phxboot.sh`、`kinst.sh`、`full.sh`、`bringup5.sh`、`phxcppcd.sh`（星耀14 定制：默认 `vcn=decode`、VCN 卡死 repair 报需重启；**v1.3 起 phxboot/full 用上游 9cf7cda 版、phxcppcd 用上游 9cf7cda + S0i3 opt-in 修订**）、`verify_native_metal_release.sh`、`phxctl/{mesboot,phxctl,phx_av1}` |
| `xingyao14bar/` | `/Applications/WujieBar.app` + 登录自启 | 定制版 **星耀14Bar 1.1.0**：`WujieBar.swift` 源码、`WujieBar.app`、`build.sh`、说明（删除 S0i3/60Hz/pmwatch，健康检查 6 项，VCN/MMHUB 增强） |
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
