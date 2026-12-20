import SwiftUI

struct LibraryView: View {
    let category: Category?
    let onPick: ((Exercise) -> Void)?

    @State private var viewModel: LibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showAbout = false

    init(category: Category? = nil, onPick: ((Exercise) -> Void)? = nil) {
        self.category = category
        self.onPick = onPick
        _viewModel = State(initialValue: LibraryViewModel(category: category))
    }

    var body: some View {
        NavigationStack {
            List(viewModel.results) { exercise in
                if let onPick {
                    Button { onPick(exercise) } label: { row(exercise) }
                } else {
                    NavigationLink { ExerciseDetailView(exercise: exercise, entry: nil) } label: { row(exercise) }
                }
            }
            .overlay {
                if viewModel.results.isEmpty {
                    ContentUnavailableView.search(text: viewModel.searchText)
                }
            }
            .searchable(text: $viewModel.searchText)
            .navigationTitle("Library")
            .toolbar {
                if onPick == nil {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { showAbout = true } label: { Image(systemName: "info.circle") }
                    }
                } else {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { filterMenu }
            }
            .sheet(isPresented: $showAbout) {
                NavigationStack {
                    AboutView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showAbout = false }
                            }
                        }
                }
                .presentationDetents([.medium])
            }
        }
    }

    func row(_ exercise: Exercise) -> some View {
        HStack(spacing: 12) {
            ExerciseImage(exerciseID: exercise.id, pose: "start")
                .frame(width: 48, height: 48)
                .background(Color(.secondarySystemGroupedBackground))
            VStack(alignment: .leading) {
                Text(exercise.name).foregroundStyle(.primary)
                Text("\(viewModel.prettyName(exercise.bodyPart)) · \(exercise.difficulty.capitalized)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    var filterMenu: some View {
        Menu {
            if category == nil {
                Picker("Category", selection: $viewModel.category) {
                    Text("All categories").tag(Category?.none)
                    ForEach(Category.allCases, id: \.self) { Text($0.title).tag(Category?.some($0)) }
                }
            }
            Picker("Difficulty", selection: $viewModel.difficulty) {
                Text("All difficulties").tag(String?.none)
                ForEach(viewModel.difficulties, id: \.self) { Text($0.capitalized).tag(String?.some($0)) }
            }
            Picker("Body part", selection: $viewModel.bodyPart) {
                Text("All body parts").tag(String?.none)
                ForEach(viewModel.bodyParts, id: \.self) { Text(viewModel.prettyName($0)).tag(String?.some($0)) }
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease.circle")
        }
    }
}
