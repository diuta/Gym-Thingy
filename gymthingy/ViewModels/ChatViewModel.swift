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
            tools: [AddToPlanTool(container: container), ShowPlanTool(container: container), SearchLibraryTool()],
            instructions: """
            You are a friendly, knowledgeable fitness coach inside a gym app. \
            Answer like a normal helpful coach: clear, complete answers, not one-liners. \
            Every question comes with "Library moves that match" and "The user's saved plan". Trust those lists. \
            Never say a move is in the library unless it is in that list, and never say you checked or searched anything yourself. \
            Recommend the listed library moves that fit the user's goal first. If none or few fit, also suggest other \
            useful exercises from your own knowledge, and say clearly that those are not in the library. \
            Always include practical advice: sets and reps or hold time, how many times per week, rest, and form cues. \
            Do not mention adding to the plan unless the user asks. When they do, call addToPlan with an exact name from the list. \
            If addToPlan says it was not found, say so honestly. Do not use markdown headings.
            """
        )
    }

    // The small on-device model invents library moves if it has to remember them, so every question carries the facts.
    private func groundedPrompt(for question: String) -> String {
        let matches = ExerciseLibrary.shared.search(question, limit: 12).map(\.name)
        let found = matches.isEmpty ? "none" : matches.joined(separator: "; ")
        let plan = PlanWriter(context: ModelContext(container)).summary()
        return """
        Library moves that match the question (the ONLY moves the library has for it): \(found)
        The user's saved plan:
        \(plan.prefix(1200))

        User question: \(question)
        """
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
            for try await snapshot in session.streamResponse(to: groundedPrompt(for: trimmed)) {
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
        } catch LanguageModelSession.GenerationError.guardrailViolation {
            // The on-device safety filter sometimes blocks harmless fitness questions.
            messages.append(ChatMessage(text: "The on-device safety filter blocked that reply. Try rephrasing, for example by naming the exercise and day.", isUser: false))
        } catch {
            messages.append(ChatMessage(text: "Sorry, something went wrong: \(error.localizedDescription)", isUser: false))
        }
        isAnswering = false
    }
}
