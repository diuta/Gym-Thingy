# Problem Lookup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:superpowers-subagent-driven-development (recommended) or superpowers:superpowers-executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** When the user describes a body problem, the coach finds the muscles involved from a Wikipedia article (never from AI memory), filters the library by them, and says "no data" when it cannot find any.

**Architecture:** App code, not a model-called tool, drives a fixed pipeline: ProblemReader (model finds the problem phrase) -> cache -> WikipediaLookup (keyless HTTPS) -> MuscleReader (model copies muscles from the article text, each verified to appear verbatim) -> MuscleMatcher (text match, then model picks library labels) -> library filter and ranking -> the existing coach prompt. Library muscle labels are cleaned in the data (`tools/`), not in app code.

**Tech Stack:** SwiftUI, Apple Foundation Models (`LanguageModelSession`, `@Generable`), `URLSession`, JSON file cache, Python 3 (library script).

**Spec:** `docs/superpowers/specs/2026-12-20-problem-lookup-design.md`

## Global Constraints

- **No git:** never run `git add`, `commit`, `push`, `rm`, `checkout`, `reset`. `gymthingy/Resources/` stays git-ignored.
- **No tests, no test files** (standing rule). Verification = build, the script's output, a DEBUG console trace, and a simulator check of the paths that need no model. Steps below have no "write a failing test" steps on purpose.
- **No `@MainActor`** anywhere, including closures. State written from unisolated Tasks goes through `DispatchQueue.main.async`.
- **MVVM**, beginner-friendly names, ponytail rules (smallest change that fully works).
- **No fixed muscle list or muscle enum in app code.** Muscle names are free text from the article; the only choice list the model sees is the library's own labels read from the loaded data.
- **Never guess:** no article, no verified muscles, or no connection means a fixed reply. The coach must not name an exercise outside the listed library moves, and must not name a muscle that is not in the prompt.
- **Fixed replies (exact text):**
  - NO DATA: `I don't have the data I need to answer that problem. I only recommend moves when I can find which muscles are involved, and I couldn't for "<problem>".`
  - OFFLINE: `Couldn't reach Wikipedia. Check your connection and try again.`
  - Source line appended to a coach answer that used an article: `Source: Wikipedia, "<article title>"`
- **Network:** HTTPS to `en.wikipedia.org` only, no key, timeout 8 seconds per request, header `User-Agent: gymthingy`, only the short problem phrase is sent (never the full message, plan or any personal detail).
- **Article text is capped at 3,500 characters** (`exchars=3500`).
- **Muscle roles (user decision):** `strengthen` = the article says the muscle is weak, weakened, lengthened, or should be strengthened/trained; `stretch` = tight, tightness, shortened, or should be stretched. Everything else is left out.
- **Label cleaning mapping (exact, `old -> kept`):** `quads -> quadriceps`, `abdominals -> abs`, `lower abs -> abs`, `deltoids -> delts`, `trapezius -> traps`, `latissimus dorsi -> lats`, `chest -> pectorals`, `inner thighs -> adductors`, `groin -> adductors`. 50 labels become 41.
- **Build command** (run from `/Users/diuta/Uta's/solo/gymthingy`): `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild build -project gymthingy.xcodeproj -scheme gymthingy -destination 'generic/platform=iOS Simulator' -derivedDataPath /private/tmp/claude-501/s/918305924270/scratchpad/dd`
- **Dataset path for rebuilding the library:** `/private/tmp/claude-501/s/918305924270/scratchpad/ds/exercises-dataset-main` (re-extract `/Users/diuta/Downloads/exercises-dataset-main.zip` into a new empty directory if it is gone).
- Xcode folder is synchronized: new `.swift` files under `gymthingy/` are picked up automatically.
- The simulator cannot reliably run the on-device model. Model-dependent steps are judged on a real iPhone by the user; say so in the final report.

## Review Focus

