import Foundation

enum GMFormat {
    static func currency(cents: Int, code: String = "EUR") -> String {
        (Double(cents) / 100).formatted(.currency(code: code))
    }

    static func quantity(_ value: Double?, unit: String) -> String {
        guard let value else { return "—" }
        return "\(value.formatted(.number.precision(.fractionLength(0...1)))) \(unit)"
    }

    static func duration(start: Date?, end: Date?) -> String {
        guard let start, let end else { return "—" }
        let minutes = max(0, Int(end.timeIntervalSince(start) / 60))
        return "\(minutes) min"
    }

    static func workoutLoad(from input: String) -> Double? {
        let normalized = input
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), value.isFinite, (0...10_000).contains(value) else { return nil }
        return value
    }
}
