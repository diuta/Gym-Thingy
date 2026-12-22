import SwiftUI

// Liquid Glass input capsule with a standard system mic / send button.
struct ChatInputBar: View {
    @Binding var text: String
    let isBusy: Bool
    let speechState: SpeechState
    let onMicTap: () -> Void
    let onSend: () -> Void

    private var hasText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var canSend: Bool {
        !isBusy && hasText
    }

    private var showsSend: Bool {
        hasText && speechState != .listening
    }

    private var hint: String? {
        switch speechState {
        case .denied: "Microphone access is off. Turn it on in Settings."
        case .unsupported: "Voice isn't available for this language."
        case .failed: "Voice input stopped working. Try again."
        default: nil
        }
    }

    private var micIcon: String {
        switch speechState {
        case .listening: "stop.fill"
        case .denied, .unsupported: "mic.slash"
        default: "mic"
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            capsule
            if let hint {
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 21) // matches the floating tab bar inset
        .padding(.bottom)
    }

    // Field and button are separate system glass shapes; the system sizes the button.
    private var capsule: some View {
        GlassEffectContainer {
            HStack(alignment: .bottom) {
                TextField("Ask your coach", text: $text, axis: .vertical)
                    .lineLimit(1...5)
                    .submitLabel(.send)
                    .onSubmit { if canSend { onSend() } }
                    .padding()
                    .glassEffect(.regular.interactive(), in: .capsule)

                if showsSend {
                    Button(action: onSend) { Label("Send", systemImage: "arrow.up").labelStyle(.iconOnly) }
                        .buttonStyle(.glassProminent)
                        .buttonBorderShape(.circle)
                        .controlSize(.large)
                        .disabled(!canSend)
                } else {
                    Button(action: onMicTap) { micLabel }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .controlSize(.large)
                        .disabled(isBusy)
                }
            }
        }
    }

    @ViewBuilder
    private var micLabel: some View {
        if speechState == .preparing {
            ProgressView()
        } else {
            Label(speechState == .listening ? "Stop dictation" : "Dictate", systemImage: micIcon)
                .labelStyle(.iconOnly)
                .contentTransition(.symbolEffect(.replace))
        }
    }
}
