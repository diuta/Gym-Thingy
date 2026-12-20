import Foundation

struct Exercise: Codable, Identifiable {
    let id: String
    let name: String
    let description: String
    let instructions: [String]
    let tips: [String]
    let category: String
    let forceType: String
    let difficulty: String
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

enum Category: String, CaseIterable {
    case calisthenics, gym, posture

    var title: String {
        switch self {
        case .calisthenics: return "Calisthenics"
        case .gym: return "Gym"
        case .posture: return "Posture"
        }
    }
}

extension Exercise {
    var moveType: MoveType {
        if forceType == "static" { return .timed }
        if !isBodyweight && category == "strength" { return .weighted }
        return .reps
    }

    func isIn(_ chosenCategory: Category) -> Bool {
        switch chosenCategory {
        case .calisthenics: return tags?.contains("calisthenics") ?? false
        case .gym: return !isBodyweight && category == "strength"
        case .posture: return PostureMoves.ids.contains(id)
        }
    }

    var startLevel: Int {
        switch difficulty {
        case "intermediate": return 6
        case "advanced": return 10
        default: return 2
        }
    }
}
