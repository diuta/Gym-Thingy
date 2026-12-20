# Chat Restyle + Voice Input Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:superpowers-subagent-driven-development (recommended) or superpowers:superpowers-executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Restyle the Chat tab like the Claude iOS app (layout + Liquid Glass, black and white) and make the mic button do on-device speech-to-text.

**Architecture:** MVVM as before. `ChatView` (view) + `ChatInputBar` (view) + `SpeechInputViewModel` (new `@Observable` class); `ChatViewModel` is not changed.

**Tech Stack:** SwiftUI (iOS 26 Liquid Glass), Speech framework (`SpeechAnalyzer`, `SpeechTranscriber`), AVFoundation audio engine.

**Spec:** `docs/superpowers/specs/2026-12-20-chat-restyle-design.md`

## Global Constraints

- iOS 26.0 target; iPhone only. System colors only (`.primary`, `Color(.systemBackground)`, `Color(.secondarySystemFill)`); no custom or accent colors. Black button = `Circle().fill(.primary)` with the icon in `Color(.systemBackground)`.
- No `@MainActor`. Plain beginner-readable names. No protocols/generics/helpers beyond what a task names.
- **No automated tests and no git commits/pushes** (user decisions). Verify by building (`DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild build -project gymthingy.xcodeproj -scheme gymthingy -destination 'generic/platform=iOS Simulator'`) and the simulator check named in each task.
- Greeting text exactly `What are we training today?`; input placeholder exactly `Ask your coach`; mark = SF Symbol `dumbbell.fill`.
- Verify every Speech / glass API signature in the SDK swiftinterface (`/Applications/Xcode.app/.../iPhoneSimulator*.sdk/System/Library/Frameworks/Speech.framework`, SwiftUI) before using it.

## Review Focus

1. Mic permission denied (or speech unsupported for the language) → button shows `mic.slash`, a short hint, no crash, typing still works (Task 2).
2. Leaving the Chat tab or pressing New chat while listening → listening stops, no stuck audio session (Task 2).
3. Mic/send while the coach is answering → disabled (Task 1/2).
4. Long input → the capsule grows to at most 5 lines then scrolls; the last message is never hidden behind the capsule (Task 1).
5. Speech text appends to what was already typed and never wipes it; stopping with an empty transcript leaves the draft unchanged (Task 2).

---

## Task 1: Restyled chat screen with glass input capsule

**Files:**
- Rewrite: `gymthingy/Views/ChatView.swift` (keep the `ChatView` → `ChatScreen` structure that passes the container; keep `sendDraft()` logic and the unavailable `ContentUnavailableView`)
- Create: `gymthingy/Views/ChatInputBar.swift`

**Interfaces:**
- Consumes: `ChatViewModel` (`messages: [ChatMessage]` with `id`, `text`, `isUser`; `isAnswering: Bool`; `availabilityMessage: String?`; `send(_:) async`; `startNewChat()`).
- Produces: `struct ChatInputBar: View { @Binding var text: String; let isBusy: Bool; let onSend: () -> Void }` — a Liquid Glass capsule (`glassEffect` in a capsule, vertical-axis `TextField` with `lineLimit(1...5)`, placeholder `Ask your coach`) with a trailing round black button; in this task the button is the send arrow (`arrow.up`), disabled when `text` is blank or `isBusy`; return key also sends (`submitLabel(.send)`). Task 2 extends this with the mic states.

