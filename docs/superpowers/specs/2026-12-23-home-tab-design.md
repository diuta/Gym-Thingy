# Home tab, and posture on hold

Approved 2026-12-23.

**Intent.** Use the whole current dataset for training. Posture waits for its own data.

**Goals**
- Three tabs: Home, Chat, Library.
- Home has two native cards. Train shows today's plan and opens the current Train screen. Posture says "Will be updated later", is dimmed and cannot be tapped.
- All 1,316 moves can be added to Train. The 58 stretches get their own filter. The 10 cardio moves without a category count as Gym.
- Asked about a posture problem, the coach says posture is coming later and offers no moves.

**Non-goals.** New posture data, a rewrite of the problem lookup, changes to exercises.json.

**Constraints**
- Native SwiftUI components, system colors and fonts.
- Saved posture routines stay in the store, hidden. Nothing is deleted.
- The launch step that moved "posture" plan entries into routines must go, or it would take new stretches out of Train.

**Approaches**
1. Two cards on Home that open a screen. Picked: it is what was asked for and keeps the purposes apart.
2. Train and Posture sections directly on Home. Rejected: one long mixed screen.
3. A plain list with two rows. Less code, but cards were asked for.

**Left to the builder.** Card spacing and the wording of the coach's reply.
