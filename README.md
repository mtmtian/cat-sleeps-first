# 猫先睡了

iPhone 上的离线就寝提醒原型。打开 `SleepCat.xcodeproj`，选 `SleepCat` 和一台 iPhone 模拟器运行。最低 iOS 17，便于直接使用 SwiftUI 的 Observation 状态观察和新版 `onChange`。工程用 Swift 6，无第三方包、账号服务或网络请求。

## 文档

| 文件 | 回答什么 |
|---|---|
| [AGENTS.md](AGENTS.md) | 协作入口：硬约束、公开仓库守则、怎么改 |
| [ARCHITECTURE.md](ARCHITECTURE.md) | 代码怎么分，哪些约束不能破 |
| [REVIEW.md](REVIEW.md) | 评审要点和踩过的坑 |
| [docs/product.md](docs/product.md) | 产品规则 |
| [DECISIONS.md](DECISIONS.md) | 定下来的事和还没定的事 |
| [docs/collaboration.md](docs/collaboration.md) | 谁管什么，怎么提交和合并 |
| [ROADMAP.md](ROADMAP.md) | 做到哪一步了 |
| [docs/assets.md](docs/assets.md) | 素材的来源和许可 |

代码和美术现在没有开源许可，保留所有权利。

## 从设置到打卡

