import Foundation

extension Double {
    func formatted(decimals: Int) -> String { formatted(.number.precision(.fractionLength(decimals))) }

    func hertz(decimals: Int = 0, signed: Bool = false) -> String {
        Measurement(value: self, unit: UnitFrequency.hertz).formatted(.measurement(
            width: .abbreviated, usage: .asProvided,
            numberFormatStyle: .number.precision(.fractionLength(decimals)).sign(strategy: signed ? .always(includingZero: false) : .automatic)))
    }

    func percent(decimals: Int = 1) -> String {
        (self / 100).formatted(.percent.precision(.fractionLength(decimals)))
    }

    func change(decimals: Int = 1) -> String {
        formatted(.number.precision(.fractionLength(decimals)).sign(strategy: .always(includingZero: false)))
    }

    var clock: String {
        Duration.seconds(Int(max(0, self))).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 2)))
    }
}

enum MetricFormat {
    case score, hertz

    func value(_ value: Double) -> String {
        switch self {
        case .score: value.formatted(decimals: 1)
        case .hertz: value.hertz()
        }
    }

    func change(_ change: Double) -> String {
        switch self {
        case .score: change.change()
        case .hertz: change.hertz(signed: true)
        }
    }

    var threshold: Double {
        switch self {
        case .score: 0.05
        case .hertz: 0.5
        }
    }
}
