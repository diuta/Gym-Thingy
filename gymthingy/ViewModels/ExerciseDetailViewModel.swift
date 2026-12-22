import Foundation

@Observable class ExerciseDetailViewModel {
    let exercise: Exercise

    init(exercise: Exercise) {
        self.exercise = exercise
    }

    var musclesText: String? {
        if exercise.primaryMuscles.isEmpty { return nil }
        return exercise.primaryMuscles.map(\.prettyName).joined(separator: ", ")
    }
}
