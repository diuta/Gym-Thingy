import Foundation
import FoundationModels

struct Exercise: Decodable, Identifiable {
    let id: String
    let name: String
    let description: String
    let instructions: [String]
    let tips: [String]
    let category: ExerciseKind
    let forceType: ForceType
    let difficulty: Difficulty
    let bodyPart: String
    let primaryMuscles: [String]?
    let isBodyweight: Bool
    let tags: [String]?

    enum CodingKeys: String, CodingKey {
        case id, name, description, instructions, tips, category, difficulty, tags
        case forceType = "force_type"
        case bodyPart = "body_part"
        case primaryMuscles = "primary_muscles"
        case isBodyweight = "is_bodyweight"
    }
}

enum MoveType {
    case reps, timed, weighted
}

@Generable
enum Category: String, CaseIterable {
    case calisthenics, gym, posture

    var title: String { rawValue.capitalized }
}

// The enums below decode unknown JSON values as .other, so one new value never breaks the whole file.
protocol SafeEnum: RawRepresentable, Decodable where RawValue == String {
    static var fallback: Self { get }
}

extension SafeEnum {
    init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: text) ?? .fallback
    }
}

enum Difficulty: String, SafeEnum, CaseIterable {
    case beginner, intermediate, advanced, other
    static var fallback: Difficulty { .other }
}

enum ForceType: String, SafeEnum {
    case staticHold = "static", other
    static var fallback: ForceType { .other }
}

enum ExerciseKind: String, SafeEnum {
    case strength, other
    static var fallback: ExerciseKind { .other }
}

extension Exercise {
    var moveType: MoveType {
        if forceType == .staticHold { return .timed }
        if !isBodyweight && category == .strength { return .weighted }
        return .reps
    }

    func isIn(_ chosenCategory: Category) -> Bool {
        switch chosenCategory {
        case .calisthenics: return tags?.contains("calisthenics") ?? false
        case .gym: return !isBodyweight && category == .strength
        case .posture: return PostureMoves.ids.contains(id)
        }
    }

    var startLevel: Int {
        switch difficulty {
        case .intermediate: return 6
        case .advanced: return 10
        default: return 2
        }
    }
}

extension String {
    // "upper_arms" becomes "Upper Arms".
    var prettyName: String {
        replacingOccurrences(of: "_", with: " ").capitalized
    }
}
