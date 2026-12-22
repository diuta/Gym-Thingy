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

// What kind of move it is. Why it is done (training or posture) depends on where it is saved.
enum Category: String, CaseIterable {
    case calisthenics, gym
    case stretch = "posture" // the name exercises.json uses

    static let training: [Category] = [.gym, .calisthenics]

    var title: String { self == .stretch ? "Stretch & mobility" : rawValue.capitalized }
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

    // nil for stretches and Library-only moves such as cardio machines.
    var trainingCategory: Category? {
        Category.training.first(where: isIn)
    }

    func isIn(_ chosenCategory: Category) -> Bool {
        categories.contains(chosenCategory.rawValue)
    }
}

extension String {
    // "upper_arms" becomes "Upper Arms".
    var prettyName: String {
        replacingOccurrences(of: "_", with: " ").capitalized
    }
}
