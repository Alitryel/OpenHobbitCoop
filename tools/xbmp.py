"""Decode top-level textures in the PC XBMP formats used by the local importer."""
from pathlib import Path
import struct
from PIL import Image


def read_xbmp(path: Path) -> Image.Image:
    data = path.read_bytes()
    if len(data) < 32:
        raise ValueError(f"{path.name}: incomplete XBMP header")
    size, palette, width, height, pitch, _, mips, kind = struct.unpack_from("<8I", data)
    if palette or not 0 < width <= 8192 or not 0 < height <= 8192 or width != pitch:
        raise ValueError(f"{path.name}: unsupported PC bitmap layout")
    if len(data) < 32 + size:
        raise ValueError(f"{path.name}: incomplete image payload")
    offset = 32
    if mips:
        image_offset, mip_w, mip_h = struct.unpack_from("<IHH", data, 32)
        if (mip_w, mip_h) != (width, height) or image_offset < 8 * (mips + 1):
            raise ValueError(f"{path.name}: invalid first mipmap")
        offset += image_offset
    payload = data[offset:32 + size]
    if kind == 78:  # DXT3 blocks, explicit alpha
        return Image.frombytes("RGBA", (width, height), payload, "bcn", (2, "DXT3"))
    if kind == 3:
        return Image.frombytes("RGBA", (width, height), payload, "raw", "BGRA")
    raise ValueError(f"{path.name}: unsupported XBMP pixel format {kind}")
