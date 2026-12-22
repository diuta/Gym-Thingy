import SwiftUI
import SwiftData

// The muscle-building plan, by weekday.
struct TrainView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [PlanEntry]
    @State private var viewModel = TrainViewModel()
    @State private var showingAddSheet = false
    @State private var chosenDay = Weekday.monday
    @State private var entryToSchedule: PlanEntry?
    @State private var showingDuplicate = false

    var body: some View {
        NavigationStack {
            List {
                if !entries.isEmpty {
                    Picker("Show", selection: $viewModel.filter) {
                        Text("All").tag(Category?.none)
                        ForEach(Category.training, id: \.self) { Text($0.title).tag(Category?.some($0)) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                let waiting = viewModel.unscheduled(from: entries)
                if !waiting.isEmpty {
                    Section("Not scheduled") {
                        ForEach(waiting) { entry in
                            NavigationLink { detail(for: entry) } label: { row(entry) }
                                .swipeActions(edge: .leading) {
                                    Button("Schedule") { entryToSchedule = entry }.tint(.blue)
                                }
                        }
                        .onDelete { offsets in
                            for index in offsets { PlanWriter(context: context).delete(waiting[index]) }
                        }
                    }
                }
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
                if viewModel.groups(from: entries).isEmpty && viewModel.unscheduled(from: entries).isEmpty {
                    ContentUnavailableView("No moves yet", systemImage: "plus.circle",
                                           description: Text("Tap + to add a move."))
                        .allowsHitTesting(false) // the filter underneath stays tappable
                }
            }
            .navigationTitle("Train")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingAddSheet = true } label: { Label("Add move", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $showingAddSheet) { addSheet }
            .confirmationDialog("Schedule on", isPresented: Binding(get: { entryToSchedule != nil }, set: { if !$0 { entryToSchedule = nil } }),
                                titleVisibility: .visible) {
                ForEach(Weekday.allCases, id: \.self) { day in
                    Button(day.name) {
                        if let entry = entryToSchedule { PlanWriter(context: context).schedule(entry, on: day) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    func detail(for entry: PlanEntry) -> some View {
        if let exercise = ExerciseLibrary.shared.find(id: entry.exerciseID) {
            ExerciseDetailView(exercise: exercise)
        } else {
            Text("Exercise no longer available")
        }
    }

    func row(_ entry: PlanEntry) -> some View {
        MoveRow(exerciseID: entry.exerciseID, name: viewModel.title(for: entry), detail: entry.target.text)
    }

    var addSheet: some View {
        LibraryView(category: viewModel.filter, choices: Category.training, onPick: { exercise in
            if PlanWriter(context: context).add(exercise, to: exercise.trainingCategory ?? .gym, on: chosenDay) {
                showingAddSheet = false
            } else {
                showingDuplicate = true
            }
        }, day: $chosenDay)
        .alert("Already on \(chosenDay.name)", isPresented: $showingDuplicate) {}
    }
}