1. 在右上角分别设置工作日和周末的就寝时间。原型支持 18:00 至次日 05:59。每晚按本地日历归组，正午换晚。例如周五设 00:10，用的是周五的工作日设置，周五 23:40、周六 00:10 和 00:30 都归周五。
2. 点「开启三条提醒」允许通知。每次打开、回到前台或保存新时间时，从系统读回待发请求，先撤销失效和改时的条目，再补齐缺项。最多预排 14 晚 42 条。错过的提醒不补发，打卡当晚不再排。持续两周不开 App 不会无限续排。系统专注模式、摘要、通知权限和预览设置会影响送达和展示。
3. 点通知进入 App。点「一起睡觉」才打卡，同时开始播放。无需通知权限也能打卡。最近显示五晚，每晚只记一次。点早了，可以在[按时范围](docs/product.md#按时晚了补记)内再点一次。播放中不会叠音。可以手动停止，来电中断或旧音频设备断开时停止。
4. 记录保存在应用沙盒 `Library/Application Support/SleepCat/sleep-records.json`，两个时间存放在本机偏好里。覆盖安装需一直用同一个开发团队和 Bundle Identifier。删除应用会丢失本地数据。两台设备各自保存。

## 本地验证

先用 `xcrun simctl list devices available` 确认 iPhone 模拟器，设置 `SIM` 为对应 UUID。命令在仓库根目录执行。默认测试包含排程、猫图显示和真实点击、手动停止播放的界面测试，会写入该模拟器的本晚记录。

先把新文件纳入版本管理。守则检查会在临时目录用替身程序运行仓库的 Git 钩子，只在可信检出中运行。推送前用 `python3 Tools/check_guardrails.py --commits "$(git rev-parse origin/main)..$(git rev-parse HEAD)"` 连同新增提交说明一起检查。代码地图需要 [CodeGraph](AGENTS.md#代码索引codegraph)。

```sh
python3 Tools/check_guardrails.py
python3 Tools/update_codemap.py --check
dest="platform=iOS Simulator,id=$SIM"
timeout 200 xcodebuild -project SleepCat.xcodeproj -scheme SleepCat -destination "$dest" SWIFT_STRICT_CONCURRENCY=complete SWIFT_TREAT_WARNINGS_AS_ERRORS=YES build
timeout 300 xcodebuild -project SleepCat.xcodeproj -scheme SleepCat -destination "$dest" -parallel-testing-enabled NO SWIFT_STRICT_CONCURRENCY=complete SWIFT_TREAT_WARNINGS_AS_ERRORS=YES test
timeout 200 xcodebuild -project SleepCat.xcodeproj -scheme SleepCat -destination "$dest" -parallel-testing-enabled NO 'SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG P0_LIVE' SWIFT_STRICT_CONCURRENCY=complete SWIFT_TREAT_WARNINGS_AS_ERRORS=YES build-for-testing
```

完整的通知测试使用单独的空白模拟器。按当地时间选择夜间运行，确保 32 分钟后的目标时间和现在都处于同一晚且在支持范围内。下例会把两套就寝时间都设成 32 分钟后，等系统弹出第一条横幅再点「一起睡觉」，完整等待 15 分钟。要单独检查重启时的记录和剩余 39 条，请在另一台新模拟器用 `testNotificationAndRelaunch` 替换 `testNight`。两个检查各自需要空白状态。

```sh
timeout 1300 xcodebuild -project SleepCat.xcodeproj -scheme SleepCat \
  -destination "platform=iOS Simulator,id=$FRESH_SIM" -parallel-testing-enabled NO \
  -only-testing:SleepCatUI/NightProbe/testNight 'SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG P0_LIVE' \
  -test-timeouts-enabled YES -default-test-execution-time-allowance 1200 \
  -maximum-test-execution-time-allowance 1200 test
```

Debug 模拟器的应用容器 `Documents` 内有 `pending.json`、`delivery.txt` 和 `playback.log`。依次是系统待发列表、前台投递事件、真实播放回调。用 `xcrun simctl get_app_container "$FRESH_SIM" local.purrnight.SleepCat data` 定位。真机需另外检查断网、实际锁屏通知、锁屏听感和签名覆盖。

## 静音试播与替换录音

模拟器每次播放前把播放器音量设为 0，新排的通知也不带提示音。无需改 Mac 音量。使用重新构建的版本，检查 `playback.log` 开始行含 `playing=true volume=0.0`，结束行含 `audioPlayerDidFinishPlaying success=true playing=false`，用 `elapsed` 核对是否约 900 秒。真机保留正常音量和通知提示音，锁屏播放仍需真机验证。

当前打包的是[幼猫 Chickpea 的真实录音](docs/adr/0011-chickpea-purr.md)。以后换录音时，先核实许可并更新[素材表](docs/assets.md)，再同名替换 `Resources/purr.m4a`，重新构建安装即可。下列规格针对打包成品，原始录音可保留原格式。

- M4A 容器，单条 AAC 音轨，24 kHz，单声道，全长 900 秒，最后 45 秒在文件内渐弱至静音。
- 项目为控制安装包体积，约定单文件上限 12 MiB（12,582,912 字节），可按 96 kb/s 编码。用 `afinfo Resources/purr.m4a` 和 `stat -f %z Resources/purr.m4a` 核对音轨和大小，用波形检查结尾。此上限是项目预算。

## 声音与图片的来源和许可

呼噜声取自 Purrfect Sounds，来源、投稿署名和许可原文见[素材表](docs/assets.md)。播放器启用系统音频后台模式，文件播放一次，依靠播放结束回调释放音频会话，无循环和后台定时器。

主画面和三条提醒共用一张透明底的贴纸版睡猫图。猫图和 app 图标都是团队原创静态图。以后调整画风时，按[素材表](docs/assets.md)里的路径和规格同名替换两张 PNG，更新来源后重新构建。新排的提醒会用新图，覆盖安装前已排好且时间没变的提醒可能仍显示旧图。

`Tools/purr.c` 只用于复现早期的合成占位音。以下命令在 macOS 上把占位音写到临时目录。

```sh
work=$(mktemp -d)
clang -O2 Tools/purr.c -o "$work/synth"
"$work/synth" | python3 -c 'import sys,wave; w=wave.open(sys.argv[1],"wb"); w.setparams((1,2,24000,0,"NONE","")); w.writeframes(sys.stdin.buffer.read()); w.close()' "$work/purr.wav"
afconvert -f m4af -d aac -b 48000 "$work/purr.wav" "$work/purr.m4a"
afinfo "$work/purr.m4a"
```

请勿用临时目录里的合成音覆盖打包的真实录音。
