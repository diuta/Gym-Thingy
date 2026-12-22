# Chat Answers and Saved Moves Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:superpowers-subagent-driven-development (recommended) or superpowers:superpowers-executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The app writes short, exact answers for exercise questions, shows tappable replies, and saves suggested moves into a per-tab "Not scheduled" area where the user later picks a day.

**Architecture:** The first model call sorts a message into problem / exerciseRequest / planAction / chat. Problem and exercise answers are built by the app from the Wikipedia facts and the library, with no model writing. Only `chat` goes to the model. Tapping "Yes" saves the remembered moves with `weekday = 0` (no database change).

**Tech Stack:** SwiftUI, SwiftData, Apple Foundation Models.

**Spec:** `docs/superpowers/specs/2026-12-20-chat-answers-and-saved-moves-design.md` (builds on `2026-12-20-problem-lookup-design.md`, which stays as is).

## Global Constraints

- **No git:** never run `git add`, `commit`, `push`, `rm`, `checkout`, `reset`.
- **No tests, no test files** (standing rule). Verification = build, a simulator check of what needs no model, and a message list for the user's iPhone.
- **No `@MainActor`** anywhere, including closures. State written from unisolated Tasks goes through `DispatchQueue.main.async`.
- **MVVM**, beginner-friendly names, ponytail rules (smallest change that fully works; no new layers).
- **Native controls:** `.buttonStyle(.bordered)` + `.buttonBorderShape(.capsule)` for the replies; swipe action + `confirmationDialog` for scheduling.
- **"Not scheduled" = `PlanEntry.weekday == 0`.** No SwiftData schema change. `Weekday(rawValue: 0)` is nil, so check every place that reads a weekday.
- **Fixed texts (exact):**
  - Plan question line: `Do you want me to make a plan for it?`
  - Reply buttons: `Yes, save it to my plan` and `Not now`
  - After `Not now`: `Okay.`
  - No moves: `The library has no moves for that.`
  - After saving: `Done. Saved <names> to your plan, not scheduled yet. Pick days in each tab.` plus, when needed, a line `Already saved: <names>` and a line `Not saved (no category): <names>`
  - Day 0 in the plan summary: `Not scheduled`
- **Answer caps:** problem answer lists at most 4 strengthen moves and 3 stretch moves; exercise-request answer lists at most 5 moves and the 3 most common muscle labels.
- **Build command** (from `/Users/diuta/Uta's/solo/gymthingy`): `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild build -project gymthingy.xcodeproj -scheme gymthingy -destination 'generic/platform=iOS Simulator' -derivedDataPath /private/tmp/claude-501/s/918305924270/scratchpad/dd`
- The simulator cannot run the on-device model, and no screen can create a `weekday == 0` entry without it. Say so in the final report; do not claim those paths verified.

## Review Focus

1. "hello", "test", "thanks": a short model reply, never an exercise list, never reply buttons.
2. Tap `Yes, save it to my plan` twice (or tap it, then type "yes add them"): moves are saved once; the second time says they are already saved; no crash.
3. A suggested move with no category (cardio machine) is not saved and is named under "Not saved (no category)".
4. Scheduling an unscheduled move onto a day that already holds the same move in that category removes the unscheduled copy and does not duplicate.
5. New chat, or sending any message, removes the reply buttons and forgets the remembered moves; a late answer from an old chat never shows buttons in the new chat.
6. Typed "yes add them" with nothing remembered falls through to the model (which has the add tool and asks which move and day), not to a crash or a fake "Done".

---

### Task 1: "Not scheduled" in the plan and the tabs

**Files:**
- Modify: `gymthingy/Models/PlanWriter.swift`, `gymthingy/ViewModels/CategoryViewModel.swift`, `gymthingy/Views/CategoryView.swift`

**Interfaces:**
- Produces:
  - `PlanWriter.add(_ exercise: Exercise, to category: Category, on day: Weekday?) -> Bool` (`nil` day stores `weekday = 0`; existing callers passing a `Weekday` keep compiling)
  - `PlanWriter.schedule(_ entry: PlanEntry, on day: Weekday)` (sets `weekday`, `sortIndex` to the end of that day's list; if the same move is already in that category on that day, deletes `entry` instead; saves nothing itself, the view's context autosaves as today)
  - `CategoryViewModel.unscheduled(from entries: [PlanEntry]) -> [PlanEntry]` (own category, `weekday == 0`, sorted by `sortIndex`)

