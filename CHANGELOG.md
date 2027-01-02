# CHANGELOG

## v1.5 — 2027-01-02（5 档 RSMU 软件功耗墙 6/8/10/15/28W + 超省电续航三档 + 开机加速序列 + daemon 自愈 + 星耀14Bar 2.1 + 关闭 S4 休眠）

### 新增 / 完成

- **RSMU 软件功耗墙 5 档**（`ctl/power-tier` = 6 / 8 / 10 / 15 / 28W）：daemon 经 `debug.phxs0ix_rsmu_send` 下发 STAPM/SPPT/FPPT/tau/P3T，**在 AC profile 末尾 0x11 电源源通知之后最后写入**（击败 EC/ALIB 把限值重套回 35W 的行为）。实测满载钳位：6W→6.0W、8W→6.0–8.3W、10W→6.6–10.3W。
- **超省电续航三档（Bar 一键）**：🌙 超级省电续航 10W / 🌙❄️ 极限续航 8W / 🌙❄️❄️ 极寒续航 6W = 硬墙 + 白苹果内核 eco 调度（CLPC per-thread QoS EPP、pmChooseCPU 优选核、idle_epp=-1）+ 6 全速核 + 2 深闲 E 核(cap84) + 关睿频 + GPU 800MHz + 深度 C2/CC6 + 60Hz；再点恢复智能均衡。8W 重载实测比 10W 慢 1.78×（墙真实生效），桌面 UI 流畅度无差异（CLPC 按 QoS 保前台）。
- **开机加速序列**（daemon §0b，冷启动一次，boottime 标记）：等 WindowServer 出现 → 满血 5s（FPPT 75W + GPU 2700 + 睿频）→ 均衡 30s（SPL15/SPPT25/FPPT30W + GPU 1200）→ 主循环接管默认档。
- **daemon 自愈**：AC/DC 每 60s 全量重申 profile+54W+tier；发送失败 3 次冷却 10 tick；AC 强制 54W 覆盖（修复电池→AC 热插后 CPU 被压 1.3GHz 的问题）。
- **星耀14Bar 2.1（`com.xingyao14.xingyaobar`）**：库仑计电量（电流积分，绕开 EC RSOC 冻结；冻结或偏差≥4% 显示 ≈NN%(EC表MM%) + 估算剩余时间）；预设/子菜单勾选与 ctl 全同步；遥测 EPP 在 CLPC 接管时显示 `EPP=CLPC(eco)`；LaunchAgent `ProcessType=Interactive` + `Nice=-20` 由 launchd 托管（实测 NI -20 / PRI 37）；UserDefaults 持久化节流（3s→60s/15mAh）；6W/8W/10W 菜单项与互斥勾选。
- **关闭 S4 休眠**：`pmset -a hibernatemode 0 standby 0 autopoweroff 0`；EFI 停用 `SSDT-S3-FAKE.aml` 与 `PhxSleepPolicy.kext`，`HibernateMode=None`、`DiscardHibernateMap=False`；删除 `/var/vm/sleepimage`。
- **功耗遥测与归因**：Bar 主瓦数用 SMU 整芯（PMFW 真值）；实测静置 8–9.9W 来自真实后台（Chrome/Electron/WindowServer），自家组件仅 daemon 2.2% + Bar <1% CPU。

### 发布后修订（仍属 v1.5）

- **Fn+X 功耗墙检测**（daemon §12c）：每 5 tick 读 `debug.phxs0ix_rsmu_stat` live mailbox；发现 EC/ALIB 写回非我们下发的限值（Balance 15W: 0x14/0x15/0x16=15000/30000/25000；Performance 28W: 28000/45000/35000）→ 立刻重申功耗墙并记录 `ctl/fnx-detected`。
- **Bar 电量显示与系统菜单栏电池图标完全同源**（IOPS 系统百分比）；去掉 `≈库仑计`、`EC表` 标注、冻结徽标（EC 原始油量计为硬件真值、系统值为 Apple 平滑迟滞，两者会短暂不同）。
- **功耗分项可加和**：`整芯(ApuPower) = 核(AverageCorePower) + SoC(VDDCR_SOC) + 其它(内存/IO/核显轨)`，修复 17.4+5.3≠30.3 的显示口径问题。
- **Bar 全量遥测审计**：体检第 5 项接受 60Hz（修复用户选 60Hz 时 ⚠️ 常驻误报）；GFXOFF 标签按 PhxBringup 语义（0=关 / 1=可休眠 / 2=活动保持）。