1. A goal that looks like a problem ("bigger shoulders", "how to create abs"): must skip the lookup and use the normal word search, not return NO DATA.
2. Offline with a problem seen before: must answer from the cache; offline with a new problem: OFFLINE reply, nothing cached.
3. Article found but the model returns a muscle that is not in the article text: it must be dropped; if nothing survives, NO DATA.
4. A muscle with no library label or no matching moves (for example "deep cervical flexor"): named in the answer as "no library moves", and no exercise is suggested for it.
5. New chat tapped while a lookup is in progress: no crash, no stale answer appears in the new chat.

---

### Task 1: Clean the library's muscle labels in the data

**Files:**
- Create: `tools/muscle_labels.json`
- Modify: `tools/build_library.py`
- Modify (words only): `gymthingy/Models/SearchSynonyms.swift`
- Regenerates (git-ignored): `gymthingy/Resources/exercises.json`, `gymthingy/Resources/media/`

**Interfaces:**
- Produces: `exercises.json` where every move's `primaryMuscles` uses only the cleaned labels (41 distinct values), order kept, no duplicates within a move.

- [ ] **Step 1: Create `tools/muscle_labels.json`** with exactly the nine pairs from Global Constraints, as `{"quads": "quadriceps", ...}`.
- [ ] **Step 2: In `tools/build_library.py`,** load that file next to `overrides.json`, and when building `muscles` map each label through it (`labels.get(label, label)`), then drop duplicates while keeping order. Apply this before overrides.
- [ ] **Step 3: Re-run the script** with the dataset path. Then print the distinct labels: `python3 -c "import json;e=json.load(open('gymthingy/Resources/exercises.json'))['exercises'];print(len({x for m in e for x in m['primaryMuscles']}))"`. Expected: `41`.
- [ ] **Step 4: Update the words in `SearchSynonyms.table`** that use a label which no longer exists: replace `quads` with `quadriceps`. Check every other word in the table against the 41 labels (`abs`, `delts`, `traps`, `lats`, `pectorals`, `glutes`, `hamstrings`, `calves`, `biceps`, `triceps`, `adductors`, `abductors` all still exist). Build to confirm.

---

### Task 2: Data types, Wikipedia lookup, cache

**Files:**
- Create: `gymthingy/Models/ProblemFacts.swift`, `gymthingy/Models/WikipediaLookup.swift`, `gymthingy/Models/ProblemCache.swift`

**Interfaces:**
- Produces:
  - `struct ArticleMuscle: Codable { let name: String; let libraryLabels: [String] }` (`libraryLabels` empty means no library moves)
  - `struct ProblemFacts: Codable { let problem: String; let sourceTitle: String; let strengthen: [ArticleMuscle]; let stretch: [ArticleMuscle] }`
  - `struct WikipediaArticle { let title: String; let text: String }`
  - `struct WikipediaLookup { func article(for problem: String) async throws -> WikipediaArticle? }` (throws on network failure, returns nil when no matching article)
  - `struct ProblemCache { func facts(for problem: String) -> ProblemFacts?; func save(_ facts: ProblemFacts) }`

- [ ] **Step 1: `ProblemFacts.swift`:** the two structs above.
- [ ] **Step 2: `WikipediaLookup.swift`.** Build URLs with `URLComponents` against `https://en.wikipedia.org/w/api.php`. Request 1: `action=query&list=search&srsearch=<problem>&srlimit=3&format=json`. Pick the first result whose title shares at least one significant word (3+ letters, ignoring "the", "and", "of") with the problem, case-insensitive; none returns `nil`. Request 2: `action=query&prop=extracts&explaintext=1&exchars=3500&titles=<title>&format=json`; take the single page's `extract`. Empty extract returns `nil`. Use a `URLRequest` with `timeoutInterval = 8` and `User-Agent: gymthingy`. Let `URLError` propagate.
- [ ] **Step 3: `ProblemCache.swift`.** One JSON file `problem-cache.json` in the Application Support directory (create the directory if missing). Key = problem lowercased, trimmed, repeated spaces collapsed to one. `facts(for:)` returns nil if the file is missing or unreadable; `save` rewrites the file atomically. Keep a `[String: ProblemFacts]` dictionary.
- [ ] **Step 4: Build.**

---

