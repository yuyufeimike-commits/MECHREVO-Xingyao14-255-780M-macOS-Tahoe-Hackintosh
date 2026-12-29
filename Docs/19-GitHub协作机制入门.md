# 19 · GitHub 协作机制入门（fork / issue / PR / star / release 都是什么）

> 2026-12-29 新增（v1.3）。面向“想给上游提问题、想让别人看到我们的适配、想同步上游更新”的日常使用，尽量用人话讲清楚。结合本项目举例：上游 `lhdswl/mechrevo-wujie14-macos-tahoe`、根上游 `luuumi-dev/nullarc`、本仓库 `yuyufeimike-commits/MECHREVO-Xingyao14-255-Hackintosh`。

## 1. 一条最短的路径：把东西放到 GitHub 上会发生什么

```
你的电脑                          GitHub 云端
~/.ssh 或 token  ──git push──▶   repository（仓库）
                                 ├── main 分支（提交历史 commits）
                                 ├── issues（问题单）
                                 ├── pull requests（合并请求）
                                 ├── releases（发布包）
                                 └── Actions（自动构建/测试）
```

- **Repository（仓库）**：一个项目文件夹 + 全部历史 + 协作设施。网页上看到的文件列表只是 `main` 分支某一刻的快照。
- **Commit（提交）**：一次快照，带 SHA（如 `9cf7cda`）、作者、时间、说明。**历史不可改写**（改了要 force push，多人协作时很危险）。
- **Branch（分支）**：指向某条提交的可移动标签。`main` 是默认分支；改东西先开分支是惯例（`fix/xxx`、`feat/xxx`）。
- **Tag / Release（标签 / 发布）**：`Tag` 是给某个 commit 起固定名字（如 `v1.2`）；`Release` 是在 tag 上挂说明 + 编译好的二进制附件。**用户下载现成驱动看 Release，不一定要会编译**。

## 2. Clone / Fork / Pull / Push：四个容易混的词

| 词 | 在哪发生 | 是什么 | 类比 |
|---|---|---|---|
| **Clone（克隆）** | 本地 | `git clone <url>` 把整个仓库（含历史）复制到本地 | 把整本书复印回家 |
| **Fork（派生）** | GitHub 云端 | 在**你的账号**下创建一份上游仓库的副本（带“forked from …”标记），可以随便改、不影响原仓库 | 在图书馆登记一本“我的修订版” |
| **Pull（拉取）** | 本地 | `git pull` = fetch（取回远端新提交）+ merge（并入当前分支） | 把别人的修订页夹进你的书 |
| **Push（推送）** | 云端 | `git push` 把本地提交传到你的 GitHub 仓库 | 把你改好的页交给图书馆上架 |

补充：
- **Fork ≠ Clone**：Fork 是在 GitHub 上建立“你的仓库”；Clone 是把它下载到本机。通常流程是：**Fork → Clone 你自己的 fork → 改 → Push → 向上游发 Pull Request**。
- **Remote / origin / upstream**：`origin` 默认指你 clone 的那个地址（一般是你的 fork）；`upstream` 是大家约定俗成的名字，指原仓库。同步上游：
  ```bash
  git remote add upstream https://github.com/lhdswl/mechrevo-wujie14-macos-tahoe.git
  git fetch upstream
  git checkout main
  git merge upstream/main        # 或 rebase
  git push origin main
  ```
- **Fork 数**只是“多少人建了副本”，不代表贡献；**Star 数**是“多少人觉得有用/收藏”，是一种点赞；**Watch** 是“有新 issue/PR 时通知我”。

## 3. Issue（问题单）：报告 bug / 提需求 / 提问

- 每个 Issue 有编号（如 `#4`）、标题、正文、标签（`bug` / `enhancement` / `question`）、指派人、里程碑，以及**评论区**。
- **开 Issue** 就是公开说“这里有问题/我想要这个”。好的 Issue 一般包含：环境（机型、系统版本、驱动版本/UUID）、复现步骤、预期 vs 实际、日志（`log show` 片段、`sysctl` 输出）、已经试过什么。
- **关闭 Issue** 有两种：`closed as completed`（修好了）或 `closed as not planned`（不修/无法复现）；提交修复的 commit/PR 里写 `Fixes #4` 或 `Closes #4`，合并后会自动关闭。
- **本项目的用法**：
  - `lhdswl/...` 的 **Issue #3**（零拷贝 `FAULT_ADDR=0x0_08000000`）和 **Issue #4**（300×190 mm / 登录分辨率）就是别人报的问题单；我们的 v1.2 / v1.3 修复正好对应它们。
  - 你自己遇到新问题，先**搜现有 Issue** 再开新的；给上游报问题时附上“星耀14 255 + H 255 / 780M + 驱动版本”的差异，别只贴“不能用”。

