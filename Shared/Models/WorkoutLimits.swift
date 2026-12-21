import Foundation

enum WorkoutLimits {
    static func liveRange(minimum: Int, maximum: Int) -> ClosedRange<Int> {
        let lower = max(1, minimum)
        return lower...max(lower, maximum)
    }

    static func record(_ text: String) -> Double? {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard let value = Double(input), validRecord(value) else { return nil }
        return value
    }

    static func validRecord(_ value: Double) -> Bool {
        value.isFinite && value > 0 && value <= Double(Int32.max)
    }

    static func validForImport(_ ex: Exercise) -> Bool {
        ex.sets <= 50 && ex.effectiveEmomRounds <= 120 && ex.reps <= 300 && (ex.subExercises ?? []).allSatisfy { $0.reps <= 300 }
            && (ex.pyramidSteps ?? []).allSatisfy { $0.reps <= 300 }
    }
}
