# Patches/sched-ecebbb5 — 上游 ecebbb5 版 phxcppcd + 2 处本机安全门控

来源：上游 [`lhdswl/mechrevo-wujie14-macos-tahoe`](https://github.com/lhdswl/mechrevo-wujie14-macos-tahoe) `main @ ecebbb5` 的 `scripts/macos/phxcppcd.sh`。

本仓库仅做两处修订（其余与上游逐行一致）：

1. **S0i3 睡眠策略 opt-in 门控**：`ctl/sleep-mode` 文件不存在时不进入 S0i3/pmset 分支。星耀14 255 的 DSDT 无 `EC0.ECS3`，硬开 S0i3 有睡死风险；本机继续 S4（`SSDT-S3-FAKE` + `PhxSleepPolicy` + `pmset hibernatemode 25`，见 Docs/15）。
2. **零拷贝冷启动门控**（来自本仓库 Docs/20）：`zc_boot_ready`（开机 100s 且 bringup 完成）+ fault 熔断（相对基线新增 fault 触发关闭、稳定后最多重试 3 次）。

安装位置：`/Users/Shared/gpu/phxcppcd.sh`（root:wheel 755，LaunchDaemon `local.phxcppcd`）。上游新增能力（battery V/f knee、`choose_bg_smt`、`gfxoff_fast`、`tlb_defer`、`race_burst_busy`、热闭环喂 CLPC、DRR/外屏亮度）全部保留。

**2027-01-02 增量（v1.5.1 预发布）**：§12c 重写为**真实限值检测**——每 5 tick 读 `debug.phx_pm_stapm_opn_mw`（PhxBringup E2A0650D 新增 sysctl，暴露 SMU metrics 表的 StapmOpnLimit/StapmCurrentLimit），与期望墙（tier 或 54W/28W profile）偏差 >2000mW 即视为 Fn+X/EC/ALIB 改档 → 立即重申 + `ctl/fnx-detected`。旧的 live-mailbox 启发式已删除（SMN 寄存器为陈旧残留值，不可靠）。需重启加载新 PhxBringup。

**2027-01-03 增量（v1.6 草案）**：§12b 去掉 6/8/10/15/28 固定档，`ctl/power-tier` 改为 `off` 或 6..15 任意整数 W，按锚点连续推导 STAPM/SlowPPT/FastPPT/tau/P3T（W≤10: t14=t16=W, t15=8000+(W-6)*1000, t18=40, t20=W*4000；W>10: t14=W, t16=10000+(W-10)*3000, t15=12000+(W-10)*3600, t18=28, t20=10000+(W-10)*22000）。§12c 期望墙同步：有滑块取 W*1000，无滑块按 rsmu_target 取 AC 54W / DC 28W（off 时跳过检测）。Bar 2.2 用 NSSlider 菜单视图项替代三档按钮；三预设不再清 `power-tier`（滑块为独立维度）。

**2027-01-03 补充**：修复 `auto:dc`/`auto:batt` 映射——daemon 的 `src` 实际值是 `batt` 不是 `dc`，导致 `auto:batt` 落进 `*) rsmu_arg="auto"`（PhxS0ix mode 0 读 EC ERAX 失败返回 -10，sysctl 仍返回 0，等于 no-op），电池下切换/取消滑块墙从未真正重发 DC profile。现 `dc|auto:dc|auto:batt` 统一走 `rsmu_arg="dc"`（内核 mode 2，不读 EC，全量 0x14/0x16/0x15=28000 + 0x18=50 + 0x17=5 + 0x19=100 + 0x20=100000 + 0x12），AC 分支在 54W 覆盖时补齐 `0x18=50 / 0x17=5 / 0x20=150000`，取消滑块后 tau/P3T 也能回默认。实测：电池下 `off` → msg=0x12、ok +8、prof mode=dc 28000mW；`10` → +14（DC profile 8 + tier 6）、live 0x20=40000。
