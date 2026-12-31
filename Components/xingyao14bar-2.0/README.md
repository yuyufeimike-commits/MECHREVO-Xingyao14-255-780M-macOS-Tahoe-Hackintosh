# 星耀14Bar 2.0（XingyaoBar）

基于上游 `lhdswl/mechrevo-wujie14-macos-tahoe` `apps/WujieBar/WujieBar.swift`（main @ ecebbb5）移植到星耀 14 255（R7 H 255 / Radeon 780M 1002:1900，内屏 Samsung ATNA40HQ01 2880×1800 OLED）。

## 产物
- 应用：`/Applications/XingyaoBar.app`（显示名：星耀14Bar，Bundle ID `com.xingyao14.xingyaobar`，v2.0.0）
- 启动项：`~/Library/LaunchAgents/com.xingyao14.xingyaobar.plist`
- 源码：`XingyaoBar.swift`；构建：`bash build.sh`
- 旧版：`backup-pre-author/old-app/WujieBar.app`（v1.3.6）及旧 LaunchAgent 备份

## 保留（作者能力）
- 实时遥测卡：整芯/核心功耗、780M 频率/温度、VCN 实时解码、电池/功率、显示/CPPC
- 系统驱动体检（6 项）：Metal 原生驱动与旧进程一致性、VCN 硬解、DCN 零拷贝、GPU 内核稳定、内屏 2880×1800 HiDPI@120Hz、Wi-Fi/AirDrop
- 一键修复：repair-all、刷新视频解码进程、重建图标缓存、恢复 Wi-Fi/AirDrop
- 场景预设：超级续航 / 智能均衡 / 满血性能
- 白苹果内核调度：PhxCLPC auto/sprint/eco/遥测/关闭、优选核选择、虚拟 E-Core（6P+2E/7P+1E/2-eco）、后台 E-Core 节能笼
- CPU CPPC：EPP 0–255、睿频
- 780M：GFXOFF、Race-to-Idle/auto/eco/silent/max
- 显示：120Hz/60Hz 手动切换、电池自动 120↔60Hz、DCN 零拷贝、硬件 Gamma LUT 状态
- VCN：实时观察、置顶 HUD、full/decode/off 切换（decode 默认标注推荐）
- 菜单栏样式（功率/电池/温度/核显/VCN/仅图标）、VCN 徽标、开机自启、退出

## 删除（星耀 14 无用/不安全）
- 睡眠模式（PhxS0ix S0i3/shallow/display）：本机无 EC.ECS3/S3，走 S4 + PhxSleepPolicy，S0i3 已安全门控
- 外接显示器刷新率（多屏动态）、HDMI DDC/CI 硬件亮度：本机外接输出未启用（缺 vbios.bin）
- 硬件 ProMotion DRR（48↔120Hz）：本机三星屏未验证 VRR，保留驱动能力但不在 UI 暴露
- 软件 ProMotion（按鼠标空闲 120↔60Hz）：与电池自动刷新重复且属“鼠标空闲判空闲”，删除
- pmwatch 终端监视：本机无对应脚本
- “在终端运行完整硬件自检报告”：依赖上游脚本路径，未适配
- 健康检查的 S0i3 项替换为内屏 2880×1800 HiDPI@120Hz 检查

## 品牌适配
- 菜单栏图标换回星耀四角星+闪电；卡片标题“星耀14 255 · R7 H 255 / Radeon 780M”
- 所有 WujieBar/无界文案改为星耀14Bar/星耀14；应用路径/LaunchAgent/Bundle ID/队列标签全部改为 xingyao
- 后台节能笼排除名单加入 xingyaobar（保留 wujiebar）

## 安装/构建
```bash
cd /Users/mike/RaccoonWork/port-26.7.3/bar-xingyao
bash build.sh                      # 生成 XingyaoBar.app
ditto --norsrc XingyaoBar.app /Applications/XingyaoBar.app
cp com.xingyao14.xingyaobar.plist ~/Library/LaunchAgents/
open -a /Applications/XingyaoBar.app
```
