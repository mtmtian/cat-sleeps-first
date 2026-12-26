import Foundation

struct SleepRecord: Codable, Identifiable, Equatable {
    let nightID: String
    let date: Date
    let target: Date?
    let isBackfill: Bool

    // Preserve the wall clock of the tap even if the phone later changes calendar or zone.
    fileprivate let utcOffset: Int?
    var id: String { nightID }

    init(date: Date, target: Date?, calendar: Calendar, isBackfill: Bool = false) {
        self.init(nightID: BedtimePlanner.nightIdentifier(containing: date, calendar: calendar),
                  date: date, target: target, isBackfill: isBackfill,
                  utcOffset: calendar.timeZone.secondsFromGMT(for: date))
    }

    init(nightID: String, date: Date, target: Date?, isBackfill: Bool = false, utcOffset: Int? = nil) {
        self.nightID = nightID
        self.date = date
        self.target = target
        self.isBackfill = isBackfill
        self.utcOffset = utcOffset
    }

    private enum CodingKeys: String, CodingKey {
        case nightID, date, target, isBackfill, dateSubsecond, utcOffset
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        nightID = try values.decode(String.self, forKey: .nightID)
        utcOffset = try values.decodeIfPresent(Int.self, forKey: .utcOffset)
        let storedDate = try values.decode(Date.self, forKey: .date)
        date = storedDate.addingTimeInterval(try values.decodeIfPresent(TimeInterval.self, forKey: .dateSubsecond) ?? 0)
        target = try values.decodeIfPresent(Date.self, forKey: .target)
        isBackfill = try values.decodeIfPresent(Bool.self, forKey: .isBackfill) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeIfPresent(utcOffset, forKey: .utcOffset)
        try values.encode(nightID, forKey: .nightID)
        // Keep the previous ISO date field readable without rounding a late tap into the window.
        let seconds = date.timeIntervalSinceReferenceDate
        let dateSubsecond = seconds - floor(seconds)
        try values.encode(Date(timeIntervalSinceReferenceDate: floor(seconds)), forKey: .date)
        try values.encodeIfPresent(target, forKey: .target)
        try values.encode(isBackfill, forKey: .isBackfill)
        if dateSubsecond > 0 { try values.encode(dateSubsecond, forKey: .dateSubsecond) }
    }
}

enum CatSize: String, Equatable {
    case kitten = "幼猫"
    case teen = "少年猫"
    case adult = "成猫"
}

struct NightProgress: Equatable {
    let streak: Int
    let lampAvailable: Bool
    let gifts: [String]
    let nightsToNextGift: Int
    let onTimeTotal: Int
    let size: CatSize
    let welcomedBack: Bool
}

enum SleepRules {
    private static let onTimeWindow: ClosedRange<TimeInterval> = -7200...1800

    private static let gifts: [(night: Int, name: String)] = [
        (1, "猫窝"), (3, "阿贝贝"), (5, "逗猫棒"), (7, "小夜灯"),
        (10, "毛线球"), (14, "月亮抱枕"), (21, "猫爬架"), (30, "窗边吊床")
    ]

    private static let days: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    // UTC midnight represents the local date on which a night began, not the instant of bedtime.
    private static func nightDay(at date: Date, offset: Int) -> Date {
        BedtimePlanner.nightDate(containing: date.addingTimeInterval(TimeInterval(offset)), calendar: days)
    }

    private static func recordedNight(of record: SleepRecord, calendar: Calendar) -> Date {
        if let offset = record.utcOffset { return nightDay(at: record.date, offset: offset) }

        // Old files have only the local label and the tap instant. Search the possible local
        // nights (UTC−12 through UTC+14) instead of treating the label's year as Gregorian.
        let anchor = nightDay(at: record.date, offset: 0)
        for identifier in [calendar.identifier, .gregorian] {
            var labels = Calendar(identifier: identifier)
            labels.timeZone = days.timeZone
            for delta in [0, -1, 1] {
                if let candidate = days.date(byAdding: .day, value: delta, to: anchor),
                   BedtimePlanner.nightIdentifier(for: candidate, calendar: labels) == record.nightID {
                    return candidate
                }
            }
        }
        return nightDay(at: record.date, offset: calendar.timeZone.secondsFromGMT(for: record.date))
    }