## 4. Pull Request（PR，合并请求）：改别人的代码怎么被接收

PR 不是“请求拉代码”，而是**“请把我的分支合并进你的分支”**：

```
上游 main ──┬── (你的 fork) 新分支 fix/xxx ── commit A ── commit B
            │                                          │
            │                         GitHub 上 "Compare & pull request"
            ▼                                          ▼
        上游 main ◀────── 审核通过后 Merge ◀──── PR #12（讨论 + 代码差异 + CI 结果）
```

- **PR 页面**里有：Conversation（讨论）、Commits（提交）、Checks（自动测试/编译结果）、Files changed（逐行 diff，可评论某一行）。
- **合并方式**（点 Merge 时选）：
  - `Create a merge commit`：保留分支历史，生成一个合并提交（默认，最忠实）。
  - `Squash and merge`：把多个 commit 压成一个（历史干净，适合小修）。
  - `Rebase and merge`：把提交逐个搬到目标分支上，不产生合并提交（线性历史）。
- **Draft PR**：还没写完先开成草稿，避免别人以为可以合并。
- **Review / Approve / Request changes**：维护者审阅，可以批准或要求修改；`CODEOWNERS` 可指定某些目录必须由谁审。
- **Merge conflict（冲突）**：你的分支和上游改了同一行，Git 不知道怎么合，需要人工选；PR 页面会显示冲突，需要本地 `git pull upstream main` 解决后再推送。
- **本项目的用法**：把星耀14 的修复回馈上游时，建议**小步、一个修复一个 PR**（例如“ALC256 headset fix for Xingyao14 255”），并在描述里写清与无界14 的硬件差异和验证日志。

## 5. 围绕代码的其它常见机制

