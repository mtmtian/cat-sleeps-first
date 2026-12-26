import Foundation
import UserNotifications

enum ReminderMoment: String, CaseIterable, Sendable {
    case before
    case bedtime
    case lastCall

    var offset: TimeInterval {
        switch self {
        case .before: -30 * 60
        case .bedtime: 0
        case .lastCall: 20 * 60
        }
    }

    var title: String {
        switch self {
        case .before: "猫困了，准备收尾吧"
        case .bedtime: "我上床等你啦"
        case .lastCall: "猫先睡了，给你留了位置"
        }
    }
}

struct PlannedReminder: Identifiable, Equatable, Sendable {
    let night: Date
    let bedtime: Date
    let moment: ReminderMoment
    let fireDate: Date
    let nightID: String
    var id: String { "\(nightID)-\(moment.rawValue)" }
}

struct ExistingReminder: Equatable, Sendable {
    let id: String
    let fireDate: Date?
}

struct ReminderChanges: Equatable, Sendable {
    let removeIDs: Set<String>
    let add: [PlannedReminder]
}

private struct PendingSnapshot: Encodable {
    let id: String
    let fireDate: Date?
    let title: String
    let attachmentCount: Int
}

enum ReminderReconciler {
    static func changes(plan: [PlannedReminder], existing: [ExistingReminder], prefix: String) -> ReminderChanges {
        let existingByID = Dictionary(existing.filter { $0.id.hasPrefix(prefix) }.map { ($0.id, $0) },
                                     uniquingKeysWith: { first, _ in first })
        let plannedByID = Dictionary(uniqueKeysWithValues: plan.map { ($0.id, $0) })
        let removeIDs = Set(existingByID.compactMap { id, reminder -> String? in
            guard let planned = plannedByID[id], let fireDate = reminder.fireDate,
                  abs(fireDate.timeIntervalSince(planned.fireDate)) < 1 else { return id }
            return nil
        })
        let preserved = Set(existingByID.keys).subtracting(removeIDs)
        return ReminderChanges(removeIDs: removeIDs,
                               add: plan.filter { !preserved.contains($0.id) })
    }
}

enum BedtimePlanner {
    static let horizon = 14

    static func nightIdentifier(for night: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: night)
        return String(format: "cat-night-%04d%02d%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func nightDate(containing date: Date, calendar: Calendar = .current) -> Date {
        let day = calendar.startOfDay(for: date)
        return calendar.component(.hour, from: date) < 12
            ? calendar.date(byAdding: .day, value: -1, to: day) ?? day : day
    }

    static func nightIdentifier(containing date: Date, calendar: Calendar = .current) -> String {
        nightIdentifier(for: nightDate(containing: date, calendar: calendar), calendar: calendar)
    }

    /// Weekday keys use Calendar weekday values, where Sunday is 1 and Saturday is 7.
    static func plan(
        now: Date,
        weekdayMinutes: [Int: Int],
        calendar inputCalendar: Calendar = .current,
        nights: Int = horizon
    ) -> [PlannedReminder] {
        guard nights > 0, weekdayMinutes.values.allSatisfy(isAllowedBedtime) else { return [] }
        var calendar = inputCalendar
        calendar.timeZone = inputCalendar.timeZone
        let today = calendar.startOfDay(for: now)
        var bedtimes: [(night: Date, bedtime: Date)] = []

        // Starting yesterday lets a 00:10 bedtime remain attached to the preceding night.
        for dayOffset in -1...nights + 2 {
            guard let night = calendar.date(byAdding: .day, value: dayOffset, to: today),
                  let bedtime = bedtime(forNight: night, weekdayMinutes: weekdayMinutes, calendar: calendar)
            else { continue }
            if bedtime.addingTimeInterval(ReminderMoment.lastCall.offset) > now {
                bedtimes.append((night, bedtime))
            }
        }

        return bedtimes.sorted { $0.bedtime < $1.bedtime }.prefix(nights).flatMap { item in
            ReminderMoment.allCases.map { moment in
                PlannedReminder(night: item.night, bedtime: item.bedtime, moment: moment,
                                fireDate: item.bedtime.addingTimeInterval(moment.offset),
                                nightID: nightIdentifier(for: item.night, calendar: calendar))
            }
        }
    }

    static func bedtime(forNight night: Date, weekdayMinutes: [Int: Int], calendar: Calendar) -> Date? {
        guard let weekday = calendar.dateComponents([.weekday], from: night).weekday,
              let minuteOfDay = weekdayMinutes[weekday], isAllowedBedtime(minuteOfDay) else { return nil }
        let hour = minuteOfDay / 60
        let targetDay: Date
        if hour < 12 {
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: night) else { return nil }
            targetDay = nextDay
        } else {
            targetDay = night
        }
        return calendar.date(bySettingHour: hour, minute: minuteOfDay % 60, second: 0, of: targetDay)
    }

    static func pendingPlan(now: Date, weekdayMinutes: [Int: Int], completedNightIDs: Set<String> = [],
                            calendar: Calendar = .current, nights: Int = horizon) -> [PlannedReminder] {
        plan(now: now, weekdayMinutes: weekdayMinutes, calendar: calendar, nights: nights)
            .filter { $0.fireDate > now && !completedNightIDs.contains($0.nightID) }
    }

    static func isAllowedBedtime(_ minuteOfDay: Int) -> Bool {
        (0...359).contains(minuteOfDay) || (1080...1439).contains(minuteOfDay)
    }

    static func weekdayMinutes(workday: Int, weekend: Int) -> [Int: Int] {
        Dictionary(uniqueKeysWithValues: (1...7).map { day in
            (day, (day == 1 || day == 7) ? weekend : workday)
        })
    }
}