### 上游参考

- 调度/驱动基线仍为上游 [`lhdswl/mechrevo-wujie14-macos-tahoe`](https://github.com/lhdswl/mechrevo-wujie14-macos-tahoe) `main @ ecebbb5`（PhxBringup B85 / PhxS0ix v22.7 / NVMTL v79 / VCN 4.0.2 / phxcppcd / apps/WujieBar）；根上游 [luuumi-dev/nullarc](https://github.com/luuumi-dev/nullarc)、[nullmoth/nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver)（PolyForm NC）、[retropineaple/ForbiddenItlwm](https://github.com/retropineaple/ForbiddenItlwm)。
- v1.5 增量中：功耗墙/开机序列/daemon 自愈/库仑计/休眠拆除/Bar 2.1 定制为**本仓库原创**；CLPC/ecore/chooseCPU/RSMU 邮箱能力来自上游内核。详见 [Docs/23](Docs/23-省电调度与星耀14Bar2.1.md)。

## v1.4 — 2026-12-31（macOS 26.7.3/25G342 原地升级 + 上游 ecebbb5 全栈移植 + 星耀14Bar 2.0 + 关机白屏/功耗墙修复）

### 新增 / 完成

- **macOS 26.6.2 (25G83) → 26.7.3 (25G342) 完整安装器原地升级**：对齐上游 [`lhdswl/mechrevo-wujie14-macos-tahoe`](https://github.com/lhdswl/mechrevo-wujie14-macos-tahoe) `ecebbb5` 的 25G342 验收基线；升级前移除 boot-args `-btleadv`、加 `-lilubetaall`（待验证后加回）。升级副作用与修复见 [Docs/22](Docs/22-macOS26.7.3升级与作者栈移植.md)：CoreTypes.bundle 更新清空 `PhxGPU/` 导致 WindowServer 崩溃回落 GOP（从升级前备份恢复）；26.7.3 AuxKC `restricted` 标志导致 kinst.sh 发布失败（已修补）；WindowServer 保存模式变 60Hz（CG API 持久设回 120Hz）。
- **内核栈切换到上游 `ecebbb5` 最新**（全部为 lhdswl 产物，本仓库负责适配/安装/验证）：`PhxBringup` **B85** `C23E3623`、`PhxS0ix` **v22.7.0** `50E31010`（虚拟 E-Core 6P+2E、电池 V/f 膝点）、`NVMTLDriver` **v79** `4BF6DDCC`、VCN 新解码三件套（保持 `ctl/vcn=decode`）。`phxcppcd` 换上游 ecebbb5 版 + **2 处本机安全门控**（`Patches/sched-ecebbb5/`）：S0i3 opt-in（本机无 `EC0.ECS3`，继续 S4）、零拷贝冷启动 100s 门控 + fault 熔断重试。
- **合并版 PhxAccel `51CB6927`（本仓库源码级三方合并）**：上游 ecebbb5（Issue #3 OTG 锁 + power-dirty CTX15 重装、Gamma LUT v2、DRR v2 默认关、Issue #4/#5）+ 本仓库 120Hz V_TOTAL、DPCD OLED 亮度、`systemWillShutdown` 关机灭背光、300×190mm HiDPI。源码与构建脚本 `Patches/phxaccel-merged/`，产物 `Components/PhxAccel.kext`。
- **关机/开机白屏根因修复（Docs/20）**：DCN 零拷贝写 HUBP 缺 `OTG_MASTER_UPDATE_LOCK` → VMID 撕裂 fault/白屏；`gZcPowerDirty` 跨电源周期重装 CTX15；关机先灭背光再排空零拷贝；`zc_boot_ready` 冷启动门控。
- **功耗墙三档（Docs/21，当前停用保留）**：RSMU 邮箱软件三档 10/15/28W（`Patches/power-tiers/`），实测 10W 满载 8.1–10.2W、15W 满载 15.0W、28W 静置 26–28W。
- **星耀14Bar 2.0（XingyaoBar）**：基于上游 `apps/WujieBar @ ecebbb5` 移植（`Components/xingyao14bar-2.0/`，BundleID `com.xingyao14.xingyaobar`）；保留遥测/体检/预设/CLPC/E-Core/race/120Hz/零拷贝/Gamma/VCN，删除本机不适用项（S0i3、外接屏、DRR、软件 ProMotion、pmwatch），S0i3 体检替换为内屏 120Hz HiDPI 体检。旧星耀14Bar 1.3.6 保留在 `Components/xingyao14bar/`。
- **调度策略**：停用本机旧六态用户态调度，采用上游 v22.7 内核级 CLPC/pmChooseCPU/E-Core（更接近苹果 XCPM 模型，上游电池 A/B +36.7%）；旧成果（功耗墙三档、六态 Bar）全部保留未删。

### 已知未完成 / 待验证（v1.4）

- 关机/开机白屏是否彻底消除待完整关机重启验证；`-btleadv` 未加回（AirDrop 待验证）。
- DRR 默认关闭未启用；VCN 硬编并发未解除（decode-only）；功耗墙三档停用。
- 本仓库 `EFI/OC/Kexts` 已更新 B85/v22.7；`Components/NVMTLDriver.bundle` 已同步 v79。

## v1.3 — 2026-12-29（开机锁屏白屏修复：PhxBringup B79 + PhxS0ix v22.3 + NVMTL v62 + irq-fence MSI；CPU 响应；归属与局限文档）

### 新增 / 完成

- **开机首次锁屏白屏 → ✅ 已修复（2026-12-29 两次重启实测：13:03 / 13:19）**
  - 根因（v1.2 修完分辨率后仍白屏的原因）：**三层版本错配** —— ① GPU 内核栈仍是 `PhxBringup Build 68`（`BFC93CC9`），与已生效的 NVMTL v57 不配套（上游要求 B77+）；② EFI 里有 `PhxS0ix.kext v21.5.0` 但 `config.plist → Kernel → Add` **未启用**，`PhxCLPC`/`pmChooseCPU`/0 µs 升档**从未加载**；③ `debug.phx_irq_fence=0`（250 µs 轮询、5 s fallback），对应日志 `synchronize timed out` / `timed out fence` / `Render callback delayed 2.87–7.85 s`；另 NVMTL v57 缺 v59–v62 的 Blit 死锁 / WindowServer 热路径 / AIR 切片裁剪修复。
  - 修复（对齐上游 [`lhdswl/mechrevo-wujie14-macos-tahoe`](https://github.com/lhdswl/mechrevo-wujie14-macos-tahoe) `main @ 9cf7cda`，**修复功劳归上游 lhdswl；底层架构归 `luuumi-dev/nullarc` / `QiRanChenk/nullarc` / `nullmoth/nvidia-macos-driver`**）：
    - EFI：`PhxBringup.kext` → **Build 79**（`8BA4FC6A-90DB-3108-9775-289127F37F85`）；`PhxS0ix.kext` → **v22.3.0**（`2CAA653D-54FA-33BA-B520-83D9621D0461`，White-Mac Scheduler 2.0：PhxCLPC + pmChooseCPU + 0 µs 瞬时升档 / 1.5 ms 降档滞回 / 电池 CC6 聚拢）；`config.plist` 在 `PhxCPPC` 后新增 `PhxS0ix.kext` 一条（幂等）。
    - GPU 驱动：`NVMTLDriver` v57 `61EF659D` → **v62**（`B0357A13-6D8E-365A-8C8F-29C436759A74`），经上游 `switch_metal_driver.sh --upgrade-ws` 安装；保留 WindowServer 门禁 `/Users/Shared/gpu/phx-native-windowserver`。
    - 运行时：`phxboot.sh` / `full.sh` 换上游 9cf7cda 版；`phxcppcd.sh` 换上游 9cf7cda 版 + **本仓库 1 处修订**（§7 S0i3 睡眠策略 gate 到 `ctl/sleep-mode`，保留 12-28 的 S4 方案，不改 `pmset`）；`ctl/{cppc-mode,clpc,choose-cpu}=auto`、`ctl/rsmu-auto=0`（保留 DPTC 28 W/15 W）、`ctl/irq-fence=1`（B79 硬件 MSI 围栏唤醒，phxcppcd 等 bringup 完成后写入）。
    - **保留未动**：本仓库自编 `Components/PhxAccel.kext` v1.2（`B36D8116`，含 `switchPanelToNative120`——上游 `73BAA08D` 无此逻辑）、`ctl/gpu-cap=eco`、`ctl/zerocopy=0`、`ctl/vcn=decode`。
  - 实测：
    - 13:19 boot：白屏消失；开机显示重配 **0.101 s**（v1.2 为 2.075 s）；首次锁屏 `lockScreenImmediate→animationDidStop` **1.18 s**（13:20:01.874→03.050；此前 13:04 为 2.03 s）；`Render::Server callback delayed` **0**（此前 2.87/1.78/7.85 s）；`synchronize timed out` 22 次（集中在 13:19:28–31 登录前/过渡，约 3 s，不再白屏）、`timed out fence` 3 次；`debug.phx_irq_fence=1`、`irq_stat on=1 active=1 msi=1 irqs=46717 fallbacks=130 missed=4 rearm=4`；`phxs0ix_ready=1`、`clpc=2`、`choose_cpu=2`、`choose_pack=1`、`hold_us=1500`、`clpc_stat max_cb_ns=34914 dedup=88%`；`PhxCLPC` 接管全部 16 CPU；`phx_pm_mode=2 / gfx_max=1200`。
    - 说明：`fallbacks=130` 主要来自开机早期（`irq-fence` 写入之前），不是“从开机起 0 fallback”；热启用后 3 分钟维持 13 未增长。
- **CPU 响应优化（v1.3 起生效，归属同上游 PhxS0ix v22.3）**
  - 开启 `PhxCLPC`（按任务 QoS 调 EPP，AC 下 `debug.phx_cppc_epp=128`）+ `pmChooseCPU`（优选核免 SMT 争用、电池 CC6 核心聚拢）+ 0 µs 瞬时升档 + 1.5 ms 降档滞回；配合 `irq-fence=1` 硬件 MSI 唤醒 GPU 围栏（缩短登录/锁屏过渡等待）。`ctl/cppc-boost=1` 保持。
- **文档与脚本**
  - 新增 [Docs/17](Docs/17-内核栈升级与锁屏白屏修复.md)（问题、归属、实测、用法、局限、回滚）、[Docs/18](Docs/18-项目归属与贡献矩阵.md)（逐驱动/补丁的**来源项目、原作者、主要功劳、本仓库角色、许可矩阵**）、[Docs/19](Docs/19-GitHub协作机制入门.md)（fork / issue / PR / star / release / CI 等机制 + 本项目实操）。
  - 新增 `Patches/sched-b79/`：`install_sched_b79.sh`（参数化上游目录与 EFI 挂载点；幂等；备份）、`rollback_sched_b79.sh`、`verify_after_boot.sh`、`phxcppcd.sh`（上游 9cf7cda + 本地 S0i3 opt-in 修订）、`README.md`。
  - `EFI/OC/Kexts/` 新增 `PhxBringup.kext`（B79）、`PhxS0ix.kext`（v22.3.0）；`EFI/OC/config.plist` 增 `PhxS0ix.kext` 一条；`Components/README.md`、`README.md` 同步。

### 已知未完成 / 局限（v1.3）

- 登录过渡仍有 CA `synchronize timed out` 22 次（约 3 s 窗口，`callback delayed=0`，不白屏）——遗留观察项，未根治。
- 首次锁屏 1.18 s 仍可感知；候选 A/B：`ctl/clpc=sprint` 或 `ctl/cppc-mode="epp 0"`（会关 CLPC），未做。
- 零拷贝本次为 `ctl/zerocopy=0`（A/B 变量），尚未在 B79 下重开 `zerocopy=1` 验证。
- `ctl/gpu-cap=race` 本机不适用（120 Hz 桌面 GPU `busy=99%` → 钉 2.6 GHz / 25 W，抢 CPU boost），保持 `eco`。
- 上游安装脚本 `OC_DEV` 写死 `/dev/disk0s2`；本机 EFI 是 `/dev/disk0s5`（`ESP-MAC`），本仓库脚本已适配。
- 不要用上游 `PhxAccel` `73BAA08D` 替换本机 v1.2（缺 `switchPanelToNative120`，120 Hz 会失效）。
- 许可：`NVMTLDriver` / `PhxAccel` 为 **PolyForm Noncommercial 1.0.0**（仅非商业用途）；`PhxBringup`/`PhxCPPC`/`PhxS0ix` 等为 MIT / GPL-2.0 可选；`air-to-nir` 为 BSD-2-Clause-Patent；Mesa 部分 MIT。
- S4 真实睡眠→唤醒、外接 HDMI/USB-C DP、VCN 硬解+硬编并发（默认 decode-only）未覆盖，同前。

## v1.2 — 2026-12-29（2026-12-28～29 工作整理：AC 适配器与功耗墙 · 耳机孔补丁 · 登录项清理 · S4 休眠待实测 · 内屏 300×190 mm HiDPI）

### 新增 / 完成

- **电源适配器（AC）识别 + DPTC 功耗墙（`SSDT-ALIB.aml` ALIBFIX rev 5）**
  - 根因：固件 `SSDT-1` 的 `ALIB(0x01)` → `A026()` 没有 `Return` → 每 60 s `AE_AML_NO_RETURN_VALUE`，`ACAD._PSR` 失败、`ACDC` 永不更新 → `pmset` 一直 `Battery Power`；EFI 里的 `SSDT-ALIB.aml` 因 `config.plist` 没有 `ALIB → XLIB` rename 而 `AE_ALREADY_EXISTS`，从未生效。
  - 修复：`config.plist → ACPI → Patch` 新增 `ALIB -> XLIB rename`（Find `14 42 5D 'ALIB' 02` → Replace `14 42 5D 'XLIB' 02`，Count 1，TableSignature SSDT）；`ACPI/SSDT-ALIB.aml` 升级为 **rev 5**（OEM `DRIP`/`ALIBFIX`，364 B，源码 `ACPI/SSDT-ALIB.dsl`）。
  - rev 5：Darwin 下 `ALIB(0x01)=Return Zero`；`ALIB(0x0C)` 的 DPTC `MSID 0x05/0x06/0x07` 直调 `\_SB.A018(0x14/0x15/0x16,…)` 写三档（绕过 A032 无返回值路径）：`ALF0==0`（开机默认）一律 Performance **28000/45000/35000 mW**，见到 Performance SPL 请求 `0x6D60` 后置 `ALF0=1` 交还 EC（Fn+X → Balance **15000/30000/25000** ↔ Performance）。
  - 验证：`pmset -g batt = AC Power`、日志 `AE_AML_NO_RETURN_VALUE` 0 条；**Fn+X 实测 15W（16 线程 2.60–2.75 GHz / 12.7–16.9W / 42–43℃）↔ 28W（3.68–3.82 GHz / 23–34W / 52–54℃）**，开机默认 28W。详见 [Docs/13](Docs/13-电源适配器与功耗墙-ALIB.md)。

- **耳机孔修复（Realtek ALC256，kext 层补丁，无启动项）**
  - 更正：本机 codec 是 **Realtek ALC256**（`0x10ec0256`，子系统 `1d05:e005`）；旧文档写的 “Senary SN6140” 是另一台机器的。
  - 根因：layout 21 下 ALC256 的 UAJ 在自动模式，`GET_PIN_SENSE(0x21)` 恒 0 → 只有 `'ispk'` 没有 `'hdpn'`。把 UAJ 切 manual/headset-mode（`0x20:45=0xd089`、`0x20:1b=0x0c4b`、`0x20:06=0x6104`、`0x57:03=0x09a3`、`0x57:05=0x3680`、`0x21` pin ctl `0xc0` + unsol `0x83`）后 sense=0x80000000，AppleHDA 建出 `hdpn`。
  - 实现：`EFI/OC/Kexts/AppleALC.kext/Contents/Info.plist` → `HDAConfigDefault` 中 `CodecID=283902550`、`LayoutID=21` 的条目 `ConfigData` 80→136 B、`WakeConfigData` 16→72 B（追加 14 个 HDA 帧）；`config.plist` boot-args 追加 `alcapplid=21 alcverbs=1`，HDEF DeviceProperties 加 `apple-layout-id=<15000000>`。
  - **移除了 LaunchDaemon `local.alcjack` + `/usr/local/libexec/hpfix/`**（不再有启动项）；**不要**把 `Info.plist` 存成二进制 plist（OpenCore 只认 XML plist，二进制会导致 AppleALC 完全不加载、整机无音频）。
  - 重启验证：AppleALC 1.9.9 加载、无 alcjack 进程；coef 读回一致；`Output Source` 随插拔在 耳机(`0x21 ctl=0xc0`)/内置扬声器(`0x14 ctl=0x40`) 切换，听感用户确认。详见 [Docs/14](Docs/14-耳机孔与第二组扬声器.md)。

- **登录项 / 后台项清理（系统层，不在 EFI 内）**
  - 停用 Adobe Acrobat 的 3 个启动项（`com.adobe.ARMDC.Communicator`、`com.adobe.ARMDC.SMJobBlessHelper` → `/Library/LaunchDaemons/*.plist.disabled`；`com.adobe.ARMDCHelper.*` → `/Library/LaunchAgents/*.plist.disabled`），删除调试残留 `local.logdump`；重启后 `sfltool dumpbtm` 中 adobe/logdump 记录归零。
  - 保留的启动项：`local.phxboot`、`local.phxcppcd`、`local.vcnboot`（GPU 栈），`com.mike.tahoe-dynamic-wallpaper`，`local.phx.allow-nn`，`com.wujie14.wujiebar`。

- **睡眠：S4 休眠方案已部署（⚠️ 未实测）**
  - `EFI/OC/ACPI/SSDT-S3-FAKE.aml`（OEM `STRIX`/`S3FAKE`，Darwin 下伪造 `_S3`）、`EFI/OC/Kexts/PhxSleepPolicy.kext`（1.0.0，`org.nullarc.PhxSleepPolicy`，强制 `kTypeHibernate`）、`config.plist` `HibernateMode=Auto`、`DiscardHibernateMap=true`、Kernel Add 第 2 位插入 `PhxSleepPolicy.kext`、ACPI Add 追加 `SSDT-S3-FAKE.aml`；系统 `pmset hibernatemode 25 standby 0 autopoweroff 0 tcpkeepalive 0 powernap 0`。
  - 状态：开机已加载生效（`ACPI: sleep states S3 S4 S5`、`PMRD: sleep params v2, type 4`、`debug.phxsleep_installed=1`），A1 静态验证 `PASS=17 WARN=1 FAIL=0`；**`kern.hibernatecount=0`，还未做过一次真实睡眠→唤醒**。详见 [Docs/15](Docs/15-睡眠S4方案-已部署待实测.md)。

- **内屏 300×190 mm HiDPI / 登录分辨率修复（✅ 已实测生效，2026-12-29）**
  - 根因（上游 Issue #4）：`PhxAMDFB::getInformationForDisplayMode()` 未填 `imageWidth/imageHeight`、native 模式无 `kDisplayModeNativeFlag`，且缺 `DisplayProductID-717` 覆盖 → 内屏被当成 `unkn/0x717`、72 dpi / 47.2"；登录界面按 2880×1800 @1x 排版，输密码后切 1440×900 @2x 触发 9.78 s 显示重配 + WindowServer 59 次 CA 超时（白屏、窗口 Y=-870）。
  - 修复：`Patches/hidpi/phxfb_wujie14.cpp`（v1.2 最终版）填 `imageWidth/Height=300/190` + native 模式 `kDisplayModeNativeFlag`、发布 `PhxFBPanelDimsMM`、兼容 `3040×1889`/`3080×1920` 时序；`measureRefresh()` 改为边沿同步快速测量（2000 ms → ~108 ms，13 帧 / 108.5 ms → 120.000 Hz）；`getInformationForDisplayMode` 只填尺寸，不含 detailed timing。
  - 配套：安装 `/Library/Displays/.../DisplayVendorID-756e6b6e/DisplayProductID-717`（300×190 mm、9.6 ppmm、IOGFlags=4、2880×1800、17 档 scale-resolutions）；清理 WindowServer plist（系统级 + ByHost）各 6 条残留 1x 2880×1800 单屏条目；EFI `UEFI.Output.UIScale` 0→2；重编 `Components/PhxAccel.kext`（UUID `B36D8116-1769-3B37-ADD3-9926A05F83D7`，410,528 B）。
  - 实测（12-29 12:38 重启）：`PhxFB: modes: HiDPI=1 scaled=1 dualRefresh=1 dims=300x190mm (8 modes)`；`refresh: OTG0 3080x1920 totals, 13 frames in 108529 us -> 120.000 Hz`；登录阶段重配 `12:38:31.931→34.006` = **2.075 s**；锁屏/Installer Progress 窗口 frame=1440×900；`CGDisplayMode` 1440×900 px 2880×1800、`CGDisplayScreenSize` **299.8×189.7 mm** @120.0 Hz。安装/回滚/验证：`Patches/hidpi/{install_hidpi_fix.sh,rollback_hidpi_fix.sh,verify-hidpi.sh}`。详见 [Docs/16](Docs/16-内屏HiDPI与分辨率修复.md)。
  - 环境备注：12-29 排查白屏期间把系统层 `NVMTLDriver.bundle` 升到了上游 v57（M14C，18,295,616 B，UUID `61EF659D…`，需 Build 77+ 配套）；仓库 `Components/NVMTLDriver.bundle` 仍是 v1.1 的 M9E 未替换。

### 已知未完成 / 不启用

- **S4 休眠实测**：未做（见 Docs/15 §4 的前置条件与脚本）；失败可 `sleep-fix/admin/rollback-s4.sh`。
- **第二组扬声器 pin `0x1b`**：曾由 `alcjack` daemon 在外放时开；改成静态 `ConfigData` 后被 SimpleHDA 初始化清零（`0x1b ctl=0`）→ **当前不自动启用**（不影响主喇叭/耳机）。要恢复需改 pin default config 或 layout/Platforms path map（与已回滚的 step5 同风险，未做）。
- **外放音质（发闷/单薄）**：未解决，用户已放弃继续调。失败尝试：step5 把 layout 70 的 IntSpeaker SignalProcessing 搬给 layout 21 → `AppleHDADriver !registered, !matched`、整机无音频（已回滚为原版 AppleALC 二进制 sha `2d5f6ad1…`）；eqMac 1.9.2 试装后已卸载。
- **开机首次锁屏白屏（未解决，12-29 实测仍在）**：分辨率重配降到 2.08 s 后，开机登录过渡仍有 WindowServer CoreAnimation `synchronize timed out` ×11、`timed out fence` 多次、`Render::Server callback delayed` 2.87/1.78/7.85 s；12:40:27 零拷贝 `FAULT TRIP! FAULT_STAT=0x1 FAULT_ADDR=0x0_08000000` 自动回退 SSE（与上游 Issue #3 同签名，现 `debug.phxfb_zerocopy=0`）。内核仍是 PhxBringup Build 68（`phx-build=68`）；下一步升级内核栈 B77/B79 或 `zerocopy-off` A/B。见 Docs/16 §5。
- 其余 v1.1 未完成项不变（外接 HDMI/USB-C DP、GFXOFF 空闲、隔空投送端到端实传等）。

## v1.2a — 2026-12-28（AC 识别修复 / DPTC 功耗墙 / 星耀14Bar 1.2.0 功耗与噪音改版）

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
