# Problem lookup for the chat coach (design)

Status: draft for approval. Nothing is built. Not committed (standing rule: no git commits unless asked).

## Intent

When a user describes a body problem ("im having major anterior pelvic tilt, what exercises help?"), the coach should
recommend moves based on the real muscles involved, not on words that happen to appear in move names.
The muscles come from a Wikipedia article about the problem, never from the AI's memory.
If the app has no data, the coach says so plainly and suggests nothing for that problem.

Why: the current word search only finds moves with "pelvic" or "tilt" in the name. Real fixes (glutes, core, hamstrings,
hip flexor stretches) are never found, and the on-device model invents or assumes the rest.

## Goals

- A problem in the message becomes two muscle lists: **strengthen** and **stretch**, taken from Wikipedia text.
- Those muscles filter the library, then the existing word search ranks the results using the leftover words.
- Never guess: no article, no muscles in the article, or no connection means a fixed "no data" reply.
- The muscles are whatever the article says (free text, no fixed list of muscles in the app). The only list the model may choose from is the library's own muscle labels, read from the data.
- If the library has no moves for a muscle the article names, the coach still tells the user that muscle needs work, then says the library has no exercise for it. It suggests no exercise from its own knowledge.
- Works with the on-device model only. No API key, no server, no cost.
- Each problem is looked up once. The result is saved on the phone and reused, including offline.

## Non-goals

- A hand-written problem table (removed by decision).
- A Search on/off button (removed by decision). The top bar keeps only New chat.
- Other sources (PubMed, paid search APIs), a server, or a cloud AI.
- Diagnosing or medical advice. The coach keeps "not medical advice" wording.
- Tests (standing rule). Verification is a device and simulator check plus a printed debug trace while building.

## Anti-goals (failure even if it "works")

- The AI adding a muscle that the article doesn't say.
- A confident exercise list for a problem the app has no data on.
- Sending the user's whole message, plan or any personal data off the phone.

## Constraints

- iOS 26 / Apple Foundation Models, SwiftUI, SwiftData, MVVM, no `@MainActor`, beginner-friendly names, ponytail rules.
- Network: HTTPS to `en.wikipedia.org` only, no key. Only the short problem phrase (e.g. "anterior pelvic tilt") is sent.
  The request must not carry any user detail in headers (generic `User-Agent: gymthingy`).
- The on-device model has a small context window (~4,000 tokens): article text is capped (about 3,500 characters).
- Wikipedia text is CC BY-SA 4.0: every answer that used it ends with `Source: Wikipedia, "<article title>"`.
- The simulator cannot reliably run the on-device model, so the AI steps are judged on a real iPhone.
- Black/white native UI. No new screens.

## Approaches considered

For how Search gets its data (the user chose A and then removed the table and the toggle):

| | A. App fetches Wikipedia, model reads it (chosen) | B. Model-called search tool | C. Paid search API |
|---|---|---|---|
| Predictable | Yes, fixed steps | No (earlier the model skipped a tool and invented a move) | Yes |
| Cost/setup | Free, no key | Free | Key must stay on a server, costs money |
| Coverage | Limited to Wikipedia | Same | Wider |
    git push --set-upstream origin V2
Decisions made with the user: Wikipedia only; no table; no toggle; the on-device model extracts the problem phrase;
no data means say so (no estimate, no model guess, no fallback to word search for that problem).

## Design

### When the lookup runs (and when it does not)

The lookup runs only when the first model call (ProblemReader) finds a problem phrase. Three layers decide:

1. **The model's job is narrow:** copy the phrase only if the user describes a body problem, pain, posture issue or imbalance
   (anterior pelvic tilt, rounded shoulders, forward head, knee valgus, tight hips). It returns none for goals ("bigger shoulders", "how to create abs", "lose belly fat"),
   body parts, muscles, equipment, exercise names, plan requests ("add plank to Monday") and chit-chat. The instructions list a few of each as examples.
2. **A guard from the library's own data (my call, no hardcoded list):** if the phrase is just a library body part, muscle label or move name
   ("shoulders", "abs", "push-up"), it is a goal, not a problem: skip the lookup, use the normal word search.
