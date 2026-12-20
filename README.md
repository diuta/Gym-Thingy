# gymthingy

A workout planner for iPhone. Build a weekly plan of calisthenics, gym and posture moves, browse an exercise library, and chat with an on-device assistant that can add moves to your plan.

## Requirements
- iOS 26, Xcode 27

## Exercise data
The exercise library is not in the repo. Add the free RepDB dataset:
1. Copy `free.en.json` to `gymthingy/Resources/exercises.json`.
2. Copy the dataset's images into `gymthingy/Resources/`.

`gymthingy/Resources/` is git-ignored. Do not republish the data.
Exercise data and images are from RepDB and follow its license. Credit RepDB and check its terms before using the data anywhere else.

Without the data the Library tab shows "Library data missing".
