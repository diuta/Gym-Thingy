# Dataset Swap Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:superpowers-subagent-driven-development (recommended) or superpowers:superpowers-executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the RepDB library (708 moves, webp stills) with the Gym visual dataset (1,324 moves, jpg thumbnail + animated GIF each), with no difficulty anywhere.

**Architecture:** A stdlib-only Python script converts the raw dataset into one app-shaped `exercises.json` plus a flat media folder. The app only reads that file. Categories and move type are decided in the script (rules plus an overrides file), stored in the JSON, and the Swift code just reads them.

**Tech Stack:** Python 3 (script), SwiftUI, SwiftData, ImageIO/UIKit (`UIImageView` animated GIF), Xcode 27.3, iOS 26.0.

**Spec:** `docs/superpowers/specs/2026-12-20-dataset-swap-design.md`

## Global Constraints

- **No git:** never run `git add`, `commit`, `push`, `rm`. `gymthingy/Resources/` stays git-ignored (media is © Gym visual).
- **No tests, no test files** (standing rule). Verification = the script's report, a successful build, and a simulator check. Steps below have no "write failing test" steps on purpose.
- **No `@MainActor`** anywhere, including closures. Writes to UI state from unisolated Tasks use `DispatchQueue.main.async`.
- **MVVM**, beginner-friendly names, ponytail rules (smallest change that fully works, no new layers).
- **Black/white system colors and native controls only.**
- **Difficulty is removed everywhere:** no `Difficulty` type, no field, no filter, no row label, no search-result label. Every move starts at `Ladder.startLevel = 2`.
- **Credit text** exactly: `Exercise data and media © Gym visual (gymvisual.com)`, linking to `https://gymvisual.com`.
- **Dataset input path** (already extracted): `/private/tmp/claude-501/s/918305924270/scratchpad/ds/exercises-dataset-main` (raw JSON at `data/exercises.json`, media at `images/*.jpg` and `videos/*.gif`). If gone, re-extract `/Users/diuta/Downloads/exercises-dataset-main.zip` into a new empty directory.
- **App JSON file** keys (exact): `id, name, instructions, equipment, bodyPart, primaryMuscles, moveType, categories, imageFile, animationFile`, wrapped as `{"exercises":[...]}`. `moveType` values: `reps | timed | weighted`. `categories` values: `calisthenics | gym | posture`.
- **Build command:** `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild build -project gymthingy.xcodeproj -scheme gymthingy -destination 'generic/platform=iOS Simulator' -derivedDataPath /private/tmp/claude-501/s/918305924270/scratchpad/dd` run from `/Users/diuta/Uta's/solo/gymthingy`.
- Xcode folder is synchronized: resources flatten into the bundle root, so media lookups use `Bundle.main.url(forResource: name, withExtension: ext)` with no subdirectory.

## Review Focus

1. A move whose cleaned name collides with another (6 in source): one is kept, the dropped one is in the report, nothing crashes.
2. A move with no category (cardio machines, rope, tire): appears in Library, in no category tab, no crash.
3. Saved `PlanEntry`/`MoveLevel` rows pointing at old IDs (`cat-cow`): purged on launch, no empty or broken card.
4. A move whose GIF fails to load or is missing: the detail screen falls back to the jpg, then the figure icon.
5. Unknown `moveType` string in the JSON: decodes as `.reps` instead of failing the whole file.

---

### Task 1: Conversion script, overrides, and generated library

**Files:**
- Create: `tools/build_library.py`
- Create: `tools/overrides.json` (content: `{}`)
- Generates (git-ignored): `gymthingy/Resources/exercises.json`, `gymthingy/Resources/media/*.jpg`, `gymthingy/Resources/media/*.gif`
- Deletes (git-ignored): old `gymthingy/Resources/exercises.json`, `gymthingy/Resources/images/`

**Interfaces:**
- Produces: the app JSON file described in Global Constraints. Later tasks rely on exact key names and value sets, and on every `imageFile`/`animationFile` existing in the bundle root after build.