3. **The article check:** the top Wikipedia result's title must share a significant word with the phrase, so anatomy pages or unrelated pages are rejected (NO DATA).

Everything that skips the lookup behaves exactly like today's word search plus synonyms. Builder: test the reader with a mixed list of problems and goals on a real iPhone
and keep adding examples to its instructions until the split is reliable.

### Flow (per user message)

```
message
 1. ProblemReader (one-shot model call): problem phrase or none
     none  -> current behaviour (word search + synonyms), nothing else changes
     found -> 2
 2. ProblemCache: saved result for this phrase? yes -> step 5
 3. WikipediaLookup: search the phrase, take the top article, check it matches, fetch plain text (capped)
     network failure -> reply "Couldn't reach Wikipedia. Check your connection and try again." (not cached)
     no article / no match -> reply NO DATA (not cached)
 4. MuscleReader (one-shot model call): from the article text only, list the muscles to strengthen and to stretch, as written in the article
     each muscle is kept only if its exact words appear in the article text (see Verification of muscles)
     both lists empty -> reply NO DATA (not cached)
     then MuscleMatcher links each article muscle to library labels (see Matching article muscles to library labels); save everything to the cache
 5. Library filter + ranking (below), then the normal coach answer with the facts in the prompt
```

NO DATA reply (fixed text, shown without calling the coach model, in the chat as a coach message):
`I don't have the data I need to answer that problem. I only recommend moves when I can find which muscles are involved, and I couldn't for "<problem>".`

If the same message also asks for something else ("also add plank to Monday"), the app still shows the NO DATA reply first
for the problem, and the user can ask the other part again. (Builder: keep this simple, no splitting of messages.)

### New code (all small, in the existing MVVM layout)

- `Models/ProblemFacts.swift`: `struct ProblemFacts: Codable { problem, sourceTitle, strengthen: [ArticleMuscle], stretch: [ArticleMuscle] }` and
  `struct ArticleMuscle: Codable { name: String /* as the article writes it */, libraryLabels: [String] /* empty = no library moves */ }`.
  No fixed muscle list or enum in the app.
- `Models/MuscleMatcher.swift`: links an article muscle name to library labels (see the matching section).
- `Models/WikipediaLookup.swift`: `struct WikipediaLookup { func article(for problem: String) async throws -> (title: String, text: String)? }`
  Uses `URLSession`. Steps: (1) `action=query&list=search&srsearch=<problem>&srlimit=3&format=json`; (2) pick the first result whose
  title shares at least one significant word with the problem (words of 3+ letters, ignoring "the/and/of"); none -> returns nil;
  (3) `action=query&prop=extracts&explaintext=1&exchars=3500&titles=<title>&format=json` -> plain text. Timeout 8 seconds per request.
  Throws on network errors so the caller can tell "no data" from "no connection".
- `Models/ProblemCache.swift`: a small Codable dictionary `[normalizedProblem: ProblemFacts]` saved as one JSON file in
  Application Support (library-like data, not personal data, so not SwiftData). Only successful lookups are saved.
  Normalised key = lowercased, trimmed, single spaces.
- `ViewModels/ProblemLookup.swift` (the coordinator, MVVM view-model layer): `func facts(for problem: String) async -> LookupResult`
  where `LookupResult` is `.facts(ProblemFacts)`, `.noData`, `.offline`. Owns steps 2 to 4 and the two model calls.
  - ProblemReader: `@Generable struct ProblemMention { var problem: String? }` in a fresh `LanguageModelSession`
    with instructions like: "Copy the body problem, posture issue or condition named in the user's message as a short phrase (2 to 4 words).
    If there is none, leave it empty. Do not add anything that is not in the message." Any error (including the safety filter) -> treat as none.
  - MuscleReader: `@Generable struct MuscleReading { var strengthen: [String]; var stretch: [String] }` in a fresh session,
    prompt contains only the capped article text. Instructions: "strengthen = muscles the text says are weak, weakened, lengthened, or should be strengthened or trained;
    stretch = muscles the text says are tight, tightness, shortened, or should be stretched; copy each muscle's name exactly as the text writes it;
    use only what the text says; if it says nothing about a muscle, leave it out."
    (User decision: "tight" counts as stretch and "weak" counts as strengthen. Example, "Rounded shoulders" article: stretch = pectoralis minor;
    strengthen = lower trapezius, deep cervical flexor, pectoral muscle.)
    The source line shows where the advice came from; the article's advice can differ from usual trainer advice (that article says to strengthen the chest).
