import Foundation

struct DayGroup {
    let day: Weekday
    let entries: [PlanEntry]
}

@Observable class CategoryViewModel {
    let category: Category

    init(category: Category) {
        self.category = category
    }

    func groups(from entries: [PlanEntry]) -> [DayGroup] {
        let mine = entries.filter { $0.category == category }
        return Weekday.allCases.compactMap { day in
            let todays = mine.filter { $0.weekday == day.rawValue }.sorted { $0.sortIndex < $1.sortIndex }
            return todays.isEmpty ? nil : DayGroup(day: day, entries: todays)
        }
    }

    // Saved moves that have no day yet.
    func unscheduled(from entries: [PlanEntry]) -> [PlanEntry] {
        entries.filter { $0.category == category && $0.weekday == 0 }.sorted { $0.sortIndex < $1.sortIndex }
    }

    func title(for entry: PlanEntry) -> String {
        ExerciseLibrary.shared.find(id: entry.exerciseID)?.name ?? "Exercise no longer available"
    }
}