    static func completedNightIDs(records: [SleepRecord], calendar: Calendar) -> Set<String> {
        var labels = calendar
        labels.timeZone = days.timeZone
        return Set(records.map { BedtimePlanner.nightIdentifier(for: recordedNight(of: $0, calendar: calendar), calendar: labels) })
    }

    // Returns nil when the existing history should be left untouched.
    static func recording(records: [SleepRecord], candidate: SleepRecord, calendar: Calendar) -> [SleepRecord]? {
        let candidateNight = recordedNight(of: candidate, calendar: calendar)
        guard let index = records.firstIndex(where: {
            recordedNight(of: $0, calendar: calendar) == candidateNight
        }) else {
            return [candidate] + records
        }

        guard let previousTarget = records[index].target,
              records[index].date.timeIntervalSince(previousTarget) < onTimeWindow.lowerBound,
              let target = candidate.target,
              onTimeWindow.contains(candidate.date.timeIntervalSince(target)) else { return nil }

        var updated = records
        updated[index] = candidate
        return updated
    }

    static func progress(records: [SleepRecord], through now: Date, calendar: Calendar) -> NightProgress {
        let byNight = Dictionary(records.map { (recordedNight(of: $0, calendar: calendar), $0) }, uniquingKeysWith: { first, _ in first })
        let currentDay = nightDay(at: now, offset: calendar.timeZone.secondsFromGMT(for: now))
        // Travel can put a saved night ahead of the current local date. Keep its earned progress.
        let lastDay = max(byNight.keys.max() ?? currentDay, currentDay)
        var day = byNight.keys.min() ?? currentDay
        var activeWeek: Date?
        var streak = 0
        var lampAvailable = true
        var onTimeTotal = 0
        var lastWasMiss = false
        var welcomedBack = false

        while day <= lastDay {
            let week = days.dateInterval(of: .weekOfYear, for: day)?.start ?? day
            if activeWeek != week {
                lampAvailable = true
                activeWeek = week
            }

            let record = byNight[day]
            if let record, let target = record.target,
               onTimeWindow.contains(record.date.timeIntervalSince(target)) {
                streak += 1
                onTimeTotal += 1
                if lastWasMiss && day == currentDay { welcomedBack = true }
                lastWasMiss = false
            } else if record?.target != nil || (record == nil && day < currentDay) {
                // A late tap and a completed empty night count alike. Unknown old targets are neutral.
                if lampAvailable {
                    lampAvailable = false
                } else {
                    streak = gifts.last(where: { $0.night <= streak })?.night ?? 0
                }
                lastWasMiss = true
            }

            guard let next = days.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }

        // A setback always stops at the last earned gift, so this prefix never shrinks.
        let nextGift = gifts.first { $0.night > streak }
        return NightProgress(streak: streak, lampAvailable: lampAvailable,
                             gifts: gifts.prefix { $0.night <= streak }.map(\.name),
                             nightsToNextGift: nextGift.map { $0.night - streak } ?? 0,
                             onTimeTotal: onTimeTotal,
                             size: onTimeTotal >= 30 ? .adult : onTimeTotal >= 7 ? .teen : .kitten,
                             welcomedBack: welcomedBack)
    }

    static func target(for date: Date, weekdayMinutes: [Int: Int], calendar: Calendar) -> Date? {
        let night = BedtimePlanner.nightDate(containing: date, calendar: calendar)
        return BedtimePlanner.bedtime(forNight: night, weekdayMinutes: weekdayMinutes, calendar: calendar)
    }
}
