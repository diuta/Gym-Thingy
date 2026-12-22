import SwiftUI
import SwiftData

// Posture routines, one per body problem. Days are set for the whole routine.
struct PostureView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PostureRoutine.createdAt) private var routines: [PostureRoutine]
    @State private var pickingFor: PickTarget?
    @State private var showingDuplicate = false
    @State private var routineToDelete: PostureRoutine?

    // Which routine the open library sheet adds to.
    private struct PickTarget: Identifiable {
        let name: String
        let category: Category?
        var id: String { name }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(routines) { routine in
                    Section {
                        DayButtons(routine: routine)
                        ForEach(PostureStep.allCases, id: \.self) { step in
                            stepRows(step, of: routine)
                        }
                    } header: {
                        header(routine)
                    }
                }
            }
            .overlay {
                if routines.isEmpty {
                    ContentUnavailableView("No routines yet", systemImage: "figure.stand",
                                           description: Text("Tell the coach what you want to work on, for example anterior pelvic tilt. Or tap + to add a stretch."))
                }
            }
            .navigationTitle("Posture")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        pickingFor = PickTarget(name: PostureRoutine.generalName, category: .stretch)
                    } label: { Label("Add stretch", systemImage: "plus") }
                }
            }
            .sheet(item: $pickingFor) { target in
                LibraryView(category: target.category, onPick: { exercise in
                    let writer = PlanWriter(context: context)
                    if writer.add(exercise, to: writer.routine(named: target.name)) {
                        pickingFor = nil
                    } else {
                        showingDuplicate = true
                    }
                })
                .alert("Already in \(target.name)", isPresented: $showingDuplicate) {}
            }
            .alert("Delete \(routineToDelete?.name ?? "routine")?",
                   isPresented: Binding(get: { routineToDelete != nil }, set: { if !$0 { routineToDelete = nil } }),
                   presenting: routineToDelete) { routine in
                Button("Delete", role: .destructive) { context.delete(routine) }
            } message: { _ in
                Text("Its moves and days are removed.")
            }
        }
    }

    private func header(_ routine: PostureRoutine) -> some View {
        HStack {
            Text(routine.name)
                .font(.headline)
                .foregroundStyle(Color.primary) // plain .primary turns grey inside a section header
            Spacer()
            Menu {
                Button("Add move", systemImage: "plus") { pickingFor = PickTarget(name: routine.name, category: nil) }
                Button("Delete routine", systemImage: "trash", role: .destructive) { routineToDelete = routine }
            } label: {
                Label("Options for \(routine.name)", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
            }
        }
        .textCase(nil)
    }

    @ViewBuilder
    private func stepRows(_ step: PostureStep, of routine: PostureRoutine) -> some View {
        let moves = routine.moves(in: step)
        if !moves.isEmpty {
            Text(step.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .listRowSeparator(.hidden, edges: .bottom)
                .accessibilityAddTraits(.isHeader)
            ForEach(moves) { move in
                if let exercise = move.exercise {
                    NavigationLink { ExerciseDetailView(exercise: exercise, postureMove: move) } label: {
                        MoveRow(exerciseID: exercise.id, name: exercise.name, detail: move.target(for: exercise).text)
                    }
                }
            }
            .onDelete { offsets in
                for index in offsets { context.delete(moves[index]) }
            }
        }
    }
}

// Seven round buttons, one per weekday.
private struct DayButtons: View {
    let routine: PostureRoutine

    var body: some View {
        HStack {
            ForEach(Weekday.allCases, id: \.self) { day in
                let isOn = routine.days.contains(day.rawValue)
                Button { routine.toggle(day) } label: {
                    Text(day.letter)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isOn ? Color(.systemBackground) : .primary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Circle().fill(isOn ? Color.primary : Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.name)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

// A saved move with its picture and target.
struct MoveRow: View {
    let exerciseID: String
    let name: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            ExerciseThumbnail(exerciseID: exerciseID)
            VStack(alignment: .leading) {
                Text(name)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
