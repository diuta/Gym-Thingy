import Foundation
import FoundationModels
import SwiftData

// Lets the chat model add a move to the plan.
struct AddToPlanTool: Tool {
    let container: ModelContainer

    let name = "addToPlan"
    let description = "Adds an exercise from the library to the plan. Category is calisthenics, gym or posture. Weekday is Monday to Sunday."

    @Generable
    struct Arguments {
        @Guide(description: "Exercise name from the library")
        var exerciseName: String
        @Guide(description: "calisthenics, gym or posture")
        var category: String
        @Guide(description: "Day of the week, like Monday")
        var weekday: String
    }

    func call(arguments: Arguments) async throws -> String {
        addMove(exerciseName: arguments.exerciseName, category: arguments.category, weekday: arguments.weekday)
    }

    func addMove(exerciseName: String, category: String, weekday: String) -> String {
        let trimmedName = exerciseName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedName.isEmpty {
            return "No exercise named '' in the library."
        }
        guard let exercise = ExerciseLibrary.shared.find(name: trimmedName) else {
            return "No exercise named '\(trimmedName)' in the library."
        }
        let categoryText = category.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let chosenCategory = Category(rawValue: categoryText.lowercased()) else {
            return "Unknown category '\(categoryText)'. Use calisthenics, gym or posture."
        }
        let dayText = weekday.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let day = Weekday.allCases.first(where: { $0.name.lowercased() == dayText.lowercased() }) else {
            return "Unknown day '\(dayText)'."
        }

        let context = ModelContext(container)
        let wasAdded = PlanWriter(context: context).add(exercise, to: chosenCategory, on: day)
        if !wasAdded {
            return "\(exercise.name) is already there."
        }
        do {
            try context.save()
        } catch {
            return "Could not save: \(error.localizedDescription)"
        }
        return "Added \(exercise.name) to \(chosenCategory.title) on \(day.name)."
    }
}

// Lets the chat model read the current plan.
struct ShowPlanTool: Tool {
    let container: ModelContainer

    let name = "showPlan"
    let description = "Shows every move currently in the plan."

    @Generable
    struct Arguments {
    }

    func call(arguments: Arguments) async throws -> String {
        PlanWriter(context: ModelContext(container)).summary()
    }
}
