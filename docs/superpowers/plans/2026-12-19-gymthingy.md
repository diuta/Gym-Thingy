# Gymthingy Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:superpowers-subagent-driven-development (recommended) or superpowers:superpowers-executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A personal SwiftUI gym planner: one master library of 708 moves, three category tabs with weekday-grouped cards, a per-move 12-level ladder that sets targets, and an on-device chat that can add moves to the plan.

**Architecture:** MVVM. `Models/` holds plain data and SwiftData models, `ViewModels/` holds `@Observable` classes with the logic (no SwiftUI imports), `Views/` holds dumb SwiftUI views. The library is a bundled read-only JSON loaded once; SwiftData stores only the user's plan cards and levels, which point at exercises by `id`.

**Tech Stack:** SwiftUI, SwiftData, Foundation Models. No third-party packages. No `@MainActor` anywhere (see Global Constraints).

**Spec:** `docs/superpowers/specs/2026-12-19-gymthingy-design.md`

## Global Constraints

- iPhone only, iOS 26+ (project currently says 27.3: leave it). Black/white only: use `.primary`, `.secondary`, `Color(.systemBackground)`, `Color(.secondarySystemGroupedBackground)`. No custom colors, no category colors.
- No `@MainActor` in code. Project default actor isolation must be set to nonisolated (Task 1).
- Names plain and readable: `PlanEntry`, `PlanWriter`, `Ladder`, `LibraryViewModel`. No protocols, generics or helpers unless a task names them.
- Library is English only, from RepDB `free.en.json`. RepDB credit text: "Exercise data by RepDB (repdb.co)" linking to `https://repdb.co` on the About screen.
- Dataset files (`exercises.json`, `images/`) are not committed: they go in `.gitignore` (RepDB license: no republishing).
- Data/plan constants: levels 1…12; default level from difficulty beginner 2, intermediate 6, advanced 10; weekdays Monday=1 … Sunday=7; categories `calisthenics`, `gym`, `posture`.
- **No automated tests for now** (user's decision): no test target, no test files. Verify each task by building (⌘B in Xcode, or `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild build -project gymthingy.xcodeproj -scheme gymthingy -destination 'generic/platform=iOS Simulator'`) and the simulator check named in the task. Keep logic in pure functions/view models so tests can be added later.

## Review Focus

Failure modes the spec implies but doesn't spell out (each must be checked by hand in the simulator in the named task, since there are no automated tests):
1. A move has no image file → placeholder symbol, no crash (Task 4).
2. A card's `exerciseID` no longer exists in the library → row says "Exercise no longer available" (Task 5).
3. Level outside 1…12 (stale or edited data) → clamped, never crashes (Task 2).
4. Adding a move already on that day in that category → ignored, no duplicate (Task 3).
5. Chat asks for a move name that isn't in the library, or the model is unavailable → the tool returns an error string / the chat tab shows an unavailable message, no crash (Task 7).

---

## File Structure

```
gymthingy/
  MyApp.swift                      (modify) container + MainTabView
  Models/Exercise.swift            Exercise (Codable), MoveType, Category
  Models/ExerciseLibrary.swift     loads exercises.json; find(id:), find(name:)
  Models/Ladder.swift              Target + Ladder.target(...) (pure maths)
  Models/Weekday.swift             Weekday enum
  Models/PlanEntry.swift           @Model card
  Models/MoveLevel.swift           @Model level per move
  Models/PlanWriter.swift          add/delete/summary on a ModelContext (UI + chat share it)
  Models/PostureMoves.swift        curated posture IDs
  ViewModels/LibraryViewModel.swift
  ViewModels/CategoryViewModel.swift
  ViewModels/ExerciseDetailViewModel.swift
  ViewModels/ChatViewModel.swift
  Views/MainTabView.swift
  Views/LibraryView.swift
  Views/CategoryView.swift
  Views/ExerciseDetailView.swift
  Views/ExerciseImage.swift
  Views/ChatView.swift
  Views/AboutView.swift
  Resources/exercises.json         (copied, git-ignored)
  Resources/images/                (copied from images/flat, git-ignored)
```

---

### Task 1: Project setup and exercise library

**Files:**
- Modify: `gymthingy.xcodeproj/project.xcproj` (or Xcode Build Settings): `SWIFT_DEFAULT_ACTOR_ISOLATION` → `nonisolated`, `SUPPORTED_PLATFORMS` → `iphoneos iphonesimulator`, `TARGETED_DEVICE_FAMILY` → `1`
- Modify: `.gitignore` (create): `gymthingy/Resources/`
- Create: `gymthingy/Models/Exercise.swift`, `gymthingy/Models/ExerciseLibrary.swift`, `gymthingy/Resources/exercises.json`, `gymthingy/Resources/images/*`

**Interfaces:**
- Produces:
  - `struct Exercise: Codable, Identifiable { id: String; name: String; description: String; instructions: [String]; tips: [String]; category: String; forceType: String; difficulty: String; bodyPart: String; primaryMuscles: [String]; isBodyweight: Bool; tags: [String]? }` (use `CodingKeys` or `.convertFromSnakeCase`)
  - `struct ExerciseLibrary { let exercises: [Exercise]; static let shared: ExerciseLibrary; init(exercises: [Exercise]); func find(id: String) -> Exercise?; func find(name: String) -> Exercise? }`

- [ ] **Step 1: Set up the project.** In Xcode: Build Settings → Default Actor Isolation = nonisolated; Supported Platforms = iOS only; device family iPhone. Copy `~/Downloads/repdb-free/free.en.json` to `gymthingy/Resources/exercises.json` and `~/Downloads/repdb-free/images/flat/` contents to `gymthingy/Resources/images/`. Add `gymthingy/Resources/` to `.gitignore`.
- [ ] **Step 2: Implement** `Exercise` and `ExerciseLibrary`. `shared` decodes the top-level `{"exercises": [...]}` object from `Bundle.main`'s `exercises.json`; `find(name:)` is exact case-insensitive match first, then first name that contains the text.
- [ ] **Step 3: Build** (⌘B). Expected: builds with no errors and no `@MainActor` warnings. The library itself is checked in Task 4.
- [ ] **Step 4: Commit** `feat: project setup and exercise library` (do not add `Resources/`).

---

### Task 2: Move types, categories and the 12-level ladder

**Files:**
- Modify: `gymthingy/Models/Exercise.swift` (add extensions)
- Create: `gymthingy/Models/Ladder.swift`, `gymthingy/Models/Weekday.swift`, `gymthingy/Models/PostureMoves.swift`

**Interfaces:**
- Consumes: `Exercise` from Task 1.
- Produces:
  - `enum MoveType { case reps, timed, weighted }`; `Exercise.moveType: MoveType` (`timed` if `forceType == "static"`; else `weighted` if `!isBodyweight && category == "strength"`; else `reps`)
  - `enum Category: String, CaseIterable { case calisthenics, gym, posture; var title: String }`; `Exercise.isIn(_ category: Category) -> Bool` (calisthenics: tags contain `"calisthenics"`; gym: `!isBodyweight && category == "strength"`; posture: `id` in `PostureMoves.ids`)
  - `Exercise.startLevel: Int` (beginner 2, intermediate 6, advanced 10)
  - `struct Target: Equatable { var sets: Int; var reps: Int?; var seconds: Int?; var weight: Double?; var text: String }` where `text` renders `"3 × 12"`, `"45 sec"` (one set) / `"2 × 45 sec"`, `"4 × 8 @ 40 kg"`
  - `enum Ladder { static func target(for type: MoveType, level: Int, baseWeight: Double = 10, weightStep: Double = 2.5) -> Target }` — level clamped to 1…12. With `t = (level-1)/11`: **reps** sets `3 + round(2t)`, reps `6 + round(14t)`; **timed** seconds `20 + round(70t)`, sets 1 for levels 1–6, 2 for 7–10, 3 for 11–12; **weighted** sets `3 + round(2t)`, reps `12 - round(7t)`, weight `baseWeight + (level-1) * weightStep`.
  - `enum Weekday: Int, CaseIterable { case monday = 1 … sunday; var name: String }`
  - `enum PostureMoves { static let ids: Set<String> }`

- [ ] **Step 1: Implement** the types above. For `PostureMoves.ids`: search `ExerciseLibrary.shared` for stretching/mobility moves (`category == "stretching"` or tag `mobility`) aimed at neck, upper back/thoracic, shoulders, hips and core, and hard-code 30–40 ids (include `chin-tuck-hold` if present).
- [ ] **Step 2: Build** (⌘B). Expected: builds. Ladder maths and posture ids are checked in Tasks 4–6 (see the targets in the detail screen).
- [ ] **Step 3: Commit** `feat: ladder, categories and move types`.

---

### Task 3: Personal data models and PlanWriter

**Files:**
- Create: `gymthingy/Models/PlanEntry.swift`, `gymthingy/Models/MoveLevel.swift`, `gymthingy/Models/PlanWriter.swift`

**Interfaces:**
- Consumes: `Exercise`, `Category`, `Weekday`, `Ladder`, `Target` (Tasks 1–2).
- Produces:
  - `@Model class PlanEntry { var id: UUID; var categoryRaw: String; var weekday: Int; var exerciseID: String; var sets: Int; var reps: Int?; var seconds: Int?; var weight: Double?; var sortIndex: Int; var category: Category { get }; var target: Target { get } }`
  - `@Model class MoveLevel { var exerciseID: String; var level: Int; var baseWeight: Double; var weightStep: Double }` (defaults 10 and 2.5)
  - `struct PlanWriter { let context: ModelContext; func level(for exercise: Exercise) -> MoveLevel` (fetch or create-and-insert with `startLevel`); `@discardableResult func add(_ exercise: Exercise, to category: Category, on day: Weekday) -> Bool` (false and no insert if same exercise already on that category+day; otherwise inserts a `PlanEntry` filled from `Ladder.target` at the move's level, `sortIndex` = count already that day); `func delete(_ entry: PlanEntry)`; `func summary() -> String` (one line per entry: `"Monday – Gym: Barbell Bench Press 4 × 8"`, or `"The plan is empty."`) }`

- [ ] **Step 1: Implement** the models and `PlanWriter` (plain `FetchDescriptor` queries; no caching).
- [ ] **Step 2: Build** (⌘B). Expected: builds. Duplicate-add and level reuse are checked by hand in Task 5.
- [ ] **Step 3: Commit** `feat: plan and level models with PlanWriter`.

---

### Task 4: App shell and Library tab

**Files:**
- Modify: `gymthingy/MyApp.swift` (`.modelContainer(for: [PlanEntry.self, MoveLevel.self])`, root `MainTabView`); delete `gymthingy/ContentView.swift`
- Create: `gymthingy/Views/MainTabView.swift`, `gymthingy/Views/LibraryView.swift`, `gymthingy/Views/ExerciseImage.swift`, `gymthingy/ViewModels/LibraryViewModel.swift`

**Interfaces:**
- Consumes: `ExerciseLibrary.shared`, `Category`.
- Produces:
  - `@Observable class LibraryViewModel { var searchText: String; var category: Category?; var difficulty: String?; var bodyPart: String?; var results: [Exercise] { get } }` — case-insensitive name contains, ANDed with the filters; empty filters mean all.
  - `ExerciseImage(exerciseID: String, pose: String)` (pose `"start"` or `"peak"`); `static func imageURL(exerciseID: String, pose: String) -> URL?` looks up `"<id>-<pose>"` `.webp` in the bundle (root, then subdirectory `images`); returns `nil` if missing. View shows SF Symbol `figure.strengthtraining.traditional` (secondary color) when nil.
  - `MainTabView`: tabs Calisthenics, Gym, Posture, Chat, Library (SF Symbols, stock `TabView`); first four are placeholders `Text` until Tasks 5 and 7.
  - `LibraryView(category: Category? = nil, onPick: ((Exercise) -> Void)? = nil)`: searchable `List`, filter `Menu`, `NavigationLink` to detail (placeholder `Text(exercise.name)` until Task 6) when `onPick == nil`, otherwise tapping calls `onPick`. `ContentUnavailableView.search` when `results` is empty.

- [ ] **Step 1: Implement** the files above.
- [ ] **Step 2: Build and run in the simulator:** the Library tab lists 708 moves with thumbnails, search works, a move without an image shows the placeholder symbol, an empty search shows the empty state.
- [ ] **Step 3: Commit** `feat: library tab and app shell`.

---

### Task 5: Category tabs with weekday cards

**Files:**
- Create: `gymthingy/ViewModels/CategoryViewModel.swift`, `gymthingy/Views/CategoryView.swift`
- Modify: `gymthingy/Views/MainTabView.swift` (use `CategoryView` for the three tabs)

**Interfaces:**
- Consumes: `PlanEntry`, `PlanWriter`, `ExerciseLibrary`, `LibraryView(category:onPick:)`.
- Produces:
  - `struct DayGroup { let day: Weekday; let entries: [PlanEntry] }`
  - `@Observable class CategoryViewModel { let category: Category; init(category: Category); func groups(from entries: [PlanEntry]) -> [DayGroup]` (only this category's entries, Monday→Sunday, empty days omitted, ordered by `sortIndex`); `func title(for entry: PlanEntry) -> String` (library name, or `"Exercise no longer available"` when the id is missing) }`
  - `CategoryView(category:)`: `@Query` all `PlanEntry`, `List` of weekday `Section`s, each row = thumbnail + title + `entry.target.text` in `.secondary`, `NavigationLink` to detail (placeholder until Task 6), swipe-to-delete via `PlanWriter.delete`. A **+** toolbar button opens a sheet: first a `Picker` for the day, then `LibraryView(category:onPick:)`; picking calls `PlanWriter.add` and dismisses. `ContentUnavailableView` when the category has no entries.

- [ ] **Step 1: Implement** the view model and views.
- [ ] **Step 2: Build and run in the simulator:** add moves to Monday and Wednesday in Gym, see grouped cards in Monday→Sunday order, swipe-delete one, add the same move to the same day twice (second is ignored), relaunch and confirm they persist.
- [ ] **Step 3: Commit** `feat: category tabs with weekday cards`.

---

### Task 6: Detail screen, levels and target editing

**Files:**
- Create: `gymthingy/ViewModels/ExerciseDetailViewModel.swift`, `gymthingy/Views/ExerciseDetailView.swift`
- Modify: `gymthingy/Views/LibraryView.swift`, `gymthingy/Views/CategoryView.swift` (replace the placeholder destinations)

**Interfaces:**
- Consumes: `PlanWriter`, `MoveLevel`, `PlanEntry`, `Ladder`, `ExerciseImage`.
- Produces:
  - `@Observable class ExerciseDetailViewModel { let exercise: Exercise; init(exercise: Exercise, entry: PlanEntry? = nil); func setLevel(_ level: Int, context: ModelContext)` (clamps 1…12, saves on the `MoveLevel`; only the level changes, existing cards keep their own targets); `func resetTarget(of entry: PlanEntry, context: ModelContext)` (rewrites the card's sets/reps/seconds/weight from the current level); `var libraryTarget(level:) -> Target` }`
  - `ExerciseDetailView(exercise:entry:)`: start/peak images side by side, description, numbered steps, tips, primary muscles, a `Stepper` for the level (1–12), and — when opened from a card — editable sets/reps-or-seconds/weight (`Stepper`s writing straight to the `PlanEntry`) plus a "Reset to level target" button. For weighted moves also fields for base weight and step per level (`MoveLevel`).

- [ ] **Step 1: Implement** the view model and view; wire the two destinations.
- [ ] **Step 2: Build and run in the simulator:** open a card, edit reps, raise the level, reset; confirm the card row's text changes. Level 0 or 13 can't be reached from the stepper; confirm 1 and 12 stop there. Check ladder values: level 1 reps move = 3 × 6, level 12 = 5 × 20.
- [ ] **Step 3: Commit** `feat: exercise detail with levels and editable targets`.

---

### Task 7: Chat tab (Foundation Models)

**Files:**
- Create: `gymthingy/ViewModels/ChatViewModel.swift`, `gymthingy/Views/ChatView.swift`
- Modify: `gymthingy/Views/MainTabView.swift`

**Interfaces:**
- Consumes: `ExerciseLibrary`, `PlanWriter`, `Category`, `Weekday`.
- Produces:
  - `struct AddToPlanTool: Tool` — `name "addToPlan"`; `@Generable struct Arguments { exerciseName: String; category: String; weekday: String }`; holds a `ModelContainer`. `func addMove(exerciseName: String, category: String, weekday: String) -> String` does the work: it creates `ModelContext(container)` **inside the call**, resolves names via `ExerciseLibrary.find(name:)`, `Category(rawValue:)` and a case-insensitive `Weekday` name match, calls `PlanWriter.add`, saves, and returns a one-line result (`"Added X to Gym on Monday."`, `"X is already there."`, or `"No exercise named '…' in the library."` / `"Unknown category …"` / `"Unknown day …"`). `call(arguments:)` just forwards to it.
  - `struct ShowPlanTool: Tool` — no arguments; returns `PlanWriter(context: ModelContext(container)).summary()`.
  - `@Observable class ChatViewModel { var messages: [ChatMessage]; var isAnswering: Bool; var availabilityMessage: String?` (non-nil when `SystemLanguageModel.default.availability` is not `.available`)`; init(container: ModelContainer); func send(_ text: String) async }` with `struct ChatMessage: Identifiable { id; text; isUser }`. One `LanguageModelSession` with both tools and short instructions (gym coach; use only moves from the library via the tool; end advice with "This isn't medical advice.").
  - `ChatView`: stock message list + text field; when `availabilityMessage != nil` shows `ContentUnavailableView` and no input.

- [ ] **Step 1: Implement** the tools, view model and view.
- [ ] **Step 2: Build and run.** On an Apple-Intelligence-capable simulator or device: ask "add a beginner push day to my Gym tab on Monday" and confirm cards appear in the Gym tab **without relaunching** (this proves `@Query` sees writes made by the tool's separate `ModelContext`; if it doesn't, refresh by re-querying on tab appear). On a device without the model, the tab shows the unavailable message.
- [ ] **Step 3: Commit** `feat: chat tab with plan tools`.

---

### Task 8: About screen and final pass

**Files:**
- Create: `gymthingy/Views/AboutView.swift`
- Modify: `gymthingy/Views/LibraryView.swift` (toolbar `info.circle` button opens the About sheet)

**Interfaces:**
- Produces: `AboutView` — app name, a `Link("Exercise data by RepDB (repdb.co)", destination: URL(string: "https://repdb.co")!)`, and the line "Not medical advice. Exercise at your own risk."

- [ ] **Step 1: Implement** `AboutView` and the toolbar button.
- [ ] **Step 2: Manual pass in the simulator** (light and dark mode): each tab opens; library search and filters; add/delete cards; detail level and target edits; empty states (no plan, no search results); About link visible. No colors except system ones.
- [ ] **Step 3: Build** (⌘B) one last time. Expected: no errors or warnings.
- [ ] **Step 4: Commit** `feat: about screen and polish`.
