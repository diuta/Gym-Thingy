import SwiftUI
import SwiftData

struct ExerciseDetailView: View {
    @Environment(\.modelContext) private var context
    @State private var viewModel: ExerciseDetailViewModel
    @State private var moveLevel: MoveLevel?
    @ScaledMetric private var imageHeight = 160.0

    private let postureMove: PostureMove? // set when opened from a posture routine

    init(exercise: Exercise, postureMove: PostureMove? = nil) {
        self.postureMove = postureMove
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

            if let postureMove {
                levelSection(postureMove, title: "Level in this routine")
            } else if let moveLevel {
                levelSection(moveLevel, title: "Training level")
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
            if postureMove == nil { moveLevel = PlanWriter(context: context).level(for: viewModel.exercise) }
        }
    }

    // A training level change also updates the plan entries for this move.
    private func binding<Item: Leveled, Value>(_ item: Item, _ path: ReferenceWritableKeyPath<Item, Value>) -> Binding<Value> {
        Binding(get: { item[keyPath: path] }, set: {
            item[keyPath: path] = $0
            if let training = item as? MoveLevel {
                PlanWriter(context: context).apply(training, to: viewModel.exercise)
            }
        })
    }

    func levelSection<Item: Leveled>(_ moveLevel: Item, title: String) -> some View {
        Section(title) {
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
