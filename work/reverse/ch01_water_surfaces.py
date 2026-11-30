"""Export the two CH01 Water objects which the original actually renders."""
import json
import struct
from pathlib import Path
from ch01_world_export import CACHE, OUT, LEVEL, slug, texture_png


def export_water_surfaces():
    ponds = []
    for filename in ("MILL_POND_HIGH", "PLAYGROUND_HIGH"):
        sections = json.loads((CACHE/"layers"/(filename+".EXPORT.json")).read_text("cp1252"))
        for section in sections:
            if section["name"] != "Water":
                continue
            for row in section["rows"]:
                if not row["bRender:d"]:
                    continue
                reflection = row["RefTexture:s"].lower()
                texture_png(reflection)
                ponds.append({
                    "guid": row["GUID:s"], "name": row["Name:s"], "p": row["Pos:fff"],
                    "yaw": row["Orient:fff"][1], "half": row["HalfDimensions:fff"],
                    "height": row["Height:ffffffffff"][0], "quad": row["QuadSize:f"],
                    "density": row["UVDensity:f"], "normal": row["NormalEx:f"],
                    "alpha": [row["MinAlpha:d"], row["MaxAlpha:d"]],
                    "reflection": reflection, "tint": row["Tint:dddd"],
                    "waves": [[row[f"Wave{i}{key}:f"] for key in ("Amp","Ang","Len","Time")] for i in range(4)],
                })
    (OUT/"pond_surfaces.json").write_text(json.dumps(ponds, separators=(",",":")), "utf8")


    export_stream_materials()


def export_stream_materials():
    # The PC v1004 material has two copies of its linear UV track followed by
    # fixed-size texture name slots, including the independent opacity map.
    path = LEVEL/"HTOWN01_WATER01.RGEOM"
    raw = path.read_bytes()
    materials = {}
    material_file = (CACHE/"HTOWN01_WATER01.mtl").read_text("ascii")
    for line in material_file.splitlines():
        if line.startswith("newmtl "):
            name = line[7:]
            start = raw.index(name.replace("_"," ").encode()+bytes(1))
        elif line.startswith("map_Kd "):
            diffuse = Path(line[7:]).name
            first = raw.index(diffuse.encode()+bytes(1),start)
            track = list(struct.iter_unpack("<2f",raw[start+2568:first]))
            frames = len(track)//2
            assert frames > 1 and track[frames:] == track[:frames], name
            delta = [(b-a)*30/(frames-1) for a,b in zip(track[0],track[frames-1])]
            second = raw[first+256:first+512].partition(bytes(1))[0]
            mask = second.decode("ascii").lower() if second.lower().endswith(b".xbmp") else ""
            if mask: texture_png(mask)
            materials[name] = {"rate":delta, "mask":slug(Path(mask).stem) if mask else "",
                               "alpha":struct.unpack_from("<f",raw,start+312)[0]/255,
                               "order":struct.unpack_from("<I",raw,start+264)[0]}
    (OUT/"stream_materials.json").write_text(json.dumps(materials,separators=(",",":")), "utf8")


if __name__ == "__main__":
    export_water_surfaces()
