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
    }

    func libraryTarget(level: Int, context: ModelContext) -> Target {
        let moveLevel = PlanWriter(context: context).level(for: exercise)
        return Ladder.target(for: exercise.moveType, level: level,
                             baseWeight: moveLevel.baseWeight, weightStep: moveLevel.weightStep)
    }

    func resetTarget(of entry: PlanEntry, context: ModelContext) {
        let moveLevel = PlanWriter(context: context).level(for: exercise)
        entry.apply(moveLevel.target(for: exercise))
    }

    var musclesText: String? {
        guard let muscles = exercise.primaryMuscles, !muscles.isEmpty else { return nil }
        return muscles
            .map(\.prettyName)
            .joined(separator: ", ")
    }
}
