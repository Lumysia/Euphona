import Foundation

extension EuphonaResult {
    public var voiceBalance: Double { min(max(timbre.score / 100, 0), 1) }
}

extension AnalysisRecord {
    public var voiceBalance: Double { min(max(timbreScore / 100, 0), 1) }
}
