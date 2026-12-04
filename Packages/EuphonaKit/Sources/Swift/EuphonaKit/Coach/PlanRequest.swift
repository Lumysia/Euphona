import Foundation

public struct PlanRequest: Sendable, Equatable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case easier
        case harder
        case rest
        case focus
        case reset
    }

    public var kind: Kind
    public var skill: Skill?
    public var date: Date

    public init(_ kind: Kind, skill: Skill? = nil, date: Date = .now) {
        self.kind = kind
        self.skill = kind == .focus ? skill : nil
        self.date = date
    }
}

public struct PlanRequests: Sendable, Equatable {
    public var levelShift = 0
    public var focus: Skill?
    public var rest = false

    public static let none = PlanRequests()
    public static let maximumShift = 2

    public init() {}

    public init(_ requests: [PlanRequest], on day: Date = .now, calendar: Calendar = .current) {
        for request in requests.sorted(by: { $0.date < $1.date }) where calendar.isDate(request.date, inSameDayAs: day) {
            apply(request)
        }
    }

    public mutating func apply(_ request: PlanRequest) {
        switch request.kind {
        case .easier: levelShift = max(levelShift - 1, -Self.maximumShift)
        case .harder: levelShift = min(levelShift + 1, Self.maximumShift)
        case .rest: rest = true
        case .focus:
            if request.skill != focus { levelShift = 0 }
            focus = request.skill
        case .reset: self = .none
        }
    }
}
