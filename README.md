# gymthingy

A workout planner for iPhone. Plan moves by weekday in Train, browse an exercise library, and chat with an on-device assistant that can add moves to your plan.

## Requirements
- iOS 26, Xcode 27

## Exercise data
The exercise library is built from the Gym visual exercises dataset (`exercises-dataset-main`):
1. Unzip the dataset.
2. Run `python3 tools/build_library.py <path-to-unzipped-folder>`. It writes `gymthingy/Resources/exercises.json` and `gymthingy/Resources/media/` (thumbnails and GIFs).
3. Build the app.

A wrong category or move type? Add the move's id to `tools/overrides.json` (keys: `name`, `moveType`, `categories`) and run the script again.

The images and GIFs are not covered by an open license. The dataset's `NOTICE.md` says a copy of the dataset is not a license to use them.
The exercise media is © Gym visual (gymvisual.com), fixed at 180×180, and the credit must stay in the About sheet. Check their terms before using it anywhere else.

Without the data the Library tab shows "Library data missing".
