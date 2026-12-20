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

    // Ranks moves by how well name, body part, equipment and muscles match the words in the text.
    func search(_ text: String, limit: Int = 10) -> [Exercise] {
        let ignored: Set<String> = ["the", "and", "that", "with", "have", "having", "what", "are", "best", "exercise", "exercises",
                                    "library", "help", "fix", "how", "can", "you", "for", "from", "this", "major", "some", "need", "want"]
        let words = text.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count > 2 && !ignored.contains($0) }
        let related = SearchSynonyms.expand(text)
        if words.isEmpty && related.isEmpty { return [] }
        let scored = exercises.compactMap { move -> (Exercise, Int)? in
            let name = move.name.lowercased()
            let others = ([move.bodyPart, move.equipment] + move.primaryMuscles).joined(separator: " ").lowercased()
            // A hit in the name beats a hit in the muscles; words typed by the user count double.
            func points(_ word: String) -> Int { name.contains(word) ? 2 : (others.contains(word) ? 1 : 0) }
            let score = 2 * words.map(points).reduce(0, +) + related.map(points).reduce(0, +)
            return score > 0 ? (move, score) : nil
        }
        return scored.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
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