- `Models/ExerciseLibrary.swift`: new `func moves(forProblem facts: ProblemFacts, extraWords: String, perMuscle: Int = 3, limit: Int = 12) -> (strengthen: [Exercise], stretch: [Exercise])`.
- `ViewModels/ChatViewModel.swift`: `send` runs steps 1 to 5 before the main model call; `groundedPrompt` gets a "problem facts" block.
  The existing `refreshAvailability`, streaming and New chat code stay.

### Verification of muscles (the "never assume" guard)

After the model answers, each returned muscle string is kept only if it appears word for word (case-insensitive) in the article text.
Anything else is dropped, even if the model returned it. A muscle in both lists keeps the list where the article's wording puts it
(strengthen wins ties). No hardcoded word lists.

### Cleaning the library's muscle labels (in the data, not the app)

The library's labels repeat themselves (quads / quadriceps, abs / abdominals / core, delts / deltoids, traps / trapezius, lats / latissimus dorsi).
Fix this in the data source, not in app code:
- New data file `tools/muscle_labels.json`: `{ "quadriceps": "quads", "abdominals": "abs", "deltoids": "delts", ... }` (old label -> kept label).
- The existing `tools/build_library.py` applies it to each move's `primaryMuscles` while building `exercises.json` (a few lines, then removes duplicates, keeps order).
- Rebuild the library. The app code does not change for this. To fix a label later, edit the JSON file and rebuild.
- Merge only true synonyms; keep the more common label. Agreed mapping (the other 41 labels stay as they are):
  `quads -> quadriceps`, `abdominals -> abs`, `lower abs -> abs`, `deltoids -> delts`, `trapezius -> traps`, `latissimus dorsi -> lats`,
  `chest -> pectorals`, `inner thighs -> adductors`, `groin -> adductors`. 50 labels become 41.
  Not merged on purpose: `shoulders` (a region) vs `delts` (a muscle), `core` vs `abs`, `back` / `spine` / `lower back` / `upper back`, `soleus` vs `calves`,
  `rear deltoids`, `upper chest`.
- The synonym table in `Models/SearchSynonyms.swift` uses a few old labels ("quads", "abs" stays); update its words to the cleaned labels when building.

### Matching article muscles to library labels (MuscleMatcher)

The library labels are read from the loaded library at runtime (the distinct `primaryMuscles` values), so nothing is hardcoded in the app.
For each article muscle:
1. **Text match (automatic):** same number of words and each word has the same first five letters as the library label's word
   ("gluteus" ~ "glutes", "hamstring" ~ "hamstrings"). A match gives that label.
2. **Model translation (only for muscles step 1 could not match):** the article names a specific muscle ("pectoralis minor", "lower trapezius") while library labels
   are whole groups ("pectorals", "traps"). A one-shot model call is shown the article muscle name and the library's label list and must answer with the label(s) whose
   group contains that muscle, or none if it is not clearly part of any label. The answer is limited to the list. The answer is constrained to the list (guided generation with a dynamic schema,
   or a list in the prompt with the answer checked against it). Builder: prefer the constrained form.
   The coach shows the link so a loose match is visible, for example "pectoralis minor (library: pectorals)".
3. Still no label -> `libraryLabels` stays empty: the muscle needs work but the library has no moves for it.
The result is saved in the cache with the facts.

### Library filter and ranking (step 5)

- Strengthen candidates: moves whose `primaryMuscles` include any label in `strengthen[*].libraryLabels`, excluding stretches
  (name contains stretch/pose/mobility, or `moveType == timed` with a posture category).
- Stretch candidates: moves in category `posture` or whose name matches stretch/pose/mobility, whose muscles include any label in `stretch[*].libraryLabels`.
- Score: +3 if the label is the move's first listed muscle (the main target), +1 if it is a secondary one;
  plus the existing word-search score on the leftover words (the question minus the problem phrase's words, so "anterior pelvic tilt"
  words are removed; "at home", "dumbbell", "beginner" still count). Synonyms from `SearchSynonyms` apply to the leftover words only.
