# 120Hz 原生刷新率补丁与工具

详见 [Docs/04-120Hz原生刷新率.md](../../Docs/04-120Hz原生刷新率.md)。

## 文件

| 文件 | 说明 |
|---|---|
| `phxfb_wujie14.cpp` | 最终版 PhxAccel 显示驱动源码（上游最新 + 120Hz V_TOTAL 减半 + DPCD 亮度/probe v2 + reprobe；已移除会破坏 HiDPI 的 detailed timing 补丁） |
| `phxfb_vs_upstream.patch` | 相对上游 `lhdswl/mechrevo-wujie14-macos-tahoe` `scripts/macmini/phxfb_wujie14.cpp` 的 unified diff |
| `tools/otgrate.c` / `bin/otgrate` | 只读硬件验证：读 OTG0 帧计数 10 秒 → Hz，同时打印 H/V totals、管线错误位、DPCD link status（需 sudo） |
| `tools/phxedp120d.c` / `bin/phxedp120d` | 早期运行时 V_TOTAL 切换/验证工具（本机 VTotal 已 1920 时只读测量；也可用于回滚实验） |
| `tools/phxedp_diag2.c` / `bin/phxedp_diag2` | 只读时序/链路/DPCD 诊断（需 sudo） |
| `tools/strobe.m` / `bin/strobe` | 全屏黑白逐帧频闪，配合 iPhone 240fps 慢动作做物理验证 |
| `tools/laprobe.m` / `bin/laprobe` | 左右分屏 120Hz vs 模拟 60Hz 动画 + 帧率统计 |
| `tools/modeprobe.m` / `bin/modeprobe` | 读取主屏模式、刷新率、maxFPS |
| `tools/vblrate.c` / `bin/vblrate` | 测量 CVDisplayLink 回调节拍 |
| `tools/hangwatch.c` / `bin/hangwatch` | 采样 OTG0 帧计数/管线状态/驱动计数器（需 root，历史排错工具） |

## 用法

```bash
sudo Patches/120hz/tools/bin/otgrate 10
Patches/120hz/tools/bin/modeprobe
Patches/120hz/tools/bin/vblrate
Patches/120hz/tools/bin/laprobe 10
Patches/120hz/tools/bin/strobe 15
```

或双击 `Tools/verify-120hz-deep.command` 一键跑完并打印频闪拍摄说明。

## 关闭 120Hz

- 保留新驱动、回到固件 60Hz：boot-args 加 `-phxvtotal120off`。
- 完全回退 PhxAccel：恢复备份 kext + `kinst.sh` + 重启。
