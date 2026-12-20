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
        moveLevel.level = level
        // Keep the card on the plan in step with the new level.
        entry?.apply(moveLevel.target(for: exercise))
    }

    func libraryTarget(level: Int, context: ModelContext) -> Target {
        let moveLevel = PlanWriter(context: context).level(for: exercise)
        return Ladder.target(for: exercise.moveType, level: level,
                             baseWeight: moveLevel.baseWeight, weightStep: moveLevel.weightStep)
    }

    var musclesText: String? {
        if exercise.primaryMuscles.isEmpty { return nil }
        return exercise.primaryMuscles.map(\.prettyName).joined(separator: ", ")
    }
}
