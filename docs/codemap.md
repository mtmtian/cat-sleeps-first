# 代码地图

由 `Tools/update_codemap.py` 从当前已跟踪 Swift/C 源码建立的独立临时 CodeGraph 索引生成。
提交前需更新此文件；GitHub Actions 会检查它与代码一致。
CodeGraph 的调用关系由静态分析得出，动态派发和 SwiftUI 声明式绑定可能未完整呈现。

## 源文件与主要类型

### `App/BedtimeScheduler.swift` (swift)

- enum `ReminderMoment` (L4)
- struct `PlannedReminder` (L26)
- struct `ExistingReminder` (L35)
- struct `ReminderChanges` (L40)
- struct `PendingSnapshot` (L45)
- enum `ReminderReconciler` (L52)
- enum `BedtimePlanner` (L68)
- class `BedtimeScheduler` (L149)

### `App/Purr.swift` (swift)

- class `Purr` (L5)

### `App/Rules/SleepRules.swift` (swift)

- struct `SleepRecord` (L3)
- enum `SleepRecord::CodingKeys` (L27)
- enum `CatSize` (L55)
- struct `NightProgress` (L61)
- enum `SleepRules` (L71)

### `App/SleepCatApp.swift` (swift)

- struct `SleepCatApp` (L5)
- class `SleepCatDelegate` (L16)
- enum `RecordStore` (L49)
- struct `SleepCatHomeView` (L76)

### `Tests/SleepRulesTests.swift` (swift)

- struct `SleepRulesTests` (L5)
- function `SleepRulesTests::weeklyLampAndLeapDayUseTheCalendarThatGeneratedNightIDs::entry` (L56)

### `Tests/SleepScheduleTests.swift` (swift)

- struct `SleepScheduleTests` (L6)

### `Tools/purr.c` (c)

- function `main` (L6)

### `UITests/BedtimeFlow.swift` (swift)

- class `BedtimeFlow` (L5)

### `UITests/NightProbe.swift` (swift)

- class `NightProbe` (L5)

## 已识别的调用关系

