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
    func add(_ exercise: Exercise, to category: Category, on day: Weekday?) -> Bool {
        let dayNumber = day?.rawValue ?? 0 // 0 means "not scheduled yet"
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

    // Gives an unscheduled move a day. If that day already has the move, the unscheduled copy is removed.
    func schedule(_ entry: PlanEntry, on day: Weekday) {
        let dayNumber = day.rawValue
        let sameDay = (try? context.fetch(FetchDescriptor<PlanEntry>(predicate: #Predicate { $0.weekday == dayNumber }))) ?? []
        if sameDay.contains(where: { $0.exerciseID == entry.exerciseID && $0.categoryRaw == entry.categoryRaw }) {
            context.delete(entry)
            return
        }
        entry.weekday = dayNumber
        entry.sortIndex = sameDay.filter { $0.categoryRaw == entry.categoryRaw }.count
    }

    // Saves moves with no day yet, each in its own category. Returns move names by outcome.
    func saveUnscheduled(_ moves: [Exercise]) -> (saved: [String], already: [String], noCategory: [String]) {
        var saved: [String] = [], already: [String] = [], noCategory: [String] = []
        for move in moves {
            guard let category = move.categories.first.flatMap({ Category(rawValue: $0) }) else {
                noCategory.append(move.name)
                continue
            }
            if add(move, to: category, on: nil) { saved.append(move.name) } else { already.append(move.name) }
        }
        try? context.save()
        return (saved, already, noCategory)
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
            let dayName = Weekday(rawValue: entry.weekday)?.name ?? "Not scheduled"
            let moveName = ExerciseLibrary.shared.find(id: entry.exerciseID)?.name ?? entry.exerciseID
            return "\(dayName) – \(entry.category.title): \(moveName) \(entry.target.text)"
        }.joined(separator: "\n")
    }
}
