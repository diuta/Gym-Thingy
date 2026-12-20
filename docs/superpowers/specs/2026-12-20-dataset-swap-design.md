# Dataset swap: RepDB to Gym visual exercises dataset (design)

Status: draft for approval. Not committed (standing rule: no git commits unless asked).

## Intent

Replace the whole exercise library (RepDB, 708 moves, `.webp` stills) with the
`exercises-dataset-main` set (1,324 moves, 180x180 `.jpg` thumbnail and animated `.gif` per move).
One source only, no mixing. The user wants more moves and a looping example on each move's detail screen.
This also brings back the "video example" idea from the first brief, as a GIF.

## Goals

- Library, categories (Calisthenics / Gym / Posture), plan, ladder, detail screen and chat coach all run on the new data.
- The app reads one clean, app-shaped `exercises.json`. It never reads the raw dataset.
- The detail screen plays the move's GIF on a loop. Lists and cards show the static `.jpg`.
- The conversion is repeatable and its output can be checked before it ships.

## Non-goals

- Keeping old saved plans or levels (only 71 of 708 names match, IDs change).
- Multi-language instructions (English only; the source has 10 languages).
- Converting GIF to video, hosting media on a server, or lazy download.
- New features, new tabs, logging.
- Tests (standing rule: no testing for now). The script prints a report instead (see Verification).

## Anti-goals

- The app must not guess categories or difficulty at launch. All derived fields are decided once, offline.
- A wrong guess must be fixable by editing one small file, not Swift code.
- Gym visual's media must not end up in git.

## Constraints

- Deployment target iOS 26.0. SwiftUI + SwiftData + MVVM. No `@MainActor`. Beginner-friendly names. Ponytail rules (smallest change that fully works).
- Black and white system styling, native controls.
- Media licence: images and GIFs are (c) Gym visual, fixed at 180x180, credit "(c) Gym visual - gymvisual.com" must show in the About sheet. Text and structure are MIT.
- App size grows by about 136 MB (125 MB GIFs + 11 MB jpgs, minus the old 1,231 webp files). Still under the 200 MB cellular download limit. The user accepted this.
- The Xcode folder is synchronized, so resources flatten into the bundle root. File names must be unique across jpg and gif (they are: `<id>-<mediaId>.jpg/.gif`).

## Approaches considered

| | A. Convert once, offline (chosen) | B. App derives fields from the raw file at launch | C. Import library into SwiftData |
|---|---|---|---|
| Rules live | In one script + one overrides file | In Swift, run on 1,324 moves each launch | In Swift + migration code |
| Checkable before shipping | Yes (report, diff of JSON) | No | No |
| Cost | A script to write and re-run | Cheapest now, hardest to fix later | Duplicates a read-only library into personal data |

Chosen: **A**. The user handed over the "how" ("best practice"), so this is my call. It also keeps the earlier rule:
bundled JSON is the library, SwiftData holds only personal data.

User decision: **GIFs ship in this swap** (not thumbnails-only).

## Design

### 1. Conversion script: `tools/build_library.py`

Python 3, standard library only. Usage: `python3 tools/build_library.py <dataset-folder>`.
It reads `<dataset>/data/exercises.json`, `tools/overrides.json`, and writes:

