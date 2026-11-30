"""Preserve the PC pickup's separately mapped inner and outer triangles."""
from collections import defaultdict


def pickup_surfaces(groups, points, uv):
    output = {}
    for name, indices in groups.items():
        # UV seams duplicate vertices. The transparent hull is a connected
        # component sampling a small swatch; the visible centre uses the atlas.
        links = defaultdict(set)
        xyz = [tuple(round(x, 5) for x in p) for p in points]
        faces = [indices[i:i + 3] for i in range(0, len(indices), 3)]
        for face in faces:
            vertices = {xyz[v] for v in face}
            for v in vertices: links[v].update(vertices)
        component = {}
        for seed in links:
            if seed in component: continue
            component[seed] = seed
            todo = [seed]
            while todo:
                for v in links[todo.pop()]:
                    if v not in component:
                        component[v] = seed
                        todo.append(v)
        pieces = defaultdict(list)
        for face in faces:
            pieces[component[xyz[face[0]]]].extend(face)
        for piece in pieces.values():
            coords = [uv[i] for i in piece]
            spans = [max(a)-min(a) for a in zip(*coords)]
            role = 'shell' if max(spans) < 0.08 else 'core'
            output.setdefault(name+'|'+role, []).extend(piece)
    return output


def bake_reflections(exporter):
    """Record the PC type-10 map slots belonging to the textured geometry."""
    import json
    import struct
    from pathlib import Path

    result = {}
    converted = set()
    for geometry, material in (("health", "mushieSpec"), ("needlepickup", "needle"),
                               ("sugar", "sugar"), ("flour", "flour"), ("sausagepu", "flour")):
        key = geometry + ".rgeom"
        data = exporter.SOURCE[key].read_bytes()
        start = data.index(material.encode() + b"\0")
        assert struct.unpack_from("<I", data, start + 260)[0] == 10, key
        assert struct.unpack_from("<I", data, start + 2564)[0] == 1004, key
        names = []
        for i in (1, 2):  # diffuse is slot zero, already part of the mesh
            offset = start + 2568 + 256 * i
            name = data[offset:offset + 256].partition(b"\0")[0].decode().lower()
            assert name.endswith(("[m].xbmp", "[d].xbmp")[i - 1]), name
            if name not in converted:
                exporter.texture_png(name, retain_alpha=(i == 2))
                converted.add(name)
            names.append(exporter.slug(Path(name).stem))
        result[key] = names
    (exporter.OUT / "pickup_reflections.json").write_text(
        json.dumps(result, separators=(",", ":")), encoding="utf8")
