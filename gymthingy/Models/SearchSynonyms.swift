import Foundation

// Everyday words and problems mapped to the words the library really uses (move names, muscles, equipment).
// Add a line here when a search misses something.
enum SearchSynonyms {
    static let table: [String: [String]] = [
        "core": ["abs", "plank", "crunch", "dead bug", "pelvic tilt"],
        "stomach": ["abs", "crunch", "plank", "sit-up"],
        "belly": ["abs", "crunch", "plank", "sit-up"],
        "six pack": ["abs", "crunch", "plank"],
        "butt": ["glutes", "bridge", "hip thrust"],
        "booty": ["glutes", "bridge", "hip thrust"],
        "glute": ["glutes", "bridge", "hip thrust"],
        "chest": ["pectorals", "push-up", "fly"],
        "pec": ["pectorals", "push-up", "fly"],
        "shoulder": ["delts", "shoulder"],
        "back": ["lats", "upper back"],
        "lower back": ["spine", "lower back", "back extension", "bridge", "superman"],
        "leg": ["quadriceps", "hamstrings", "calves"],
        "thigh": ["quadriceps", "hamstrings", "squat", "lunge"],
        "arm": ["biceps", "triceps", "curl"],
        "hip": ["hip", "glutes", "adductors", "abductors"],
        "posture": ["upper back", "traps", "spine", "chin tuck", "pelvic tilt", "rear delt"],
        "anterior pelvic tilt": ["pelvic tilt", "glutes", "bridge", "abs", "plank", "hip flexor", "dead bug"],
        "pelvic tilt": ["glutes", "bridge", "abs", "plank", "hip flexor", "dead bug"],
        "apt": ["pelvic tilt", "glutes", "bridge", "abs", "hip flexor"],
        "rounded shoulders": ["upper back", "rear delt", "chest stretch", "pec stretch", "traps"],
        "hunched": ["upper back", "rear delt", "chest stretch", "traps"],
        "slouch": ["upper back", "rear delt", "chest stretch", "traps"],
        "forward head": ["neck", "chin tuck", "traps", "upper back"],
        "neck": ["neck", "traps", "levator scapulae"],
        "tight": ["stretch", "mobility"],
        "flexibility": ["stretch", "mobility", "pose"],
        "mobility": ["stretch", "mobility", "pose"],
        "sore": ["stretch", "roller"],
        "cardio": ["run", "jump", "burpee", "cardio"],
        "endurance": ["run", "jump", "burpee", "cardio"],
        "fat loss": ["run", "jump", "burpee", "cardio"],
        "weight loss": ["run", "jump", "burpee", "cardio"],
        "home": ["body weight", "band"],
        "no equipment": ["body weight"],
        "bodyweight": ["body weight"],
        "pull up": ["pull-up", "chin-up", "lats"],
        "pullup": ["pull-up", "chin-up", "lats"],
        "push up": ["push-up", "pectorals", "triceps"],
        "pushup": ["push-up", "pectorals", "triceps"],
        "sit up": ["sit-up", "crunch", "abs"],
        "situp": ["sit-up", "crunch", "abs"],
        "bench": ["bench press", "pectorals"],
        "squat": ["squat", "quadriceps", "glutes"],
        "deadlift": ["deadlift", "hamstrings", "glutes"],
    ]

    // Extra search words for a question. Keys match whole words only, so "abs" will not match "absolutely".
    static func expand(_ question: String) -> [String] {
        let words = question.lowercased().split { !$0.isLetter }.map(String.init)
        // Also try each word without a plural "s", so "glutes" finds the "glute" entry.
        let padded = " " + words.map { $0.hasSuffix("s") && $0.count > 3 ? String($0.dropLast()) : $0 }.joined(separator: " ") + " "
        let exact = " " + words.joined(separator: " ") + " "
        let matched = table.keys.filter { exact.contains(" \($0) ") || padded.contains(" \($0) ") }
        // A longer match wins: "lower back" replaces plain "back", "rounded shoulders" replaces "shoulder".
        let specific = matched.filter { key in
            !matched.contains { other in other != key && other.count > key.count && other.contains(key) }
        }
        var extras: [String] = []
        for key in specific.sorted() {
            for word in table[key] ?? [] where !extras.contains(word) { extras.append(word) }
        }
        return extras
    }
}
