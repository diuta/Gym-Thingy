import SwiftData
import SwiftUI

// Creates the view model once the container is known.
struct ChatView: View {
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        ChatScreen(container: modelContext.container)
    }
}

private struct ChatScreen: View {
    @State private var viewModel: ChatViewModel
    @State private var draft = ""

    init(container: ModelContainer) {
        _viewModel = State(initialValue: ChatViewModel(container: container))
    }

    var body: some View {
        NavigationStack {
            if let message = viewModel.availabilityMessage {
                ContentUnavailableView("Coach unavailable", systemImage: "bubble.left.and.bubble.right", description: Text(message))
            } else {
                VStack {
                    ScrollViewReader { proxy in
                        List(viewModel.messages) { message in
                            Text(message.text)
                                .frame(maxWidth: .infinity, alignment: message.isUser ? .trailing : .leading)
                                .fontWeight(message.isUser ? .semibold : .regular)
                                .id(message.id)
                        }
                        .listStyle(.plain)
                        .scrollDismissesKeyboard(.immediately)
                        .onChange(of: viewModel.messages.count) {
                            if let last = viewModel.messages.last {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }

                    HStack {
                        TextField("Ask your coach", text: $draft)
                            .textFieldStyle(.roundedBorder)
                            .submitLabel(.send)
                            .onSubmit { sendDraft() }
                        Button("Send") { sendDraft() }
                            .disabled(viewModel.isAnswering || draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding()
                }
                .navigationTitle("Coach")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("New chat") { viewModel.startNewChat() }
                    }
                }
            }
        }
    }

    private func sendDraft() {
        if viewModel.isAnswering || draft.trimmingCharacters(in: .whitespaces).isEmpty { return }
        let text = draft
        draft = ""
        Task { await viewModel.send(text) }
    }
}