- `gymthingy/Resources/exercises.json` (the app's file)
- `gymthingy/Resources/media/<file>.jpg` and `<file>.gif` (copied from the dataset)
- a printed report (counts per category/moveType, dropped duplicates, moves in no category)

It first deletes the old RepDB `Resources/exercises.json` and `Resources/images/` so nothing stale is bundled.

### 2. App file shape

```json
{ "exercises": [ {
  "id": "0025",
  "name": "Barbell bench press",
  "instructions": ["Lie flat on a bench ...", "..."],
  "equipment": "barbell",
  "bodyPart": "chest",
  "primaryMuscles": ["pectorals", "triceps", "delts"],
  "moveType": "weighted",
  "categories": ["gym"],
  "imageFile": "0025-EIeI8Vf.jpg",
  "animationFile": "0025-EIeI8Vf.gif"
} ] }
```

`primaryMuscles` is the dataset's `target` first, then `secondary_muscles`, no duplicates.
`categories` is an array (possibly empty). `moveType` is `reps | timed | weighted`.

### 3. Derivation rules (decided in the script, editable via overrides)

- **id**: dataset `id`, unchanged. It is the permanent key for plans and levels.
- **name**: dataset name, remove ` (male)` / ` (female)`, capitalise the first letter. If two moves end up with the same name,
  keep the first and list the dropped one in the report. (6 duplicate names in the source, 33 gender tags.)
- **instructions**: `instruction_steps.en`.
- **moveType**:
  - `timed` if the name contains hold, plank, stretch, pose, wall sit, or body part is `cardio`;
  - else `weighted` if equipment is one of barbell, ez barbell, olympic barbell, trap bar, dumbbell, cable,
    leverage machine, smith machine, sled machine, kettlebell, weighted, hammer, tire, medicine ball, rope;
  - else `reps` (body weight, band, resistance band, assisted, stability ball, bosu ball, roller, wheel roller).
- **difficulty**: removed (user decision). No field, no Library filter, no row label. Every move starts at one fixed ladder level (`Ladder.startLevel = 2`); the user changes it with the Level stepper.
- **categories** (rule order, one category per move, first match wins):
  1. `posture`: name contains stretch/pose/mobility/rotation/hold, with equipment body weight/band/roller/stability ball;
     or target is spine / levator scapulae; or body part is neck. Excludes weighted equipment.
  2. `gym`: `moveType == weighted`.
  3. `calisthenics`: equipment body weight, and not matched above.
  4. otherwise `[]` (move still appears in the Library, just in no category tab).
- **Dropped fields**: description, tips, difficulty, force type, `isBodyweight`, tags, `ExerciseKind` category.

`tools/overrides.json`: `{ "<id>": { "moveType": "...", "categories": [...], "name": "..." } }`,
all keys optional. Starts empty (`{}`); the user or builder adds entries after reviewing the report.

### 4. App changes (MVVM, no `@MainActor`)

- `Models/Exercise.swift`: new `Decodable` shape matching section 2 (names are already camelCase, so no `CodingKeys`);
  remove `ForceType`, `ExerciseKind`, `isBodyweight`, `tags`, `tips`, `description`, `category`.
  Remove `Difficulty` and the `startLevel` switch. Keep `SafeEnum` for the new `MoveType` raw decoding with a safe fallback (`.reps`).
  `moveType` becomes a stored field, `isIn(_:)` becomes `categories.contains(chosenCategory.rawValue)`.
  Delete `PostureMoves.swift`.
- `Models/ExerciseLibrary.swift`: unchanged API (`find(id:)`, `find(name:)`). Names are now cleaned, so partial matching still works.
- `Views/ExerciseImage.swift`: replace the webp pose lookup. Static `.jpg` for thumbnails (`Bundle.main.url(forResource:withExtension:)`).
  Keep `ExerciseThumbnail` and its `@ScaledMetric` size.
- New `Views/AnimatedGIF.swift`: a small `UIViewRepresentable` around a `UIImageView` that loads the GIF with ImageIO
  (`CGImageSourceCreateWithURL`, build `UIImage.animatedImage(with:duration:)`) and loops. Loads off the main thread, then sets the image.
  Only the detail screen uses it. `AsyncImage` cannot animate GIFs, so this is needed.
- `Views/ExerciseDetailView.swift`: the two pose images become one animated GIF (same `@ScaledMetric` height), falling back to the jpg, then the figure icon.
  Remove the Tips section. About shows the muscles and equipment.
- `ViewModels/LibraryViewModel.swift` and `LibraryView.swift`: the difficulty filter is removed; the body-part filter stays. Row subtitle is just the body part.
- `ViewModels/PlanTools.swift`: `SearchLibraryTool` searches name, body part, equipment and muscles (no tags, and results no longer show difficulty).
- About sheet: credit changes from RepDB to "Exercise data and media (c) Gym visual - gymvisual.com".
- `README.md`: new dataset steps (run the script) and the licence note.
- `.gitignore`: `gymthingy/Resources/` stays ignored.

### 5. Saved data

Plans and levels from the old IDs are dropped. On launch, a one-time cleanup deletes `PlanEntry` and `MoveLevel`
rows whose `exerciseID` is not in the new library, so no card shows a missing move. No migration is attempted. The user chose a full swap
and the app is in early use.

## Verification (no automated tests, per the standing rule)

The script's report is the check. Expected: 1,324 in, ~1,318 out (name duplicates), counts per category,
every move has an existing jpg and gif, no move with an empty instructions list. Then run the app: Library loads with jpg thumbnails,
a detail screen plays its GIF, filters work, adding a move to a day works, chat `searchLibrary` returns the new names, Posture tab is not empty.

## Left to the builder

- Fine tuning the keyword lists so the report looks sensible (Posture should have a believable size; check a sample of 20 moves per category).
- GIF memory and speed in the detail view (180x180, one at a time; decode off the main thread).
- Exact About-sheet wording within the credit rule.

## Risks

- Category and moveType are heuristic guesses; some will be wrong until overrides are added.
- Posture coverage in this dataset is stretch-heavy and may lack classic posture drills (wall angel, bird dog). No fix in this swap.
- App size about 136 MB.
- If the saved SwiftData store has duplicates it could still fail to open (existing `@Attribute(.unique)` risk, unchanged).
