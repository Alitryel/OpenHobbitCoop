"""Exercise the local XBMP importer with synthetic, public-domain pixel blocks."""
from pathlib import Path
import struct
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from xbmp import read_xbmp


class BitmapImportTest(unittest.TestCase):
    def decode(self, header, payload):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "sample.xbmp"
            path.write_bytes(struct.pack("<8I", *header) + payload)
            return read_xbmp(path)

    def test_explicit_alpha_dxt3(self):
        # BC2 block: fully opaque alpha, first RGB565 color red, all indices zero.
        block = bytes.fromhex("ff ff ff ff ff ff ff ff 00 f8 00 00 00 00 00 00")
        image = self.decode((16, 0, 4, 4, 4, 3, 0, 78), block)
        self.assertEqual(image.tobytes(), bytes((255, 0, 0, 255)) * 16)

    def test_native_bgra(self):
        image = self.decode((4, 0, 1, 1, 1, 3, 0, 3), bytes((12, 34, 56, 78)))
        self.assertEqual(image.getpixel((0, 0)), (56, 34, 12, 78))

    def test_invalid_mip_dimensions(self):
        table = struct.pack("<IHHIHH", 16, 2, 4, 32, 2, 2)
        with self.assertRaisesRegex(ValueError, "first mipmap"):
            self.decode((48, 0, 4, 4, 4, 3, 1, 78), table + bytes(32))

    def test_truncated_payload(self):
        with self.assertRaisesRegex(ValueError, "incomplete image payload"):
            self.decode((16, 0, 4, 4, 4, 3, 0, 78), bytes(8))


if __name__ == "__main__":
    unittest.main()
