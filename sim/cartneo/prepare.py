# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Fills the run directory of sim/cartneo with synthetic games, never a real ROM.

g/, s/, z/: the regions P, S, M, V1, C of a game as Darksoft files (<name>.bin); g is the large one (P 256 KB, S 128 KB,
M 128 KB, V1 256 KB, C 512 KB), s the small one, z a small one with no S and no V1.
t/: the same games as .neo (big, small, zero), small cut short, a JSON, a 9 MB P, and one header with each limit
passed, built by tools/cart_convert.py, which is the reference of the byte order.
m/, k/, w/: games with data that compresses (m large, k small, w with a V2; V1 and V2 as one vroma0 in w/) as Darksoft
files, and t/m, t/k, t/w as .neo and .mlz with settings in the block; t/ also has the .mlz files that must be refused.
"""
import pathlib
import random
import struct
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from cartconv import formats as cc  # noqa: E402

run = pathlib.Path(sys.argv[1])
rnd = random.Random(2026)
KB = 1024


def game(name, sizes):
    d = run / name
    d.mkdir(parents=True, exist_ok=True)
    parts = {"V2": b""}
    for r, n in zip(("P", "S", "M", "V1", "C"), sizes):
        parts[r] = rnd.randbytes(n)
        (d / f"{r}.bin").write_bytes(parts[r])
    return parts


def write(name, data):
    p = run / "t" / name
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_bytes(data)


def header(sizes):
    h = bytearray(cc.HEADER)
    h[0:4] = b"NEO\x01"
    h[4:28] = struct.pack("<6I", *sizes)
    return bytes(h)


def text(n, period=3000):
    block = rnd.randbytes(period)
    return (block * (n // period + 1))[:n]


def mix(n):
    out = bytearray()
    while len(out) < n:
        k = rnd.randrange(1, 4)
        if k == 1:
            out += rnd.randbytes(rnd.randrange(1, 3000))
        elif k == 2:
            out += bytes(rnd.randrange(1, 4000))
        else:
            out += rnd.randbytes(rnd.randrange(3, 40)) * rnd.randrange(2, 60)
    return bytes(out[:n])


def packed(name, parts):
    """A game whose parts are given, as Darksoft files (V1 holds V1 and V2)."""
    d = run / name
    d.mkdir(parents=True, exist_ok=True)
    for r in ("P", "S", "M", "V1", "C"):
        data = parts.get(r, b"") + (parts.get("V2", b"") if r == "V1" else b"")
        (d / f"{r}.bin").write_bytes(data)
    return parts


SET = {0x30C: 1, 0x310: 0x200000, 0x314: 0x1FFFFF, 0x400: 1, 0x408: 1}      # nam1975's and kof99's, as the game list writes them
big = game("g", (256 * KB, 128 * KB, 128 * KB, 256 * KB, 512 * KB))
small = game("s", (8 * KB, 4 * KB, 4 * KB, 8 * KB, 16 * KB))
zero = game("z", (8 * KB, 0, 4 * KB, 0, 16 * KB))
write("big.neo", cc.neo_bytes(big, 0, "big"))
write("small.neo", cc.neo_bytes(small, 0, "small"))
write("zero.neo", cc.neo_bytes(zero, 0, "zero"))
write("big.mlz", cc.mlz_bytes(big, 0, "big", {}))
write("cut.neo", cc.neo_bytes(small, 0, "cut")[:-1000])
write("json.json", b'{"data":{"magic":"APF_VER_1","slots":[' + b" " * 200 + b"]}}")
# P of 9 MB, the largest the loader's window takes, and nothing else: 4 KB header, then P of zeros
write("p9.neo", header((9 * KB * KB, 0, 0, 0, 0, 0)) + bytes(9 * KB * KB))
m = packed("m", {"P": mix(300 * KB), "S": rnd.randbytes(64 * KB), "M": rnd.randbytes(32 * KB), "V1": text(400 * KB),
                 "V2": b"", "C": mix(600 * KB)})
k = packed("k", {"P": mix(20 * KB), "S": rnd.randbytes(4 * KB), "M": rnd.randbytes(4 * KB), "V1": text(24 * KB),
                 "V2": b"", "C": mix(48 * KB)})
w = packed("w", {"P": mix(8 * KB), "S": b"", "M": rnd.randbytes(4 * KB), "V1": text(16 * KB), "V2": text(12 * KB, 3000),
                 "C": mix(16 * KB)})
for n, g in (("m", m), ("k", k), ("w", w)):
    write(f"{n}.neo", cc.neo_bytes(g, 0, n, SET))
    write(f"{n}.mlz", cc.mlz_bytes(g, 0, n, SET))
write("k0.mlz", cc.mlz_bytes(k, 0, "k0", {}))
write("cutk.mlz", cc.mlz_bytes(k, 0, "cutk", SET)[:-1000])
km = bytearray(cc.mlz_bytes(k, 0, "junkk", SET))
km[4096:4096 + 600] = rnd.randbytes(600)          # P's stream is no stream
write("junkk.mlz", bytes(km))
nb = bytearray(cc.mlz_bytes(k, 0, "nob", SET))
nb[512:516] = bytes(4)
write("nob.mlz", bytes(nb))
sk = cc.mlz_bytes(k, 0, "sk", SET)
sizes = list(cc.struct.unpack_from("<6I", sk, 512 + 8))
assert sizes[0] < len(k["P"]) and sizes[5] < len(k["C"]) and sizes[3] < len(k["V1"]), sizes
# One byte-aligned word past each limit, in a header alone: the core must refuse before reading a region
for name, i, v in (("limp", 0, 0x900004), ("lims", 1, 0x80004), ("limm", 2, 0x80004), ("limv1", 3, 0x1000004),
                   ("limv2", 4, 0x1000004), ("limc", 5, 0x4000004)):
    s = [0] * 6
    s[i] = v
    write(f"{name}.neo", header(s))
# V1 and V2 together past 16 MB, each within its own limit; and the same as an .mlz, which also has to be refused
s = [0] * 6
s[3], s[4], s[0] = 0xC00000, 0x500000, 4
write("limv12.neo", header(s))
h = bytearray(header(s))
h[0:4] = b"MLZC"
h[512:516] = b"MLZ\x01"
h[520:544] = struct.pack("<6I", 100, 0, 0, 100, 0, 0)
h[544:552] = struct.pack("<2I", 0xFFFFFFFF, 0)
write("limv12.mlz", bytes(h))

# A .neo with no block, as another tool writes it: the header alone, with the NGH number, the sizes and the name. The core
# must take the settings from them as the converter does (cartconv.settings_for, the reference). q.txt lists each file and
# its registers.
import cartconv  # noqa: E402

M = KB * KB
ROWS = [(n, 2 * M, 0, b"") for n in (0x022, 0x050, 0x052, 0x047, 0x006, 0x257, 0x055, 0x266, 0x008, 0x3E7)]
ROWS += [(0x263, 2 * M, 512 * KB, b""), (0x263, 2 * M, 128 * KB, b""),
         (0x253, 9 * M, 0, b""), (0x253, 9 * M, 0, b"x" * 27 + b"A"), (0x253, 8 * M, 0, b""),
         (0x251, 9 * M, 0, b""), (0x251, 8 * M, 0, b""), (0x271, 9 * M, 0, b""), (0x271, 8 * M, 0, b""),
         (0x256, 9 * M, 0, b""), (0x256, 8 * M, 0, b""), (0x268, 8 * M, 0, b""), (0x268, 5 * M, 0, b""),
         (0x268, 9 * M, 0, b""), (0x269, 8 * M, 0, b""), (0x269, 8 * M, 0, b"x" * 15 + b"S"), (0x269, 9 * M, 0, b""),
         (0x242, 2 * M, 0, b""), (0, 2 * M, 0, b""),
         (0x253, 8 * M, 0, b"x" * 27 + b"A"), (0x256, 5 * M, 0, b""), (0x269, 9 * M, 0, b"x" * 15 + b"S"),
         (0x257, 9 * M, 0, b""), (0x257, 5 * M, 0, b""), (0x151, 9 * M, 0, b"")]
ROWS = [r + (4 * M, 0) for r in ROWS]                                   # V1, V2
ROWS += [(0x001, 2 * M, 0, b"", 2 * M, 0x180000), (0x001, 2 * M, 0, b"", M, M), (0x251, 9 * M, 0, b"", 4 * M, 3),
         (0x001, 2 * M, 0, b"", 0, M)]


def bare(ngh, p, s, name, v1, v2, block=None):
    h = bytearray(cc.header(b"NEO\x01", [p, s, 4, v1, v2, 4], None if block is None else [p, s, 4, v1, v2, 4], ngh,
                            "", block or {}))
    h[44:77] = name[:33].ljust(33, b"\0")
    return bytes(h)


lines = []
for i, (ngh, p, s, name, v1, v2) in enumerate(ROWS):
    parts = {"P": bytes(p), "S": bytes(s), "M": b"", "V1": bytes(v1), "V2": bytes(v2), "C": b""}
    want = cartconv.settings_for(cartconv.Game(parts, "zz", None, ngh, "", name[:33].ljust(33, b"\0")))[0] or {}
    write(f"q{i}.neo", bare(ngh, p, s, name, v1, v2))
    lines.append((f"/t/q{i}.neo", want))
write("qb.neo", bare(0x251, 9 * M, 0, b"", 4 * M, M, block={}))        # a block, even an empty one, wins
lines.append(("/t/qb.neo", {}))
for i, ngh in enumerate((0x266, 0x050)):        # no NGH number in the header: the core reads the one in P, at 0x108
    p = bytearray(1024)
    p[0x100:0x108] = b"EN-OEG\x00O"
    p[0x108:0x10A] = struct.pack("<H", ngh)
    parts = {"P": bytes(p), "S": b"", "M": b"", "V1": b"", "V2": b"", "C": b""}
    want = cartconv.settings_for(cartconv.Game(parts, "zz", None, 0, "", bytes(33)))[0]
    assert want, "the reference reads P's NGH number"
    write(f"qp{i}.neo", bytes(cc.header(b"NEO\x01", [1024, 0, 0, 0, 0, 0], None, 0, "", {})) + bytes(p))
    lines.append((f"/t/qp{i}.neo", want))
write("qr.neo", bytes(cc.header(b"NEO\x01", [1024, 0, 0x80004, 0, 0, 0], None, 0x266, "", {})))
lines.append(("/t/qr.neo", {}))                 # a refused file (M past its limit) writes nothing
assert sum(bool(w) for _, w in lines) >= 20, "the reference gives the rows their registers"
(run / "q.txt").write_text("".join(f"{f} {len(w)} " + " ".join(f"{k:x} {v:x}" for k, v in sorted(w.items())) + "\n"
                                   for f, w in lines), newline="\n")
