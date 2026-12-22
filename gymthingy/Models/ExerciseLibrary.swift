import Foundation

struct ProblemMoves {
    let strengthen: [Exercise]
    let stretch: [Exercise]
    let musclesWithoutMoves: [String] // for example "deep cervical flexor (strengthen)"
}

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

    private static let ignoredWords: Set<String> = [
        "the", "and", "that", "with", "have", "having", "what", "are", "best", "exercise", "exercises",
        "library", "help", "fix", "how", "can", "you", "for", "from", "this", "major", "some", "need", "want",
        "add", "them", "only", "build", "bigger", "stronger", "make", "dumbbells", "dumbells", "barbell", "kettlebell", "those", "plan", "please", "yes", "okay", "thanks", "hello", "test", "day",
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]

    // Equipment the user says they have, for example "i only have dumbbells". nil means they named none.
    // Bodyweight moves are always allowed.
    func allowedEquipment(in text: String) -> (equipment: Set<String>, names: [String])? {
        let groups: [(name: String, pattern: String, equipment: [String])] = [
            ("dumbbells", #"dumbb?ell?s?"#, ["dumbbell"]),
            ("barbell", #"barbells?"#, ["barbell", "ez barbell", "olympic barbell", "trap bar"]),
            ("kettlebell", #"kettle ?bells?"#, ["kettlebell"]),
            ("cables", #"cables?"#, ["cable"]),
            ("bands", #"(?<!\bit )bands?"#, ["band", "resistance band"]), // not the "IT band"
            ("machines", #"machines?"#, ["leverage machine", "smith machine", "sled machine"]),
            ("a stability ball", #"(stability|swiss|exercise) balls?"#, ["stability ball"]),
            ("a medicine ball", #"med(icine)? balls?"#, ["medicine ball"])]
        let lower = text.lowercased()
        let found = groups.filter { lower.range(of: "\\b" + $0.pattern + "\\b", options: .regularExpression) != nil }
        let bodyweightOnly = lower.contains("no equipment") || lower.contains("bodyweight")
        if found.isEmpty && !bodyweightOnly { return nil }
        return (Set(found.flatMap(\.equipment) + ["body weight"]), found.map(\.name) + ["bodyweight"])
    }

    // The words typed by the user, and the synonyms found for them.
    private func searchWords(_ text: String) -> (words: [String], related: [String]) {
        let words = text.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count > 2 && !Self.ignoredWords.contains($0) }
        return (words, SearchSynonyms.expand(text))
    }

    // A hit in the name beats a hit in the muscles; words typed by the user count double.
    private func wordScore(_ move: Exercise, _ words: [String], _ related: [String]) -> Int {
        let name = move.name.lowercased()
        let others = ([move.bodyPart, move.equipment] + move.primaryMuscles).joined(separator: " ").lowercased()
        func points(_ word: String) -> Int { name.contains(word) ? 2 : (others.contains(word) ? 1 : 0) }
        return 2 * words.map(points).reduce(0, +) + related.map(points).reduce(0, +)
    }

    // Ranks moves by how well name, body part, equipment and muscles match the words in the text.
    func search(_ text: String, limit: Int = 10) -> [Exercise] {
        let (words, related) = searchWords(text)
        let allowed = allowedEquipment(in: text)?.equipment
        let scored = exercises.filter { allowed?.contains($0.equipment) ?? true }.map { ($0, wordScore($0, words, related)) }.filter { $0.1 > 0 }
        return scored.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
    }

    // Moves for the muscles a problem involves: strengthening moves, stretches, and muscles the library has nothing for.
    func moves(for facts: ProblemFacts, leftoverWords: String, perMuscle: Int = 2, limit: Int = 12) -> ProblemMoves {
        let (words, leftoverRelated) = searchWords(leftoverWords)
        // Moves known to suit the problem rank first, for example "pelvic tilt" and "dead bug" for anterior pelvic tilt.
        let related = leftoverRelated + SearchSynonyms.expand(facts.problem)
        let allowed = allowedEquipment(in: leftoverWords)?.equipment
        var withoutMoves: [String] = []

        func pick(_ muscles: [ArticleMuscle], stretches: Bool, role: String) -> [Exercise] {
            var perMuscleMoves: [[Exercise]] = []
            for muscle in muscles {
                let candidates = exercises
                    .filter { allowed?.contains($0.equipment) ?? true }
                    .filter { $0.isStretch == stretches && muscle.matches($0) }
                    .map { move -> (Exercise, Int) in
                        let isMainMuscle = muscle.libraryLabels.contains(move.primaryMuscles.first ?? "")
                        return (move, (isMainMuscle ? 3 : 1) + wordScore(move, words, related))
                    }
                    .sorted { $0.1 > $1.1 }
                    .prefix(perMuscle)
                if candidates.isEmpty { withoutMoves.append("\(muscle.name) (\(role))") }
                perMuscleMoves.append(candidates.map(\.0))
            }
            // Take one move from each muscle in turn, so the cut never drops a whole muscle.
            var chosen: [Exercise] = []
            for round in 0..<perMuscle {
                for list in perMuscleMoves where round < list.count && !chosen.contains(where: { $0.id == list[round].id }) {
                    chosen.append(list[round])
                }
            }
            return Array(chosen.prefix(limit))
        }

        let strengthen = pick(facts.strengthen, stretches: false, role: "strengthen")
        let stretch = pick(facts.stretch, stretches: true, role: "stretch")
        return ProblemMoves(strengthen: strengthen, stretch: stretch, musclesWithoutMoves: withoutMoves)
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
