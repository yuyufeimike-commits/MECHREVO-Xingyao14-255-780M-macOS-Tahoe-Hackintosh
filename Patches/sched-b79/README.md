# Patches/sched-b79 · 内核栈升级（B79 + PhxS0ix v22.3 + NVMTL v62）

2026-12-29 新增（v1.3）。解决“分辨率已修但开机首次锁屏仍白屏 / 锁屏卡 2 s”的根因——三层版本错配（内核 Build 68 × 驱动 v57 × `PhxS0ix` 未启用 × `irq-fence` 未开）。

完整说明见 [Docs/17](../../Docs/17-内核栈升级与锁屏白屏修复.md)，归属见 [Docs/18](../../Docs/18-项目归属与贡献矩阵.md)。

## 文件

| 文件 | 说明 |
|---|---|
| `install_sched_b79.sh` | 安装：备份 → 换 EFI `PhxBringup`/`PhxS0ix` → `config.plist` 插入 `PhxS0ix.kext`（幂等）→ 覆盖 `phxboot.sh`/`full.sh`/`phxcppcd.sh` → 升 NVMTL v62 → 写 `ctl` |
| `rollback_sched_b79.sh` | 回滚到 `/Users/Shared/gpu/backup-pre-sched-v22_3-b79-latest`（或指定目录） |
| `verify_after_boot.sh` | 重启后只读验证（kext UUID、sysctl、CA fence 错误计数、锁屏里程碑） |
| `phxcppcd.sh` | 上游 `lhdswl/... @ 9cf7cda` 版 + 本仓库 1 处修订（S0i3 睡眠策略 gate 到 `ctl/sleep-mode`，保留本机 S4） |

## 用法

```bash
git clone https://github.com/lhdswl/mechrevo-wujie14-macos-tahoe.git upstream
(cd upstream && git checkout 9cf7cda)          # 或更新

sudo diskutil mount /dev/disk0s5               # 星耀14 255 的 EFI 在 disk0s5（卷标 ESP-MAC）
sudo bash Patches/sched-b79/install_sched_b79.sh /path/to/upstream
# 重启
bash Patches/sched-b79/verify_after_boot.sh
```

可选环境变量：`EFI_MOUNT=/Volumes/ESP-MAC`、`EFI_DEV=/dev/disk0s5`。

## 注意

- **保留本仓库的 `Components/PhxAccel.kext` v1.2**（`B36D8116`，含本机 120Hz / DPCD 亮度）；**不要**换成上游 `build-out/ext-display/PhxAccel.kext`（`73BAA08D` 缺 `switchPanelToNative120`，会让 120Hz 失效）。
- 脚本**不碰** `ctl/gpu-cap`（本机保持 `eco`）、`ctl/zerocopy`、`ctl/vcn`。
- `ctl/gpu-cap=race` 在本机不适用（120 Hz 桌面 GPU `busy=99%` → 钉 2.6 GHz、25 W 抢 CPU boost）。
- 回滚后需重启。
