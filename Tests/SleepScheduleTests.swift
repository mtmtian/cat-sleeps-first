import Foundation
import UIKit
import Testing
@testable import SleepCat

struct SleepScheduleTests {
    @Test func bundledCatIllustrationIsPresentAndDecodable() throws {
        let imageURL = try #require(Bundle.main.url(forResource: "cat", withExtension: "png"))
        #expect(UIImage(contentsOfFile: imageURL.path) != nil)
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return value
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private var weekdayTimes: [Int: Int] {
        Dictionary(uniqueKeysWithValues: (1...7).map { ($0, $0 == 1 || $0 == 7 ? 22 * 60 : 23 * 60 + 30) })
    }

    @Test func plansFourteenNightsWithFortyTwoUniqueIdentifiers() {
        let plan = BedtimePlanner.pendingPlan(now: date(2026, 12, 27, 12, 0), weekdayMinutes: weekdayTimes, calendar: calendar)

        #expect(plan.count == 42)
        #expect(Set(plan.map(\.id)).count == 42)
        #expect(Set(plan.map(\.night)).count == 14)
        #expect(plan.filter { $0.moment == .before }.count == 14)
        #expect(plan.filter { $0.moment == .bedtime }.count == 14)
        #expect(plan.filter { $0.moment == .lastCall }.count == 14)
    }

    @Test func afterMidnightBedtimeBelongsToPreviousNight() throws {
        let night = date(2026, 12, 26, 12, 0)
        let weekday = calendar.component(.weekday, from: night)
        let plan = BedtimePlanner.pendingPlan(now: date(2026, 12, 26, 12, 0),
                                             weekdayMinutes: [weekday: 10], calendar: calendar, nights: 1)
        let bedtime = try #require(plan.first { $0.moment == .bedtime })
        let reminders = plan.filter { $0.nightID == bedtime.nightID }

        #expect(reminders.count == 3)
        #expect(calendar.component(.hour, from: bedtime.bedtime) == 0)
        #expect(calendar.component(.minute, from: bedtime.bedtime) == 10)
        #expect(calendar.isDate(bedtime.night, inSameDayAs: night))
        #expect(calendar.isDate(bedtime.fireDate, inSameDayAs: date(2026, 12, 27, 0, 10)))
        #expect(bedtime.id.hasPrefix(BedtimePlanner.nightIdentifier(for: night, calendar: calendar)))
        #expect(Set(reminders.map(\.fireDate)) == Set([date(2026, 12, 26, 23, 40), date(2026, 12, 27, 0, 10), date(2026, 12, 27, 0, 30)]))
    }

    @Test func bedtimeUsesCalendarDayAcrossSpringDSTAndNightOwnershipIsCentralized() throws {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = TimeZone(identifier: "America/New_York")!
        let night = newYork.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 12))!
        let now = newYork.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 12))!
        let weekday = newYork.component(.weekday, from: night)
        let plan = BedtimePlanner.pendingPlan(now: now, weekdayMinutes: [weekday: 2 * 60 + 10],
                                              calendar: newYork, nights: 1)
        let bedtime = try #require(plan.first { $0.moment == .bedtime })
        let nextDay = newYork.date(byAdding: .day, value: 1, to: night)!
        let expected = newYork.date(bySettingHour: 2, minute: 10, second: 0, of: nextDay)!

        #expect(bedtime.bedtime == expected)
        #expect(newYork.isDate(bedtime.bedtime, inSameDayAs: nextDay))
        #expect(bedtime.nightID == BedtimePlanner.nightIdentifier(containing: night, calendar: newYork))
        #expect(BedtimePlanner.nightIdentifier(containing: expected, calendar: newYork) == bedtime.nightID)
    }

    @Test func invalidSettingsProduceNoReminderPlan() {
        let invalid = BedtimePlanner.weekdayMinutes(workday: 12 * 60, weekend: 22 * 60)
        #expect(!BedtimePlanner.isAllowedBedtime(12 * 60))
        #expect(BedtimePlanner.pendingPlan(now: date(2026, 12, 27, 12, 0),
                                           weekdayMinutes: invalid, calendar: calendar).isEmpty)
    }

    @Test func corruptRecordFileThrowsAndKeepsOriginalBytes() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "sleep-cat-records-\(UUID().uuidString).json")
        let original = Data("{not valid json".utf8)
        try original.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        var loadFailed = false
        do {
            _ = try RecordStore.load(from: url)
        } catch {
            loadFailed = true
        }

        #expect(loadFailed)
        #expect(try Data(contentsOf: url) == original)
    }

    @Test func changingTheTimeProducesStableUniqueRequests() {
        let now = date(2026, 12, 27, 12, 0)
        let changed = Dictionary(uniqueKeysWithValues: (1...7).map { ($0, 22 * 60 + 15) })
        let first = BedtimePlanner.pendingPlan(now: now, weekdayMinutes: weekdayTimes, calendar: calendar)
        let second = BedtimePlanner.pendingPlan(now: now, weekdayMinutes: changed, calendar: calendar)
        let existing = first.map { ExistingReminder(id: $0.id, fireDate: $0.fireDate) }
        let changes = ReminderReconciler.changes(plan: second, existing: existing, prefix: "cat-night-")

        #expect(second.count == 42)
        #expect(Set(second.map(\.id)).count == 42)
        #expect(Set(first.map(\.id)) == Set(second.map(\.id)))
        #expect(second.allSatisfy { calendar.component(.minute, from: $0.bedtime) == 15 })
        #expect(changes.removeIDs.count == 42)
        #expect(changes.add.count == 42)
    }

    @Test func completingTheCurrentNightRemovesItAndPreservesTheNextNight() throws {
        let now = date(2026, 12, 27, 12, 0)
        let before = BedtimePlanner.pendingPlan(now: now, weekdayMinutes: weekdayTimes, calendar: calendar)
        let tonight = try #require(before.first).nightID
        let afterMarking = BedtimePlanner.pendingPlan(now: now, weekdayMinutes: weekdayTimes,
                                                     completedNightIDs: [tonight], calendar: calendar)
        let existing = before.map { ExistingReminder(id: $0.id, fireDate: $0.fireDate) }
        let changes = ReminderReconciler.changes(plan: afterMarking, existing: existing, prefix: "cat-night-")
        let nextNight = try #require(before.first { $0.nightID != tonight }).nightID

        #expect(afterMarking.filter { $0.nightID == tonight }.isEmpty)
        #expect(afterMarking.filter { $0.nightID == nextNight }.count == 3)
        #expect(changes.removeIDs == Set(before.filter { $0.nightID == tonight }.map(\.id)))
        #expect(changes.add.isEmpty)
    }

    @Test func returningAfterANightFillsOneMissingRequestAndTheNewNightOnlyOnce() throws {
        let beforeNow = date(2026, 12, 27, 12, 0)
        let before = BedtimePlanner.pendingPlan(now: beforeNow, weekdayMinutes: weekdayTimes, calendar: calendar)
        let expiredNight = try #require(before.first).nightID
        let missing = try #require(before.first { $0.nightID != expiredNight })
        let existing = before.filter { $0.id != missing.id }.map {
            ExistingReminder(id: $0.id, fireDate: $0.fireDate)
        }

        let afterNow = date(2026, 12, 28, 12, 0)
        let current = BedtimePlanner.pendingPlan(now: afterNow, weekdayMinutes: weekdayTimes, calendar: calendar)
        let changes = ReminderReconciler.changes(plan: current, existing: existing, prefix: "cat-night-")
        let newNightID = try #require(current.first { reminder in
            !before.contains { $0.nightID == reminder.nightID }
        }).nightID
        let newNightAdds = changes.add.filter { $0.nightID == newNightID }

        #expect(changes.removeIDs == Set(before.filter { $0.nightID == expiredNight }.map(\.id)))
        #expect(changes.add.contains(missing))
        #expect(newNightAdds.count == 3)
        #expect(changes.add.count == 4)

        let afterFirstRefresh = existing.filter { !changes.removeIDs.contains($0.id) }
            + changes.add.map { ExistingReminder(id: $0.id, fireDate: $0.fireDate) }
        let secondRefresh = ReminderReconciler.changes(plan: current, existing: afterFirstRefresh, prefix: "cat-night-")
        #expect(secondRefresh.removeIDs.isEmpty)
        #expect(secondRefresh.add.isEmpty)
    }
}
