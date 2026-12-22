import Foundation
import SwiftData

// Anything whose sets, reps or weight come from a level.
protocol Leveled: AnyObject {
    var level: Int { get set }
    var baseWeight: Double { get set }
    var weightStep: Double { get set }
}

extension Leveled {
    func target(for exercise: Exercise) -> Target {
        Ladder.target(for: exercise.moveType, level: level, baseWeight: baseWeight, weightStep: weightStep)
    }
}

// The training level of a move. Posture moves keep their own level.
@Model
class MoveLevel: Leveled {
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
}
