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
    @State private var speech = SpeechInputViewModel()
    @State private var draft = ""
    @State private var baseText = ""

    init(container: ModelContainer) {
        _viewModel = State(initialValue: ChatViewModel(container: container))
    }

    var body: some View {
        NavigationStack {
            if let message = viewModel.availabilityMessage {
                ContentUnavailableView("Coach unavailable", systemImage: "bubble.left.and.bubble.right", description: Text(message))
            } else {
                content
                    .safeAreaInset(edge: .bottom, spacing: 8) {
                        ChatInputBar(text: $draft, isBusy: viewModel.isAnswering, speechState: speech.state, onMicTap: { startOrStopMic() }, onSend: { sendDraft() })
                    }
                    .onChange(of: speech.transcript) {
                        if speech.state == .listening || speech.isFinishing {
                            draft = baseText.isEmpty ? speech.transcript : baseText + " " + speech.transcript
                        }
                    }
                    .onChange(of: speech.isFinishing) {
                        if !speech.isFinishing && !speech.transcript.isEmpty {
                            draft = baseText.isEmpty ? speech.transcript : baseText + " " + speech.transcript
                        }
                    }
                    .onDisappear { speech.stop() }
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                speech.stop(discardLateText: true)
                                viewModel.startNewChat()
                            } label: {
                                Image(systemName: "square.and.pencil")
                            }
                            .accessibilityLabel("New chat")
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.messages.isEmpty {
            Text("What are we training today?")
                .font(.title2)
                .foregroundStyle(.primary.opacity(0.7))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(viewModel.messages) { message in
                            if message.isUser {
                                Text(message.text)
                                    .foregroundStyle(.primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemFill)))
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                                    .padding(.leading, 48)
                                    .id(message.id)
                            } else {
                                Text(message.text)
                                    .foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(message.id)
                            }
                        }
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.immediately)
                .onChange(of: viewModel.messages.count) {
                    if let last = viewModel.messages.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
    }

    private func startOrStopMic() {
        baseText = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        Task { await speech.toggle() }
    }

    private func sendDraft() {
        speech.stop(discardLateText: true)
        if viewModel.isAnswering || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        let text = draft
        draft = ""
        Task { await viewModel.send(text) }
    }
}
