import SwiftUI
import SwiftData

struct CategoryView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [PlanEntry]
    @State private var viewModel: CategoryViewModel
    @State private var showingAddSheet = false
    @State private var chosenDay = Weekday.monday

    init(category: Category) {
        _viewModel = State(initialValue: CategoryViewModel(category: category))
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(viewModel.groups(from: entries), id: \.day) { group in
                    Section(group.day.name) {
                        ForEach(group.entries) { entry in
                            NavigationLink { detail(for: entry) } label: { row(entry) }
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                PlanWriter(context: context).delete(group.entries[index])
                            }
                        }
                    }
                }
            }
            .overlay {
                if viewModel.groups(from: entries).isEmpty {
                    ContentUnavailableView("No moves yet", systemImage: "plus.circle",
                                           description: Text("Tap + to add a move."))
                }
            }
            .navigationTitle(viewModel.category.title)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingAddSheet = true } label: { Label("Add move", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $showingAddSheet) { addSheet }
        }
    }

    @ViewBuilder
    func detail(for entry: PlanEntry) -> some View {
        if let exercise = ExerciseLibrary.shared.find(id: entry.exerciseID) {
            ExerciseDetailView(exercise: exercise, entry: entry)
        } else {
            Text("Exercise no longer available")
        }
    }

    func row(_ entry: PlanEntry) -> some View {
        HStack(spacing: 12) {
            ExerciseThumbnail(exerciseID: entry.exerciseID)
            VStack(alignment: .leading) {
                Text(viewModel.title(for: entry))
                Text(entry.target.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    var addSheet: some View {
        LibraryView(category: viewModel.category, onPick: { exercise in
            PlanWriter(context: context).add(exercise, to: viewModel.category, on: chosenDay)
            showingAddSheet = false
        }, day: $chosenDay)
    }
}