- [ ] **Step 1: `PlanWriter.add`:** change `on day: Weekday` to `on day: Weekday?`; `dayNumber = day?.rawValue ?? 0`. The existing duplicate check (same `weekday` and `categoryRaw` and `exerciseID`) already covers day 0.
- [ ] **Step 2: `PlanWriter.schedule(_:on:)`** as above.
- [ ] **Step 3: `PlanWriter.summary()`:** a weekday of 0 prints `Not scheduled` as its day name (today it falls back to "Day 0"). Sort order stays by weekday, so day 0 lists first.
- [ ] **Step 4: `CategoryViewModel.unscheduled(from:)`.** `groups(from:)` stays unchanged (days 1 to 7 only).
- [ ] **Step 5: `CategoryView`:** add a first `Section("Not scheduled")`, shown only when `unscheduled(from: entries)` is non-empty, with the same row and navigation link as scheduled moves, `onDelete` like the others, and a leading swipe action `Schedule` that sets `@State private var entryToSchedule: PlanEntry?`. A `.confirmationDialog("Schedule on", isPresented:..., presenting: entryToSchedule)` offers one button per `Weekday.allCases` (title `day.name`) calling `PlanWriter(context: context).schedule(entry, on: day)`. The empty-state overlay shows only when there are no entries of this category at all (scheduled or not).
- [ ] **Step 6: Build.**

---

### Task 2: Route messages by intent

**Files:**
- Modify: `gymthingy/ViewModels/ProblemLookup.swift`

**Interfaces:**
- Produces:
  - `@Generable enum MessageKind { case problem, exerciseRequest, planAction, chat }`
  - `struct ProblemLookup { func readIntent(_ message: String) async -> (kind: MessageKind, problem: String?); func facts(for problem: String, onSearching: () -> Void) async -> LookupResult }`
  - `LookupResult` loses `.notAProblem` (cases: `.facts(ProblemFacts)`, `.noData(problem: String)`, `.offline`)

- [ ] **Step 1: Replace `ProblemMention` and `readProblem`** with `@Generable struct MessageIntent { var kind: MessageKind; var problem: String }` (`problem` described as "the problem phrase, empty unless kind is problem") and `readIntent`. Instructions: problem = a body problem, pain, posture issue or imbalance; exerciseRequest = asks for exercises, a muscle, a body part or a goal; planAction = asks to save or add the suggested moves to the plan; chat = everything else including greetings, thanks and "test". For `problem`, copy the phrase exactly as the user wrote it.
- [ ] **Step 2: Keep the guards** inside `readIntent`: a `problem` whose phrase is empty or not word for word in the message becomes `exerciseRequest` if the message mentions any exercise/muscle/body-part word via `ExerciseLibrary.shared.search` returning results, otherwise `chat`; a phrase that is only a library term (existing `isLibraryTerm`) becomes `exerciseRequest`. Any model error returns `(.chat, nil)` (DEBUG `print` the error).
- [ ] **Step 3: `facts(for:onSearching:)`** is the existing pipeline from the cache lookup onward (cache, Wikipedia, muscle reading, verification, label linking, cache save), unchanged, returning `LookupResult`. Remove the old `lookup(for:)`.
- [ ] **Step 4: Build.** `ChatViewModel` will not compile until Task 4; make this task's build pass by temporarily leaving the old call site compiling or build only after Task 4. Note which.

---

### Task 3: Answer builders

**Files:**
- Create: `gymthingy/ViewModels/ChatAnswers.swift`

**Interfaces:**
- Consumes: `ProblemFacts`, `ExerciseLibrary.moves(for:leftoverWords:perMuscle:limit:)`, `ExerciseLibrary.search`, `Exercise`.
- Produces:
  - `struct Answer { let text: String; let moves: [Exercise] }` (`moves` is what the answer lists, in order, strengthen first; empty means no plan question)
  - `enum ChatAnswers { static func problem(_ facts: ProblemFacts, question: String) -> Answer; static func exercises(for question: String) -> Answer }`

- [ ] **Step 1: `problem(_:question:)`.** Leftover words = the question's words minus the words of `facts.problem` (reuse the logic already in `problemPrompt`). Call `moves(for: facts, leftoverWords:, limit: 4)`; stretch list `prefix(3)`. Build text lines in this order, skipping a block whose muscles list is empty: `From Wikipedia, "<sourceTitle>":`, `Strengthen: <article muscle names, comma separated>`, `Best moves: <names>` (only if moves exist), `Stretch: <names>`, `Best moves: <names>`, `No library exercise for: <musclesWithoutMoves, comma separated>` (only if any), a blank line, then the plan question. If both move lists are empty, replace the last two lines by `The library has no moves for these muscles.` and return `moves: []`.
- [ ] **Step 2: `exercises(for:)`.** `ExerciseLibrary.shared.search(question, limit: 5)`; if empty return `Answer(text: "The library has no moves for that.", moves: [])`. Muscle line = the 3 most common labels among each found move's first `primaryMuscles` entry (ties broken alphabetically), `Muscles to work: a, b, c`; then `Best moves: <names>`; blank line; plan question.
- [ ] **Step 3: Build** (may depend on Task 4).

---

### Task 4: Chat flow, replies, saving

**Files:**
- Modify: `gymthingy/ViewModels/ChatViewModel.swift`, `gymthingy/ViewModels/PlanTools.swift` (remove `SearchLibraryTool`), `gymthingy/Models/PlanWriter.swift`

