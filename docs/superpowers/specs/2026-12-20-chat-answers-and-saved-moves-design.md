# Exact chat answers, tappable replies, and "not scheduled" moves (design)

Status: draft for approval. Nothing is built. Not committed (standing rule: no git commits unless asked).
Builds on: `2026-12-20-problem-lookup-design.md` (Wikipedia lookup stays as is).

## Intent

The chat coach must answer exercise questions in a short, exact, predictable way, and let the user save the suggested moves in one tap.

- Problems ("i have anterior pelvic tilt") and goals ("how to build a bigger arm") get the same short answer: the muscles to work, then the best library moves, then "Do you want me to make a plan for it?".
- Under that question the chat shows tappable replies. Tapping "Yes" saves the suggested moves into the plan, but not on any day yet. They wait in a new "Not scheduled" area in each tab, where the user later picks a day.
- Greetings and small talk ("hello", "test") get a short friendly reply and never an exercise list.

Why: the on-device model writes loose, wrong answers when it has to compose exercise advice itself (it mixed a move with a muscle, echoed its notes, invented a problem from its own instructions, re-listed everything after "add them"). The app already knows the exact muscles and moves, so the app writes those answers.

## Goals

- Muscles shown are the article's muscles for problems, and the library's own labels of the best moves for goals. Nothing is invented.
- One short answer format, no sets, reps, tips or routines.
- One-tap save, no typing, and no AI involved in saving.
- Saved moves can wait unscheduled, then be given a day later.

## Non-goals

- Choosing days in the chat (decided: the "Not scheduled" area is where days are chosen).
- Generating routines, sets or reps (a saved move uses its normal ladder target, as today).
- Changing the Wikipedia lookup, the library, or the Library tab.
- Tests (standing rule). Verification is a build, a simulator check of the screens that need no model, and a list of messages for the user to try on a real iPhone.

## Anti-goals

- An exercise list for "hello", "test", or any message that did not ask for exercises.
- The model composing exercise names or muscles.
- Saved moves landing on a day the user did not choose.

## Constraints

- iOS 26, SwiftUI, SwiftData, Apple Foundation Models, MVVM, no `@MainActor`, ponytail rules (smallest change that fully works).
- No SwiftData schema change: "not scheduled" is `PlanEntry.weekday == 0` (days are 1 to 7 today), so no migration risk.
- Native controls (bordered capsule buttons for the replies, swipe action and confirmation dialog for scheduling).

## Approaches considered

| | A. App writes the answer from a template (chosen) | B. Model writes it with stricter rules |
|---|---|---|
| Exactness | Exact, same format every time | Still drifts (this is what failed) |
| Feels | Short and plain | More conversational |
| Saving moves | The app remembers the listed moves and saves them itself | The model must call a tool and remember what it said |

For where unscheduled moves live (user asked for "another area"): a **"Not scheduled" section at the top of each category tab** (chosen) vs. one separate screen for all categories. The section keeps moves next to their category and needs no new tab or screen.

## Design

### 1. Message routing (extend the first model call)

Today the first call returns only a problem phrase. It returns an intent instead:

```swift
@Generable enum MessageKind { case problem, exerciseRequest, planAction, chat }
@Generable struct MessageIntent { var kind: MessageKind; var problem: String }
```

- `problem`: the user describes a body problem, pain, posture issue or imbalance. Same rules as today: the phrase must appear word for word in the message, else treated as `exerciseRequest`/`chat`; a phrase that is only a library body part, muscle or move name is not a problem (it becomes `exerciseRequest`).
- `exerciseRequest`: asks for exercises, a muscle, a body part or a goal ("bigger arms", "chest exercises", "how do i train abs").
- `planAction`: asks to save or add the suggested moves ("yes add them", "make a plan").
- `chat`: everything else (greetings, "test", thanks, questions about the app).
- Any model error or unavailable model counts as `chat`.

### 2. Answers (written by the app, no model)

Short fixed template, at most 4 moves in a list, plain text with the existing bold rendering:

