"""Pack native Hobbiton trunk shadow UVs into one atlas without splitting the meshes."""
from pathlib import Path
import math
import re
import struct

from PIL import Image, ImageOps

TRUNKS = {"htown01_treea", "inst_htown_appletree", "inst_htown_appletree_lod2",
          "inst_htown_treeb_lod2", "inst_htown_treec_lod1"}
MASKS = ("trunkshadb", "rootshadsb", "limbshadb", "appletrnkshad")
TILE, GAP = 128, 4


def bake_masks(exporter):
    tile_size = TILE + GAP * 2
    atlas = Image.new("L", (tile_size * 2, tile_size * 2))
    for slot, mask in enumerate((*MASKS, "treegrassblend")):
        key = f"lvl_htown_{mask}_mip0[m].xbmp"
        dds = exporter.CACHE / (exporter.slug(Path(key).stem) + ".dds")
        exporter.convert("xbmpconverter.exe", [str(exporter.SOURCE[key]), str(dds)], exporter.CACHE)
        im = Image.open(dds).convert("L")
        if slot == len(MASKS):
            im.save(exporter.OUT / "textures/tree_root_blend.png")
            continue
        tile = im.resize((TILE, TILE), Image.Resampling.BILINEAR)
        # Copy edge texels into the gutters to isolate adjoining mip chains.
        block = ImageOps.expand(tile, GAP)
        for y in range(tile_size):
            for x in range(tile_size):
                if GAP <= x < TILE + GAP and GAP <= y < TILE + GAP: continue
                block.putpixel((x, y), tile.getpixel((min(TILE-1,max(0,x-GAP)),min(TILE-1,max(0,y-GAP)))))
        atlas.paste(block, (tile_size * (slot % 2), tile_size * (slot // 2)))
    atlas.save(exporter.OUT / "textures/tree_shade_atlas.png")


def channels(path, cache, positions):
    data = path.read_bytes()
    names = [s[7:] for s in (cache / (path.stem + ".mtl")).read_text().splitlines() if s.startswith("newmtl ")]
    pages = []
    for stride in (40, 48):
        for match in re.finditer(re.escape(struct.pack("<3I", stride, 1, 0)), data):
            pos = match.start()
            size, = struct.unpack_from("<I", data, pos + 12)
            if size and size % stride == 0 and pos + 20 + size <= len(data):
                pages.append((pos + 20, size, stride))
    if len(pages) != len(names): raise ValueError(f"Unrecognized trunk buffers in {path}")
    result, blend = [], []
    width = (TILE + 2 * GAP) * 2
    for (start, size, stride), name in zip(sorted(pages), names):
        header = next(m.start() for m in re.finditer(re.escape(name.encode() + bytes(1)), data)
                      if data[m.start()+2564:m.start()+2568] == struct.pack("<I",1004))
        first = data.index(b"Lvl_Htown_Trunktile", header + 2564, header + 5000)
        slots = []
        while data[first:first+4].lower() == b"lvl_":
            slots.append(data[first:first+256].partition(bytes(1))[0].decode().lower())
            first += 256
        tile = next(i for i, mask in enumerate(MASKS) if mask in slots[-1])
        x = (tile % 2) * (TILE + 2*GAP) + GAP + 0.5
        y = (tile // 2) * (TILE + 2*GAP) + GAP + 0.5
        for v in struct.iter_unpack("<" + "f" * (stride // 4), data[start:start+size]):
            i = len(result)
            if math.dist([c*.017 for c in v[:3]], positions[i]) > 0.00002:
                raise ValueError(f"Tree positions disagree in {path}, vertex {i}")
            u, t = [min(1,max(0,c)) for c in v[8:10]]
            result.append(((x + u*(TILE-1)) / width, (y + t*(TILE-1)) / width))
            blend.append(v[10:12] if stride == 48 else (0, 0))
    if len(positions) != len(result): raise ValueError(f"Truncated tree geometry in {path}")
    return result, blend


if __name__ == '__main__':
    import ch01_world_export as exporter
    bake_masks(exporter)
    for key in sorted(TRUNKS):
        exporter.write_glb(exporter.SOURCE[key + ".rgeom"], [])
        print(key)