@MainActor
final class BedtimeScheduler {
    private let center: UNUserNotificationCenter
    private let calendar: Calendar
    private let identifierPrefix = "cat-night-"
    private let imageURL: URL
    private var operationTail: Task<Result<Void, Error>, Never>?

    init(
        center: UNUserNotificationCenter = .current(),
        calendar: Calendar = .current,
        imageURL: URL
    ) {
        self.center = center
        self.calendar = calendar
        self.imageURL = imageURL
    }

    func requestPermissionAndSchedule(now: Date = .now, weekdayMinutes: [Int: Int],
                                      records: [SleepRecord]) async throws -> Bool {
        var allowed = false
        try await serialize {
            allowed = try await self.center.requestAuthorization(options: [.alert, .sound])
            guard allowed else { return }
            try await self.refreshNow(now: now, weekdayMinutes: weekdayMinutes, records: records)
        }
        return allowed
    }

    /// Keeps future IDs stable, removes stale requests, and fills missing requests after foregrounding.
    func refresh(now: Date = .now, weekdayMinutes: [Int: Int], records: [SleepRecord]) async throws {
        try await serialize {
            let settings = await self.center.notificationSettings()
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            try await self.refreshNow(now: now, weekdayMinutes: weekdayMinutes, records: records)
        }
    }

    func markAsleep(at date: Date = .now) async throws {
        try await serialize {
            await self.markAsleepNow(at: date)
        }
    }

    private func refreshNow(now: Date, weekdayMinutes: [Int: Int], records: [SleepRecord]) async throws {
        // Match the calendar used for the plan, even if system preferences changed while running.
        let completedNightIDs = SleepRules.completedNightIDs(records: records, calendar: calendar)
        let plan = BedtimePlanner.pendingPlan(now: now, weekdayMinutes: weekdayMinutes,
                                              completedNightIDs: completedNightIDs, calendar: calendar)
        let existing = await center.pendingNotificationRequests()
        let snapshots = existing.map {
            ExistingReminder(id: $0.identifier, fireDate: ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate())
        }
        let changes = ReminderReconciler.changes(plan: plan, existing: snapshots, prefix: identifierPrefix)
        center.removePendingNotificationRequests(withIdentifiers: Array(changes.removeIDs))
        for item in changes.add {
            try await add(item)
        }
    }

    private func markAsleepNow(at date: Date) async {
        let nightID = BedtimePlanner.nightIdentifier(containing: date, calendar: calendar)
        let pending = await center.pendingNotificationRequests()
        let identifiers = pending.map(\.identifier).filter { $0.hasPrefix(nightID + "-") }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func pendingRequests() async -> [UNNotificationRequest] {
        let requests = await center.pendingNotificationRequests()
        return requests.filter { $0.identifier.hasPrefix(identifierPrefix) }
    }

    func exportPending() async throws {
        #if DEBUG && targetEnvironment(simulator)
        let snapshots = await pendingRequests().map { request in
            PendingSnapshot(id: request.identifier, fireDate: (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate(),
                            title: request.content.title, attachmentCount: request.content.attachments.count)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(snapshots).write(to: URL.documentsDirectory.appending(path: "pending.json"), options: .atomic)
        #endif
    }

    private func serialize(_ operation: @escaping @MainActor () async throws -> Void) async throws {
        let previous = operationTail
        let next = Task { @MainActor in
            _ = await previous?.value
            do {
                try await operation()
                return Result<Void, Error>.success(())
            } catch {
                return Result<Void, Error>.failure(error)
            }
        }
        operationTail = next
        try await next.value.get()
    }

    private func add(_ reminder: PlannedReminder) async throws {
        let content = UNMutableNotificationContent()
        content.title = reminder.moment.title
        content.body = "猫先睡了，给你留个舒服的位置。"
        #if !targetEnvironment(simulator)
        content.sound = .default
        #endif
        let temporaryDirectory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporaryDirectory) }
        let temporaryImage = temporaryDirectory.appending(path: "cat.png")
        try FileManager.default.copyItem(at: imageURL, to: temporaryImage)
        content.attachments = [try UNNotificationAttachment(identifier: reminder.id, url: temporaryImage)]
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: reminder.fireDate)
        let request = UNNotificationRequest(identifier: reminder.id, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        try await center.add(request)
    }

}