| 名词 | 含义 | 一句话用法 |
|---|---|---|
| **README.md** | 仓库首页说明 | 别人先看它；写清这是什么、怎么装、局限 |
| **LICENSE / NOTICE / LICENSES/** | 许可与第三方声明 | 没有 LICENSE 默认“保留所有权利”，别人不能合法使用；**本仓库部分组件是 PolyForm Noncommercial，不能商用** |
| **CONTRIBUTING.md** | 贡献指南 | 提 PR 前看它（分支命名、提交信息格式、测试要求） |
| **CODE_OF_CONDUCT.md** | 行为准则 | 社区文明规范 |
| **Wiki / Discussions** | 文档区 / 论坛区 | 长篇文档放 Wiki，开放式讨论放 Discussions（区别于 Issue 的“具体任务”） |
| **Projects / Milestones** | 看板 / 里程碑 | 排期与进度管理（如“v1.3 待办”） |
| **Labels** | 标签 | `bug`、`enhancement`、`good first issue`、`help wanted`、`wontfix` |
| **Assignees / Reviewers** | 指派负责人 / 审阅人 | 谁在处理、谁在审 |
| **Reactions** | 表情回应（👍🎉❤️） | 表示赞同，不用刷“+1” |
| **Actions / CI** | `.github/workflows/*.yml` 自动流程 | 每次 push/PR 自动编译、跑测试、发 Release |
| **Pages** | GitHub 托管的静态网站 | 项目主页/文档站 |
| **Gist** | 单文件/片段分享 | 贴长日志、小脚本（不适合放整个仓库） |
| **Submodule / LFS** | 子模块 / 大文件存储 | 引用别的仓库；存大二进制（模型、固件） |
| **Security Advisories / Dependabot** | 安全公告 / 依赖升级机器人 | 依赖有漏洞时自动提 PR |
| **Sponsor / Funding** | 赞助按钮 | 给作者打钱（自愿） |
| **CLA / DCO** | 贡献者许可协议 / 签署声明 | 大项目要求你确认代码版权/有权提交 |
| **CHANGELOG.md** | 变更记录 | 本仓库按版本记录修了什么、没修什么、局限 |
| **`.gitignore`** | 忽略规则 | 不提交构建产物、私钥、三码 |
| **force push / revert / cherry-pick** | 重写历史 / 回滚某提交 / 挑单个提交 | 自己的分支可 force push；已合并的别乱改，用 revert；把某修复搬到别的分支用 cherry-pick |

## 6. 实操：本项目最常见的三种 GitHub 动作

### A. 给上游报一个星耀14 的问题
1. GitHub 打开 `lhdswl/mechrevo-wujie14-macos-tahoe` → Issues → New issue。
2. 标题写清现象和机型（`[Xingyao14 255] …`）；正文附：macOS 版本、驱动 UUID/版本（`dwarfdump --uuid`、`sysctl debug.*`）、相关 `log show` 片段、复现步骤、对比无界14 是否有同样现象。
3. 如果是已有 Issue 的补充，直接去那个 Issue 下评论，不要另开。

### B. 把本仓库的修复回馈上游（发 PR）
1. 在 GitHub 上 **Fork** 上游 → `git clone` 你的 fork → `git checkout -b fix/xxx`。
2. 改完 `git add` / `git commit -m "fix(xxx): ..."` / `git push -u origin fix/xxx`。
3. GitHub 页面出现 **Compare & pull request** → 填说明（问题、改法、测试结果）→ 提交。
4. 维护者 review 后点 Merge；有冲突就本地 `git fetch upstream && git rebase upstream/main` 再推。

### C. 把上游更新同步进本仓库
```bash
git remote add upstream https://github.com/lhdswl/mechrevo-wujie14-macos-tahoe.git   # 只需一次
git fetch upstream
git log --oneline HEAD..upstream/main        # 看上游多了哪些提交
git merge upstream/main                      # 或只挑某个提交：git cherry-pick <sha>
# 解决冲突 → 测试 → git push origin main
```
> 本仓库 v1.2/v1.3 采用的是“**不直接改仓库、交付 `repo-update/` 覆盖包 + `repo-update.patch`**”的方式，正是因为它可以像 cherry-pick 一样只取需要的文件，不会破坏本机脱敏的 `config.plist`。

## 7. 跟本项目直接相关的三个上游记录（照着看就懂了）

| 位置 | 是什么 | 对应我们的哪次修复 |
|---|---|---|
| `lhdswl/mechrevo-wujie14-macos-tahoe` Issue **#4** | 登录界面 2880×1800 1x、屏幕被算成 47″、重配卡 9.78 s | v1.2 HiDPI 修复（[Docs/16](16-内屏HiDPI与分辨率修复.md)）；上游修复 commit `d20ee21` |
| 同上 Issue **#3** | 零拷贝 `FAULT_ADDR=0x0_08000000` 自动回退 SSE | v1.2 记录 + v1.3 的 `zerocopy=0` A/B |
| 上游 commit **`9cf7cda`** | “Release: White-Mac Scheduler 2.0 (PhxS0ix v22.3.0), Zero-Fallback MSI (PhxBringup B79) …” | v1.3 内核栈升级（[Docs/17](17-内核栈升级与锁屏白屏修复.md)） |

## 8. 一页速查表

| 你想做的事 | 用什么 |
|---|---|
| 下载现成驱动/固件 | **Releases**（不是 clone） |
| 收藏/点赞某个项目 | **Star** |
| 收到某项目新动态 | **Watch**（选 Issues/PR/Releases） |
| 报 bug / 提需求 | **Issue** |
| 提交代码让作者合并 | **Fork → 分支 → PR** |
| 在自己账号下改着玩 | **Fork** + clone 自己的 fork |
| 把上游更新拉进来 | `git fetch upstream` + `merge` / `cherry-pick` |
| 看某个文件怎么一步步变成现在这样 | 文件页 **Blame / History** 或 `git log -p -- <file>` |
| 看某个修复什么时候进来的 | `git log --grep=xxx`、`git show <sha>` |
| 给某行代码评论/提问 | PR / commit 的 **Files changed** 行内评论 |
| 说明“我修了 #4” | commit/PR 描述写 `Fixes #4` |
