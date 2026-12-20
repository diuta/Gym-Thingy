import SwiftUI
import SwiftData

struct ExerciseDetailView: View {
    @Environment(\.modelContext) private var context
    @State private var viewModel: ExerciseDetailViewModel
    @State private var moveLevel: MoveLevel?

    init(exercise: Exercise, entry: PlanEntry?) {
        _viewModel = State(initialValue: ExerciseDetailViewModel(exercise: exercise, entry: entry))
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    ExerciseImage(exerciseID: viewModel.exercise.id, pose: "start")
                    if ExerciseImage.imageURL(exerciseID: viewModel.exercise.id, pose: "start")
                        != ExerciseImage.imageURL(exerciseID: viewModel.exercise.id, pose: "peak") {
                        ExerciseImage(exerciseID: viewModel.exercise.id, pose: "peak")
                    }
                }
                .frame(height: 160)
            }

            Section("About") {
                Text(viewModel.exercise.description)
                if let muscles = viewModel.musclesText {
                    LabeledContent("Muscles", value: muscles)
                }
            }

            if let moveLevel {
                levelSection(moveLevel)
            }

            if let entry = viewModel.entry {
                targetSection(entry)
            }

            Section("Steps") {
                ForEach(Array(viewModel.exercise.instructions.enumerated()), id: \.offset) { index, step in
                    Text("\(index + 1). \(step)")
                }
            }

            if !viewModel.exercise.tips.isEmpty {
                Section("Tips") {
                    ForEach(viewModel.exercise.tips, id: \.self) { Text($0) }
                }
            }
        }
        .navigationTitle(viewModel.exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            moveLevel = PlanWriter(context: context).level(for: viewModel.exercise)
        }
    }

    func levelSection(_ moveLevel: MoveLevel) -> some View {
        Section("Level") {
            Stepper("Level \(moveLevel.level)", value: Binding(
                get: { moveLevel.level },
                set: { viewModel.setLevel($0, context: context) }
            ), in: 1...12)
            Text("Target: \(viewModel.libraryTarget(level: moveLevel.level, context: context).text)")
                .foregroundStyle(.secondary)

            if viewModel.exercise.moveType == .weighted {
                Stepper("Base weight: \(moveLevel.baseWeight.formatted()) kg",
                        value: Binding(get: { moveLevel.baseWeight }, set: { moveLevel.baseWeight = $0 }),
                        in: 0...500, step: 2.5)
                Stepper("Step per level: \(moveLevel.weightStep.formatted()) kg",
                        value: Binding(get: { moveLevel.weightStep }, set: { moveLevel.weightStep = $0 }),
                        in: 0...50, step: 0.5)
            }
        }
    }

    func targetSection(_ entry: PlanEntry) -> some View {
        @Bindable var entry = entry
        return Section("This card") {
            Stepper("Sets: \(entry.sets)", value: $entry.sets, in: 1...20)

            if entry.seconds != nil {
                Stepper("Seconds: \(entry.seconds ?? 0)",
                        value: Binding(get: { entry.seconds ?? 0 }, set: { entry.seconds = $0 }),
                        in: 5...600, step: 5)
            } else {
                Stepper("Reps: \(entry.reps ?? 0)",
                        value: Binding(get: { entry.reps ?? 0 }, set: { entry.reps = $0 }),
                        in: 1...100)
            }

            if entry.weight != nil {
                Stepper("Weight: \((entry.weight ?? 0).formatted()) kg",
                        value: Binding(get: { entry.weight ?? 0 }, set: { entry.weight = $0 }),
                        in: 0...500, step: 2.5)
            }

            Button("Reset to level target") {
                viewModel.resetTarget(of: entry, context: context)
            }
        }
    }
}
