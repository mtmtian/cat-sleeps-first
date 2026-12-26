import Foundation
import Testing
@testable import SleepCat

struct SleepRulesTests {
    @Test func completedNightStaysExcludedInTheSchedulersCalendar() {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = calendar.timeZone
        let now = date(2026, 12, 27, 22)
        let record = SleepRecord(date: now, target: date(2026, 12, 27, 23, 30), calendar: calendar)
        let schedule = BedtimePlanner.weekdayMinutes(workday: 1410, weekend: 1410)
        for planner in [calendar, buddhist] {
            let ids = SleepRules.completedNightIDs(records: [record], calendar: planner)
            let plan = BedtimePlanner.pendingPlan(now: now, weekdayMinutes: schedule,
                                                  completedNightIDs: ids, calendar: planner, nights: 2)
            #expect(plan.count == 3)
            let tomorrow = BedtimePlanner.nightIdentifier(for: date(2026, 12, 28), calendar: planner)
            #expect(plan.allSatisfy { $0.nightID == tomorrow })
        }
    }

    @Test func changingCalendarKeepsGiftsAndRecognizesTheSameNightAfterReload() throws {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = calendar.timeZone
        for (source, destination) in [(calendar, buddhist), (buddhist, calendar)] {
            let records = (21...29).map { day in
                let target = date(2026, 12, day, 22)
                let tap = target.addingTimeInterval([27, 28].contains(day) ? 31 * 60 : 0)
                return SleepRecord(date: tap, target: target, calendar: source)
            }
            let restored = try JSONDecoder().decode([SleepRecord].self, from: JSONEncoder().encode(records))
            let now = date(2026, 12, 29, 23)
            let result = SleepRules.progress(records: restored, through: now, calendar: destination)
            #expect(result == SleepRules.progress(records: records, through: now, calendar: source))
            #expect(result.streak == 7)
            #expect(result.gifts.last == "小夜灯")
            #expect(result.welcomedBack)
            let ids = SleepRules.completedNightIDs(records: restored, calendar: destination)
            #expect(ids.contains(BedtimePlanner.nightIdentifier(containing: now, calendar: destination)))
            var west = destination
            west.timeZone = TimeZone(identifier: "Pacific/Honolulu")!
            let moved = SleepRules.progress(records: restored, through: now, calendar: west)
            #expect(moved.gifts == result.gifts)
            #expect(moved.streak == result.streak)
            if source.identifier == .gregorian {
                let old = records.map { SleepRecord(nightID: $0.nightID, date: $0.date, target: $0.target) }
                #expect(SleepRules.progress(records: old, through: now, calendar: west) == moved)
            }
        }
    }

    @Test func weeklyLampAndLeapDayUseTheCalendarThatGeneratedNightIDs() {
        for identifier: Calendar.Identifier in [.buddhist, .republicOfChina, .japanese, .hebrew, .islamicCivil] {
            var local = Calendar(identifier: identifier)
            local.timeZone = calendar.timeZone
            func entry(_ target: Date, late: Bool = false) -> SleepRecord {
                SleepRecord(nightID: BedtimePlanner.nightIdentifier(containing: target, calendar: local),
                            date: target.addingTimeInterval(late ? 31 * 60 : 0), target: target)
            }
            let weekend = [entry(date(2026, 12, 26, 22)), entry(date(2026, 12, 27, 22), late: true)]
            let before = SleepRules.progress(records: weekend, through: date(2026, 12, 28, 11, 59), calendar: local)
            let monday = SleepRules.progress(records: weekend, through: date(2026, 12, 28, 12), calendar: local)
            #expect(!before.lampAvailable)
            #expect(monday.lampAvailable)
            #expect(monday.streak == 1)
            let leap = SleepRules.progress(records: [entry(date(2028, 2, 29, 22))],
                                           through: date(2028, 3, 1, 3), calendar: local)
            #expect(leap.onTimeTotal == 1)
        }
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Taipei")!
        value.firstWeekday = 2
        value.minimumDaysInFirstWeek = 4
        return value
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func record(_ night: Date, at time: Date? = nil, target: Date? = nil, backfill: Bool = false) -> SleepRecord {
        let bedtime = target ?? date(calendar.component(.year, from: night), calendar.component(.month, from: night),
                                     calendar.component(.day, from: night), 23, 30)
        return SleepRecord(nightID: BedtimePlanner.nightIdentifier(for: night, calendar: calendar),
                           date: time ?? bedtime, target: bedtime, isBackfill: backfill)
    }

    private func afterNight(_ night: Date) -> Date { calendar.date(byAdding: .day, value: 1, to: night)!.addingTimeInterval(2 * 60 * 60) }

    @Test func earlyCheckInCanBeReplacedByAnOnTimeCheckIn() throws {
        let night = date(2026, 12, 21)
        let oldTarget = date(2026, 12, 21, 23, 30)
        let early = SleepRecord(date: date(2026, 12, 21, 20, 30), target: oldTarget, calendar: calendar)
        let previousNight = record(date(2026, 12, 20))
        let newTarget = date(2026, 12, 21, 22)
        let candidate = SleepRecord(date: date(2026, 12, 21, 21), target: newTarget, calendar: calendar)

        let updated = try #require(SleepRules.recording(records: [early, previousNight], candidate: candidate,
                                                        calendar: calendar))
        #expect(updated.count == 2)
        #expect(updated[0] == candidate)
        #expect(updated[1] == previousNight)