**Interfaces:**
- Consumes: Tasks 1 to 3.
- Produces:
  - `struct Suggestion: Identifiable { let id = UUID(); let title: String; let saves: Bool }`
  - `ChatMessage` gains `var suggestions: [Suggestion] = []`
  - `ChatViewModel.pendingMoves: [Exercise]` (private), `func tap(_ suggestion: Suggestion) async`
  - `PlanWriter.saveUnscheduled(_ moves: [Exercise]) -> (saved: [String], already: [String], noCategory: [String])` (category = the move's first `categories` entry mapped to `Category`; none means `noCategory`; uses `add(..., on: nil)`; `false` from `add` means `already`; saves the context at the end)

- [ ] **Step 1: Delete the prompt builders** (`groundedPrompt`, `problemPrompt`) and the long coach instructions. New `makeSession` instructions (chat only, tools stay `AddToPlanTool` and `ShowPlanTool`, drop `SearchLibraryTool`): short friendly replies of one or two sentences; never write a workout plan or list exercises; if asked for exercises or told to add moves without naming the move and the day, say which is missing; when the user names a move and a day, call `addToPlan` and reply only `Done. Added <move> to <day>.`; do not use markdown headings.
- [ ] **Step 2: New `send` flow.** After appending the user message and setting `isAnswering`: clear every message's `suggestions` (only the last coach message ever shows them) and set `intent = await problemLookup.readIntent(trimmed)`; `if myChat != chatNumber { return }`. Then switch:
  - `.problem`: `statusText` via `DispatchQueue.main.async` inside `onSearching`; `await problemLookup.facts(for:onSearching:)`; clear `statusText`; `.noData` and `.offline` reply with the existing fixed texts (`reply(...)`); `.facts` builds `ChatAnswers.problem`, then `showAnswer`.
  - `.exerciseRequest`: `ChatAnswers.exercises(for: trimmed)`, then `showAnswer`.
  - `.planAction` with `pendingMoves` non-empty: same as tapping Yes (`savePending()`); with none, fall through to the chat model.
  - `.chat` (and the fall-through): the existing streaming code with `prompt = trimmed` (no source line, no injected notes).
  `showAnswer(_ answer: Answer, chat: Int)`: if `chat == chatNumber`, append a coach `ChatMessage` with the text; if `answer.moves` is non-empty set `pendingMoves = answer.moves` and attach the two suggestions (`Yes, save it to my plan` with `saves: true`, `Not now` with `saves: false`), else `pendingMoves = []`; set `isAnswering = false`.
- [ ] **Step 3: `tap(_:)`.** Ignored while `isAnswering`. Clears all suggestions, appends the tapped title as a user message, then: `saves` true runs `savePending()`; false appends the coach message `Okay.` and clears `pendingMoves`.
- [ ] **Step 4: `savePending()`.** `PlanWriter(context: ModelContext(container)).saveUnscheduled(pendingMoves)`; append the Done message from Global Constraints (names joined by `, `; the Done line only if something was saved; the other two lines only if non-empty); clear `pendingMoves`; `isAnswering = false`.
- [ ] **Step 5: `startNewChat`** also clears `pendingMoves`. Moves remembered from an old chat never apply after New chat.
- [ ] **Step 6: Build.** Remove `SearchLibraryTool` from `PlanTools.swift` after confirming no other reference (`grep -rn SearchLibraryTool gymthingy`).

---

### Task 5: Reply buttons in the chat view

**Files:**
- Modify: `gymthingy/Views/ChatView.swift`

**Interfaces:**
- Consumes: `ChatMessage.suggestions`, `ChatViewModel.tap(_:)`.

- [ ] **Step 1:** In the coach-message branch of the messages `ForEach`, wrap the text in a `VStack(alignment: .leading, spacing: 8)` and, when `message.suggestions` is non-empty, add an `HStack` of `Button(suggestion.title) { Task { await viewModel.tap(suggestion) } }` styled `.buttonStyle(.bordered)` and `.buttonBorderShape(.capsule)`, disabled while `viewModel.isAnswering`. If the two titles do not fit one line on a narrow phone, wrap them with `ViewThatFits` (HStack, then VStack).
- [ ] **Step 2: Build.** Expected: `BUILD SUCCEEDED`.

---

### Task 6: Verify

**Files:** none changed unless a bug is found.

- [ ] **Step 1:** Install and launch in the simulator. Check without the model: the three category tabs load, the empty state shows only when a tab has no entries, scheduled days still list and schedule from the Library add sheet, About still shows both credit lines.
- [ ] **Step 2: Report (do not claim verified):** the Not scheduled section, the Schedule swipe and dialog, the routing, the templates and the reply buttons can only be tried with Apple Intelligence on a real iPhone. Give the user this list: (1) "hello", "test", "thanks"; (2) "i have anterior pelvic tilt"; (3) "how to build a bigger arm"; (4) tap `Yes, save it to my plan`, then check Not scheduled in each tab, then tap `Yes` again or type "yes add them" and check nothing duplicates; (5) swipe a Not scheduled move and schedule it on Monday; (6) tap `Not now`; (7) "add push-ups to Monday"; (8) "yes add them" with nothing suggested.
