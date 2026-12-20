#!/usr/bin/env python3
"""Turns the raw Gym visual dataset into the app's exercises.json plus a flat media folder.

Usage: python3 tools/build_library.py <dataset-folder>
Wrong category or move type? Add an entry to tools/overrides.json, then run this again.
"""
import json, random, re, shutil, sys
from pathlib import Path

repo = Path(__file__).resolve().parent.parent
resources = repo / "gymthingy" / "Resources"
dataset = Path(sys.argv[1])

WEIGHTED_EQUIPMENT = {
    "barbell", "ez barbell", "olympic barbell", "trap bar", "dumbbell", "cable",
    "leverage machine", "smith machine", "sled machine", "kettlebell", "weighted",
    "hammer", "tire", "medicine ball", "rope",
}
POSTURE_NAME = re.compile(r"\b(stretch|pose|mobility)\b", re.I)  # whole words, so "outstretched" does not match
POSTURE_EQUIPMENT = {"body weight", "band", "resistance band", "roller", "stability ball", "rope", "assisted"}
GYM_EXTRA_EQUIPMENT = {"band", "resistance band"}
CALISTHENICS_EQUIPMENT = {"body weight", "assisted", "stability ball", "bosu ball", "wheel roller", "roller"}
TIMED_NAME_WORDS = ("hold", "plank", "stretch", "pose", "wall sit")


def clean_name(name):
    name = re.sub(r"\s*\((male|female)\)", "", name, flags=re.I).strip()
    return name[:1].upper() + name[1:]


def move_type(name, equipment, body_part):
    lower = name.lower()
    if body_part == "cardio" or any(word in lower for word in TIMED_NAME_WORDS):
        return "timed"
    return "weighted" if equipment in WEIGHTED_EQUIPMENT else "reps"


def categories(name, equipment, body_part, target, kind):
    if POSTURE_NAME.search(name) and equipment in POSTURE_EQUIPMENT:
        return ["posture"]
    if body_part == "neck" and equipment in POSTURE_EQUIPMENT:
        return ["posture"]
    if body_part == "cardio" and equipment != "body weight":
        return []  # cardio machines and jump rope stay Library-only
    if equipment in WEIGHTED_EQUIPMENT or equipment in GYM_EXTRA_EQUIPMENT:
        return ["gym"]
    if equipment in CALISTHENICS_EQUIPMENT:
        return ["calisthenics"]
    return []


raw = json.loads((dataset / "data" / "exercises.json").read_text())
overrides = json.loads((repo / "tools" / "overrides.json").read_text())
muscle_labels = json.loads((repo / "tools" / "muscle_labels.json").read_text())  # merges duplicate muscle labels

# Start clean so no old RepDB file is bundled.
(resources / "exercises.json").unlink(missing_ok=True)
shutil.rmtree(resources / "images", ignore_errors=True)
shutil.rmtree(resources / "media", ignore_errors=True)
(resources / "media").mkdir(parents=True)

exercises, seen_names, dropped, missing_media = [], set(), [], 0
for item in raw:
    name = clean_name(item["name"])
    if name.lower() in seen_names:
        dropped.append(f'{name} ({item["id"]})')
        continue
    seen_names.add(name.lower())

    equipment, body_part, target = item["equipment"], item["body_part"], item["target"]
    muscles = []
    for muscle in [target] + item.get("secondary_muscles", []):
        muscle = muscle_labels.get(muscle, muscle)
        if muscle not in muscles:
            muscles.append(muscle)
    kind = move_type(name, equipment, body_part)

    move = {
        "id": item["id"],
        "name": name,
        "instructions": item["instruction_steps"]["en"],
        "equipment": equipment,
        "bodyPart": body_part,
        "primaryMuscles": muscles,
        "moveType": kind,
        "categories": categories(name, equipment, body_part, target, kind),
        "imageFile": Path(item["image"]).name,
        "animationFile": Path(item["gif_url"]).name,
    }
    move.update(overrides.get(item["id"], {}))

    image, gif = dataset / item["image"], dataset / item["gif_url"]
    if image.exists() and gif.exists():
        shutil.copy2(image, resources / "media" / move["imageFile"])
        shutil.copy2(gif, resources / "media" / move["animationFile"])
    else:
        missing_media += 1
    exercises.append(move)

(resources / "exercises.json").write_text(
    json.dumps({"exercises": exercises}, indent=1, ensure_ascii=False), encoding="utf-8")

print(f"records in: {len(raw)}, out: {len(exercises)}")
print(f"dropped duplicates ({len(dropped)}): {', '.join(dropped)}")
print(f"missing media: {missing_media}, empty instructions: {sum(1 for m in exercises if not m['instructions'])}")
for kind in ("calisthenics", "gym", "posture"):
    names = [m["name"] for m in exercises if kind in m["categories"]]
    print(f"{kind}: {len(names)}  e.g. {random.Random(1).sample(names, min(15, len(names)))}")
print(f"no category: {sum(1 for m in exercises if not m['categories'])}")
for kind in ("reps", "timed", "weighted"):
    print(f"moveType {kind}: {sum(1 for m in exercises if m['moveType'] == kind)}")
