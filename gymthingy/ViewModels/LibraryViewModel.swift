import Foundation

@Observable class LibraryViewModel {
    var searchText = ""
    var category: Category?
    var bodyPart: String?

    init(category: Category? = nil) {
        self.category = category
    }

    let bodyParts = Array(Set(ExerciseLibrary.shared.exercises.map(\.bodyPart))).sorted()

    var results: [Exercise] {
        // "pull up" finds "pull-up"
        func plain(_ text: String) -> String { text.lowercased().replacingOccurrences(of: "-", with: " ") }
        let text = plain(searchText.trimmingCharacters(in: .whitespaces))
        return ExerciseLibrary.shared.exercises.filter { exercise in
            if !text.isEmpty && !plain(exercise.name).contains(text) { return false }
            if let category, exercise.category != category { return false }
            if let bodyPart, exercise.bodyPart != bodyPart { return false }
            return true
        }
    }
}