- [ ] **Step 1: Write `tools/build_library.py`.** Usage `python3 tools/build_library.py <dataset-folder>`; stdlib only; resolves repo root from the script's own location. Steps in order: delete old `Resources/exercises.json` and `Resources/images/`; read raw `data/exercises.json` and `tools/overrides.json`; transform each record; write app JSON (UTF-8, `indent=1`, `ensure_ascii=False`); copy each move's jpg (`image` field basename) and gif (`gif_url` basename) into `Resources/media/`; print the report.
- [ ] **Step 2: Implement the transform.** Per record:
  - `id` = source `id`.
  - `name` = source `name` with ` (male)` / ` (female)` removed (case-insensitive), whitespace trimmed, first letter capitalised. If the cleaned name (lowercased) was already emitted, skip the record and add it to a `dropped duplicates` report list.
  - `instructions` = `instruction_steps["en"]`.
  - `equipment` = source `equipment`; `bodyPart` = source `body_part`.
  - `primaryMuscles` = `[target] + secondary_muscles`, no duplicates, order kept.
  - `moveType`: `timed` if the lowercase name contains any of `hold, plank, stretch, pose, wall sit` or `bodyPart == "cardio"`; else `weighted` if equipment is one of `barbell, ez barbell, olympic barbell, trap bar, dumbbell, cable, leverage machine, smith machine, sled machine, kettlebell, weighted, hammer, tire, medicine ball, rope`; else `reps`.
  - `categories` (first match wins, array of one or empty): `posture` if (name contains `stretch, pose, mobility, rotation, hold` and equipment in `body weight, band, resistance band, roller, wheel roller, stability ball`) or `target in {spine, levator scapulae}` or `bodyPart == "neck"`, and `moveType != weighted`; else `gym` if `moveType == weighted`; else `calisthenics` if equipment is `body weight`; else `[]`.
  - `imageFile` / `animationFile` = basenames of `image` / `gif_url`.
  - Then apply `overrides[id]` keys `name, moveType, categories` if present.
- [ ] **Step 3: Report.** Print: records in, records out, dropped duplicates (names + ids), counts per `categories` value and for `[]`, counts per `moveType`, count of moves whose jpg or gif was missing in the dataset (must be 0), count with empty `instructions` (must be 0), and 15 random sample names per category for eyeballing.
- [ ] **Step 4: Create `tools/overrides.json` containing `{}` and run it.**
  Run: `python3 tools/build_library.py /private/tmp/claude-501/s/918305924270/scratchpad/ds/exercises-dataset-main`
  Expected: `records out` is about 1318, missing media 0, empty instructions 0, `posture` count above 0, all three categories non-empty, `Resources/media` holds the jpg and gif files.
- [ ] **Step 5: Tune the keyword lists if the report looks wrong** (for example Posture holds almost nothing or holds weighted moves). Re-run. Do not hand-edit the generated JSON.

---

### Task 2: Model layer (Exercise, categories, ladder start level)

