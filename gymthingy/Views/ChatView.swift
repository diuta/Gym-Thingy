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
    @State private var lastMergedText: String?
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric private var bubblePadding = 10.0
    @ScaledMetric private var bubbleRadius = 20.0

    init(container: ModelContainer) {
        _viewModel = State(initialValue: ChatViewModel(container: container))
    }

    // The model writes **bold** and *italic*. Keep line breaks, fall back to plain text if it can't be read.
    static func formatted(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }

    // Headings, list items and the source line get Apple text styles, so they scale with Dynamic Type.
    @ViewBuilder
    private func coachText(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(text.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                if line.hasPrefix("## ") {
                    Text(line.dropFirst(3)).font(.headline).padding(.top, 6)
                } else if line.hasPrefix("Source: ") {
                    Text(line).font(.caption).foregroundStyle(.secondary)
                } else if line.isEmpty {
                    Spacer().frame(height: 4)
                } else {
                    Text(Self.formatted(line)).font(.body)
                }
            }
        }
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
                    .onChange(of: speech.mergedText) {
                        // Late words only land while the field still holds our last dictation.
                        guard speech.state == .listening || speech.isFinishing else { return }
                        if let last = lastMergedText, last != draft { return }
                        draft = speech.mergedText
                        lastMergedText = draft
                    }
                    .onDisappear { speech.stop() }
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                speech.stop(discardLateText: true)
                                viewModel.startNewChat()
                            } label: {
                                Label("New chat", systemImage: "square.and.pencil")
                            }
                        }
                    }
            }
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { viewModel.refreshAvailability() }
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
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(viewModel.messages) { message in
                        if message.isUser {
                            Text(Self.formatted(message.text))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, bubblePadding * 1.4)
                                .padding(.vertical, bubblePadding)
                                .background(RoundedRectangle(cornerRadius: bubbleRadius).fill(Color(.secondarySystemFill)))
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .padding(.leading, 48)
                        } else {
                            VStack(alignment: .leading, spacing: 8) {
                                coachText(message.text)
                                if !message.suggestions.isEmpty {
                                    HStack {
                                        ForEach(message.suggestions) { suggestion in
                                            Button(suggestion.title) { Task { await viewModel.tap(suggestion) } }
                                                .buttonStyle(.bordered)
                                                .buttonBorderShape(.capsule)
                                                .disabled(viewModel.isAnswering)
                                        }
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    if viewModel.isAnswering, viewModel.messages.last?.isUser == true {
                        HStack {
                            ProgressView()
                            if let status = viewModel.statusText {
                                Text(status).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding()
            }
            .defaultScrollAnchor(.bottom)
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .scrollDismissesKeyboard(.immediately)
        }
    }

    private func startOrStopMic() {
        if speech.state != .listening {
            speech.baseText = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            lastMergedText = nil
        }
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
