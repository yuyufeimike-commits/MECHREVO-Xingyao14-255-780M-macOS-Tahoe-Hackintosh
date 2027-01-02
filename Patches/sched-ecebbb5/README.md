# Patches/sched-ecebbb5 — 上游 ecebbb5 版 phxcppcd + 2 处本机安全门控

来源：上游 [`lhdswl/mechrevo-wujie14-macos-tahoe`](https://github.com/lhdswl/mechrevo-wujie14-macos-tahoe) `main @ ecebbb5` 的 `scripts/macos/phxcppcd.sh`。

本仓库仅做两处修订（其余与上游逐行一致）：

1. **S0i3 睡眠策略 opt-in 门控**：`ctl/sleep-mode` 文件不存在时不进入 S0i3/pmset 分支。星耀14 255 的 DSDT 无 `EC0.ECS3`，硬开 S0i3 有睡死风险；本机继续 S4（`SSDT-S3-FAKE` + `PhxSleepPolicy` + `pmset hibernatemode 25`，见 Docs/15）。
2. **零拷贝冷启动门控**（来自本仓库 Docs/20）：`zc_boot_ready`（开机 100s 且 bringup 完成）+ fault 熔断（相对基线新增 fault 触发关闭、稳定后最多重试 3 次）。

安装位置：`/Users/Shared/gpu/phxcppcd.sh`（root:wheel 755，LaunchDaemon `local.phxcppcd`）。上游新增能力（battery V/f knee、`choose_bg_smt`、`gfxoff_fast`、`tlb_defer`、`race_burst_busy`、热闭环喂 CLPC、DRR/外屏亮度）全部保留。

**2027-01-02 增量（v1.5.1 预发布）**：§12c 重写为**真实限值检测**——每 5 tick 读 `debug.phx_pm_stapm_opn_mw`（PhxBringup E2A0650D 新增 sysctl，暴露 SMU metrics 表的 StapmOpnLimit/StapmCurrentLimit），与期望墙（tier 或 54W/28W profile）偏差 >2000mW 即视为 Fn+X/EC/ALIB 改档 → 立即重申 + `ctl/fnx-detected`。旧的 live-mailbox 启发式已删除（SMN 寄存器为陈旧残留值，不可靠）。需重启加载新 PhxBringup。
