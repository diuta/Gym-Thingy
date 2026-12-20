import Foundation
import FoundationModels
import Observation
import SwiftData

struct ChatMessage: Identifiable {
    let id = UUID()
    var text: String
    let isUser: Bool
}

@Observable
class ChatViewModel {
    var messages: [ChatMessage] = []
    var isAnswering = false
    var availabilityMessage: String?

    private var session: LanguageModelSession?
    // Bumped by New chat so an old, still-streaming answer is ignored.
    private var chatNumber = 0
    private let container: ModelContainer

    init(container: ModelContainer) {
        self.container = container
        refreshAvailability()
    }

    // Call again when the app becomes active: Apple Intelligence may have been turned on.
    func refreshAvailability() {
        switch SystemLanguageModel.default.availability {
        case .available:
            availabilityMessage = nil
            if session == nil { session = makeSession() }
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible:
                availabilityMessage = "This device doesn't support Apple Intelligence."
            case .appleIntelligenceNotEnabled:
                availabilityMessage = "Turn on Apple Intelligence in Settings to use the coach."
            case .modelNotReady:
                availabilityMessage = "The model is still downloading. Try again later."
            @unknown default:
                availabilityMessage = "The coach isn't available right now."
            }
        }
    }

    private func makeSession() -> LanguageModelSession {
        LanguageModelSession(
            tools: [AddToPlanTool(container: container), ShowPlanTool(container: container)],
            instructions: """
            You are a friendly gym coach. Keep answers short. \
            Only use moves that exist in the library: add them by calling the addToPlan tool. \
            If the tool says no exercise was found, try again with a different name. \
            Use showPlan to see the current plan. \
            End any advice with "This isn't medical advice."
            """
        )
    }

    func startNewChat() {
        guard session != nil else { return }
        session = makeSession()
        messages = []
        chatNumber += 1
        isAnswering = false
    }

    func send(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let session, !trimmed.isEmpty, !isAnswering else { return }

        messages.append(ChatMessage(text: trimmed, isUser: true))
        isAnswering = true
        let myChat = chatNumber
        do {
            var coachId: UUID?
            for try await snapshot in session.streamResponse(to: trimmed) {
                if myChat != chatNumber { return }
                if let id = coachId {
                    if let index = messages.firstIndex(where: { $0.id == id }) {
                        messages[index].text = snapshot.content
                    }
                } else {
                    let coachMessage = ChatMessage(text: snapshot.content, isUser: false)
                    coachId = coachMessage.id
                    messages.append(coachMessage)
                }
            }
        } catch where myChat != chatNumber {
            return
        } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
            self.session = makeSession()
            messages.append(ChatMessage(text: "That conversation got too long, so I started a new one. Please ask again.", isUser: false))
        } catch {
            messages.append(ChatMessage(text: "Sorry, something went wrong: \(error.localizedDescription)", isUser: false))
        }
        isAnswering = false
    }
}
