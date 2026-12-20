import Foundation

struct ExerciseLibrary {
    let exercises: [Exercise]
    var loadError: String?

    // The file looks like {"exercises": [...]}
    private struct LibraryFile: Decodable {
        let exercises: [Exercise]
    }

    static let shared: ExerciseLibrary = {
        guard let url = Bundle.main.url(forResource: "exercises", withExtension: "json") else {
            return ExerciseLibrary(exercises: [], loadError: "exercises.json is not in the app.")
        }
        do {
            let data = try Data(contentsOf: url)
            let file = try JSONDecoder().decode(LibraryFile.self, from: data)
            return ExerciseLibrary(exercises: file.exercises)
        } catch {
            return ExerciseLibrary(exercises: [], loadError: "exercises.json could not be read: \(error.localizedDescription)")
        }
    }()

    init(exercises: [Exercise], loadError: String? = nil) {
        self.exercises = exercises
        self.loadError = loadError
    }

    func find(id: String) -> Exercise? {
        exercises.first { $0.id == id }
    }

    // Exact match (ignoring case) first. Otherwise a partial match only if exactly one name contains the text.
    func find(name: String) -> Exercise? {
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = exercises.first(where: { $0.name.lowercased() == text }) {
            return exact
        }
        let partial = exercises.filter { $0.name.lowercased().contains(text) }
        return partial.count == 1 ? partial.first : nil
    }
}
