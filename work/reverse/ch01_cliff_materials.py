"""Bake one RGBA row per original cliff placement; RGB is lighting and A is the rock blend."""
import json
from pathlib import Path

from PIL import Image

CLIFFS = {f"inst_htown_cliffpiece{letter}" for letter in "abc"}


def bake(exporter, update_meshes=True):
    rows = []
    ids = {}
    for file in sorted((exporter.CACHE / "layers").glob("*.EXPORT.json")):
        groups = json.loads(file.read_bytes().decode("cp1252"))
        for group, following in zip(groups, groups[1:]):
            if group["name"] != "RigidInstance": continue
            obj = group["rows"][0]
            stem = Path(obj.get("GeometryResource:s", "")).stem.lower()
            if stem not in CLIFFS: continue
            if following["name"] != "VertColors": raise ValueError(f"No cliff colours for {obj}")
            colors = [r["Color:dddd"] for r in following["rows"]]
            guid = obj["GUID:s"]
            if guid in ids: raise ValueError(f"Duplicate {guid}")
            ids[guid] = len(rows)
            rows.append(colors)
    atlas = Image.new("RGBA", (max(map(len, rows)), len(rows)))
    for i, row in enumerate(rows):
        atlas.paste(Image.frombytes("RGBA", (len(row), 1), bytes(c for rgb in row for c in rgb)), (0, i))
    atlas.save(exporter.OUT / "textures/cliff_vertex_tints.png")
    (exporter.OUT / "cliff_light_rows.json").write_text(json.dumps(ids, separators=(",", ":")) + "\n")
    print(f"{len(rows)} cliff placements, {atlas.width} vertex columns")
    if not update_meshes: return
    for name in sorted(CLIFFS):
        file = exporter.SOURCE[name + ".rgeom"]
        raw = file.read_bytes().lower()
        assert b"lvl_htown_grass[d].xbmp" in raw and b"lvl_htown_rockwallb_mip0[d].xbmp" in raw
        exporter.write_glb(file, [])


if __name__ == "__main__":
    import ch01_world_export
    bake(ch01_world_export)
