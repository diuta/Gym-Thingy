import Foundation
import SwiftData

@Model
class MoveLevel {
    @Attribute(.unique) var exerciseID: String
    var level: Int
    var baseWeight: Double
    var weightStep: Double

    init(exerciseID: String, level: Int, baseWeight: Double = Ladder.defaultBaseWeight, weightStep: Double = Ladder.defaultWeightStep) {
        self.exerciseID = exerciseID
        self.level = level
        self.baseWeight = baseWeight
        self.weightStep = weightStep
    }

    func target(for exercise: Exercise) -> Target {
        Ladder.target(for: exercise.moveType, level: level, baseWeight: baseWeight, weightStep: weightStep)
    }
}