- Take the top `perMuscle` (3) per muscle, merge, cap at 12 per list.

### When the library has no moves for a muscle

Decision (user): stop at "none in the library". The coach may say which muscle needs work, but suggests no exercise for it.

- After step 5, every muscle in `strengthen` and `stretch` is sorted into: **has library moves** or **no library moves**
  (empty `libraryLabels`, or no move matched after filtering).
- The prompt carries both: `Library moves to strengthen: ...`, `Muscles with no library moves: deep neck flexors (strengthen), hip flexors (stretch)`.
- The coach says in plain words that those muscles need work and that the current library has no exercise for them.
  Example: "The article says the deep neck flexors need strengthening, but unfortunately the current library has no exercise for them."
- If no muscle has any library move: the coach names the muscles, says the library has no moves for them, and lists no exercises.
- The coach must not name any exercise for a muscle in the "no library moves" list, and must not add exercises from its own knowledge.

### Prompt and coach behaviour

For a found problem the grounded prompt carries:
`Problem: <phrase>. Source: Wikipedia "<title>". Muscles to strengthen (as the article writes them): ... Muscles to stretch: ... Library moves to strengthen: ... Library moves to stretch: ...`
The coach's instructions change: explain briefly which muscles the source says are involved, recommend the listed library moves,
give sets/reps/frequency advice for those moves, state the muscles with no library moves as described above, and end with the source line.
It must not name muscles that are not in the prompt and must not suggest exercises outside the listed library moves.
No problem found in the message -> today's prompt, unchanged.

### UI

- No new controls. The top bar stays New chat only.
- While looking up, the existing spinner row shows. (Builder may add the line "Looking it up..." if it helps.)
- About screen: one added line, `Problem lookups use Wikipedia (CC BY-SA).`

## Verification (no automated tests)

On a real iPhone with Apple Intelligence:
1. "im having major anterior pelvic tilt, best exercises in the library?" -> facts from "Pelvic tilt" (glutes, core, lower back to strengthen; hip flexors to stretch, named as the article writes them),
   library moves for each, a source line.
2. Ask the same again in airplane mode -> works (cache).
3. A new problem in airplane mode -> "Couldn't reach Wikipedia" message.
4. A problem whose article names a muscle the library has no moves for (for example deep neck flexors for forward head): the coach says it needs work and that the library has no exercise for it, and names no exercise.
5. An obscure problem with no article -> the fixed NO DATA reply, no exercises.
6. "show me chest exercises" -> unchanged word search, no lookup.
Before building the UI, print the extracted problem, the article title, the raw model reading and the kept muscles to the console for 6 to 8 problems
(rounded shoulders, forward head, knee valgus, lower back pain, flat feet, tight hamstrings) to see how often it ends in NO DATA.

## Left to the builder

- The contents of `tools/muscle_labels.json` and the text-match rule in MuscleMatcher (tune with the 6 to 8 sample problems).
- The title-match rule for the Wikipedia article.
- Exact instruction wording for the two model calls.
- Whether to count the title-match rule with plural/singular tolerance.
- Console tracing details.

## Risks

- Wikipedia may name muscles for only a minority of problems (APT does; others unknown). Many problems will end in NO DATA. That is the intended behaviour, but it may feel limiting.
- Wikipedia's treatment advice can differ from trainers' advice (the article lists "lower back" to strengthen for APT; many sources say stretch it).
- Three model/network steps before the answer: a few seconds the first time for a new problem; instant after (cache).
- The on-device safety filter can block the reader on health wording; that case is treated as "no problem found" and falls back to the normal word search, which could silently skip the lookup. Builder: log it during tuning.
- The model translation in MuscleMatcher decides which library label is "the same muscle", so an occasional wrong or missed match is possible
  (a missed match shows as "no library moves", a wrong one as an unrelated move). The sample-problem trace should show how often.
- The ProblemReader can misclassify a goal as a problem (or the reverse). Layer 2 above limits this, but not fully; tune with test messages.
- The small model may still misread the article; the word-in-text check limits but does not remove this.
