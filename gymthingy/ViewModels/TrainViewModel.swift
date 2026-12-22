import Foundation

struct DayGroup {
    let day: Weekday
    let entries: [PlanEntry]
}

@Observable class TrainViewModel {
    var filter: Category? // nil shows gym and calisthenics together

    private func shown(_ entry: PlanEntry) -> Bool {
        filter == nil || entry.category == filter
    }

    func groups(from entries: [PlanEntry]) -> [DayGroup] {
        let mine = entries.filter(shown)
        return Weekday.allCases.compactMap { day in
            let todays = mine.filter { $0.weekday == day.rawValue }.sorted { $0.sortIndex < $1.sortIndex }
            return todays.isEmpty ? nil : DayGroup(day: day, entries: todays)
        }
    }

    // Saved moves that have no day yet.
    func unscheduled(from entries: [PlanEntry]) -> [PlanEntry] {
        entries.filter { shown($0) && $0.weekday == 0 }.sorted { $0.sortIndex < $1.sortIndex }
    }

    func title(for entry: PlanEntry) -> String {
        ExerciseLibrary.shared.find(id: entry.exerciseID)?.name ?? "Exercise no longer available"
    }
}
