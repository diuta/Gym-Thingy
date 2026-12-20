import Foundation
import SwiftData

struct PlanWriter {
    let context: ModelContext

    func level(for exercise: Exercise) -> MoveLevel {
        let id = exercise.id
        let descriptor = FetchDescriptor<MoveLevel>(predicate: #Predicate { $0.exerciseID == id })
        if let found = try? context.fetch(descriptor).first {
            return found
        }
        let created = MoveLevel(exerciseID: id, level: Ladder.startLevel)
        context.insert(created)
        return created
    }

    @discardableResult
    func add(_ exercise: Exercise, to category: Category, on day: Weekday) -> Bool {
        let dayNumber = day.rawValue
        let categoryName = category.rawValue
        let id = exercise.id

        let sameDay = FetchDescriptor<PlanEntry>(predicate: #Predicate { $0.weekday == dayNumber })
        let entriesToday = (try? context.fetch(sameDay)) ?? []
        if entriesToday.contains(where: { $0.exerciseID == id && $0.categoryRaw == categoryName }) {
            return false
        }

        let target = level(for: exercise).target(for: exercise)
        let entry = PlanEntry(category: category, weekday: dayNumber, exerciseID: id,
                              target: target, sortIndex: entriesToday.count)
        context.insert(entry)
        return true
    }

    // Removes saved moves whose exercise is no longer in the library (for example after a dataset swap).
    func removeMissingMoves() {
        guard !ExerciseLibrary.shared.exercises.isEmpty else { return }
        for entry in (try? context.fetch(FetchDescriptor<PlanEntry>())) ?? []
        where ExerciseLibrary.shared.find(id: entry.exerciseID) == nil {
            context.delete(entry)
        }
        for level in (try? context.fetch(FetchDescriptor<MoveLevel>())) ?? []
        where ExerciseLibrary.shared.find(id: level.exerciseID) == nil {
            context.delete(level)
        }
        try? context.save()
    }

    func delete(_ entry: PlanEntry) {
        context.delete(entry)
    }

    func summary() -> String {
        let descriptor = FetchDescriptor<PlanEntry>(sortBy: [SortDescriptor(\.weekday), SortDescriptor(\.sortIndex)])
        let entries = (try? context.fetch(descriptor)) ?? []
        if entries.isEmpty { return "The plan is empty." }

        return entries.map { entry in
            let dayName = Weekday(rawValue: entry.weekday)?.name ?? "Day \(entry.weekday)"
            let moveName = ExerciseLibrary.shared.find(id: entry.exerciseID)?.name ?? entry.exerciseID
            return "\(dayName) – \(entry.category.title): \(moveName) \(entry.target.text)"
        }.joined(separator: "\n")
    }
}
