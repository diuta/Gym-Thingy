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

// Lets the chat model look up which moves the library has for a goal or muscle.
struct SearchLibraryTool: Tool {
    let name = "searchLibrary"
    let description = "Searches the exercise library by a word like a move name, muscle, body part or goal (for example glutes, core, plank). Returns up to 10 matching move names."

    @Generable
    struct Arguments {
        @Guide(description: "One search word, for example glutes")
        var keyword: String
    }

    func call(arguments: Arguments) async throws -> String {
        let word = arguments.keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matches = ExerciseLibrary.shared.exercises.filter { move in
            let text = ([move.name, move.bodyPart] + (move.primaryMuscles ?? []) + (move.tags ?? [])).joined(separator: " ").lowercased()
            return text.contains(word)
        }
        if matches.isEmpty { return "Nothing in the library matches '\(word)'." }
        return matches.prefix(10).map { "\($0.name) (\($0.difficulty.rawValue))" }.joined(separator: ", ")
    }
}