- `App/BedtimeScheduler.swift` `BedtimeScheduler::refreshNow` → `App/Rules/SleepRules.swift` `SleepRules::completedNightIDs`
- `App/Rules/SleepRules.swift` `SleepRules::nightDay` → `App/BedtimeScheduler.swift` `BedtimePlanner::nightDate`
- `App/Rules/SleepRules.swift` `SleepRules::recordedNight` → `App/BedtimeScheduler.swift` `BedtimePlanner::nightIdentifier`
- `App/Rules/SleepRules.swift` `SleepRules::completedNightIDs` → `App/BedtimeScheduler.swift` `BedtimePlanner::nightIdentifier`
- `App/Rules/SleepRules.swift` `SleepRules::target` → `App/BedtimeScheduler.swift` `BedtimePlanner::nightDate`
- `App/Rules/SleepRules.swift` `SleepRules::target` → `App/BedtimeScheduler.swift` `BedtimePlanner::bedtime`
- `App/SleepCatApp.swift` `SleepCatHomeView::home` → `App/BedtimeScheduler.swift` `BedtimePlanner::nightIdentifier`
- `App/SleepCatApp.swift` `SleepCatHomeView::home` → `App/Purr.swift` `Purr::stop`
- `App/SleepCatApp.swift` `SleepCatHomeView::home` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `App/SleepCatApp.swift` `SleepCatHomeView::sleepTogether` → `App/BedtimeScheduler.swift` `BedtimeScheduler::markAsleep`
- `App/SleepCatApp.swift` `SleepCatHomeView::sleepTogether` → `App/BedtimeScheduler.swift` `BedtimeScheduler::pendingRequests`
- `App/SleepCatApp.swift` `SleepCatHomeView::sleepTogether` → `App/BedtimeScheduler.swift` `BedtimeScheduler::exportPending`
- `App/SleepCatApp.swift` `SleepCatHomeView::sleepTogether` → `App/Purr.swift` `Purr::play`
- `App/SleepCatApp.swift` `SleepCatHomeView::sleepTogether` → `App/Rules/SleepRules.swift` `SleepRules::recording`
- `App/SleepCatApp.swift` `SleepCatHomeView::sleepTogether` → `App/Rules/SleepRules.swift` `SleepRules::target`
- `App/SleepCatApp.swift` `SleepCatHomeView::enableReminders` → `App/BedtimeScheduler.swift` `BedtimeScheduler::requestPermissionAndSchedule`
- `App/SleepCatApp.swift` `SleepCatHomeView::enableReminders` → `App/BedtimeScheduler.swift` `BedtimeScheduler::pendingRequests`
- `App/SleepCatApp.swift` `SleepCatHomeView::enableReminders` → `App/BedtimeScheduler.swift` `BedtimeScheduler::exportPending`
- `App/SleepCatApp.swift` `SleepCatHomeView::refreshSchedule` → `App/BedtimeScheduler.swift` `BedtimeScheduler::refresh`
- `App/SleepCatApp.swift` `SleepCatHomeView::refreshSchedule` → `App/BedtimeScheduler.swift` `BedtimeScheduler::pendingRequests`
- `App/SleepCatApp.swift` `SleepCatHomeView::refreshSchedule` → `App/BedtimeScheduler.swift` `BedtimeScheduler::exportPending`
- `App/SleepCatApp.swift` `SleepCatHomeView::saveSettings` → `App/BedtimeScheduler.swift` `BedtimePlanner::isAllowedBedtime`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::completedNightStaysExcludedInTheSchedulersCalendar` → `App/BedtimeScheduler.swift` `BedtimePlanner::nightIdentifier`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::completedNightStaysExcludedInTheSchedulersCalendar` → `App/BedtimeScheduler.swift` `BedtimePlanner::pendingPlan`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::completedNightStaysExcludedInTheSchedulersCalendar` → `App/BedtimeScheduler.swift` `BedtimePlanner::weekdayMinutes`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::completedNightStaysExcludedInTheSchedulersCalendar` → `App/Rules/SleepRules.swift` `SleepRules::completedNightIDs`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::changingCalendarKeepsGiftsAndRecognizesTheSameNightAfterReload` → `App/BedtimeScheduler.swift` `BedtimePlanner::nightIdentifier`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::changingCalendarKeepsGiftsAndRecognizesTheSameNightAfterReload` → `App/Rules/SleepRules.swift` `SleepRules::completedNightIDs`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::changingCalendarKeepsGiftsAndRecognizesTheSameNightAfterReload` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::weeklyLampAndLeapDayUseTheCalendarThatGeneratedNightIDs` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::weeklyLampAndLeapDayUseTheCalendarThatGeneratedNightIDs::entry` → `App/BedtimeScheduler.swift` `BedtimePlanner::nightIdentifier`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::record` → `App/BedtimeScheduler.swift` `BedtimePlanner::nightIdentifier`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::earlyCheckInCanBeReplacedByAnOnTimeCheckIn` → `App/Rules/SleepRules.swift` `SleepRules::recording`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::earlyCheckInCanBeReplacedByAnOnTimeCheckIn` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::retapReplacementIncludesBothExactOnTimeEdgesAndRejectsFractionalOutside` → `App/Rules/SleepRules.swift` `SleepRules::recording`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::retapKeepsFirstRecordExceptWhenItWasEarlyAndOldRecordsHaveTargets` → `App/Rules/SleepRules.swift` `SleepRules::recording`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::retapKeepsOneSavedNightAndSchedulerExcludesItAfterReload` → `App/BedtimeScheduler.swift` `BedtimePlanner::pendingPlan`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::retapKeepsOneSavedNightAndSchedulerExcludesItAfterReload` → `App/BedtimeScheduler.swift` `BedtimePlanner::weekdayMinutes`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::retapKeepsOneSavedNightAndSchedulerExcludesItAfterReload` → `App/Rules/SleepRules.swift` `SleepRules::completedNightIDs`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::retapKeepsOneSavedNightAndSchedulerExcludesItAfterReload` → `App/Rules/SleepRules.swift` `SleepRules::recording`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::retapKeepsOneSavedNightAndSchedulerExcludesItAfterReload` → `App/SleepCatApp.swift` `RecordStore::load`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::retapKeepsOneSavedNightAndSchedulerExcludesItAfterReload` → `App/SleepCatApp.swift` `RecordStore::save`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::retapFindsTheSameNightAfterChangingCalendars` → `App/Rules/SleepRules.swift` `SleepRules::recording`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::retapFindsTheSameNightAfterChangingCalendars` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::walkthroughRowByRowFromProductTable` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::onTimeWindowIncludesBothExactEdgesButRejectsOneMinuteOutside` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::lateCheckInAfterMidnightUsesPreviousNightTarget` → `App/BedtimeScheduler.swift` `BedtimePlanner::nightIdentifier`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::lateCheckInAfterMidnightUsesPreviousNightTarget` → `App/Rules/SleepRules.swift` `SleepRules::target`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::anUnrecordedCompletedNightConsumesTheWeeklyLamp` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::emptyCurrentNightDoesNotCountAsMissed` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::unrecordedMondayNightRefreshesLampWithoutCountingAMiss` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::firstOnTimeNightAfterAMissWelcomesBack` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::giftsStayAndRepeatedWeeklyMissesReturnToLastGiftThreshold` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::cumulativeOnTimeCountGrowsSizeAtSevenAndThirtyWithoutGoingBack` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::changingBedtimeDoesNotRewriteTargetsAlreadyStored` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::changingBedtimeDoesNotRewriteTargetsAlreadyStored` → `App/Rules/SleepRules.swift` `SleepRules::target`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::timezoneChangeKeepsRecordedNightIdentifiersAndCountsEachOnlyOnce` → `App/BedtimeScheduler.swift` `BedtimePlanner::nightIdentifier`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::timezoneChangeKeepsRecordedNightIdentifiersAndCountsEachOnlyOnce` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::legacyRecordWithoutTargetLoadsAndDoesNotChangeProgress` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::legacyRecordWithoutTargetLoadsAndDoesNotChangeProgress` → `App/SleepCatApp.swift` `RecordStore::load`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::saveLoadKeepsFractionalCheckInAndReadsLegacyISODateTogether` → `App/Rules/SleepRules.swift` `SleepRules::progress`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::saveLoadKeepsFractionalCheckInAndReadsLegacyISODateTogether` → `App/SleepCatApp.swift` `RecordStore::load`
- `Tests/SleepRulesTests.swift` `SleepRulesTests::saveLoadKeepsFractionalCheckInAndReadsLegacyISODateTogether` → `App/SleepCatApp.swift` `RecordStore::save`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::plansFourteenNightsWithFortyTwoUniqueIdentifiers` → `App/BedtimeScheduler.swift` `BedtimePlanner::pendingPlan`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::afterMidnightBedtimeBelongsToPreviousNight` → `App/BedtimeScheduler.swift` `BedtimePlanner::nightIdentifier`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::afterMidnightBedtimeBelongsToPreviousNight` → `App/BedtimeScheduler.swift` `BedtimePlanner::pendingPlan`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::bedtimeUsesCalendarDayAcrossSpringDSTAndNightOwnershipIsCentralized` → `App/BedtimeScheduler.swift` `BedtimePlanner::nightIdentifier`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::bedtimeUsesCalendarDayAcrossSpringDSTAndNightOwnershipIsCentralized` → `App/BedtimeScheduler.swift` `BedtimePlanner::pendingPlan`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::invalidSettingsProduceNoReminderPlan` → `App/BedtimeScheduler.swift` `BedtimePlanner::pendingPlan`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::invalidSettingsProduceNoReminderPlan` → `App/BedtimeScheduler.swift` `BedtimePlanner::isAllowedBedtime`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::invalidSettingsProduceNoReminderPlan` → `App/BedtimeScheduler.swift` `BedtimePlanner::weekdayMinutes`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::corruptRecordFileThrowsAndKeepsOriginalBytes` → `App/SleepCatApp.swift` `RecordStore::load`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::changingTheTimeProducesStableUniqueRequests` → `App/BedtimeScheduler.swift` `ReminderReconciler::changes`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::changingTheTimeProducesStableUniqueRequests` → `App/BedtimeScheduler.swift` `BedtimePlanner::pendingPlan`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::completingTheCurrentNightRemovesItAndPreservesTheNextNight` → `App/BedtimeScheduler.swift` `ReminderReconciler::changes`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::completingTheCurrentNightRemovesItAndPreservesTheNextNight` → `App/BedtimeScheduler.swift` `BedtimePlanner::pendingPlan`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::returningAfterANightFillsOneMissingRequestAndTheNewNightOnlyOnce` → `App/BedtimeScheduler.swift` `ReminderReconciler::changes`
- `Tests/SleepScheduleTests.swift` `SleepScheduleTests::returningAfterANightFillsOneMissingRequestAndTheNewNightOnlyOnce` → `App/BedtimeScheduler.swift` `BedtimePlanner::pendingPlan`
