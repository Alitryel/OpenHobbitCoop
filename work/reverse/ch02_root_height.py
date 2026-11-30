"""Preserve the native vertical hip track. Ground travel belongs to the game body."""
import json
import struct

import ch01_actors_export as rigs


def add_height_tracks(model, library):
    raw = model.read_bytes()
    size = struct.unpack_from('<I', raw, 12)[0]
    scene = rigs.Scene()
    scene.doc = json.loads(raw[20:20+size])
    scene.buf = bytearray(raw[28+size:])
    rest = scene.doc["nodes"][0]["translation"]
    changed = 0
    for clip in scene.doc["animations"]:
        target = {"node": 0, "path": "translation"}
        if any(ch["target"] == target for ch in clip["channels"]):
            continue
        _, count, _, translations = rigs.read_clip(library, clip["name"])
        keys = [(rest[0], v[1]*100*rigs.SCALE, rest[2]) for v in translations[0]]
        if max(abs(v[1] - rest[1]) for v in keys) < .0002:
            continue
        timeline = next((s["input"] for s in clip["samplers"]
                         if scene.doc["accessors"][s["input"]]["count"] == count), None)
        if timeline is None:
            timeline = scene.acc([(i/30,) for i in range(count)], "SCALAR", "f", True)
        output = scene.acc(keys, "VEC3", "f", True)
        clip["channels"].append({"sampler": len(clip["samplers"]), "target": target})
        clip["samplers"].append({"input": timeline, "output": output})
        changed += 1
    if changed:
        scene.save(model)
    return changed


if __name__ == "__main__":
    for model, library in [("char_leaper_bind", "WATERLEAPER"), ("wolf_bindpose", "WOLF")]:
        print(model, add_height_tracks(rigs.ROOT / "GodotPrototype/campaign/ch02_data/actors" / (model+".glb"),
                                      rigs.COMMON / "CHARACTERS" / (library+"ANIMS.CHARANIM")))

