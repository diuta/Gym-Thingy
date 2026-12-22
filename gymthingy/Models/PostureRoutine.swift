import Foundation
import SwiftData

// Moves for one body problem, done together on the same days. Training moves live in PlanEntry.
@Model
class PostureRoutine {
    // Stretches the user adds without naming a problem go here.
    static let generalName = "General mobility"

    var name: String
    var days: [Int] // Weekday raw values
    var createdAt: Date
    @Relationship(deleteRule: .cascade, inverse: \PostureMove.routine) var moves: [PostureMove]

    init(name: String) {
        self.name = name
        self.days = []
        self.createdAt = Date()
        self.moves = []
    }

    var weekdays: [Weekday] {
        Weekday.allCases.filter { days.contains($0.rawValue) }
    }

    func toggle(_ day: Weekday) {
        if days.contains(day.rawValue) {
            days.removeAll { $0 == day.rawValue }
        } else {
            days.append(day.rawValue)
        }
    }

    func moves(in step: PostureStep) -> [PostureMove] {
        moves.filter { $0.step == step }.sorted { $0.sortIndex < $1.sortIndex }
    }
}

// In the order they should be done: loosen what is tight, then strengthen what is weak.
enum PostureStep: String, CaseIterable {
    case stretch, strengthen

    var title: String { rawValue.capitalized }
}

// Has its own level, so making a move harder in Train does not change the posture routine.
@Model
class PostureMove: Leveled {
    var exerciseID: String
    var level: Int
    var baseWeight: Double
    var weightStep: Double
    var sortIndex: Int
    var routine: PostureRoutine?

    init(exercise: Exercise, sortIndex: Int) {
        self.exerciseID = exercise.id
        self.level = Ladder.startLevel
        self.baseWeight = Ladder.baseWeight(for: exercise.equipment)
        self.weightStep = Ladder.defaultWeightStep
        self.sortIndex = sortIndex
    }

    var exercise: Exercise? {
        ExerciseLibrary.shared.find(id: exerciseID)
    }

    var step: PostureStep {
        exercise?.isStretch == true ? .stretch : .strengthen
    }
}
