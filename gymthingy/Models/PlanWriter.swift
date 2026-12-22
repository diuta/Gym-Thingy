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
        let created = MoveLevel(exerciseID: id, level: Ladder.startLevel, baseWeight: Ladder.baseWeight(for: exercise.equipment))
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
                              target: target, sortIndex: nextIndex(after: entriesToday))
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
        entry.sortIndex = nextIndex(after: sameDay)
    }

    // Saves moves in their own category, on each day given, or with no day yet. Returns move names by outcome.
    func save(_ moves: [Exercise], on days: [Weekday]) throws -> (saved: [String], already: [String], noCategory: [String]) {
        var saved: [String] = [], already: [String] = [], noCategory: [String] = []
        for move in moves {
            guard let category = move.categories.first.flatMap({ Category(rawValue: $0) }) else {
                noCategory.append(move.name)
                continue
            }
            let targets: [Weekday?] = days.isEmpty ? [nil] : days
            let added = targets.map { add(move, to: category, on: $0) }
            if added.contains(true) { saved.append(move.name) } else { already.append(move.name) }
        }
        try context.save()
        return (saved, already, noCategory)
    }

    // Puts a move's current level and weights on every plan entry for it.
    func apply(_ level: MoveLevel, to exercise: Exercise) {
        let id = exercise.id
        let entries = (try? context.fetch(FetchDescriptor<PlanEntry>(predicate: #Predicate { $0.exerciseID == id }))) ?? []
        for entry in entries { entry.apply(level.target(for: exercise)) }
    }

    // Highest number plus one, so a delete never leads to two moves with the same number.
    private func nextIndex(after entries: [PlanEntry]) -> Int {
        (entries.map(\.sortIndex).max() ?? -1) + 1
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