- [ ] **Step 1: Rewrite `ChatView`/`ChatScreen`.** Empty state (no messages): centered `dumbbell.fill` mark and the greeting. With messages: a `ScrollView` + `LazyVStack` (keep auto-scroll to the newest message and `scrollDismissesKeyboard(.immediately)`); user message = right-aligned bubble (`RoundedRectangle` filled `Color(.secondarySystemFill)`, `.primary` text); coach message = plain left text. `ChatInputBar` goes in `.safeAreaInset(edge: .bottom)` so messages scroll above it. Toolbar: only a trailing "New chat" icon button (`square.and.pencil`, glass style, calls `viewModel.startNewChat()`); no navigation title (inline, empty).
- [ ] **Step 2: Create `ChatInputBar`** per the interface above.
- [ ] **Step 3: Build.** Expected: BUILD SUCCEEDED, no new warnings.
- [ ] **Step 4: Simulator check** (iPhone 18 Pro, iOS 27.3 runtime): empty state shows mark + greeting; capsule is glass over the content and the tab bar stays visible; typing enables the arrow; sending shows the user bubble and a plain coach reply; a long message grows the capsule to 5 lines; light and dark mode both stay black/white.

## Task 2: Working mic (speech-to-text)

**Files:**
- Create: `gymthingy/ViewModels/SpeechInputViewModel.swift`
- Modify: `gymthingy/Views/ChatInputBar.swift`, `gymthingy/Views/ChatView.swift`, `gymthingy.xcodeproj/project.xcproj` (add `INFOPLIST_KEY_NSMicrophoneUsageDescription` = "Used to turn your voice into text for the coach chat." and `INFOPLIST_KEY_NSSpeechRecognitionUsageDescription` = "Used to turn your voice into text on this device." to the app target's `build-settings`, next to the other `INFOPLIST_KEY_*` entries)

**Interfaces:**
- Consumes: `ChatInputBar` and `ChatScreen` from Task 1.
- Produces: `@Observable class SpeechInputViewModel { var state: SpeechState; var transcript: String; func toggle() async; func stop() }` with `enum SpeechState { case idle, preparing, listening, denied, unsupported }`.
  - `toggle()` when `idle`: request mic + speech permission (denied → `.denied`); pick the device locale via `SpeechTranscriber.supportedLocale(equivalentTo: .current)` (nil → `.unsupported`); if `AssetInventory` says the language model isn't installed, set `.preparing` and download it; start an `AVAudioEngine` input tap feeding a `SpeechAnalyzer` with a `SpeechTranscriber` (volatile results on); set `.listening`; stream results into `transcript` (the full text so far for this session). When `listening`: same as `stop()`.
  - `stop()`: stop the engine/analyzer and deactivate the audio session; set `.idle`. Safe to call when already idle.
- `ChatInputBar` gains `let speechState: SpeechState` and `let onMicTap: () -> Void`. Button icon: text blank → `mic.fill` (idle), `stop.fill` (listening), `ProgressView` (preparing), `mic.slash` (denied/unsupported; tap does nothing); text not blank and not listening → `arrow.up` send (Task 1 behavior). Short secondary hint under the capsule when `.denied` ("Microphone access is off. Turn it on in Settings.") or `.unsupported` ("Voice isn't available for this language."). The button is disabled while the coach is answering.

- [ ] **Step 1: Add the two Info.plist keys** in `project.xcproj`; confirm they land in the built app's `Info.plist` after a build (`plutil -p` on the `.app`).
- [ ] **Step 2: Implement `SpeechInputViewModel`** per the interface (confirm the exact `SpeechAnalyzer`, `SpeechTranscriber`, `AssetInventory` and `AVAudioEngine` signatures in the SDK first; report them).
- [ ] **Step 3: Wire it.** In `ChatScreen`, own a `@State` `SpeechInputViewModel`; when listening, show `baseText + transcript` in the capsule, where `baseText` is the draft captured at the moment listening started (separated by a space if both non-empty); on stop keep the final text in the draft. Call `stop()` on `.onDisappear` and when New chat is tapped. Pass `speechState`/`onMicTap` to `ChatInputBar`.
- [ ] **Step 4: Build.** Expected: BUILD SUCCEEDED.
- [ ] **Step 5: Simulator check:** mic icon shows with an empty field and morphs to the black send arrow when typing; tapping the mic shows the permission prompt; denying shows `mic.slash` and the hint; New chat and tab switching during listening stop it. **Real dictation needs a physical iPhone** (simulator speech is unreliable): the executor reports it as not verified, and the user tests it on the phone.
