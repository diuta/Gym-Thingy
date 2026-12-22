import SwiftUI
import SwiftData

struct ExerciseDetailView: View {
    @Environment(\.modelContext) private var context
    @State private var viewModel: ExerciseDetailViewModel
    @State private var moveLevel: MoveLevel?
    @ScaledMetric private var imageHeight = 160.0

    init(exercise: Exercise) {
        _viewModel = State(initialValue: ExerciseDetailViewModel(exercise: exercise))
    }

    var body: some View {
        Form {
            Section {
                let animationURL = ExerciseImage.mediaURL(viewModel.exercise.animationFile)
                Group {
                    if animationURL != nil {
                        AnimatedGIF(url: animationURL)
                    } else {
                        ExerciseImage(url: ExerciseImage.mediaURL(viewModel.exercise.imageFile))
                    }
                }
                .frame(height: imageHeight)
            }

            Section("About") {
                if let muscles = viewModel.musclesText {
                    LabeledContent("Muscles", value: muscles)
                }
                LabeledContent("Equipment", value: viewModel.exercise.equipment.prettyName)
            }

            if let moveLevel {
                levelSection(moveLevel)
            }

            Section("Steps") {
                ForEach(Array(viewModel.exercise.instructions.enumerated()), id: \.offset) { index, step in
                    Text("\(index + 1). \(step)")
                }
            }
        }
        .navigationTitle(viewModel.exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            moveLevel = PlanWriter(context: context).level(for: viewModel.exercise)
        }
    }

    // Every change also updates the plan entries for this move.
    private func binding<Value>(_ moveLevel: MoveLevel, _ path: ReferenceWritableKeyPath<MoveLevel, Value>) -> Binding<Value> {
        Binding(get: { moveLevel[keyPath: path] }, set: {
            moveLevel[keyPath: path] = $0
            PlanWriter(context: context).apply(moveLevel, to: viewModel.exercise)
        })
    }

    func levelSection(_ moveLevel: MoveLevel) -> some View {
        Section("Level") {
            Stepper("Level \(moveLevel.level)", value: binding(moveLevel, \.level), in: Ladder.levels)
            Text("Target: \(moveLevel.target(for: viewModel.exercise).text)")
                .foregroundStyle(.secondary)

            if viewModel.exercise.moveType == .weighted {
                Stepper("Base weight: \(moveLevel.baseWeight.weightText)",
                        value: binding(moveLevel, \.baseWeight),
                        in: 0...500, step: 2.5)
                Stepper("Step per level: \(moveLevel.weightStep.weightText)",
                        value: binding(moveLevel, \.weightStep),
                        in: 0...50, step: 0.5)
            }
        }
    }
}
