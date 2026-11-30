"""The PC RGEOM used by Roast Mutton keeps texture slot names and a second UV
outside the geometry/material subset decoded into OBJ/MTL by HMCT."""
import math
import re
import struct

from ch01_world_export import SCALE


class NativeBlend:
    @staticmethod
    def candidate(key):
        return key.startswith(("rm_playsurface_final_", "lvl_roast_mutton_rock"))

    def __init__(self, path, material_pattern=rb"(RM_[A-Za-z_]+_mix|Lvl_roast_m_[A-Za-z_0-9]*bolders[A-Za-z0-9_]*)\x00"):
        self.path = path
        self.raw = path.read_bytes()
        self.layers = {}
        self.instanced = path.name.lower().startswith("lvl_roast_mutton_rock")
        expected = set()
        for material in re.finditer(material_pattern, self.raw):
            name = material[1].decode()
            expected.add(name)
            # A subset header can repeat a material name before its v1004 texture table.
            if self.raw[material.start()+2564:material.start()+2568] != struct.pack("<I", 1004):
                continue
            # Each material has two fixed-size 256-byte texture-name fields.
            images = []
            for relative in (2568, 2824):
                offset = material.start() + relative
                name_bytes = self.raw[offset:offset + 256].partition(b"\0")[0]
                if not name_bytes.lower().endswith(b".xbmp"):
                    raise ValueError(f"{path.name}: malformed texture in {name}")
                images.append(name_bytes.decode().lower())
            self.layers[name] = images
        if expected.difference(self.layers):
            raise ValueError(f"{path.name}: missing material texture table: {expected.difference(self.layers)}")

    def second_uvs(self, positions, first_uvs):
        output = []
        header = rb"(?:\x20|\x28|\x30)\x00{3}\x01\x00{7}"
        for match in re.finditer(header, self.raw):
            if len(output) == len(positions):
                break  # Remaining buffers belong to the collision model.
            offset = match.start()
            stride, _, _, length, _ = struct.unpack_from("<5I", self.raw, offset)
            end = offset + 20 + length
            if not length or length % stride or end > len(self.raw):
                continue
            vertex_format = "<" + "f" * (stride // 4)
            for vertex in struct.iter_unpack(vertex_format, self.raw[offset + 20:end]):
                i = len(output)
                if (i >= len(positions) or math.dist([p * SCALE for p in vertex[:3]], positions[i]) > 0.00001
                    or math.dist(vertex[6:8], first_uvs[i]) > 0.00001):
                    raise ValueError(f"{self.path.name}: vertex buffer and OBJ disagree at {i}")
                output.append(vertex[8:10] if stride >= 40 else vertex[6:8])
        if len(output) != len(positions):
            raise ValueError(f"{self.path.name}: missing second UVs")
        return output


def write_vertex_lighting(rows, path):
    from PIL import Image
    if not rows:
        return
    width = max(map(len, rows))
    image = Image.new("RGB", (width, len(rows)))
    for index, lights in enumerate(rows):
        line = Image.frombytes("RGB", (len(lights), 1), bytes(ch for value in lights for ch in value[:3]))
        image.paste(line, (0, index))
    image.save(path)


def platform_hull(path):
    """Decode the original v2002 platform collision page, including tilted decks.
    Vertices are unsigned 16-bit world/model-local components relative to the
    section minimum. The stored bounding box includes a one-unit broad-phase margin.
    """
    data = path.read_bytes()
    header = data.rfind(struct.pack("<3I", 2002, 1, 0))
    page = len(data) - 128
    counts = struct.unpack_from("<4I", data, page)
    if header < 0 or counts != (12, 12, 8, 112):
        raise ValueError(f"{path.name}: expected the retail 12-triangle collision hull")
    origin = struct.unpack_from("<3f", data, header+36)
    quantization = struct.unpack_from("<3f", data, header+48)
    corners = struct.iter_unpack("<3H", data[page+52:page+100])
    return [[round((origin[j]+v*quantization[j])*SCALE,7) for j,v in enumerate(corner)] for corner in corners]
