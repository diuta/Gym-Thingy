# Chat restyle + voice input — Design (short)

## Intent
Make the Chat tab feel like the Claude iOS app (layout + Liquid Glass only), and make the mic button work (speech-to-text).

## Goals
- Empty state: centered simple mark (SF Symbol) and greeting "What are we training today?".
- Messages: user = soft grey rounded bubble on the right; coach = plain text on the left, no bubble.
- Input: only a Liquid Glass capsule floating at the bottom (`glassEffect`), multi-line growing (1–5 lines), placeholder "Ask your coach". No "+" button.
- Round black button inside the capsule on the right: mic when the field is empty, up-arrow (send) once there is text, stop-square while listening, spinner while the speech model prepares, mic.slash when permission is denied. Disabled while the coach is answering.
- Top right: glass circular "New chat" button (replaces the text button). No large title.
- Speech-to-text with `SpeechAnalyzer` + `SpeechTranscriber` (approach A, chosen): on-device, streaming into the text field, language = device language.

## Non-goals
Claude's orange accent, serif font, Anthropic logo/name; "+" attachments; wake word / hands-free / spoken replies; history drawer; suggestion chips.

## Anti-goals
Anything that breaks black and white (system colors only); a crash or dead button when the mic is denied or the speech model is unsupported; the mic staying on after leaving the screen.

## Constraints
- iOS 26.0 target (set in the target's build settings; builds fine at 26). `glassEffect`, `GlassEffectContainer`, `SpeechAnalyzer` are all iOS 26.0.
- Same project rules as before: MVVM, beginner-readable names, no `@MainActor`, no automated tests, **no git commits/pushes for now** (user decision).
- Info.plist keys needed (project uses generated Info.plist): `INFOPLIST_KEY_NSMicrophoneUsageDescription`, `INFOPLIST_KEY_NSSpeechRecognitionUsageDescription` in the app target's build settings in `gymthingy.xcodeproj/project.xcproj`.

## Approaches
1. **SpeechAnalyzer + SpeechTranscriber** (iOS 26, on-device, streaming, one-time language-model download) — **chosen**.
2. SFSpeechRecognizer (older, simpler, may use Apple servers) — rejected: older API, privacy.
Layout: native SwiftUI glass APIs, no custom blur hacks.

## Design
- Files: rewrite `Views/ChatView.swift`; new `Views/ChatInputBar.swift` (capsule + round button); new `ViewModels/SpeechInputViewModel.swift`. `ChatViewModel` unchanged.
- Black button: `Circle().fill(.primary)` with the icon in `Color(.systemBackground)`, so it is black in light mode and white in dark mode (my call: keeps contrast).
- Mark: `dumbbell.fill` (my call). Greeting is static text (my call).
- Voice: tapping mic asks permission once, checks/downloads the language asset, starts the audio engine, streams the transcript into the draft (text already typed stays; speech is appended). Tapping again stops. Leaving the tab or tapping New chat stops listening.

## Left to the builder
Exact spacing, bubble corner radius, symbol animations, wording of the "denied" hint and the "preparing" state; confirm all Speech API signatures in the SDK swiftinterface.
