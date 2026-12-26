# 架构

写于 2026-12-27。现在包含提醒、呼噜声、打卡记录和连续晚数、留灯、礼物、体型的纯计算。主页文字显示规则结果；正式画面仍未完成。

改了结构或下面的约束，在同一个 PR 里改这页。

## 一句话

一个 SwiftUI 写的 iPhone app，没有服务器。部件分别排提醒、计算规则、放呼噜声、存记录。界面只负责把它们接起来。

## 目录

| 路径 | 放什么 |
|---|---|
| `App/SleepCatApp.swift` | SwiftUI 入口、通知展示 delegate、主画面、设置面板、打卡记录的读写 |
| `App/Rules/SleepRules.swift` | 睡眠记录和连续晚数、留灯、礼物、体型的纯计算 |
| `App/BedtimeScheduler.swift` | 提醒：算哪一晚排哪几条，和系统里已排的对账，增删 |
| `App/Purr.swift` | 呼噜声播放 |
| `Resources/` | 主画面和提醒共用的 `cat.png`、app 图标、`purr.m4a`。来源见 [docs/assets.md](docs/assets.md)。这个目录里的文件都会被打进 app |
| `Tests/` | 单元测试（Swift Testing）：排程、跨零点、夏令时、改时间、记录文件损坏 |
| `UITests/` | 界面测试打开设置、读取主页规则文字并测打卡后起停播放。`NightProbe` 仅在模拟器定义 `P0_LIVE` 时编译，默认不跑 |
| `SleepCat.xcodeproj/` | app、单元测试和界面测试 target，以及共享 scheme |
| `.github/workflows/ci.yml` | PR 和 `main` 推送时在标准 Intel macOS 机器上构建、跑默认测试并编译扩展通知探针，在 Ubuntu 上检查代码地图和仓库守则。同一 PR 的新运行取消旧运行，`main` 各次推送独立运行 |
| `Tools/purr.c` | 复现早期的合成占位音 |
| `docs/` | 产品规则、协作方式、决策记录 |
| `.githooks/` | 按 [AGENTS.md](AGENTS.md) 启用后，提交、合并和切分支时刷新本地 CodeGraph 索引 |
| `Tools/update_codemap.py` | 在临时目录为已跟踪的 Swift 和 C 源文件建立独立索引，生成[代码地图](docs/codemap.md)。CI 用 `--check` 比对，不写回 |
| `Tools/check_guardrails.py` | 用 Python 标准库检查已跟踪文件、同步目录和新提交说明，核对模拟器静音分支和索引工具的运行环境 |

## 部件

### 提醒

都在 `App/BedtimeScheduler.swift`，分三层，越靠前越不碰系统：

| 名字 | 做什么 | 碰不碰系统 |
|---|---|---|
| `BedtimePlanner` | 输入现在的时间和一周七天的就寝时间，输出接下来 14 晚、每晚 3 条的计划 | 不碰，纯计算 |
| `ReminderReconciler` | 拿计划和系统里已排的比，得出要撤哪些、要补哪些。时间差严格小于 1 秒的算同一条，不动 | 不碰，纯计算 |
| `BedtimeScheduler` | 申请权限并排程、刷新和撤销都用 `serialize` 等上一项任务结束。读取待发列表无需排队 | 负责申请权限和增删请求。主画面也会直接读通知权限，`SleepCatDelegate` 处理前台展示 |

### 呼噜声

`App/Purr.swift`。用 `AVAudioPlayer` 把 `Resources/purr.m4a` 播一次，播完在回调里收尾。被电话打断或耳机拔掉就停，不自动续播。

### 记录

`SleepRecord` 和 `SleepRules` 在 `App/Rules/SleepRules.swift`，文件读写 `RecordStore` 在 `App/SleepCatApp.swift`。每晚一条 `{nightID, date, target, isBackfill, utcOffset}`，可选的 `dateSubsecond` 保留打卡时间不足一秒的部分，避免重启后把窗口外的打卡算成按时。全部存成一个 JSON 文件，位置是应用沙盒的 `Library/Application Support/SleepCat/sleep-records.json`。旧记录缺少 `target` 时保留但不计作按时或未按时；缺少记录的完整晚仍按未按时处理。历史目标不随当前设置改变。