### Task 3: The lookup pipeline (reader, verification, matcher)

**Files:**
- Create: `gymthingy/ViewModels/ProblemLookup.swift`, `gymthingy/Models/MuscleMatcher.swift`

**Interfaces:**
- Consumes: Task 2 types; `ExerciseLibrary.shared.exercises` (its `primaryMuscles`, `name`, `bodyPart`).
- Produces:
  - `enum LookupResult { case notAProblem, facts(ProblemFacts), noData(problem: String), offline }`
  - `class ProblemLookup { init(); func lookup(for message: String) async -> LookupResult }`
  - `struct MuscleMatcher { static func libraryLabels() -> [String] /* distinct primaryMuscles from the loaded library */; func match(_ articleMuscle: String) async -> [String] }`

- [ ] **Step 1: ProblemReader.** In `ProblemLookup.swift` define `@Generable struct ProblemMention { var problem: String? }` and a function that runs a fresh `LanguageModelSession(instructions:)` and `respond(to: message, generating: ProblemMention.self)`. Instructions: copy the body problem, pain, posture issue or imbalance named in the message as a short phrase of 2 to 4 words, exactly as the user wrote it; return nothing for goals ("bigger shoulders", "how to create abs", "lose belly fat"), body parts, muscles, equipment, exercise names, plan requests ("add plank to Monday") and chit-chat; include a few of each as examples. Any error, an empty phrase, or an unavailable model returns `.notAProblem` (in DEBUG, `print` the reason).
- [ ] **Step 2: Data guard.** After the reader returns a phrase, return `.notAProblem` if the lowercased phrase equals (or is only the plural/singular of) any library `bodyPart`, any library muscle label, or any move name. No hardcoded word list.
- [ ] **Step 3: Cache, then network.** Look up `ProblemCache` first (a hit goes straight to returning `.facts`). Otherwise call `WikipediaLookup.article(for:)`: a `URLError` returns `.offline`; `nil` returns `.noData(problem:)`.
- [ ] **Step 4: MuscleReader.** `@Generable struct MuscleReading { var strengthen: [String]; var stretch: [String] }` in a fresh session, prompt = the article text only. Instructions (use the exact role definitions from Global Constraints): copy each muscle's name exactly as the text writes it; use only what the text says; leave out any muscle the text does not describe that way. Errors return `.noData`.
- [ ] **Step 5: Verification.** Keep a muscle only if it appears word for word, case-insensitive, in the article text. A muscle in both lists stays only in `strengthen`. If both lists are empty after this, return `.noData(problem:)`.
- [ ] **Step 6: MuscleMatcher.** `match(_:)` first tries the text rule against `libraryLabels()`: same number of words, and each word pair has the same first five letters (or is entirely the same if shorter), case-insensitive ("gluteus" ~ "glutes", "hamstring" ~ "hamstrings"); any hit returns those labels. If none, run a fresh one-shot model call given the muscle name and the label list that must answer with the label(s) whose group contains that muscle, or none if it is not clearly part of any label; prefer a constrained answer (`DynamicGenerationSchema` with an `anyOf` of the label strings). If the constrained API is not workable, use `@Generable struct LabelPick { var labels: [String] }` and discard any returned label that is not in the list. Errors return `[]`.
- [ ] **Step 7: Assemble.** Build `ArticleMuscle` values with `libraryLabels` from the matcher, save `ProblemFacts` to the cache, return `.facts`. In DEBUG, print: the extracted problem, article title, raw reading, kept muscles, and each muscle's labels (this trace is how the sample problems are judged).
- [ ] **Step 8: Build.**

---

### Task 4: Library filter and ranking

**Files:**
- Modify: `gymthingy/Models/ExerciseLibrary.swift`

**Interfaces:**
- Consumes: `ProblemFacts`, existing `search` scoring words/synonyms.
- Produces:
  - `struct ProblemMoves { let strengthen: [Exercise]; let stretch: [Exercise]; let musclesWithoutMoves: [String] /* e.g. "deep cervical flexor (strengthen)" */ }`
  - `func moves(for facts: ProblemFacts, leftoverWords: String, perMuscle: Int = 3, limit: Int = 12) -> ProblemMoves`