**Files:**
- Modify: `gymthingy/Models/Exercise.swift`
- Modify: `gymthingy/Models/Ladder.swift` (add `static let startLevel = 2`)
- Modify: `gymthingy/Models/PlanWriter.swift:13` (use `Ladder.startLevel`)
- Delete: `gymthingy/Models/PostureMoves.swift` (plain `rm` is fine here only because the file is tracked by git; if you cannot delete without touching git, empty the file's contents and tell the controller)

**Interfaces:**
- Consumes: the JSON shape from Task 1.
- Produces: `struct Exercise: Decodable, Identifiable` with `id, name, instructions: [String], equipment: String, bodyPart: String, primaryMuscles: [String], moveType: MoveType, categories: [String], imageFile: String, animationFile: String`; `enum MoveType: String, SafeEnum { case reps, timed, weighted }` (fallback `.reps`); `func isIn(_ category: Category) -> Bool`; `Ladder.startLevel: Int`. `Category`, `SafeEnum`, `String.prettyName` stay as they are.

- [ ] **Step 1: Rewrite `Exercise`** to the shape above. Remove `description, tips, category, forceType, difficulty, isBodyweight, tags`, the `CodingKeys`, and the enums `Difficulty`, `ForceType`, `ExerciseKind`. Move `MoveType` into a `SafeEnum` with raw `String` values.
- [ ] **Step 2: `isIn(_:)`** returns `categories.contains(chosenCategory.rawValue)`. Delete the `startLevel` computed property.
- [ ] **Step 3: Add `Ladder.startLevel = 2`; change `PlanWriter` line 13 to use it.**
- [ ] **Step 4: Remove `PostureMoves.swift` and fix every reference.** Run `grep -rn "PostureMoves\|Difficulty\|startLevel\|isBodyweight\|forceType\|\.tags\|\.tips\|\.description" gymthingy --include=*.swift` and resolve what remains later tasks do not own (Tasks 3 and 4 own the rest).
- [ ] **Step 5: Build.** The build may fail only on files owned by Tasks 3 and 4; note which.

---

### Task 3: Library, search tool, credit, README, launch cleanup

**Files:**
- Modify: `gymthingy/ViewModels/LibraryViewModel.swift`, `gymthingy/Views/LibraryView.swift`, `gymthingy/ViewModels/PlanTools.swift`, `gymthingy/Views/AboutView.swift`, `gymthingy/MyApp.swift`, `README.md`

**Interfaces:**
- Consumes: `Exercise` from Task 2.
- Produces: `LibraryViewModel` with no `difficulty`/`difficulties`; `PlanWriter(context:).removeMissingMoves()` called once at launch (add this method to `PlanWriter.swift`).

- [ ] **Step 1: LibraryViewModel:** delete `difficulty`, `difficulties` and its filter line. **LibraryView:** delete the Difficulty picker and change the row subtitle to `exercise.bodyPart.prettyName` only.
- [ ] **Step 2: `SearchLibraryTool`:** search text = name + bodyPart + equipment + primaryMuscles (lowercased, joined); result string is just the names, comma separated, max 10. Update the tool description to say it searches name, body part, equipment or muscle.
- [ ] **Step 3: AboutView:** replace the RepDB link with `Link("Exercise data and media © Gym visual (gymvisual.com)", destination: URL(string: "https://gymvisual.com")!)`.
- [ ] **Step 4: `PlanWriter.removeMissingMoves()`:** fetch all `PlanEntry` and `MoveLevel`, delete each whose `exerciseID` has no `ExerciseLibrary.shared.find(id:)`, then `try? context.save()`. Skip entirely when `ExerciseLibrary.shared.exercises` is empty (so a missing library never wipes your data). Call it once from `MyApp.swift` at launch using a `ModelContext(container)`, not on every view appearance.
- [ ] **Step 5: README:** replace the RepDB steps with: unzip the dataset, run `python3 tools/build_library.py <dataset-folder>`, build. Mention the Gym visual licence (media 180x180, credit required, do not republish) and that `tools/overrides.json` fixes wrong categories/move types.
- [ ] **Step 6: Build** (may still depend on Task 4 for image files).

---

### Task 4: Images and the animated GIF detail screen

**Files:**
- Modify: `gymthingy/Views/ExerciseImage.swift`, `gymthingy/Views/ExerciseDetailView.swift`
- Create: `gymthingy/Views/AnimatedGIF.swift`

**Interfaces:**
- Consumes: `Exercise.imageFile`, `Exercise.animationFile`, `ExerciseLibrary.shared.find(id:)`.
- Produces: `ExerciseImage(url:)` unchanged signature; `ExerciseThumbnail(exerciseID:)` unchanged signature but loads the jpg; `AnimatedGIF(url: URL?)` view.

- [ ] **Step 1: `ExerciseImage.swift`:** replace `imageURL(exerciseID:pose:)` with `static func mediaURL(_ fileName: String) -> URL?` that splits the name on its last `.` and calls `Bundle.main.url(forResource:withExtension:)`. `ExerciseThumbnail` looks up the exercise by ID and uses its `imageFile`. Keep the neutral placeholder while loading and the figure icon on failure/missing.
- [ ] **Step 2: `AnimatedGIF.swift`:** a `UIViewRepresentable` wrapping a `UIImageView` (`contentMode = .scaleAspectFit`). Decode in a background `Task` with ImageIO: `CGImageSourceCreateWithURL`, read each frame's `kCGImagePropertyGIFDictionary` delay (`UnclampedDelayTime`, fall back to `DelayTime`, minimum 0.02s), build `UIImage.animatedImage(with: frames, duration: totalDelay)`, then set it with `DispatchQueue.main.async` (no `@MainActor`). Cancel/ignore the result if the view's URL changed.
- [ ] **Step 3: `ExerciseDetailView`:** replace the start/peak HStack with one `AnimatedGIF(url: mediaURL(animationFile))` in the same `@ScaledMetric` height; if the GIF file is missing show `ExerciseImage(url: mediaURL(imageFile))`. Remove the Tips section. In About, show the description line removed and keep `LabeledContent("Muscles", …)` from `primaryMuscles` plus a new `LabeledContent("Equipment", value: exercise.equipment.prettyName)`. Update `ExerciseDetailViewModel.musclesText` to read the non-optional array.
- [ ] **Step 4: Full build** with the Global build command. Expected: `BUILD SUCCEEDED`, no remaining reference to the removed fields.

---

### Task 5: Simulator check

**Files:** none changed unless a bug is found.

- [ ] **Step 1: Delete the old app** from the simulator (`xcrun simctl uninstall 2B362043-F86B-4225-B238-D3D827D47D2A <bundle id>`) so the store starts clean, then install and launch the build.
- [ ] **Step 2: Check:** Library lists about 1,318 moves with jpg thumbnails and no difficulty label or filter; a detail screen plays the GIF on a loop; Calisthenics, Gym and Posture tabs each offer moves in the add-to-plan picker; adding a move to a day shows its card with a thumbnail; the Level stepper still changes the target; About shows the Gym visual credit; Chat `searchLibrary` answers with new names (if the on-device model is available).
- [ ] **Step 3: Report** anything not verified (real-device GIF smoothness, memory, Apple Intelligence).
