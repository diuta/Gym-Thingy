import Foundation
import SwiftData

@Model
class PlanEntry {
    var id: UUID
    var categoryRaw: String
    var weekday: Int
    var exerciseID: String
    var sets: Int
    var reps: Int?
    var seconds: Int?
    var weight: Double?
    var sortIndex: Int

    init(category: Category, weekday: Int, exerciseID: String, target: Target, sortIndex: Int) {
        self.id = UUID()
        self.categoryRaw = category.rawValue
        self.weekday = weekday
        self.exerciseID = exerciseID
        self.sets = target.sets
        self.reps = target.reps
        self.seconds = target.seconds
        self.weight = target.weight
        self.sortIndex = sortIndex
    }

    var category: Category {
        Category(rawValue: categoryRaw) ?? .calisthenics
    }

    var target: Target {
        Target(sets: sets, reps: reps, seconds: seconds, weight: weight)
    }

    func apply(_ target: Target) {
        sets = target.sets
        reps = target.reps
        seconds = target.seconds
        weight = target.weight
    }
}
