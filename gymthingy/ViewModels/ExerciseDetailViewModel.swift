import Foundation
import SwiftData

@Observable class ExerciseDetailViewModel {
    let exercise: Exercise
    let entry: PlanEntry?

    init(exercise: Exercise, entry: PlanEntry? = nil) {
        self.exercise = exercise
        self.entry = entry
    }

    func setLevel(_ level: Int, context: ModelContext) {
        let moveLevel = PlanWriter(context: context).level(for: exercise)
        moveLevel.level = min(max(level, 1), 12)
    }

    func libraryTarget(level: Int, context: ModelContext) -> Target {
        let moveLevel = PlanWriter(context: context).level(for: exercise)
        return Ladder.target(for: exercise.moveType, level: level,
                             baseWeight: moveLevel.baseWeight, weightStep: moveLevel.weightStep)
    }

    func resetTarget(of entry: PlanEntry, context: ModelContext) {
        let moveLevel = PlanWriter(context: context).level(for: exercise)
        let target = Ladder.target(for: exercise.moveType, level: moveLevel.level,
                                   baseWeight: moveLevel.baseWeight, weightStep: moveLevel.weightStep)
        entry.sets = target.sets
        entry.reps = target.reps
        entry.seconds = target.seconds
        entry.weight = target.weight
    }

    var musclesText: String? {
        guard let muscles = exercise.primaryMuscles, !muscles.isEmpty else { return nil }
        return muscles
            .map { $0.replacingOccurrences(of: "_", with: " ").capitalized }
            .joined(separator: ", ")
    }
}
