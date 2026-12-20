import Foundation

struct ExerciseLibrary {
    let exercises: [Exercise]

    // The file looks like {"exercises": [...]}
    private struct LibraryFile: Codable {
        let exercises: [Exercise]
    }

    static let shared: ExerciseLibrary = {
        guard let url = Bundle.main.url(forResource: "exercises", withExtension: "json") else {
            print("Could not find exercises.json in the app bundle")
            return ExerciseLibrary(exercises: [])
        }
        do {
            let data = try Data(contentsOf: url)
            let file = try JSONDecoder().decode(LibraryFile.self, from: data)
            return ExerciseLibrary(exercises: file.exercises)
        } catch {
            print("Could not load exercises.json: \(error)")
            return ExerciseLibrary(exercises: [])
        }
    }()

    init(exercises: [Exercise]) {
        self.exercises = exercises
    }

    func find(id: String) -> Exercise? {
        exercises.first { $0.id == id }
    }

    // Exact match (ignoring case) first, then the first name containing the text.
    func find(name: String) -> Exercise? {
        let text = name.lowercased()
        if let exact = exercises.first(where: { $0.name.lowercased() == text }) {
            return exact
        }
        return exercises.first { $0.name.lowercased().contains(text) }
    }
}
