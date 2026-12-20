import Foundation
import FoundationModels

enum LookupResult {
    case notAProblem
    case facts(ProblemFacts)
    case noData(problem: String)
    case offline
}

@Generable struct ProblemMention {
    @Guide(description: "The body problem, empty if the message names none")
    var problem: String
}

@Generable struct MuscleReading {
    var strengthen: [String]
    var stretch: [String]
}

@Generable struct LabelPick {
    var labels: [String]
}

// Finds the muscles behind a body problem from Wikipedia. The AI only reads text; it never supplies anatomy itself.
struct ProblemLookup {
    func lookup(for message: String, onSearching: () -> Void = {}) async -> LookupResult {
        guard let problem = await readProblem(message) else { return .notAProblem }
        if let saved = ProblemCache.facts(for: problem) { return .facts(saved) }

        onSearching()
        let article: WikipediaArticle?
        do { article = try await WikipediaLookup().article(for: problem) } catch { return .offline }
        guard let article, let reading = await readMuscles(article.text) else { return .noData(problem: problem) }

        // A muscle counts only if its exact words are in the article.
        let text = article.text.lowercased()
        func inArticle(_ names: [String]) -> [String] {
            var seen = Set<String>()
            return names.filter { text.contains($0.lowercased()) && seen.insert($0.lowercased()).inserted }
        }
        let strengthen = inArticle(reading.strengthen)
        let stretch = inArticle(reading.stretch).filter { name in !strengthen.contains { $0.lowercased() == name.lowercased() } }
        if strengthen.isEmpty && stretch.isEmpty { return .noData(problem: problem) }

        let facts = ProblemFacts(
            problem: problem, sourceTitle: article.title,
            strengthen: await link(strengthen), stretch: await link(stretch))
        #if DEBUG
        print("[lookup] problem=\(problem) article=\(article.title) strengthen=\(facts.strengthen) stretch=\(facts.stretch)")
        #endif
        ProblemCache.save(facts)
        return .facts(facts)
    }

    // Step 1: does the message describe a body problem? Returns its short name, or nil.
    private func readProblem(_ message: String) async -> String? {
        let session = LanguageModelSession(instructions: """
            Copy the body problem, pain, posture issue or imbalance named in the message as a short phrase of 2 to 4 words, \
            exactly as the user wrote it. Examples of problems: "anterior pelvic tilt", "rounded shoulders", "forward head", "tight hips". \
            Leave it empty for goals ("bigger shoulders", "how to create abs", "lose belly fat"), body parts, muscles, equipment, \
            exercise names, requests to change the plan ("add plank to Monday") and chit-chat.
            """)
        do {
            let phrase = try await session.respond(to: message, generating: ProblemMention.self).content.problem
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if phrase.isEmpty || isLibraryTerm(phrase) { return nil }
            return phrase
        } catch {
            #if DEBUG
            print("[lookup] problem reader failed: \(error)")
            #endif
            return nil
        }
    }

    // "shoulders", "abs" or "push-up" is a goal or an exercise, not a problem.
    private func isLibraryTerm(_ phrase: String) -> Bool {
        func singular(_ text: String) -> String {
            let lower = text.lowercased()
            return lower.hasSuffix("s") ? String(lower.dropLast()) : lower
        }
        let terms = ExerciseLibrary.shared.exercises.flatMap { [$0.name, $0.bodyPart] + $0.primaryMuscles }
        return terms.contains { singular($0) == singular(phrase) }
    }

    // Step 2: copy muscles from the article, split by what the article says about them.
    private func readMuscles(_ articleText: String) async -> MuscleReading? {
        let session = LanguageModelSession(instructions: """
            Read the text. strengthen = muscles the text says are weak, weakened, lengthened, or should be strengthened or trained. \
            stretch = muscles the text says are tight, shortened, or should be stretched. \
            Copy each muscle's name exactly as the text writes it. Use only what the text says. \
            Leave out any muscle the text does not describe that way.
            """)
        return try? await session.respond(to: articleText, generating: MuscleReading.self).content
    }

    // Step 3: link each article muscle to the library's own muscle labels.
    private func link(_ names: [String]) async -> [ArticleMuscle] {
        let labels = Array(Set(ExerciseLibrary.shared.exercises.flatMap(\.primaryMuscles))).sorted()
        var linked: [ArticleMuscle] = []
        for name in names {
            var found = labels.filter { sameMuscle(name, $0) }
            if found.isEmpty { found = await askModel(name, labels) }
            linked.append(ArticleMuscle(name: name, libraryLabels: found))
        }
        return linked
    }

    // "gluteus" ~ "glutes": same number of words and the same first five letters in each word.
    private func sameMuscle(_ a: String, _ b: String) -> Bool {
        let first = a.lowercased().split(separator: " "), second = b.lowercased().split(separator: " ")
        return first.count == second.count && zip(first, second).allSatisfy { $0.prefix(5) == $1.prefix(5) }
    }

    // For specific names like "pectoralis minor": which library label's muscle group contains it?
    private func askModel(_ muscle: String, _ labels: [String]) async -> [String] {
        let session = LanguageModelSession(instructions: """
            You match a muscle name to a list of muscle group labels. Answer with the labels whose muscle group contains the muscle, \
            taken only from the list. If the muscle is not clearly part of any label, answer with an empty list.
            """)
        let prompt = "Muscle: \(muscle)\nLabels: \(labels.joined(separator: ", "))"
        let picked = (try? await session.respond(to: prompt, generating: LabelPick.self).content.labels) ?? []
        return picked.filter { labels.contains($0) }
    }
}
