import Foundation
import FoundationModels
import Observation
import SwiftData

// A tappable reply under a coach message.
struct Suggestion: Identifiable {
    let id = UUID()
    let title: String
    let saves: Bool // true saves the suggested moves to the plan
}

struct ChatMessage: Identifiable {
    let id = UUID()
    var text: String
    let isUser: Bool
    var suggestions: [Suggestion] = []
}

@MainActor @Observable
class ChatViewModel {
    var messages: [ChatMessage] = []
    var isAnswering = false
    var availabilityMessage: String?
    var statusText: String? // light grey text under the spinner, for example while searching Wikipedia

    private var session: LanguageModelSession?
    // Bumped by New chat so an old, still-streaming answer is ignored.
    private var chatNumber = 0
    private let container: ModelContainer
    private let problemLookup = ProblemLookup()
    // The moves in the last answer, saved to the plan if the user says yes.
    private var pendingMoves: [Exercise] = []
    private var pendingProblem: String?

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
            You are a gym coach in a workout app. Reply in one or two short, friendly sentences. \
            Never write a workout plan and never list exercises. Only when the user asks you to add a move \
            and the move or the day is missing, say which one is missing. Otherwise never ask for a day. \
            When the user names a move and a day, call addToPlan and reply only "Done. Added <move> to <day>." \
            A message may start with the moves you suggested; use their exact names. \
            Do not use markdown headings.
            """
        )
    }

    func startNewChat() {
        guard session != nil else { return }
        session = makeSession()
        messages = []
        pendingMoves = []
        chatNumber += 1
        isAnswering = false
    }

    func send(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let session, !trimmed.isEmpty, !isAnswering else { return }

        clearSuggestions()
        messages.append(ChatMessage(text: trimmed, isUser: true))
        isAnswering = true
        let myChat = chatNumber

        if !pendingMoves.isEmpty, let days = ChatAnswers.daysToSave(trimmed) {
            savePendingMoves(on: days, chat: myChat)
            return
        }

        let intent = await problemLookup.readIntent(trimmed)
        if myChat != chatNumber { return }

        switch intent.kind {
        case .problem:
            let result = await problemLookup.facts(for: intent.problem ?? trimmed) {
                statusText = "Searching articles on Wikipedia…"
            }
            statusText = nil
            switch result {
            case .facts(let facts):
                show(ChatAnswers.problem(facts, question: trimmed), chat: myChat)
            case .noData(let problem):
                reply("I don't have the data I need to answer that problem. I only recommend moves when I can find which muscles are involved, and I couldn't for \"\(problem)\".", chat: myChat)
            case .offline:
                reply("Couldn't reach Wikipedia. Check your connection and try again.", chat: myChat)
            }
            return
        case .exerciseRequest:
            show(ChatAnswers.exercises(for: trimmed), chat: myChat)
            return
        default:
            break // chat or a plan action: the model answers (and can add a named move)
        }

        // The model never saw the app's own answers, so tell it what "the first one" can mean.
        let names = pendingMoves.enumerated().map { "\($0.offset + 1). \($0.element.name)" }.joined(separator: ", ")
        let prompt = names.isEmpty ? trimmed : "Suggested moves: \(names).\nUser: \(trimmed)"

        do {
            var coachId: UUID?
            for try await snapshot in session.streamResponse(to: prompt) {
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

    // The user tapped a reply button.
    func tap(_ suggestion: Suggestion) async {
        if isAnswering { return }
        clearSuggestions()
        messages.append(ChatMessage(text: suggestion.title, isUser: true))
        if suggestion.saves {
            savePendingMoves(on: [], chat: chatNumber)
        } else {
            pendingMoves = []
            reply("Okay.", chat: chatNumber)
        }
    }

    private func clearSuggestions() {
        for index in messages.indices { messages[index].suggestions = [] }
    }

    // An answer written by the app. If it lists moves, offer to save them.
    private func show(_ answer: Answer, chat: Int) {
        guard chat == chatNumber else { return }
        var message = ChatMessage(text: answer.text, isUser: false)
        pendingMoves = answer.moves
        pendingProblem = answer.problem
        if !answer.moves.isEmpty {
            message.suggestions = [Suggestion(title: answer.problem == nil ? "Yes, save it to my plan" : "Yes, save it to Posture", saves: true), Suggestion(title: "Not now", saves: false)]
        }
        messages.append(message)
        isAnswering = false
    }

    private func savePendingMoves(on days: [Weekday], chat: Int) {
        let result: PlanWriter.SaveResult
        do {
            result = try PlanWriter(context: ModelContext(container)).save(pendingMoves, for: pendingProblem, on: days)
        } catch {
            reply("Could not save: \(error.localizedDescription)", chat: chat)
            return
        }
        pendingMoves = []
        var lines: [String] = []
        let dayNames = days.map(\.name).joined(separator: ", ")
        if !result.training.isEmpty {
            let names = result.training.joined(separator: ", ")
            lines.append(days.isEmpty
                ? "Done. Saved \(names) to Train, not scheduled yet. Pick days there."
                : "Done. Added \(names) to Train on \(dayNames).")
        }
        if !result.posture.isEmpty, let routine = result.routine {
            let when = routine.weekdays.isEmpty ? "Pick its days there." : "It's on \(routine.weekdays.map(\.name).joined(separator: ", "))."
            lines.append("Done. Saved \(result.posture.joined(separator: ", ")) to your \(routine.name) routine in Posture. \(when)")
        } else if !days.isEmpty, let routine = result.routine {
            lines.append("Your \(routine.name) routine is now also on \(dayNames).")
        }
        if !result.already.isEmpty { lines.append("Already saved: \(result.already.joined(separator: ", "))") }
        if !result.noCategory.isEmpty { lines.append("Not saved (no category): \(result.noCategory.joined(separator: ", "))") }
        reply(lines.joined(separator: "\n"), chat: chat)
    }

    // A fixed coach message that needs no model call.
    private func reply(_ text: String, chat: Int) {
        if chat == chatNumber { messages.append(ChatMessage(text: text, isUser: false)) }
        isAnswering = false
    }
}
