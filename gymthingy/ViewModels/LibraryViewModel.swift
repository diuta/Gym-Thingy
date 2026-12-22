import Foundation

@Observable class LibraryViewModel {
    var searchText = ""
    var category: Category?
    var bodyPart: String?

    private let choices: [Category]

    init(category: Category? = nil, choices: [Category] = Category.allCases) {
        self.choices = choices
        self.category = category
    }

    let bodyParts = Array(Set(ExerciseLibrary.shared.exercises.map(\.bodyPart))).sorted()

    var results: [Exercise] {
        // "pull up" finds "pull-up"
        func plain(_ text: String) -> String { text.lowercased().replacingOccurrences(of: "-", with: " ") }
        let text = plain(searchText.trimmingCharacters(in: .whitespaces))
        return ExerciseLibrary.shared.exercises.filter { exercise in
            if !text.isEmpty && !plain(exercise.name).contains(text) { return false }
            if let category {
                if !exercise.isIn(category) { return false }
            } else if choices.count < Category.allCases.count, !choices.contains(where: exercise.isIn) {
                return false
            }
            if let bodyPart, exercise.bodyPart != bodyPart { return false }
            return true
        }
    }
}
