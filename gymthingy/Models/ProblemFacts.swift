import Foundation

struct ArticleMuscle: Codable {
    let name: String            // as the article writes it
    let libraryLabels: [String] // empty means the library has no matching muscle

    // Some stretches name the muscle only in their title, for example "Exercise ball hip flexor stretch".
    func matches(_ move: Exercise) -> Bool {
        let lower = name.lowercased()
        let singular = lower.hasSuffix("s") ? String(lower.dropLast()) : lower
        return !Set(libraryLabels).isDisjoint(with: move.primaryMuscles) || move.name.lowercased().contains(singular)
    }
}

struct ProblemFacts: Codable {
    let problem: String
    let sourceTitle: String
    let strengthen: [ArticleMuscle]
    let stretch: [ArticleMuscle]
}

// Problems already looked up, saved on the phone so they also work offline.
enum ProblemCache {
    private static let fileURL = URL.applicationSupportDirectory.appending(path: "problem-cache-v2.json")

    static func key(_ problem: String) -> String {
        problem.lowercased().split(separator: " ").joined(separator: " ")
    }

    private static func load() -> [String: ProblemFacts] {
        guard let data = try? Data(contentsOf: fileURL) else { return [:] }
        return (try? JSONDecoder().decode([String: ProblemFacts].self, from: data)) ?? [:]
    }

    static func facts(for problem: String) -> ProblemFacts? {
        load()[key(problem)]
    }

    static func save(_ facts: ProblemFacts) {
        var all = load()
        all[key(facts.problem)] = facts
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(all).write(to: fileURL, options: .atomic)
    }
}
