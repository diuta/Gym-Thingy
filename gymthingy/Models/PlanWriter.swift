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

    // Adds a training move.
    @discardableResult
    func add(_ exercise: Exercise, to category: Category, on day: Weekday?) -> Bool {
        let dayNumber = day?.rawValue ?? 0 // 0 means "not scheduled yet"
        let id = exercise.id

        let sameDay = FetchDescriptor<PlanEntry>(predicate: #Predicate { $0.weekday == dayNumber })
        let entriesToday = (try? context.fetch(sameDay)) ?? []
        if entriesToday.contains(where: { $0.exerciseID == id }) { return false }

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
        if sameDay.contains(where: { $0.exerciseID == entry.exerciseID }) {
            context.delete(entry)
            return
        }
        entry.weekday = dayNumber
        entry.sortIndex = nextIndex(after: sameDay)
    }

    // The routine for a problem, ignoring case. Made if there is none yet.
    func routine(named name: String) -> PostureRoutine {
        let all = (try? context.fetch(FetchDescriptor<PostureRoutine>())) ?? []
        if let found = all.first(where: { ProblemCache.key($0.name) == ProblemCache.key(name) }) { return found }
        let created = PostureRoutine(name: name.prefix(1).uppercased() + name.dropFirst())
        context.insert(created)
        return created
    }

    // Adds a move to a posture routine. The days belong to the whole routine.
    @discardableResult
    func add(_ exercise: Exercise, to routine: PostureRoutine, on days: [Weekday] = []) -> Bool {
        for day in days where !routine.days.contains(day.rawValue) { routine.days.append(day.rawValue) }
        if routine.moves.contains(where: { $0.exerciseID == exercise.id }) { return false }
        let move = PostureMove(exercise: exercise, sortIndex: (routine.moves.map(\.sortIndex).max() ?? -1) + 1)
        context.insert(move)
        move.routine = routine
        return true
    }

    struct SaveResult {
        var training: [String] = [] // added to Train
        var posture: [String] = []  // added to a posture routine
        var already: [String] = []
        var noCategory: [String] = []
        var routine: PostureRoutine?
    }

    // Moves for a problem go to its posture routine. Without a problem, stretches go to
    // General mobility and the rest to Train, on each day given or with no day yet.
    func save(_ moves: [Exercise], for problem: String?, on days: [Weekday]) throws -> SaveResult {
        var result = SaveResult()
        for move in moves {
            if problem != nil || move.isStretch {
                let target = routine(named: problem ?? PostureRoutine.generalName)
                result.routine = target
                if add(move, to: target, on: days) { result.posture.append(move.name) } else { result.already.append(move.name) }
            } else if let category = move.trainingCategory {
                let targets: [Weekday?] = days.isEmpty ? [nil] : days
                let added = targets.map { add(move, to: category, on: $0) }
                if added.contains(true) { result.training.append(move.name) } else { result.already.append(move.name) }
            } else {
                result.noCategory.append(move.name)
            }
        }
        try context.save()
        return result
    }

    // Posture used to be a category with a day per move. Those moves become the General mobility routine.
    func moveOldPostureEntries() {
        let old = Category.stretch.rawValue
        let entries = (try? context.fetch(FetchDescriptor<PlanEntry>(predicate: #Predicate { $0.categoryRaw == old }))) ?? []
        for entry in entries {
            guard let exercise = ExerciseLibrary.shared.find(id: entry.exerciseID) else { continue }
            let days = Weekday(rawValue: entry.weekday).map { [$0] } ?? []
            let general = routine(named: PostureRoutine.generalName)
            if add(exercise, to: general, on: days), let move = general.moves.first(where: { $0.exerciseID == exercise.id }) {
                let saved = level(for: exercise)
                move.level = saved.level
                move.baseWeight = saved.baseWeight
                move.weightStep = saved.weightStep
            }
            context.delete(entry)
        }
        try? context.save()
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
        for move in (try? context.fetch(FetchDescriptor<PostureMove>())) ?? [] where move.exercise == nil {
            context.delete(move)
        }
        try? context.save()
    }

    func delete(_ entry: PlanEntry) {
        context.delete(entry)
    }

    func summary() -> String {
        let descriptor = FetchDescriptor<PlanEntry>(sortBy: [SortDescriptor(\.weekday), SortDescriptor(\.sortIndex)])
        let entries = (try? context.fetch(descriptor)) ?? []
        let routines = (try? context.fetch(FetchDescriptor<PostureRoutine>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        if entries.isEmpty && routines.isEmpty { return "The plan is empty." }

        let training = entries.map { entry in
            let dayName = Weekday(rawValue: entry.weekday)?.name ?? "Not scheduled"
            let moveName = ExerciseLibrary.shared.find(id: entry.exerciseID)?.name ?? entry.exerciseID
            return "\(dayName) – \(entry.category.title): \(moveName) \(entry.target.text)"
        }
        let posture = routines.map { routine in
            let days = routine.weekdays.isEmpty ? "Not scheduled" : routine.weekdays.map(\.name).joined(separator: ", ")
            let names = PostureStep.allCases.flatMap { routine.moves(in: $0) }.compactMap(\.exercise?.name)
            return "\(days) – Posture, \(routine.name): \(names.joined(separator: ", "))"
        }
        return (training + posture).joined(separator: "\n")
    }
}
