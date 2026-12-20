import SwiftUI

struct LibraryView: View {
    let category: Category?
    let onPick: ((Exercise) -> Void)?
    let day: Binding<Weekday>? // picker sheet only: which day to add to

    @State private var viewModel: LibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showAbout = false

    init(category: Category? = nil, onPick: ((Exercise) -> Void)? = nil, day: Binding<Weekday>? = nil) {
        self.category = category
        self.onPick = onPick
        self.day = day
        _viewModel = State(initialValue: LibraryViewModel(category: category))
    }

    var body: some View {
        NavigationStack {
            List {
                if let day, !viewModel.results.isEmpty {
                    Picker("Day", selection: day) {
                        ForEach(Weekday.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.menu)
                }
                ForEach(viewModel.results) { exercise in
                    if let onPick {
                        Button { onPick(exercise) } label: { row(exercise) }
                            .buttonStyle(.plain)
                    } else {
                        NavigationLink { ExerciseDetailView(exercise: exercise, entry: nil) } label: { row(exercise) }
                    }
                }
            }
            .overlay {
                if ExerciseLibrary.shared.exercises.isEmpty {
                    ContentUnavailableView("Library data missing", systemImage: "exclamationmark.triangle",
                                           description: Text(ExerciseLibrary.shared.loadError ?? "The exercise dataset must be added to the app. See the README."))
                } else if viewModel.results.isEmpty {
                    ContentUnavailableView.search(text: viewModel.searchText)
                }
            }
            .searchable(text: $viewModel.searchText)
            .navigationTitle("Library")
            .toolbar {
                if onPick == nil { libraryToolbar } else { pickerToolbar }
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

    // Library tab: info button.
    @ToolbarContentBuilder
    var libraryToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { showAbout = true } label: { Label("About", systemImage: "info.circle") }
        }
    }

    // Picker sheet: Cancel button.
    @ToolbarContentBuilder
    var pickerToolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { dismiss() }
        }
    }

    func row(_ exercise: Exercise) -> some View {
        HStack(spacing: 12) {
            ExerciseThumbnail(exerciseID: exercise.id)
            VStack(alignment: .leading) {
                Text(exercise.name).foregroundStyle(.primary)
                Text("\(exercise.bodyPart.prettyName) · \(exercise.difficulty.rawValue.capitalized)")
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
                Text("All difficulties").tag(Difficulty?.none)
                ForEach(viewModel.difficulties, id: \.self) { Text($0.rawValue.capitalized).tag(Difficulty?.some($0)) }
            }
            Picker("Body part", selection: $viewModel.bodyPart) {
                Text("All body parts").tag(String?.none)
                ForEach(viewModel.bodyParts, id: \.self) { Text($0.prettyName).tag(String?.some($0)) }
            }
        } label: {
            Label("Filter", systemImage: "line.3.horizontal.decrease.circle")
        }
    }
}
