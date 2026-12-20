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
        var category: Category
        var weekday: Weekday
    }

    func call(arguments: Arguments) async throws -> String {
        guard let exercise = ExerciseLibrary.shared.find(name: arguments.exerciseName) else {
            return "No exercise named '\(arguments.exerciseName)' in the library. Try the exact name."
        }

        let context = ModelContext(container)
        let wasAdded = PlanWriter(context: context).add(exercise, to: arguments.category, on: arguments.weekday)
        if !wasAdded {
            return "\(exercise.name) is already there."
        }
        do {
            try context.save()
        } catch {
            return "Could not save: \(error.localizedDescription)"
        }
        return "Added \(exercise.name) to \(arguments.category.title) on \(arguments.weekday.name)."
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
