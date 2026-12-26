# 猫先睡了 · 协作入口

给每一个要在这个仓库里动手的人和 agent。先读这页，再动手。

iPhone app。晚上到点，一只小猫提醒你去睡觉；点「一起睡觉」，它陪你睡，可以放 15 分钟呼噜声。连续按时睡，猫会收到礼物；累计按时的晚数多了，猫会长大。第一版只给两个人自用，数据全在手机上。

这是公开仓库，任何人都能看到每一次提交。

## 先读什么

| 顺序 | 文件 | 回答什么 |
|---|---|---|
| 1 | [README.md](README.md) | 怎么跑起来，怎么验证 |
| 2 | [ARCHITECTURE.md](ARCHITECTURE.md) | 代码怎么分，哪些约束不能破 |
| 3 | [REVIEW.md](REVIEW.md) | 改这个仓库最容易错在哪。写代码前就读 |
| 4 | [docs/product.md](docs/product.md) | 产品规则。行为以它为准 |
| 5 | [DECISIONS.md](DECISIONS.md) | 已经定下的事和原因，不重新争 |
| 6 | [docs/collaboration.md](docs/collaboration.md) | 谁管什么，怎么提交和合并 |
| 7 | [ROADMAP.md](ROADMAP.md) | 做到哪一步了 |

## 硬约束

- **不联网。** 不加账号、服务器、统计、崩溃上报、远程配置和任何第三方 SDK。
- **不惩罚。** 不收回礼物，不让猫生病、倒退、摆脸色，不强制锁手机。
- **不夸大。** app 只知道你几点点了「一起睡觉」，文案里不说你几点睡着。
- **电脑不出声。** 模拟器里的播放和通知一律静音。
- **不碰账号和钱。** 不在 Xcode 里登录或切换账号，不提交签名团队编号，不买任何东西。开发者会员、出图积分、付费素材、上架，只有 Martin 能定。

想破其中一条，先写一条决策记录（见 [docs/adr/](docs/adr/)），等 Martin 定。

## 公开仓库守则

- 不提交：真实姓名、邮箱、手机号、设备标识、密钥、本机绝对路径、聊天记录。
- 提交署名用 `Martin` 和 GitHub 的 noreply 邮箱，不加工具的共同作者行。
- 不是自己做的音频、图片、字体，进仓库前在 [docs/assets.md](docs/assets.md) 记一行：来源链接、作者、许可、取用日期。许可不清楚或不许商用的不进仓库。
- 不提交别的 app 的截图、图标、角色和音效。参考资料留在本机。
- 调研报告、设计过程稿、任务书、验证日志不进仓库。进仓库的只有结论，写进 `docs/`。

## 怎么改

1. 从 `origin/main` 开自己的工作树和分支，不在别人的检出里改。
2. 一个 PR 只有一个写手。别人的 PR 要改，留评论，不直接推。
3. 文档跟着代码走，放在同一个 PR 里：
   - 改了行为，改 [docs/product.md](docs/product.md)。
   - 改了结构或约束，改 [ARCHITECTURE.md](ARCHITECTURE.md)。
   - 定了新事或推翻旧事，在 [docs/adr/](docs/adr/) 加一条，并更新 [DECISIONS.md](DECISIONS.md)。
   - 踩了新坑，在 [REVIEW.md](REVIEW.md) 加一条。
   - 修复 bug 或回归时，同时加入能拦同类问题的自动检查；优先编译器、类型或 lint 检查，再用测试。自动检查拦不住的风险写入 `REVIEW.md` 并说明原因。
4. PR 里写验证证据：跑了什么命令，退出码是多少。
5. 合并条件见 [docs/collaboration.md](docs/collaboration.md)。

## 验证

命令在 [README.md](README.md) 的「本地验证」一节。交付前至少跑一遍 build 和默认的 test，两个退出码都是 0。要等 30 多分钟的整晚实测只在改了提醒或播放时跑。

## 代码索引（codegraph）

- 索引是每台电脑自己生成的，不提交。仓库里只有 [.codegraph/.gitignore](.codegraph/.gitignore)，保证索引文件不会被误提交。
- `core.hooksPath` 的本地设置对同一克隆的所有分支和工作树生效。启用前先运行 `git config --get core.hooksPath`，再检查 `git rev-parse --git-path hooks` 指向的目录。即使没有设置路径，默认目录也可能已有自定义钩子。
- 未设置路径且默认目录没有自定义钩子时，运行 `git config core.hooksPath .githooks`。否则保留现有配置与脚本，在原目录的 post-commit、post-merge 和 post-checkout 钩子中调用 `.githooks/update-codegraph`。
- 自定义钩子调用 `.githooks/update-codegraph` 前先确认脚本存在且可执行，避免切到旧提交时让 Git 操作失败。
- 只在可信克隆中启用。检查外部贡献时，使用未启用这些钩子的独立克隆，避免执行未审查的脚本。
- 本机索引推荐固定安装：`npm install --global @colbymchenry/codegraph@1.6.2`。提交、合并和切换分支后会同步索引；CodeGraph 未安装或同步失败不会影响 Git 操作。
- [`docs/codemap.md`](docs/codemap.md) 是提交进仓库的代码地图。改动 Swift 或 C 源码后运行 `python3 Tools/update_codemap.py` 更新，新增文件先用 `git add <源文件>` 纳入版本管理。运行 `python3 Tools/update_codemap.py --check` 自查。生成和检查都用已跟踪的源码建立独立临时索引。GitHub Actions 会在 PR 和推送到 `main` 时检查地图是否过期。
- 问「谁调用了它」「改这里会影响哪些测试」这类跨文件的问题，先用 `codegraph explore`，再读文件。
- 只改一两个文件的小改动，直接读代码就行。
