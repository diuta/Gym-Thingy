import Foundation

struct Target: Equatable {
    var sets: Int
    var reps: Int?
    var seconds: Int?
    var weight: Double?

    var text: String {
        if let seconds = seconds {
            return sets == 1 ? "\(seconds) sec" : "\(sets) × \(seconds) sec"
        }
        let repsText = "\(sets) × \(reps ?? 0)"
        if let weight = weight {
            let weightText = weight == weight.rounded() ? String(Int(weight)) : String(weight)
            return "\(repsText) @ \(weightText) kg"
        }
        return repsText
    }
}

enum Ladder {
    static func target(for type: MoveType, level: Int, baseWeight: Double = 10, weightStep: Double = 2.5) -> Target {
        let level = min(max(level, 1), 12)
        let t = Double(level - 1) / 11

        switch type {
        case .reps:
            let sets = 3 + Int((2 * t).rounded())
            let reps = 6 + Int((14 * t).rounded())
            return Target(sets: sets, reps: reps, seconds: nil, weight: nil)

        case .timed:
            let seconds = 20 + Int((70 * t).rounded())
            let sets = level <= 6 ? 1 : (level <= 10 ? 2 : 3)
            return Target(sets: sets, reps: nil, seconds: seconds, weight: nil)

        case .weighted:
            let sets = 3 + Int((2 * t).rounded())
            let reps = 12 - Int((7 * t).rounded())
            let weight = baseWeight + Double(level - 1) * weightStep
            return Target(sets: sets, reps: reps, seconds: nil, weight: weight)
        }
    }
}
