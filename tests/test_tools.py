"""Tests for tools/obfs.py that don't need the game.

  python3 -m unittest discover tests
"""
import lzma
import os
import struct
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools"))
import obfs  # noqa: E402


def pack(data):
    packer = lzma.LZMACompressor(lzma.FORMAT_RAW, filters=[obfs.LZMA_FILTER])
    return struct.pack("<Q", len(data)) + packer.compress(data) + packer.flush()


class Obfs(unittest.TestCase):
    def test_name_of_the_index(self):
        # The one file name that's known from the game itself.
        self.assertEqual(obfs.fletcher32(b"data/Res.array"), 643237184)

    def test_checksum_of_long_input_does_not_overflow(self):
        self.assertLess(obfs.fletcher32(b"\xff" * 5000), 1 << 32)

    def test_unpack(self):
        data = b"weapon" * 500 + bytes(range(256))
        self.assertEqual(obfs.unpack(pack(data)), data)

    def test_truncated_file_is_an_error(self):
        with self.assertRaises((ValueError, lzma.LZMAError)):
            obfs.unpack(pack(os.urandom(500))[:-200])

    def test_index(self):
        strings = [b"data/a.array", b"x", b"data/b.room", b""]
        data = struct.pack("<I", 2) + b"".join(struct.pack("<I", len(s)) + s for s in strings)
        self.assertEqual(obfs.parse_index(data), ["data/a.array", "data/b.room"])


if __name__ == "__main__":
    unittest.main()
