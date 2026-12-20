import Foundation
import SwiftData

@Model
class MoveLevel {
    var exerciseID: String
    var level: Int
    var baseWeight: Double
    var weightStep: Double

    init(exerciseID: String, level: Int, baseWeight: Double = 10, weightStep: Double = 2.5) {
        self.exerciseID = exerciseID
        self.level = level
        self.baseWeight = baseWeight
        self.weightStep = weightStep
    }
}
