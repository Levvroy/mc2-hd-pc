#!/usr/bin/env python3
"""Explore the game's ARMv6 Mach-O binary. `func` needs: pip install capstone

  macho_xref.py extract <file.ipa> <exe>      take the binary out of the IPA
  macho_xref.py find <exe> <text>             search methods and symbols
  macho_xref.py func <exe> <name|0xaddress>   disassemble, with symbol names
  macho_xref.py xref <exe> <symbol|selector>  who uses this
  macho_xref.py missing <exe> <touchHLE src>  classes and C functions touchHLE lacks

C++ names come from the export table and are demangled with c++filt if it is
installed. Functions without a symbol are shown as the nearest symbol plus an
offset. With a large offset, that name does not own the code.
"""
import bisect
import glob
import os
import re
import shutil
import struct
import subprocess
import sys
import zipfile


class Bin:
    def __init__(self, path):
        with open(path, "rb") as f:
            self.d = d = f.read()
        if d[:4] != b"\xce\xfa\xed\xfe":
            sys.exit("not a thin 32-bit Mach-O")
        self.segs, self.secs, q = [], [], 28
        for _ in range(struct.unpack_from("<I", d, 16)[0]):
            c, l = struct.unpack_from("<2I", d, q)
            if c == 1:
                self.segs.append(struct.unpack_from("<4I", d, q + 24))
                for k in range(struct.unpack_from("<I", d, q + 48)[0]):
                    z = q + 56 + 68 * k
                    self.secs.append((d[z:z + 16].rstrip(b"\0").decode(),) + struct.unpack_from("<9I", d, z + 32))
            elif c == 2:
                self.so, self.ns, self.st, _ = struct.unpack_from("<4I", d, q + 8)
            elif c == 0xB:
                self.ind = struct.unpack_from("<I", d, q + 56)[0]
            elif c in (0x22, 0x80000022):
                self.bo, self.bs = struct.unpack_from("<2I", d, q + 16)
                self.eo = struct.unpack_from("<I", d, q + 40)[0]
            q += l
        self.text = next(s for s in self.secs if s[0] == "__text")
        self.syms = []
        for i in range(self.ns):
            t, v = d[self.so + 12 * i + 4], struct.unpack_from("<I", d, self.so + 12 * i + 8)[0]
            if t & 0xE0 == 0 and t & 0xE == 0xE and v:
                self.syms.append((v, self.symname(i)))
        self.exports()
        self.binds()
        self.objc()
        self.stubs = {}
        for x in self.secs:
            if x[7] & 255 == 8:
                for k in range(x[2] // x[9]):
                    self.stubs[x[1] + k * x[9]] = self.symname(struct.unpack_from("<I", d, self.ind + 4 * (x[8] + k))[0])
        self.syms = sorted(set(self.syms))
        self.refs()

    def off(self, a):
        for va, vs, fo, fs in self.segs:
            if va <= a < va + fs:
                return fo + a - va
        raise ValueError(hex(a))

    def u(self, a):
        return struct.unpack_from("<I", self.d, self.off(a))[0]

    def s(self, a):
        o = self.off(a)
        return self.d[o:self.d.index(b"\0", o)].decode("latin1")

    def symname(self, i):
        o = self.st + struct.unpack_from("<I", self.d, self.so + 12 * i)[0]
        return self.d[o:self.d.index(b"\0", o)].decode("latin1")

    def exports(self):
        """Walk the export trie: node = info size, info, child count, children."""
        d, found, todo = self.d, [], [(0, b"")]

        def ul(p):
            r = k = 0
            while True:
                b = d[p]
                p += 1
                r |= (b & 127) << k
                k += 7
                if b < 128:
                    return r, p

        while self.eo and todo:
            node, name = todo.pop()
            size, p = ul(self.eo + node)
            if size:
                _flags, q = ul(p)
                found.append((self.segs[1][0] + ul(q)[0], name.decode("latin1")))
            p += size
            for _ in range(d[p]):
                e = d.index(b"\0", p + 1)
                child, after = ul(e + 1)
                todo.append((child, name + d[p + 1:e]))
                p = after - 1
        names = [n for _, n in found]
        if names and shutil.which("c++filt"):
            # Mach-O adds an underscore to every name.
            names = subprocess.run(["c++filt", "-_"], input="\n".join(names), text=True,
                                   capture_output=True, check=True).stdout.splitlines()
        self.syms += [(a, n) for (a, _), n in zip(found, names)]

    def binds(self):
        d, p, end = self.d, self.bo, self.bo + self.bs
        self.bind, sg, of, n = {}, 0, 0, ""

        def ul():
            nonlocal p
            r = k = 0
            while True:
                b = d[p]
                p += 1
                r |= (b & 127) << k
                k += 7
                if b < 128:
                    return r

        def put():
            self.bind[self.segs[sg][0] + of] = n
        while p < end:
            b = d[p]
            p += 1
            o, im = b & 0xF0, b & 15
            if o in (0x20, 0x60):
                ul()
            elif o == 0x40:
                e = d.index(b"\0", p)
                n, p = d[p:e].decode(), e + 1
            elif o == 0x70:
                sg, of = im, ul()
            elif o == 0x80:
                of = (of + ul()) & 0xFFFFFFFF
            elif o == 0x90:
                put()
                of += 4
            elif o == 0xA0:
                put()
                of = (of + 4 + ul()) & 0xFFFFFFFF
            elif o == 0xB0:
                put()
                of += 4 + 4 * im
            elif o == 0xC0:
                c, k = ul(), ul()
                for _ in range(c):
                    put()
                    of += 4 + k

    def objc(self):
        self.cls = {}
        for x in self.secs:
            if x[0] != "__objc_classlist":
                continue
            for j in range(x[2] // 4):
                c = self.u(x[1] + 4 * j)
                for cc, g in ((c, "-"), (self.u(c), "+")):
                    ro = self.u(cc + 16) & ~3
                    nm = self.cls[c] = self.s(self.u(ro + 16))
                    ml = self.u(ro + 20)
                    if ml:
                        for m in range(self.u(ml + 4)):
                            e = ml + 8 + 12 * m
                            self.syms.append((self.u(e + 8), "%s[%s %s]" % (g, nm, self.s(self.u(e)))))

    def refs(self):
        """References by absolute address (ldr literal) and PC-relative ones (ldr literal + pc)."""
        self.ref, self.at = {}, {}
        a0, end, reg = self.text[1], self.text[1] + self.text[2], {}
        w = struct.unpack_from("<%dI" % (self.text[2] // 4), self.d, self.text[3])
        for i, x in enumerate(w):
            a, v = a0 + 4 * i, None
            if x & 0x0F7F0000 == 0x051F0000:
                l = a + 8 + (x & 0xFFF) * (1 if x & 0x800000 else -1)
                if a0 <= l < end and l % 4 == 0:
                    v = w[(l - a0) // 4]
                    reg[x >> 12 & 15] = (v, a)
            elif x & 0x0FFF0FF0 in (0x079F0000, 0x008F0000):
                r = x & 15
                if r in reg and a - reg[r][1] < 400:
                    v = (reg[r][0] + a + 8) & 0xFFFFFFFF
            elif x >> 24 & 15 in (10, 11):
                o = x & 0xFFFFFF
                v = a + 8 + 4 * (o - ((o >> 23) << 24))
                if v not in self.stubs and x >> 24 & 15 == 10:
                    v = None
            if v is not None:
                self.ref.setdefault(v, []).append(a)
                self.at[a] = v

    def near(self, a):
        i = bisect.bisect_right(self.syms, (a, "\xff")) - 1
        return "%s+0x%x" % (self.syms[i][1], a - self.syms[i][0]) if i >= 0 else hex(a)

    def note(self, v):
        if v in self.stubs:
            return self.stubs[v]
        if v in self.bind:
            return self.bind[v]
        if self.text[1] <= v < self.text[1] + self.text[2]:
            return self.near(v)
        try:
            p = self.u(v)
            if p in self.cls:
                return self.cls[p]
            t = self.s(p)
            if len(t) > 1 and t.isascii() and t.isprintable():
                return t[:70]
        except (ValueError, struct.error):
            pass
        try:
            t = self.s(v)
            return repr(t[:70]) if len(t) > 3 and t.isascii() and t.isprintable() else ""
        except ValueError:
            return ""


def cmd_func(b, name):
    from capstone import CS_ARCH_ARM, CS_MODE_ARM, Cs
    if name.startswith("0x"):
        i = bisect.bisect_right(b.syms, (int(name, 16), "\xff")) - 1
    else:
        i = next((k for k, x in enumerate(b.syms) if name in x[1]), None)
        if i is None:
            sys.exit("not found")
    a = b.syms[i][0]
    e = min(b.syms[i + 1][0] if i + 1 < len(b.syms) else a + 0x800, a + 0x800)
    print("%s @ %#x (the end is a guess, at most 0x800 bytes)" % (b.syms[i][1], a))
    md = Cs(CS_ARCH_ARM, CS_MODE_ARM)
    md.skipdata = True
    for x in md.disasm(b.d[b.off(a):b.off(a) + e - a], a):
        v = b.at.get(x.address)
        print("%x  %-6s %s%s" % (x.address, x.mnemonic, x.op_str, "" if v is None else "   ; %x %s" % (v, b.note(v))))


def callers(b, vals):
    return sorted({b.near(r) for v in vals for r in b.ref.get(v, [])})


def cmd_xref(b, name):
    vals = [a for a, n in b.bind.items() if n in (name, "_" + name, "_OBJC_CLASS_$_" + name)]
    vals += [a for a, n in b.stubs.items() if n in (name, "_" + name)]
    vals += [a for a, n in b.syms if n == name]
    for sec in b.secs:
        if sec[0] == "__objc_selrefs":
            vals += [a for a in range(sec[1], sec[1] + sec[2], 4) if b.s(b.u(a)) == name]
    out = callers(b, vals)
    print("\n".join(out) or "no direct references")


def cmd_missing(b, src):
    exp, cls = set(), set()
    for f in glob.glob(os.path.join(src, "src", "**", "*.rs"), recursive=True):
        with open(f, encoding="utf-8", errors="replace") as h:
            t = h.read()
        exp |= {"_" + m for m in re.findall(r'export_c_func(?:_aliased)?!\(\s*"?([\w$]+)', t)}
        exp |= set(re.findall(r'"(_[\w$]+)"', t))
        cls |= set(re.findall(r"@implementation (\w+)", t))
    if not exp:
        sys.exit("not a touchHLE source folder")
    print("# Classes")
    for c in sorted({n[14:] for n in b.bind.values() if n.startswith("_OBJC_CLASS_$_")} - cls):
        print(c, "<-", callers(b, [a for a, n in b.bind.items() if n == "_OBJC_CLASS_$_" + c])[:5])
    print("# C functions (including those in the libstdc++ and libgcc that come with touchHLE)")
    for n in sorted(set(b.stubs.values()) - exp):
        if not n.startswith(("__Z", "___", "__U")):
            print(n, "<-", callers(b, [a for a, m in b.stubs.items() if m == n])[:4])


def main(a):
    if len(a) != 3 or a[0] not in ("extract", "find", "func", "xref", "missing"):
        print(__doc__)
        return 2
    if a[0] == "extract":
        with zipfile.ZipFile(a[1]) as z, open(a[2], "wb") as f:
            f.write(z.read("Payload/Sandstorm2.app/Sandstorm2"))
        return 0
    b = Bin(a[1])
    if a[0] == "find":
        for v, n in b.syms:
            if a[2].lower() in n.lower():
                print("%#x %s" % (v, n))
    else:
        {"func": cmd_func, "xref": cmd_xref, "missing": cmd_missing}[a[0]](b, a[2])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
