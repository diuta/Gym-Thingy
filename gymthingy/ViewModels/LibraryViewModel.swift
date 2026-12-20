import Foundation

@Observable class LibraryViewModel {
    var searchText = ""
    var category: Category?
    var difficulty: String?
    var bodyPart: String?

    init(category: Category? = nil) {
        self.category = category
    }

    let difficulties = ["beginner", "intermediate", "advanced"]
    let bodyParts = ["back", "chest", "core", "full_body", "lower_arms", "lower_legs", "shoulders", "upper_arms", "upper_legs"]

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

    func prettyName(_ text: String) -> String {
        text.replacingOccurrences(of: "_", with: " ").capitalized
    }
}
