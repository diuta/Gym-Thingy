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

        let linkedStrengthen = await link(strengthen), linkedStretch = await link(stretch)
        let facts = ProblemFacts(
            problem: problem, sourceTitle: article.title,
            strengthen: linkedStrengthen.muscles, stretch: linkedStretch.muscles)
        #if DEBUG
        print("[lookup] problem=\(problem) article=\(article.title) strengthen=\(facts.strengthen) stretch=\(facts.stretch)")
        #endif
        // A failed model call must be retried next time, not remembered.
        if !linkedStrengthen.failed && !linkedStretch.failed { ProblemCache.save(facts) }
        return .facts(facts)
    }

    // Sorts the message: a body problem (with its phrase), a request for exercises, a plan action, or plain chat.
    func readIntent(_ message: String) async -> (kind: MessageKind, problem: String?) {
        if let problem = Self.namedProblem(in: message) { return (.problem, problem) }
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
                return (kindFromLibrary(message), nil)
            }
            // "shoulders", "abs" or "push-up" is a goal or an exercise, not a problem. So is "bigger arms".
            return isLibraryTerm(phrase) || hasGoalWord(phrase) ? (.exerciseRequest, nil) : (.problem, phrase)
        } catch {
            #if DEBUG
            print("[lookup] intent reader failed: \(error)")
            #endif
            // The safety filter refuses some harmless messages, so don't treat those as small talk.
            return (kindFromLibrary(message), nil)
        }
    }

    private static let commonProblems = [
        "anterior pelvic tilt", "posterior pelvic tilt", "lateral pelvic tilt", "forward head posture", "forward head",
        "tech neck", "text neck", "rounded shoulders", "winged scapula", "kyphosis", "lordosis", "scoliosis",
        "upper crossed syndrome", "lower crossed syndrome"]

    // Common posture problems are recognised without the AI, so "I only have dumbbells, fix my anterior pelvic tilt"
    // is never taken for a plain exercise request. Returns the correct spelling; long words may have one typo.
    // A message with a weekday is about the plan instead.
    static func namedProblem(in message: String) -> String? {
        let words = message.lowercased().split { !$0.isLetter }.map(String.init)
        if Weekday.allCases.contains(where: { words.contains("\($0)") }) { return nil }
        return commonProblems.first { problem in
            let wanted = problem.split(separator: " ").map(String.init)
            guard words.count >= wanted.count else { return false }
            return (0...(words.count - wanted.count)).contains { start in
                zip(words[start...], wanted).allSatisfy(isSameWord)
            }
        }
    }

    // Equal, or for words of six letters and up, one letter missing, extra or wrong.
    private static func isSameWord(_ typed: String, _ wanted: String) -> Bool {
        if typed == wanted { return true }
        guard wanted.count >= 6, abs(typed.count - wanted.count) <= 1 else { return false }
        let a = Array(typed), b = Array(wanted)
        let start = zip(a, b).prefix { $0 == $1 }.count
        let end = zip(a.reversed(), b.reversed()).prefix { $0 == $1 }.count
        return start + end >= max(a.count, b.count) - 1
    }

    private func kindFromLibrary(_ message: String) -> MessageKind {
        ExerciseLibrary.shared.search(message, limit: 1).isEmpty ? .chat : .exerciseRequest
    }

    private func hasGoalWord(_ phrase: String) -> Bool {
        let goals: Set<Substring> = ["bigger", "stronger", "leaner", "grow", "build", "tone", "strength", "exercise", "exercises", "workout"]
        return phrase.lowercased().split { !$0.isLetter }.contains { goals.contains($0) }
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
        do {
            return try await session.respond(to: articleText, generating: MuscleReading.self).content
        } catch {
            #if DEBUG
            print("[lookup] muscle reader failed: \(error)")
            #endif
            return nil
        }
    }

    // Step 3: link each article muscle to the library's own muscle labels.
    private func link(_ names: [String]) async -> (muscles: [ArticleMuscle], failed: Bool) {
        let labels = Array(Set(ExerciseLibrary.shared.exercises.flatMap(\.primaryMuscles))).sorted()
        var linked: [ArticleMuscle] = []
        var failed = false
        for name in names {
            var found = labels.filter { sameMuscle(name, $0) }
            if found.isEmpty {
                let picked = await askModel(name, labels)
                if picked == nil { failed = true }
                found = picked ?? []
            }
            linked.append(ArticleMuscle(name: name, libraryLabels: found))
        }
        return (linked, failed)
    }

    // "gluteus" ~ "glutes": same number of words and the same first five letters in each word.
    private func sameMuscle(_ a: String, _ b: String) -> Bool {
        let first = a.lowercased().split(separator: " "), second = b.lowercased().split(separator: " ")
        return first.count == second.count && zip(first, second).allSatisfy { $0.prefix(5) == $1.prefix(5) }
    }

    // For specific names like "pectoralis minor": which library label's muscle group contains it?
    private func askModel(_ muscle: String, _ labels: [String]) async -> [String]? {
        let session = LanguageModelSession(instructions: """
            You match a muscle name to a list of muscle group labels. Answer with the labels whose muscle group contains the muscle, \
            taken only from the list. If the muscle is not clearly part of any label, answer with an empty list.
            """)
        let prompt = "Muscle: \(muscle)\nLabels: \(labels.joined(separator: ", "))"
        let picked = try? await session.respond(to: prompt, generating: LabelPick.self).content.labels
        return picked?.filter { labels.contains($0) }
    }
}
