import Foundation

@Observable class LibraryViewModel {
    var searchText = ""
    var category: Category?
    var difficulty: Difficulty?
    var bodyPart: String?

    init(category: Category? = nil) {
        self.category = category
    }

    let difficulties = Difficulty.allCases.filter { $0 != .other }
    let bodyParts = Array(Set(ExerciseLibrary.shared.exercises.map(\.bodyPart))).sorted()

    var results: [Exercise] {
        let text = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        return ExerciseLibrary.shared.exercises.filter { exercise in
            if !text.isEmpty && !exercise.name.lowercased().contains(text) { return false }
            if let category, !exercise.isIn(category) { return false }
            if let difficulty, exercise.difficulty != difficulty { return false }
            if let bodyPart, exercise.bodyPart != bodyPart { return false }
            return true
        }
    }
}
