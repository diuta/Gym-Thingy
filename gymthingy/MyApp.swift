import SwiftUI
import SwiftData

@main struct MyApp: App {
    let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(for: PlanEntry.self, MoveLevel.self, PostureRoutine.self)
        } catch {
            fatalError("Could not open the saved plan: \(error)")
        }
        let writer = PlanWriter(context: ModelContext(container))
        writer.moveOldPostureEntries()
        // Drop saved moves that are no longer in the library.
        writer.removeMissingMoves()
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
        }
        .modelContainer(container)
    }
}
