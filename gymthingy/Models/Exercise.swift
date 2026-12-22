import Foundation

struct Exercise: Decodable, Identifiable {
    let id: String
    let name: String
    let instructions: [String]
    let equipment: String
    let bodyPart: String
    let primaryMuscles: [String]
    let moveType: MoveType
    let categories: [String]
    let imageFile: String
    let animationFile: String
}

enum MoveType: String, SafeEnum {
    case reps, timed, weighted
    static var fallback: MoveType { .reps }
}

enum Category: String, CaseIterable {
    case gym, calisthenics
    case stretch = "posture" // the name exercises.json uses

    var title: String { self == .stretch ? "Stretch" : rawValue.capitalized }
}

// Enums decode unknown JSON values as their fallback, so one new value never breaks the whole file.
protocol SafeEnum: RawRepresentable, Decodable where RawValue == String {
    static var fallback: Self { get }
}

extension SafeEnum {
    init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: text) ?? .fallback
    }
}

extension Exercise {
    var isStretch: Bool {
        categories.contains("posture") || name.lowercased().range(of: #"\b(stretch|pose|mobility)\b"#, options: .regularExpression) != nil
    }

    // Cardio machines have no category in the data; they count as gym.
    var category: Category {
        Category.allCases.first { categories.contains($0.rawValue) } ?? .gym
    }
}

extension String {
    // "upper_arms" becomes "Upper Arms".
    var prettyName: String {
        replacingOccurrences(of: "_", with: " ").capitalized
    }
}
