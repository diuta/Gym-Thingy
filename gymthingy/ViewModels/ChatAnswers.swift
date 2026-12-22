import Foundation

struct Answer {
    let text: String
    let moves: [Exercise] // the moves the text lists; empty means there is nothing to save
    var problem: String? = nil // the body problem the moves are for; nil means training
}

// Exercise answers written by the app, so the AI never invents muscles or moves.
enum ChatAnswers {
    static let planQuestion = "Do you want me to make a plan for it?"

    // "add them to Monday" or "yes, save it" is about the suggested moves, so the app handles it.
    // Returns the named days (empty means no day), or nil when the message says anything else.
    static func daysToSave(_ message: String) -> [Weekday]? {
        let words = Set(message.lowercased().split { !$0.isLetter }.map(String.init))
        let days = Weekday.allCases.filter { words.contains("\($0)") }
        let pointing: Set = ["save", "add", "yes", "sure", "them", "these", "those", "all", "it"]
        let filler: Set = ["please", "ok", "to", "on", "for", "and", "my", "the", "plan", "of", "moves", "exercises"]
        let rest = words.subtracting(days.map { "\($0)" })
        guard !rest.isDisjoint(with: pointing), rest.isSubset(of: pointing.union(filler)) else { return nil }
        return days
    }

    static func problem(_ facts: ProblemFacts, question: String) -> Answer {
        let problemWords = WikipediaLookup.words(facts.problem)
        let leftover = question.lowercased().split { !$0.isLetter }.map(String.init)
            .filter { !problemWords.contains($0) }.joined(separator: " ")
        let found = ExerciseLibrary.shared.moves(for: facts, leftoverWords: leftover, limit: 6)
        let strengthen = found.strengthen
        let stretch = Array(found.stretch.prefix(4))

        // "• " lines are list items; "## " lines are headings. ChatView styles them.
        var lines = ["Here's how I'd work on \(facts.problem)."]
        func block(_ intro: String, _ muscles: [ArticleMuscle], _ moves: [Exercise]) {
            if moves.isEmpty { return }
            lines += ["", intro]
            var left = moves
            for muscle in muscles {
                let mine = left.filter(muscle.matches)
                left.removeAll { move in mine.contains { $0.id == move.id } }
                if !mine.isEmpty { lines.append("• For your **\(muscle.name)**\(hint(muscle.libraryLabels.first ?? muscle.name)), try \(sentence(mine)).") }
            }
        }
        // Same order as the Posture tab: loosen first, then strengthen.
        let both = !stretch.isEmpty && !strengthen.isEmpty
        block(both ? "First, the muscles to stretch:" : "The muscles to stretch:", facts.stretch, stretch)
        block(both ? "Then, the muscles to strengthen:" : "The muscles to strengthen:", facts.strengthen, strengthen)
        let using = ExerciseLibrary.shared.allowedEquipment(in: question)?.names
        if !found.musclesWithoutMoves.isEmpty {
            lines += [using == nil ? "## Not in the library" : "## No match for your equipment", found.musclesWithoutMoves.joined(separator: ", ")]
        }

        if let using {
            lines[0] += " I kept to \(list(using))."
        }
        let moves = stretch + strengthen
        if moves.isEmpty {
            lines += ["", "The library has no moves for these muscles."]
        } else {
            lines += ["", planQuestion]
        }
        lines += ["", "Source: Wikipedia, \"\(facts.sourceTitle)\""]
        return Answer(text: lines.joined(separator: "\n"), moves: moves, problem: facts.problem)
    }

    static func exercises(for question: String) -> Answer {
        // Stretches don't build muscle, so they only show when asked for. "v. 2" copies of a move are skipped.
        let wantsStretch = question.lowercased().range(of: #"\b(stretch|mobility|flexib|sore|tight)"#, options: .regularExpression) != nil
        var names = Set<String>()
        let moves = Array(ExerciseLibrary.shared.search(question, limit: 30)
            .filter { wantsStretch || !$0.isStretch }
            .filter { names.insert($0.name.replacingOccurrences(of: #" v\. \d+$"#, with: "", options: .regularExpression)).inserted }
            .prefix(5))
        if moves.isEmpty { return Answer(text: "The library has no moves for that.", moves: []) }

        // Group the moves by the muscle each one mainly works, keeping the ranking order.
        var muscles: [String] = []
        for muscle in moves.compactMap(mainMuscle) where !muscles.contains(muscle) { muscles.append(muscle) }

        let using = ExerciseLibrary.shared.allowedEquipment(in: question)?.names
        var lines = [using.map { "Here's what I'd pick with \(list($0))." } ?? "Here's what I'd pick for you."]
        lines.append("")
        lines += muscles.map { muscle in
            "• For your **\(muscle)**\(hint(muscle)), try \(sentence(moves.filter { mainMuscle($0) == muscle }))."
        }
        lines += ["", planQuestion]
        return Answer(text: lines.joined(separator: "\n"), moves: moves)
    }

    // The data only says "delts", so the part is guessed from the move's name. Unclear names stay "delts".
    private static func mainMuscle(_ move: Exercise) -> String? {
        guard let muscle = move.primaryMuscles.first, muscle == "delts" || muscle == "rear deltoids" else { return move.primaryMuscles.first }
        let name = move.name.lowercased()
        func has(_ pattern: String) -> Bool { name.range(of: pattern, options: .regularExpression) != nil }
        if muscle == "rear deltoids" || has("rear|reverse fly") { return "rear delts" }
        if has("lateral raise|side raise|upright row") { return "side delts" }
        if has("front raise|press") { return "front delts" }
        return "delts"
    }

    // Plain words for muscle names a beginner may not know. Everyday ones like "biceps" need none.
    private static let plainNames: [String: String] = [
        "abductors": "outer hips", "abs": "stomach", "adductors": "inner thighs", "brachialis": "upper arm, under the biceps",
        "core": "your middle: stomach and lower back", "delts": "the round part of your shoulders", "front delts": "front of your shoulders",
        "side delts": "sides of your shoulders", "rear delts": "back of your shoulders", "glutes": "your butt",
        "hamstrings": "back of your thighs", "hip flexors": "front of your hips", "lats": "sides of your back",
        "levator scapulae": "side and back of your neck", "obliques": "sides of your stomach", "pectorals": "chest",
        "quadriceps": "front of your thighs", "rear deltoids": "back of your shoulders", "rhomboids": "between your shoulder blades",
        "rotator cuff": "small muscles that keep the shoulder stable", "serratus anterior": "side of your ribs, under the armpit",
        "soleus": "lower calf", "sternocleidomastoid": "front and side of your neck", "traps": "between your neck and shoulders",
        "wrist extensors": "top of your forearm", "wrist flexors": "underside of your forearm"]

    private static func hint(_ label: String) -> String {
        plainNames[label].map { " (\($0))" } ?? ""
    }

    private static func sentence(_ moves: [Exercise]) -> String {
        list(moves.map(\.name))
    }

    // "a", "a and b", "a, b and c"
    private static func list(_ items: [String]) -> String {
        guard items.count > 1, let last = items.last else { return items.first ?? "" }
        return "\(items.dropLast().joined(separator: ", ")) and \(last)"
    }
}