        let progress = SleepRules.progress(records: updated, through: afterNight(night), calendar: calendar)
        #expect(progress.streak == 2)
        #expect(progress.onTimeTotal == 2)
        #expect(progress.lampAvailable)
    }

    @Test func retapReplacementIncludesBothExactOnTimeEdgesAndRejectsFractionalOutside() throws {
        let target = date(2026, 12, 21, 23, 30)
        let early = SleepRecord(date: target.addingTimeInterval(-7201), target: target, calendar: calendar)
        for offset in [-7200.0, 1800.0] {
            let candidate = SleepRecord(date: target.addingTimeInterval(offset), target: target, calendar: calendar)
            let updated = try #require(SleepRules.recording(records: [early], candidate: candidate,
                                                            calendar: calendar))
            #expect(updated == [candidate])
        }
        for offset in [-7200.5, 1800.5] {
            let candidate = SleepRecord(date: target.addingTimeInterval(offset), target: target, calendar: calendar)
            #expect(SleepRules.recording(records: [early], candidate: candidate, calendar: calendar) == nil)
        }
    }

    @Test func retapKeepsFirstRecordExceptWhenItWasEarlyAndOldRecordsHaveTargets() throws {
        let target = date(2026, 12, 21, 23, 30)
        let early = SleepRecord(date: target.addingTimeInterval(-7201), target: target, calendar: calendar)
        let candidate = SleepRecord(date: target, target: target, calendar: calendar)
        let laterOnTime = SleepRecord(date: target.addingTimeInterval(300), target: target, calendar: calendar)
        let late = SleepRecord(date: target.addingTimeInterval(1801), target: target, calendar: calendar)
        let earlyAtBoundary = SleepRecord(date: target.addingTimeInterval(-7200), target: target, calendar: calendar)
        let legacy = SleepRecord(nightID: early.nightID, date: early.date, target: nil)
        let noTarget = SleepRecord(date: candidate.date, target: nil, calendar: calendar)
        for (existing, attempt) in [(early, early), (early, late), (candidate, laterOnTime), (late, candidate),
                                    (earlyAtBoundary, candidate), (legacy, candidate), (early, noTarget)] {
            #expect(SleepRules.recording(records: [existing], candidate: attempt, calendar: calendar) == nil)
        }
        #expect(SleepRules.recording(records: [], candidate: noTarget, calendar: calendar) == [noTarget])
    }

    @Test func retapKeepsOneSavedNightAndSchedulerExcludesItAfterReload() throws {
        let now = date(2026, 12, 21, 22)
        let target = date(2026, 12, 21, 23, 30)
        let early = SleepRecord(date: target.addingTimeInterval(-7201), target: target, calendar: calendar)
        let candidate = SleepRecord(date: now, target: target, calendar: calendar)
        let priorNight = record(date(2026, 12, 20))
        let updated = try #require(SleepRules.recording(records: [early, priorNight], candidate: candidate,
                                                        calendar: calendar))
        let url = FileManager.default.temporaryDirectory.appending(path: "sleep-cat-retap-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try RecordStore.save(updated, to: url)
        let loaded = try RecordStore.load(from: url)
        #expect(loaded.count == 2)
        #expect(loaded.filter { $0.nightID == candidate.nightID }.count == 1)
        #expect(loaded.first { $0.nightID == candidate.nightID } == candidate)

        let schedule = BedtimePlanner.weekdayMinutes(workday: 1410, weekend: 1410)
        let completed = SleepRules.completedNightIDs(records: loaded, calendar: calendar)
        let unfilteredPlan = BedtimePlanner.pendingPlan(now: now, weekdayMinutes: schedule,
                                                        calendar: calendar, nights: 1)
        #expect(!unfilteredPlan.isEmpty)
        #expect(unfilteredPlan.allSatisfy { $0.nightID == candidate.nightID })
        let plan = BedtimePlanner.pendingPlan(now: now, weekdayMinutes: schedule,
                                              completedNightIDs: completed, calendar: calendar, nights: 1)
        #expect(plan.isEmpty)
        #expect(completed.contains(candidate.nightID))
    }

    @Test func retapFindsTheSameNightAfterChangingCalendars() throws {
        let night = date(2026, 12, 21)
        let target = date(2026, 12, 21, 23, 30)
        let early = SleepRecord(date: target.addingTimeInterval(-7201), target: target, calendar: calendar)
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = calendar.timeZone
        let candidate = SleepRecord(date: target, target: target, calendar: buddhist)
        let updated = try #require(SleepRules.recording(records: [early], candidate: candidate, calendar: buddhist))

        #expect(updated.count == 1)
        #expect(updated[0] == candidate)
        #expect(SleepRules.progress(records: updated, through: afterNight(night), calendar: buddhist).streak == 1)
    }

    @Test func walkthroughRowByRowFromProductTable() {
        let monday = date(2026, 12, 21)
        var records: [SleepRecord] = []
        let events: [(Int, Bool)] = [(0, true), (1, true), (2, true), (3, false), (4, true),
                                     (5, true), (6, true), (7, false), (8, false), (9, true), (10, true)]
        let expected: [(Int, Bool, [String], Int, String)] = [
            (1, true, ["猫窝"], 2, "周一按时，得到猫窝"),
            (2, true, ["猫窝"], 1, "周二按时，还差一晚得到阿贝贝"),
            (3, true, ["猫窝", "阿贝贝"], 2, "周三按时，得到阿贝贝"),
            (3, false, ["猫窝", "阿贝贝"], 2, "周四晚了留灯，连续天数不变"),
            (4, false, ["猫窝", "阿贝贝"], 1, "周五按时，还差一晚得到逗猫棒"),
            (5, false, ["猫窝", "阿贝贝", "逗猫棒"], 2, "周六按时，得到逗猫棒"),
            (6, false, ["猫窝", "阿贝贝", "逗猫棒"], 1, "周日按时，离小夜灯还差一晚"),
            (6, false, ["猫窝", "阿贝贝", "逗猫棒"], 1, "下周一晚了，灯用掉，连续天数不变"),
            (5, false, ["猫窝", "阿贝贝", "逗猫棒"], 2, "下周二再晚，回到逗猫棒且礼物还在"),
            (6, false, ["猫窝", "阿贝贝", "逗猫棒"], 1, "下周三按时，还差一晚得到小夜灯"),
            (7, false, ["猫窝", "阿贝贝", "逗猫棒", "小夜灯"], 3, "下周四按时，得到小夜灯")
        ]

        #expect(events.count == expected.count)
        for (event, expectation) in zip(events, expected) {
            let (index, onTime) = event
            let (streak, lamp, gifts, remaining, message) = expectation
            let night = calendar.date(byAdding: .day, value: index, to: monday)!
            let bedtime = date(calendar.component(.year, from: night), calendar.component(.month, from: night),
                               calendar.component(.day, from: night), 23, 30)
            if onTime {
                records.append(record(night, target: bedtime))
            } else {
                records.append(record(night, at: bedtime.addingTimeInterval(31 * 60), target: bedtime))
            }
            let result = SleepRules.progress(records: records, through: afterNight(night), calendar: calendar)
            #expect(result.streak == streak, "\(message)")
            #expect(result.lampAvailable == lamp, "\(message)")
            #expect(result.gifts == gifts, "\(message)")
            #expect(result.nightsToNextGift == remaining, "\(message)")
        }
        let lastNight = calendar.date(byAdding: .day, value: events.count - 1, to: monday)!
        #expect(SleepRules.progress(records: records, through: afterNight(lastNight), calendar: calendar).onTimeTotal == 8)
    }

    @Test func onTimeWindowIncludesBothExactEdgesButRejectsOneMinuteOutside() {
        let night = date(2026, 12, 21)
        let target = date(2026, 12, 21, 23, 30)
        let samples: [(TimeInterval, Int)] = [(-2 * 3600 - 60, 0), (-2 * 3600, 1), (30 * 60, 1), (31 * 60, 0)]
        for (offset, expected) in samples {
            let value = SleepRules.progress(records: [record(night, at: target.addingTimeInterval(offset), target: target)],
                                            through: afterNight(night), calendar: calendar)
            #expect(value.onTimeTotal == expected)
            #expect(value.streak == expected)
        }
    }

    @Test func lateCheckInAfterMidnightUsesPreviousNightTarget() throws {
        let night = date(2026, 12, 21)
        let checkIn = date(2026, 12, 22, 0, 10)
        let schedules = Dictionary(uniqueKeysWithValues: (1...7).map { ($0, 10) })
        let target = try #require(SleepRules.target(for: checkIn, weekdayMinutes: schedules, calendar: calendar))
        #expect(BedtimePlanner.nightIdentifier(containing: checkIn, calendar: calendar)
                == BedtimePlanner.nightIdentifier(for: night, calendar: calendar))
        #expect(calendar.component(.day, from: target) == 22)
        #expect(calendar.component(.minute, from: target) == 10)
    }

    @Test func anUnrecordedCompletedNightConsumesTheWeeklyLamp() {
        let first = date(2026, 12, 21)
        let through = date(2026, 12, 23, 14)
        let result = SleepRules.progress(records: [record(first)], through: through, calendar: calendar)
        #expect(result.streak == 1)
        #expect(!result.lampAvailable)
        #expect(result.gifts == ["猫窝"])
    }

    @Test func emptyCurrentNightDoesNotCountAsMissed() {
        let first = date(2026, 12, 21)
        let result = SleepRules.progress(records: [record(first)], through: date(2026, 12, 22, 20), calendar: calendar)
        #expect(result.lampAvailable)
        #expect(result.streak == 1)
    }

    @Test func unrecordedMondayNightRefreshesLampWithoutCountingAMiss() {
        let saturday = date(2026, 12, 26)
        let sundayLate = record(date(2026, 12, 27), at: date(2026, 12, 28, 0, 1))
        let records = [record(saturday), sundayLate]
        let before = SleepRules.progress(records: records, through: date(2026, 12, 28, 11, 59), calendar: calendar)
        #expect(!before.lampAvailable)
        for sample in [records, [record(saturday)]] {
            let monday = SleepRules.progress(records: sample, through: date(2026, 12, 28, 12), calendar: calendar)
            #expect(monday.streak == 1)
            #expect(monday.lampAvailable)
            #expect(monday.onTimeTotal == 1)
        }
    }

    @Test func firstOnTimeNightAfterAMissWelcomesBack() {
        let first = date(2026, 12, 21)
        let third = calendar.date(byAdding: .day, value: 2, to: first)!
        let result = SleepRules.progress(records: [record(first), record(third)], through: afterNight(third), calendar: calendar)
        #expect(result.welcomedBack)
    }

    @Test func giftsStayAndRepeatedWeeklyMissesReturnToLastGiftThreshold() {
        let start = date(2026, 12, 21)
        var records: [SleepRecord] = []
        let events: [(Bool, Int)] = [(true, 1), (true, 2), (true, 3), (true, 4), (true, 5),
                                     (false, 5), (true, 6), (false, 6), (true, 7), (false, 7),
                                     (true, 8), (false, 7), (false, 7)]
        for (index, (onTime, expected)) in events.enumerated() {
            let night = calendar.date(byAdding: .day, value: index, to: start)!
            let parts = calendar.dateComponents([.year, .month, .day], from: night)
            let target = date(parts.year!, parts.month!, parts.day!, 23, 30)
            records.append(record(night, at: onTime ? target : target.addingTimeInterval(31 * 60), target: target))
            let value = SleepRules.progress(records: records, through: afterNight(night), calendar: calendar)
            #expect(value.streak == expected)
            #expect(value.gifts.contains("猫窝"))
            if index >= 2 { #expect(value.gifts.contains("阿贝贝")) }
            if index >= 4 { #expect(value.gifts.contains("逗猫棒")) }
        }
    }

    @Test func cumulativeOnTimeCountGrowsSizeAtSevenAndThirtyWithoutGoingBack() {
        let start = date(2026, 12, 21)
        let records = (0..<30).map { offset in
            record(calendar.date(byAdding: .day, value: offset, to: start)!)
        }
        for (count, size) in [(6, CatSize.kitten), (7, .teen), (29, .teen), (30, .adult)] {
            let result = SleepRules.progress(records: Array(records.prefix(count)),
                                             through: records[count - 1].date, calendar: calendar)
            #expect(result.size == size)
            #expect(result.onTimeTotal == count)
        }
        let afterMiss = SleepRules.progress(records: records, through: date(2027, 1, 23, 12), calendar: calendar)
        #expect(afterMiss.size == .adult)
        #expect(afterMiss.onTimeTotal == 30)
        #expect(afterMiss.gifts == ["猫窝", "阿贝贝", "逗猫棒", "小夜灯", "毛线球", "月亮抱枕", "猫爬架", "窗边吊床"])
        #expect(afterMiss.nightsToNextGift == 0)
    }

    @Test func changingBedtimeDoesNotRewriteTargetsAlreadyStored() throws {
        let night = date(2026, 12, 21)
        let storedTarget = try #require(SleepRules.target(for: date(2026, 12, 21, 22), weekdayMinutes: [2: 23 * 60 + 30], calendar: calendar))
        let recordValue = record(night, at: storedTarget, target: storedTarget)
        let changed = try #require(SleepRules.target(for: date(2026, 12, 21, 22), weekdayMinutes: [2: 22 * 60], calendar: calendar))
        #expect(storedTarget != changed)
        #expect(recordValue.target == storedTarget)
        #expect(SleepRules.progress(records: [recordValue], through: afterNight(night), calendar: calendar).onTimeTotal == 1)
    }

    @Test func timezoneChangeKeepsRecordedNightIdentifiersAndCountsEachOnlyOnce() {
        let night = date(2026, 12, 21)
        let item = record(night)
        let previous = record(date(2026, 12, 20))
        var shifted = calendar
        shifted.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        #expect(BedtimePlanner.nightIdentifier(containing: item.date, calendar: shifted) == previous.nightID)
        let result = SleepRules.progress(records: [item, previous, item], through: item.date, calendar: shifted)
        #expect(result.onTimeTotal == 2)
        #expect(result.streak == 2)
        #expect(result.lampAvailable)
    }

    @Test func legacyRecordWithoutTargetLoadsAndDoesNotChangeProgress() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "sleep-cat-legacy-\(UUID().uuidString).json")
        let bytes = Data("[{\"nightID\":\"cat-night-20261221\",\"date\":\"2026-12-22T07:00:00Z\"}]".utf8)
        try bytes.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let oldRecord = try #require(RecordStore.load(from: url).first)
        #expect(oldRecord.target == nil)
        #expect(!oldRecord.isBackfill)
        let result = SleepRules.progress(records: [oldRecord], through: date(2026, 12, 22, 14), calendar: calendar)
        #expect(result.onTimeTotal == 0)
        #expect(result.streak == 0)
        #expect(result.lampAvailable)
    }

    @Test func saveLoadKeepsFractionalCheckInAndReadsLegacyISODateTogether() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "sleep-cat-mixed-\(UUID().uuidString).json")
        let bytes = Data("[{\"nightID\":\"cat-night-20261221\",\"date\":\"2026-12-22T07:00:00Z\"}]".utf8)
        try bytes.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let legacy = try #require(RecordStore.load(from: url).first)
        let night = date(2026, 12, 22)
        let target = date(2026, 12, 22, 23, 30)
        let modern = SleepRecord(date: target.addingTimeInterval(30 * 60 + 0.5), target: target, calendar: calendar, isBackfill: true)
        try RecordStore.save([legacy, modern], to: url)
        let loaded = try RecordStore.load(from: url)
        let persistedModern = try #require(loaded.first { $0.nightID == modern.nightID })
        #expect(persistedModern == modern)
        #expect(persistedModern.isBackfill)
        #expect(persistedModern.date == modern.date)
        #expect(persistedModern.target == modern.target)
        #expect(SleepRules.progress(records: [persistedModern], through: afterNight(night), calendar: calendar).onTimeTotal == 0)
    }
}
