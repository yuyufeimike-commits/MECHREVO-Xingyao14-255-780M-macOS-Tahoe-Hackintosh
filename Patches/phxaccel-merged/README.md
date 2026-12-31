# Patches/phxaccel-merged — 合并版 PhxAccel 源码与构建脚本

三方合并基线：

- base = 上游 `5fc2e5b` 的 `scripts/macmini/phxfb_wujie14.cpp`（与本地 v1.2 修改前的共同祖先最接近的提交）
- upstream = 上游 `main @ ecebbb5`（Issue #3 OTG 锁/power-dirty CTX15 重装、Gamma LUT v2、DRR v2 默认 opt-in 关闭、Issue #4 面板尺寸、Issue #5 显示管线恢复）
- local = 本仓库 12-31 版（120Hz V_TOTAL、DPCD 0x320–0x323 OLED 亮度、kBlMin/probe 写硬件、`systemWillShutdown` 关机灭背光、300×190mm HiDPI）

5 处冲突全部按代码语义解决（保留双方特性；`phx_zc_sync_policy.h` 两边已一致直接共用）。

产物：`Components/PhxAccel.kext`（UUID `51CB6927-…`，430,288 B，ad-hoc 签名），12-31 已在 26.7.3 (25G342) 真机运行：零拷贝开启、`zc_faults=0`、120Hz HiDPI 正常。

**二次加固版（UUID `E5EBE540-…`，2026-12-31 22:38 运行期 fault 复现后）**：修复 `zcOtgLockLocked` ≤10µs 轮询超时后仍裸写 HUBP 表面寄存器的撕裂窗口（详见 Docs/20 附录）。锁未拿到：`zcFlip` 返回 busy 下一帧重试、`zcHomeSoft` 跳过本次切换；产物在 `port-26.7.3/artifacts/PhxAccel-hardened-E5EBE540.kext`，安装脚本 `port-26.7.3/install_hardened_phxaccel.sh`（含备份 + AuxKC 重建），待下次重启部署。

构建：`bash build.sh`（脚本内自动组装 nullarc 基础树 + 上游 harness 头 + MacKernelSDK）。
