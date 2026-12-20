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
    var statusText: String? // light grey text under the spinner, for example while searching Wikipedia

    private var session: LanguageModelSession?
    // Bumped by New chat so an old, still-streaming answer is ignored.
    private var chatNumber = 0
    private let container: ModelContainer
    private let problemLookup = ProblemLookup()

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
            You are a gym coach in a workout app. Reply in simple, short answers of 2 to 4 sentences. \
            For greetings and small talk reply with one short friendly sentence. Never write a workout plan unless the user asks for one. \
            When the user asks for exercises, name the best 2 or 3 and the muscle each one works, nothing more: \
            no sets, reps, routines, tips or introductions. \
            A message may start with a bracketed note listing library moves for you. Use it silently: pick only moves from it, \
            and never mention, quote or repeat the note. If there is no note, the library has no moves for the request, so say so. \
            Never invent a move and say it is in the library. \
            When the user asks you to add moves to the plan, call addToPlan once for each move and then reply only \
            "Done. Added <move names> to <day>." Do not suggest or list anything else. If addToPlan says it was not found, say so. \
            If the message starts with "Problem:", it comes from a Wikipedia article: say briefly which muscles the article says are involved, \
            and name only the listed library moves with the muscle each works. For every muscle under "Muscles with no library moves", \
            say it needs work and that unfortunately the current library has no exercise for it. \
            Never suggest an exercise that is not in the listed library moves. Do not use markdown headings.
            """
        )
    }

    // The small on-device model invents library moves if it has to remember them, so every question carries the facts.
    private func groundedPrompt(for question: String) -> String {
        let matches = ExerciseLibrary.shared.search(question, limit: 8).map(\.name)
        if matches.isEmpty { return question }
        return "[Library moves for you, do not repeat this note: \(matches.joined(separator: "; "))]\n\n\(question)"
    }

    // Facts about a body problem, from the Wikipedia lookup, in place of the plain library matches.
    private func problemPrompt(for question: String, facts: ProblemFacts) -> String {
        let leftover = question.lowercased().split { !$0.isLetter }.map(String.init)
            .filter { !WikipediaLookup.words(facts.problem).contains($0) }.joined(separator: " ")
        let moves = ExerciseLibrary.shared.moves(for: facts, leftoverWords: leftover)
        func muscles(_ list: [ArticleMuscle]) -> String {
            list.isEmpty ? "none" : list.map { $0.libraryLabels.isEmpty ? $0.name : "\($0.name) (library: \($0.libraryLabels.joined(separator: ", ")))" }.joined(separator: "; ")
        }
        func names(_ list: [String]) -> String { list.isEmpty ? "none" : list.joined(separator: "; ") }
        return """
        Problem: \(facts.problem) (source: Wikipedia "\(facts.sourceTitle)")
        Muscles to strengthen: \(muscles(facts.strengthen))
        Muscles to stretch: \(muscles(facts.stretch))
        Library moves to strengthen: \(names(moves.strengthen.map(\.name)))
        Library moves to stretch: \(names(moves.stretch.map(\.name)))
        Muscles with no library moves: \(names(moves.musclesWithoutMoves))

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

        var prompt = groundedPrompt(for: trimmed)
        var source: String?
        let result = await problemLookup.lookup(for: trimmed) {
            DispatchQueue.main.async { self.statusText = "Searching articles on Wikipedia…" }
        }
        DispatchQueue.main.async { self.statusText = nil }
        switch result {
        case .notAProblem:
            break
        case .facts(let facts):
            prompt = problemPrompt(for: trimmed, facts: facts)
            source = "\n\nSource: Wikipedia, \"\(facts.sourceTitle)\""
        case .noData(let problem):
            reply("I don't have the data I need to answer that problem. I only recommend moves when I can find which muscles are involved, and I couldn't for \"\(problem)\".", chat: myChat)
            return
        case .offline:
            reply("Couldn't reach Wikipedia. Check your connection and try again.", chat: myChat)
            return
        }
        if myChat != chatNumber { return }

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
            if let source, let id = coachId, let index = messages.firstIndex(where: { $0.id == id }) {
                messages[index].text += source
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

    // A fixed coach message that needs no model call.
    private func reply(_ text: String, chat: Int) {
        if chat == chatNumber { messages.append(ChatMessage(text: text, isUser: false)) }
        isAnswering = false
    }
}
