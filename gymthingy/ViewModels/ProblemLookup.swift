import Foundation
import FoundationModels

enum LookupResult {
    case facts(ProblemFacts)
    case noData(problem: String)
    case offline
}

@Generable enum MessageKind {
    case problem, exerciseRequest, planAction, chat
}

@Generable struct MessageIntent {
    var kind: MessageKind
    @Guide(description: "The body problem exactly as written, empty unless kind is problem")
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
    func facts(for problem: String, onSearching: () -> Void = {}) async -> LookupResult {
        if let saved = ProblemCache.facts(for: problem) { return .facts(saved) }

        onSearching()
        let article: WikipediaArticle?
        do { article = try await WikipediaLookup().article(for: problem) } catch { return .offline }
        guard let article, let reading = await readMuscles(article.text, problem: problem) else { return .noData(problem: problem) }

        // A muscle counts only if its exact words are in the article.
        let text = article.text.lowercased()
        func inArticle(_ names: [String]) -> [String] {
            var seen = Set<String>()
            return names.filter { text.contains($0.lowercased()) && seen.insert($0.lowercased()).inserted }
        }
        // A muscle named in both lists is the tight one: stretching is the more specific statement.
        let stretch = inArticle(reading.stretch)
        let strengthen = inArticle(reading.strengthen).filter { name in !stretch.contains { $0.lowercased() == name.lowercased() } }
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

    // Sorts the message: a body problem (with its phrase), a request for exercises, a plan action, or plain chat.
    func readIntent(_ message: String) async -> (kind: MessageKind, problem: String?) {
        let session = LanguageModelSession(instructions: """
            Sort the user's message. problem = they describe a body problem, pain, posture issue or imbalance; copy it as a short phrase \
            of 2 to 4 words exactly as they wrote it, keeping qualifiers such as anterior, posterior, left or right. exerciseRequest = they ask for exercises, a muscle, a body part or a goal, including wanting something bigger, stronger or leaner or saying what equipment they have \
            (for example bigger shoulders, how to create abs, chest exercises). planAction = they ask to save or add the suggested moves to the plan. \
            chat = everything else, including greetings, thanks and "test".
            """)
        do {
            let intent = try await session.respond(to: message, generating: MessageIntent.self).content
            guard intent.kind == .problem else { return (intent.kind, nil) }
            let phrase = intent.problem.trimmingCharacters(in: .whitespacesAndNewlines)
            // The small model sometimes returns an example from its instructions; the phrase must really be in the message.
            if phrase.isEmpty || !message.lowercased().contains(phrase.lowercased()) {
                return (ExerciseLibrary.shared.search(message, limit: 1).isEmpty ? .chat : .exerciseRequest, nil)
            }
            // "shoulders", "abs" or "push-up" is a goal or an exercise, not a problem. So is "bigger arms": a body part and no trouble word.
            return isLibraryTerm(phrase) || (mentionsBodyPart(phrase) && !hasTroubleWord(phrase)) ? (.exerciseRequest, nil) : (.problem, phrase)
        } catch {
            #if DEBUG
            print("[lookup] intent reader failed: \(error)")
            #endif
            return (.chat, nil)
        }
    }

    private func mentionsBodyPart(_ phrase: String) -> Bool {
        let parts = Set(ExerciseLibrary.shared.exercises.flatMap { [$0.bodyPart] + $0.primaryMuscles }.map { $0.lowercased() })
        return phrase.lowercased().split { !$0.isLetter }.contains { word in
            parts.contains(String(word)) || parts.contains(String(word.dropLast())) // "arms" ~ "arm", "abs"
        }
    }

    private func hasTroubleWord(_ phrase: String) -> Bool {
        let trouble = ["pain", "ache", "sore", "stiff", "tight", "weak", "tilt", "valgus", "injur", "strain", "sprain", "pinch",
                       "rounded", "hunch", "forward", "flat", "imbalance", "posture", "scoliosis", "kyphosis", "lordosis", "syndrome", "hurt"]
        let lower = phrase.lowercased()
        return trouble.contains { lower.contains($0) }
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
    private func readMuscles(_ articleText: String, problem: String) async -> MuscleReading? {
        let session = LanguageModelSession(instructions: """
            The reader has this problem: \(problem). Use only the parts of the text about that exact problem, \
            not about its opposite or other types. Read the text. strengthen = muscles the text says are weak, weakened, lengthened, or should be strengthened or trained. \
            stretch = muscles the text says are tight, shortened, overactive, or should be stretched or released. \
            A muscle the text calls tight or shortened goes only under stretch, never under strengthen. \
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
