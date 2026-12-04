import Foundation

public struct Streak: Sendable, Equatable {
    public var days: Int
    public var activeToday: Bool
    public var week: [Bool]

    public init(activity dates: [Date], today: Date = .now, calendar: Calendar = .current) {
        let active = Set(dates.map { calendar.startOfDay(for: $0) })
        let start = calendar.startOfDay(for: today)
        let day = { (offset: Int) in calendar.date(byAdding: .day, value: -offset, to: start)! }
        activeToday = active.contains(start)
        var count = 0
        var offset = activeToday ? 0 : 1
        while active.contains(day(offset)) {
            count += 1
            offset += 1
        }
        days = count
        week = (0..<7).reversed().map { active.contains(day($0)) }
    }

    public static func extends(at date: Date, activity dates: [Date], calendar: Calendar = .current) -> Bool {
        !dates.contains { $0 < date && calendar.isDate($0, inSameDayAs: date) }
    }
}
