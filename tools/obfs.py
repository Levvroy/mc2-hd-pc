#!/usr/bin/env python3
"""Read the game's packed data files from an IPA. Needs only Python 3.

  obfs.py list <file.ipa> [text]             original names of the files
  obfs.py extract <file.ipa> <name> <out>    unpack one file

Files are stored as data/<number>.obfs (packed) or data/<number>.sobfs (plain).
The number is the Fletcher-32 checksum of the original path. A packed file is
its size as 8 bytes, then a raw LZMA stream (lc=3, lp=0, pb=2).

The original paths are listed in data/Res.array, which is packed as well.
"""
import lzma
import struct
import sys
import zipfile

DATA = "Payload/Sandstorm2.app/data/"
INDEX = "data/Res.array"
LZMA_FILTER = {"id": lzma.FILTER_LZMA1, "lc": 3, "lp": 0, "pb": 2, "dict_size": 1 << 24}


def fletcher32(data):
    """Fletcher-32 over bytes (not 16-bit words), as the game calculates it."""
    a = b = 0xFFFF
    for start in range(0, len(data), 360):
        for byte in data[start:start + 360]:
            a += byte
            b += a
        a = (a & 0xFFFF) + (a >> 16)
        b = (b & 0xFFFF) + (b >> 16)
    a = (a & 0xFFFF) + (a >> 16)
    b = (b & 0xFFFF) + (b >> 16)
    return b << 16 | a


def unpack(data):
    size = struct.unpack_from("<Q", data)[0]
    out = lzma.LZMADecompressor(lzma.FORMAT_RAW, filters=[LZMA_FILTER]).decompress(data[8:], size)
    if len(out) != size:
        raise ValueError("expected %d bytes, got %d" % (size, len(out)))
    return out


def parse_index(data):
    """Count, then pairs of strings, each with its length in front."""
    pos = 4

    def string():
        nonlocal pos
        length = struct.unpack_from("<I", data, pos)[0]
        pos += 4 + length
        return data[pos - length:pos].decode("latin1")

    return [(string(), string())[0] for _ in range(struct.unpack_from("<I", data)[0])]


class Archive:
    def __init__(self, path):
        self.zip = zipfile.ZipFile(path)
        self.stored = set(self.zip.namelist())

    def find(self, name):
        for extension in (".obfs", ".sobfs"):
            stored = DATA + str(fletcher32(name.encode("latin1"))) + extension
            if stored in self.stored:
                return stored
        return None

    def read(self, name):
        stored = self.find(name)
        if not stored:
            raise KeyError(name)
        data = self.zip.read(stored)
        return unpack(data) if stored.endswith(".obfs") else data

    def names(self):
        return parse_index(self.read(INDEX))


def main(args):
    if len(args) in (2, 3) and args[0] == "list":
        archive = Archive(args[1])
        for name in archive.names():
            stored = archive.find(name)
            if stored and (len(args) == 2 or args[2].lower() in name.lower()):
                print("%-28s %s" % (stored[len(DATA):], name))
        return 0
    if len(args) == 4 and args[0] == "extract":
        try:
            data = Archive(args[1]).read(args[2])
        except KeyError:
            sys.exit("not in this IPA: " + args[2])
        with open(args[3], "wb") as out:
            out.write(data)
        print(len(data), "bytes")
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
