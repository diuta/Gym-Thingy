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
            return "\(repsText) @ \(weight.weightText)"
        }
        return repsText
    }
}

extension Double {
    // Weights are stored in kg. Shown with the locale's number format and unit name.
    var weightText: String {
        Measurement(value: self, unit: UnitMass.kilograms).formatted(.measurement(width: .abbreviated, usage: .asProvided))
    }
}

enum Ladder {
    static let levels = 1...12
    static let startLevel = 2
    static let defaultBaseWeight = 10.0
    static let defaultWeightStep = 2.5

    // Starting weight in kg. Saved weights are not changed.
    static func baseWeight(for equipment: String) -> Double {
        let weights: [String: Double] = [
            "dumbbell": 5, "medicine ball": 4, "kettlebell": 8, "barbell": 20, "olympic barbell": 20,
            "smith machine": 20, "leverage machine": 20, "trap bar": 30, "sled machine": 40]
        return weights[equipment] ?? defaultBaseWeight
    }

    static func target(for type: MoveType, level: Int,
                       baseWeight: Double = defaultBaseWeight, weightStep: Double = defaultWeightStep) -> Target {
        let level = min(max(level, levels.lowerBound), levels.upperBound)
        let t = Double(level - 1) / Double(levels.count - 1)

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