- [ ] **Step 1: Stretch detection helper:** a move is a stretch if its name contains one of the whole words stretch, pose, mobility, or its `categories` contains `posture`.
- [ ] **Step 2: Strengthen candidates** = non-stretch moves whose `primaryMuscles` contain any label of a `strengthen` muscle; **stretch candidates** = stretch moves whose `primaryMuscles` contain any label of a `stretch` muscle.
- [ ] **Step 3: Score** = 3 if the matching label is the move's first muscle, 1 if secondary, plus the existing word score for `leftoverWords` (refactor `search` so the scoring part can be reused; synonyms apply to the leftover words only). Per muscle take the top `perMuscle`; merge and cap each list at `limit`.
- [ ] **Step 4: `musclesWithoutMoves`:** every article muscle with empty `libraryLabels`, or whose labels yielded no candidate, as `"<name> (strengthen)"` or `"<name> (stretch)"`.
- [ ] **Step 5: Build.**

---

### Task 5: Chat integration, prompt, source line, About

**Files:**
- Modify: `gymthingy/ViewModels/ChatViewModel.swift`, `gymthingy/Views/AboutView.swift`

**Interfaces:**
- Consumes: `LookupResult`, `ProblemMoves`, existing `groundedPrompt(for:)` and `send`.

- [ ] **Step 1: `ChatViewModel` owns a `ProblemLookup`.** In `send`, after the user message is appended and before the coach call: `let result = await problemLookup.lookup(for: trimmed)`; then `if myChat != chatNumber { return }`. `.noData(problem)` appends a coach message with the exact NO DATA text and sets `isAnswering = false`; `.offline` does the same with the OFFLINE text; neither calls the coach model. `.notAProblem` continues exactly as today.
- [ ] **Step 2: `.facts` path.** Compute leftover words = the message's words minus the words of `facts.problem` (lowercased, 3+ letters). Call `ExerciseLibrary.shared.moves(for:leftoverWords:)`. Extend `groundedPrompt` (a new overload taking the facts and moves) so it states: the problem; the muscles to strengthen and to stretch as the article writes them, each followed by `(library: <labels>)` when it has labels; the library moves to strengthen and to stretch; and `Muscles with no library moves: ...`.
- [ ] **Step 3: Coach instructions** (only for the facts prompt, appended to the existing instructions): explain briefly which muscles the article says are involved; recommend only the listed library moves with sets/reps/frequency advice; for each muscle in the "no library moves" list say it needs work and that unfortunately the current library has no exercise for it; if there are no listed moves at all, name the muscles and say the library has none; never suggest an exercise that is not in the listed library moves; never name a muscle that is not in the prompt.
- [ ] **Step 4: Source line.** After the streamed answer finishes (success path), append `\n\nSource: Wikipedia, "<title>"` to the coach message text. Do not append it on errors.
- [ ] **Step 5: About screen:** add one `Text` under the credit link: `Problem lookups use Wikipedia (CC BY-SA).`
- [ ] **Step 6: Build.** Expected: `BUILD SUCCEEDED`.

---

### Task 6: Verify

**Files:** none changed unless a bug is found.

- [ ] **Step 1:** Rebuild and launch in the simulator. Check without a model: Library still lists moves, the Muscles line on a detail screen shows cleaned labels (for example a former "chest" move now says Pectorals), a plain word search in the Library works, the About line shows. If Apple Intelligence is unavailable the chat shows the unavailable screen, which is expected.
- [ ] **Step 2: Report to the user (do not claim these are verified):** the model-dependent behaviour must be tried on a real iPhone with Apple Intelligence, using these messages: "im having major anterior pelvic tilt, best exercises in the library?", "i have rounded shoulders", "forward head posture", "knee valgus", "i want to make bigger shoulders", "how to create abs", "show me chest exercises", then the first one again in airplane mode, then a new problem in airplane mode. Tell the user what the DEBUG console trace prints so they can send it back if an answer looks wrong.
