"""Retain authored body motion for the dream battle; the controller owns floor travel."""
import json
import struct
from functools import lru_cache
from pathlib import Path

import ch01_actors_export as actors

# Gameplay runs are advanced on the map. Their signed vertical motion still
# belongs to the skeleton. A dying goblin also falls sideways from the contact.
GAMEPLAY = {"idle", "s_left", "s_right", "s_double", "s_jump", "death", "run", "runsword", "combatidle", "combatidlesword", "give_orders", "attack", "strongflinch", "backflinch", "forwardflinch"}


@lru_cache(None)
def positions(source, name):
    raw = actors.sections(source)["raw"]["joints"][0]
    bind = struct.unpack_from("<3f", bytes(raw), 40)
    _, _, _, translations = actors.read_clip(source, name)
    root = translations[0]
    return [[(v * 100 if name.lower() in ("death","ch00_cine02_bolg") or axis == 1 else bind[axis]) * actors.SCALE
             for axis, v in enumerate(key)] for key in root]


def retain_body_motion(model, source):
    raw = model.read_bytes()
    size = struct.unpack_from("<I", raw, 12)[0]
    gltf = actors.Scene()
    gltf.doc = json.loads(raw[20:20 + size])
    gltf.buf = bytearray(raw[28 + size:])
    changed = 0
    for animation in gltf.doc["animations"]:
        name = animation["name"]
        if name.lower() == "ch00_cine02_bolg":
            pose_source = actors.ROOT/"Levels/CH00_DREAMWORLD/CHAR_CRITTER_WARG_BOLG_BIND.ANIM"
        elif name.lower() in GAMEPLAY:
            pose_source = source
        else:
            continue
        channels = animation["channels"]
        if any(c["target"] == {"node": 0, "path": "translation"} for c in channels):
            continue
        values = positions(pose_source, name)
        timeline = next(s["input"] for s in animation["samplers"] if gltf.doc["accessors"][s["input"]]["count"] == len(values))
        output = gltf.acc(values, "VEC3", "f", True)
        channels.append({"sampler": len(animation["samplers"]), "target": {"node": 0, "path": "translation"}})
        animation["samplers"].append({"input": timeline, "output": output, "interpolation": "LINEAR"})
        changed += 1
    if changed:
        gltf.save(model)
    return changed


if __name__ == "__main__":
    import ch00_export as chapter
    data = json.loads((chapter.DEST / "source.json").read_text(encoding="utf8"))
    groups = {"WarDwarf": "WARDWARF", "WarHuman": "WARMANELF", "WarElf": "WARMANELF", "Goblin Bolg": "GOBBOLG"}
    for model, family in sorted({(r["model"], groups.get(r["type"], "GOBLIN")) for r in data["npcs"]}):
        asset = chapter.DEST / "actors" / (model + ".glb")
        print(asset.stem, retain_body_motion(asset, chapter.ROOT / "Common/CHARACTERS" / (family + "ANIMS.CHARANIM")))
