import Foundation

struct SleepRecord: Codable, Identifiable, Equatable {
    let nightID: String
    let date: Date
    let target: Date?
    let isBackfill: Bool

    var id: String { nightID }

    init(nightID: String, date: Date, target: Date?, isBackfill: Bool = false) {
        self.nightID = nightID
        self.date = date
        self.target = target
        self.isBackfill = isBackfill
    }

    private enum CodingKeys: String, CodingKey {
        case nightID, date, target, isBackfill, dateSubsecond
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        nightID = try values.decode(String.self, forKey: .nightID)
        let storedDate = try values.decode(Date.self, forKey: .date)
        date = storedDate.addingTimeInterval(try values.decodeIfPresent(TimeInterval.self, forKey: .dateSubsecond) ?? 0)
        target = try values.decodeIfPresent(Date.self, forKey: .target)
        isBackfill = try values.decodeIfPresent(Bool.self, forKey: .isBackfill) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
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
    private static let gifts: [(night: Int, name: String)] = [
        (1, "猫窝"), (3, "阿贝贝"), (5, "逗猫棒"), (7, "小夜灯"),
        (10, "毛线球"), (14, "月亮抱枕"), (21, "猫爬架"), (30, "窗边吊床")
    ]

    static func progress(records: [SleepRecord], through now: Date, calendar: Calendar) -> NightProgress {
        let byNight = Dictionary(records.map { ($0.nightID, $0) }, uniquingKeysWith: { first, _ in first })
        let currentID = BedtimePlanner.nightIdentifier(containing: now, calendar: calendar)
        // Travel can put a saved night ahead of the current local date. Keep its earned progress.
        guard let firstID = byNight.keys.min(), let firstDay = nightDate(firstID),
              let lastDay = nightDate(max(byNight.keys.max() ?? currentID, currentID)) else {
            return NightProgress(streak: 0, lampAvailable: true, gifts: [], nightsToNextGift: 1,
                                 onTimeTotal: 0, size: .kitten, welcomedBack: false)
        }

        // Walk the stored day labels without converting historical timestamps to today's zone.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        var activeWeek: Date?
        var streak = 0
        var lampAvailable = true
        var onTimeTotal = 0
        var lastWasMiss = false
        var welcomedBack = false
        var day = firstDay

        while day <= lastDay {
            let id = BedtimePlanner.nightIdentifier(for: day, calendar: calendar)
            let week = calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? day
            if activeWeek != week {
                lampAvailable = true
                activeWeek = week
            }

            let record = byNight[id]
            if let record, let target = record.target,
               (-7200...1800).contains(record.date.timeIntervalSince(target)) {
                streak += 1
                onTimeTotal += 1
                if lastWasMiss && id == currentID { welcomedBack = true }
                lastWasMiss = false
            } else if record?.target != nil || (record == nil && id < currentID) {
                // A late tap and a completed empty night count alike. Unknown old targets are neutral.
                if lampAvailable {
                    lampAvailable = false
                } else {
                    streak = gifts.last(where: { $0.night <= streak })?.night ?? 0
                }
                lastWasMiss = true
            }

            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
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

    private static func nightDate(_ id: String) -> Date? {
        guard id.hasPrefix("cat-night-"), id.count == 18 else { return nil }
        let digits = id.suffix(8)
        guard let year = Int(digits.prefix(4)), let month = Int(digits.dropFirst(4).prefix(2)),
              let day = Int(digits.suffix(2)) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.date(from: DateComponents(year: year, month: month, day: day))
    }
}