Problem (muscles exactly as the article writes them, library moves from the existing filter, strengthen list capped at 4 and stretch list at 3):
```
From Wikipedia, "Pelvic tilt":
Strengthen: glutes, core, lower back
Best moves: Glute bridge, Dead bug, Plank
Stretch: hip flexors
Best moves: Hip flexor stretch, Low lunge
No library exercise for: deep cervical flexor

Do you want me to make a plan for it?
```
Exercise request (the existing `ExerciseLibrary.search`, top 5 moves; muscles = the three most common labels among the first of each move's `primaryMuscles`):
```
Muscles to work: biceps, triceps, forearms
Best moves: Barbell curl, Triceps pushdown, ...

Do you want me to make a plan for it?
```
- No matching moves: `The library has no moves for that.` and no question, no replies.
- "No library exercise for: ..." appears only when the Wikipedia lookup returned muscles with no library moves. The existing NO DATA and OFFLINE messages stay unchanged. Source line only on problem answers (it is already in the first line).
- `chat`: the model answers with short friendly instructions (one or two sentences, never a plan or exercise list; if asked for exercises it says it could not look that up and to try again). No library notes are injected, and the old note and prompt-building code is removed.
- `planAction`: if the chat holds suggested moves, do exactly what tapping "Yes" does; otherwise reply `I don't have a suggestion to save yet. Ask me for exercises first.`

### 3. Tappable replies

- `ChatMessage` gets `suggestions: [Suggestion]` (default empty); `Suggestion` has a title and an action (`savePlan` or `dismiss`).
- The answer templates with the plan question attach two: `Yes, save it to my plan` and `Not now`.
- The view shows them under the last coach message, as bordered capsule buttons (`.buttonStyle(.bordered)`, `.buttonBorderShape(.capsule)`), wrapped if the row is too wide. They disappear after a tap, when the user sends any message, or on New chat. Only the last message ever shows them.
- Tapping adds the button's title as a user message, then the app answers:
  - `Yes`: saves the moves (section 4), then `Done. Saved <names> to your plan, not scheduled yet. Pick days in each tab.` Moves already in the plan, or with no category, are named separately (`Already saved: ...`, `Not saved (no category): ...`).
  - `Not now`: `Okay.`
- The view model keeps `pendingMoves: [Exercise]` for the last answer (the moves shown in it). It is cleared with the replies.

### 4. Saving as "not scheduled"

- `PlanWriter.add(_:to:on:)` takes `Weekday?`; `nil` stores `weekday = 0`. Category per move = its first entry in `categories` (stretches go to Posture, weighted moves to Gym, bodyweight moves to Calisthenics). The target comes from the move's level, as today. The existing "already there" check (same move, same category, same day slot) also covers day 0.
- `PlanWriter.summary()` shows day 0 as `Not scheduled` (today it would print "Day 0").

### 5. The "Not scheduled" area in each category tab

- `CategoryViewModel` gets `unscheduled(from:)` (entries of its category with `weekday == 0`, by `sortIndex`); `groups(from:)` keeps returning only real days.
- `CategoryView`: a first section titled `Not scheduled`, shown only when it has entries; same row as a scheduled move. Swipe left still deletes. A leading swipe action `Schedule` opens a confirmation dialog `Schedule on` with the seven weekday names; choosing one sets `weekday` to that day and `sortIndex` to the end of that day's list.
- If that day already holds the same move in this category, the unscheduled copy is removed (it merges).
- The empty state ("No moves yet") shows only when there are no entries at all, scheduled or not.

### 6. Code removed or changed

- Removed: the library-note and problem-prompt builders in `ChatViewModel` (`groundedPrompt`, `problemPrompt`), and the long coach instructions. `SearchLibraryTool` is deleted if nothing else uses it.
- Kept: `AddToPlanTool` and `ShowPlanTool` for a typed request like "add push-ups to Monday" that the model handles.
- Kept: `ProblemLookup` (Wikipedia, cache, muscle verification, label matching), `ExerciseLibrary.moves(for:)`, the Wikipedia status text, `SearchSynonyms`.

## Verification (no automated tests)

Simulator, no model needed: the Not scheduled section appears in a tab when an entry with `weekday == 0` exists, the Schedule swipe and dialog move it to a day, the empty state, the plan summary. On a real iPhone with Apple Intelligence:
1. "hello", "test", "thanks" -> one short reply, no exercises, no replies buttons.
2. "i have anterior pelvic tilt" -> the problem template with the article's muscles, the moves, the question, two buttons.
3. "how to build a bigger arm" -> the exercise template with library muscles.
4. Tap `Yes, save it to my plan` -> the Done message; the moves are under Not scheduled in the right tabs; tapping Yes twice does not duplicate them.
5. Schedule one on Monday from the tab.
6. Typing "yes add them" after an answer behaves like the button; typing it with no suggestion gives the fixed message.
7. Tap `Not now`; send any message; the buttons vanish.

## Left to the builder

- Exact wording of the fixed texts, and the chat-model instructions.
- Layout of the buttons when they wrap; whether the confirmation dialog or a menu is nicer for the weekday choice.
- How to count "the three most common muscle labels" ties (any stable rule).

## Risks

- The intent call on a small model can misroute a message (an exercise request taken as chat, or the reverse). An exercise request taken as `chat` gets the "could not look that up" reply instead of a wrong list.
- Template answers are less conversational by design.
- `weekday == 0` is a small convention; any code that assumes days 1 to 7 must be checked (`Weekday(rawValue:)` returns nil for 0).
- The simulator cannot run the model, so the routing and answers can only be judged on a real iPhone.