`SleepRules.progress(records:through:calendar:)` 纯计算连续晚数、当周留灯、已得礼物、离下一件礼物的晚数、累计按时晚数、体型和是否显示「欢迎回来」。新打卡保存当时的时差 `utcOffset`（秒），按当时当地的中午划分晚，再按 ISO 周一计算。已打卡的晚按调度器所用的日历生成编号，与提醒计划对账。旧记录没有时差时，在打卡前后相邻的晚里匹配原编号；当前日历和公历均匹配不到时按当前时区还原。`Tests/SleepRulesTests.swift` 覆盖产品走查表、记录兼容、跨时区和多种日历。

两套就寝时间存在系统偏好里，键是 `workdayBedtimeMinutes` 和 `weekendBedtimeMinutes`，值是从零点起的分钟数。

### 界面

`SleepCatHomeView`，在 `App/SleepCatApp.swift` 里。一个主画面加一个设置面板。打开 app、回到前台、保存新时间时，各做一次提醒对账；主页显示规则计算的文字结果。

## 点「一起睡觉」之后

```mermaid
sequenceDiagram
    participant U as 你
    participant V as 主画面
    participant R as RecordStore
    participant P as Purr
    participant S as BedtimeScheduler
    participant N as 系统通知中心
    U->>V: 点「一起睡觉」
    opt 今晚还没记录，或原记录太早且这次按时
        V->>R: 保存这一晚的新记录
    end
    V->>P: play()
    P-->>U: 开始播放，最长 15 分钟
    V->>S: markAsleep(现在)
    S->>N: 撤掉今晚还没发的提醒
```

写入当晚记录失败时，界面显示错误并停止流程，不播放呼噜声，也不撤提醒。记录成功后才开始播放并异步撤掉当晚剩余提醒；界面不会等待 15 分钟播放结束。

## 不能破的约束

1. **一晚从中午算到次日中午。** 就寝时间设成 00:10，属于前一晚。算「哪一晚」只用 `BedtimePlanner.nightDate` 和 `nightIdentifier`，别处不另写一套。
2. **编号稳定。** 晚的编号是 `cat-night-YYYYMMDD`，通知的编号是晚的编号加 `-before`、`-bedtime` 或 `-lastCall`。同一条通知重排多少次都是同一个编号。
3. **每晚三条，最多 14 晚 42 条。** 就寝前 30 分钟、到点、到点后 20 分钟。苹果的旧文档写过每个 app 只保留最近 64 条待发通知，新文档没写上限，42 条留了余量。
4. **就寝时间只接受 18:00 到次日 05:59。**
5. **打卡只撤当晚剩下的提醒。** 别的晚上不动，已打卡的那晚不再补排。
6. **呼噜声的时长由文件决定。** 文件长 900 秒，`numberOfLoops = 0`。不用计时器，不用后台任务续播。锁屏后继续播靠 `Info.plist` 里的 `audio` 后台模式和 `.playback` 类别。
7. **模拟器里不出声。** 播放器音量固定为 0，通知不带提示音。
8. **记录文件读不出来时不写。** 报错，保留原文件，当晚不写入新记录。
9. **调试导出只在模拟器的调试版里。** `pending.json`、`delivery.txt`、`playback.log` 用 `#if DEBUG && targetEnvironment(simulator)` 包住，不进正式版。
10. **不联网。**

## 还没写的

下面是计划，位置只是建议，写的时候以实际为准并更新这页。

| 要加的 | 建议放哪 | 说明 |
|---|---|---|
| 早上的画面、补记 | 主画面的另一个状态 | 三个画面是同一个主页在不同时间的样子 |
| 提醒的开关 | 设置面板 | 三条各有开关，总开关在第一行 |
| 记录的导出和导入 | `RecordStore` 旁边 | 换手机、删 app 前用 |
| 正式的猫和礼物 | `Resources/` | 先画贴纸版成猫，见 [决策 0012](docs/adr/0012-sticker-cat-first.md) |
