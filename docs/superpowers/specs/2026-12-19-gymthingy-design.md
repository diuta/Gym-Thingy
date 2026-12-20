# Gymthingy — Design (first draft)

## Intent
A personal, single-user iOS gym planner. You pick moves from one master library and place them on weekdays inside three categories (Calisthenics, Gym, Posture). Each move has your own level (1–12) that sets its target. An on-device chatbot (Apple Foundation Models) gives advice and can add sets for you. First draft = planning only, no workout logging.

## Goals
- Native SwiftUI, stock HIG components, Apple Health feel (grouped lists, large titles, SF Symbols).
- Black/white only, using system semantic colors (`.primary`, `.secondary`, `systemBackground`, `secondarySystemGroupedBackground`). Not category-based color. Light and dark mode both work.
- Master library of ~708 moves (RepDB free tier), searchable and filterable.
- Three category tabs, each a weekly schedule of cards grouped by weekday.
- Card = move name, small image, target ("3 × 12", "45 sec", "3 × 8 @ 40 kg"). Tap → detail screen (images, description, steps, tips, target, level).
- Per-move personal level 1–12; the level generates the target; the target is editable per card.
- Chat tab using Foundation Models, with tool calling to add moves to a category/day.

## Non-goals (this draft)
Workout logging/history, auto-progression, video, accounts/sync, localization (EN only), custom user-created exercises, iPad/Mac/Watch layouts.

## Anti-goals
Custom-colored or heavily styled UI; app that crashes or looks broken on devices without Apple Intelligence; the chatbot writing to data by any path other than the app's own add/edit functions.

## Constraints
- Min iOS 26 (Foundation Models). Chat tab shows an "unavailable on this device" state when the model isn't available; the rest of the app works.
- RepDB free license: visible credit "Exercise data by RepDB (repdb.co)" on an About screen; the JSON/images must not be republished (keep them out of any public repo — add to `.gitignore` or use a private repo).
- Source data: `free.en.json` (English only) + `images/flat/*.webp` (512×512, ~38 MB with other folders; we bundle only `flat`).

## Approaches considered
1. **All in SwiftData** (import library on first launch). Uniform queries; but an import step, a duplicate copy of read-only data, and migration/re-import pain.
2. **Library as bundled read-only JSON + SwiftData for personal data only** — *chosen by you.* No import, library updatable by swapping a file, tiny database, resets don't touch the library. Cost: manual lookup by `exerciseID` and in-memory filtering (fine at 708 items).
3. Plain Codable files — rejected: loses SwiftUI-native observation/persistence.

## Design

### Data
- `Exercise` (Codable, read-only, loaded once at launch from the bundled JSON): id, name, description, instructions[], tips[], category (strength/stretching/…), difficulty (beginner/intermediate/advanced), body_part, primary/secondary muscles, force_type, is_bodyweight, tags, images (start/peak).
- Derived at load: `MoveType` = `.timed` if force_type == static (or stretching hold); `.weighted` if !is_bodyweight and category strength; else `.reps`.
- Derived category membership (a move may be in several): **Calisthenics** = tag `calisthenics`; **Gym** = loaded strength (`!is_bodyweight`); **Posture** = stretching/mobility moves, curated subset (see Builder decides).
- SwiftData models (personal data only):
  - `MoveLevel { exerciseID, level (1–12), baseWeight?, weightStep? }` — one per move you've touched; default level seeded from difficulty (beginner 2, intermediate 6, advanced 10).
  - `PlanEntry { id, categoryRaw, weekday, exerciseID, sets?, reps?, seconds?, weight?, order }` — a card. Created from the move's current level; fields are editable overrides.
- Missing ID (library updated): card shows "Exercise no longer available".

### 12-level ladder
Per MoveType, a formula maps level → target (my proposal, tunable constants in one file):
- reps: sets 3→5, reps 6→20 across levels 1→12.
- timed: 1 set, seconds 20→90 (sets 2–3 at higher levels).
- weighted: sets/reps same shape as reps but capped (e.g. 3×12 → 5×5); weight = `baseWeight + (level−1) × weightStep`, both set by you per move (kg; unit toggle is out of scope).
Editing a card changes that card only, not the level.

### Screens
- Tab bar: **Calisthenics · Gym · Posture · Chat** (plus library reached via **+** on category tabs and a Library entry in a Settings/More screen — builder picks the placement, the library must be browsable on its own).
- Category tab: `List` with weekday sections (Mon–Sun order, empty days hidden), cards as rows; `+` opens the library filtered to that category and asks which day; swipe to delete; edit mode to reorder/move day.
- Library: searchable, filter by muscle/equipment-type/difficulty/category.
- Detail: image pair, description, numbered steps, tips, muscles, level stepper (1–12), target editor.
- About: RepDB credit link.

### Chat
Foundation Models `LanguageModelSession` with a `Tool` `addToPlan(exerciseID/name, category, weekday)` that calls the same function the UI uses. It can also read your levels and current plan as context. Name matching goes against the library (model must pick from real IDs; invalid → tool returns an error and the model retries). Advice answers carry a "not medical advice" line.

## Left to the builder (my calls, flagged)
- Posture subset: hand-curate ~30–40 from stretching/mobility moves (e.g. Chin Tuck Hold) — *my call*.
- Exact ladder constants and card visual details — *my call*.
- Library placement in navigation — *my call*.
- Starting levels from difficulty (2/6/10) — *my call*.
- Image handling: bundle only `images/flat`, ~443 used by the 708 entries; remove unused if size matters.

## Build order
1. Data layer + library browse/search. 2. Category tabs + cards + detail. 3. Levels/ladder + editing. 4. Chat. 5. About + polish.
