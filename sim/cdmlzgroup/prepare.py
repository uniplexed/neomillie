# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Fills the run directory of sim/cdmlzgroup. For each vector, name_in.hex is the group's stream as cd_host's bank holds it,
a 32-bit word a line, the stream's byte 4w in bits 31:24, zero-padded to two legs (8,192 words); name_out.hex is the
chunk expected in the ring, 18,816 words of 16 bits. sizes.txt has, in this order, the stream bytes the decoder reads
for zeros, text, two_legs, edge, over and third_leg (tools/millielz_model.py's decode: a library's stream may end with bytes
no decoder needs, and a second leg is asked for exactly when that count passes 16,384), then the lengths of s_code.hex
and s_stream.hex, a byte a line: mixed bytes and the stream the hardware codes them to."""
import lzma
import pathlib
import random
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "tools"))
import millielz_model as m  # noqa: E402
from cdconv import mlcd  # noqa: E402

run = pathlib.Path(sys.argv[1])
N = mlcd.GROUP_BYTES
LEG = 16384


def pc(data):
    return lzma.compress(data, format=lzma.FORMAT_RAW, filters=mlcd.FILTERS_PC)


def mix(seed, nrand):
    """A group's bytes: nrand random ones in blocks of 64, among runs that code to almost nothing."""
    r = random.Random(seed)
    blocks = [r.randbytes(64) if i < nrand // 64 else bytes([r.randrange(4)]) * 64 for i in range(N // 64 + 1)]
    r.shuffle(blocks)
    return (r.randbytes(nrand % 64) + b"".join(blocks))[:N]


def chunk(data):
    words = []
    for s in range(16):
        d = data[s * 2052:(s + 1) * 2052]
        words += [0] * 6 + [d[i] | d[i + 1] << 8 for i in range(0, 2052, 2)] + [0] * 144
    return words


sizes = []


def add(name, stream, data):
    """data None: a stream that is not one; no chunk is expected."""
    if data is not None:
        got, _ = m.decode(stream, N)
        assert got == data, name
        sizes.append(m.decode.read)
    pad = (stream + bytes(2 * LEG))[:2 * LEG]
    (run / f"{name}_in.hex").write_text("\n".join(pad[i:i + 4].hex() for i in range(0, 2 * LEG, 4)) + "\n")
    (run / f"{name}_out.hex").write_text("\n".join(f"{w:04x}" for w in chunk(data or bytes(N))) + "\n")


add("zeros", pc(bytes(N)), bytes(N))

line = b"".join(b"%04d NEO-GEO CD SYSTEM FILE %02d.PRG\r\n" % (i, i % 37) for i in range(60))
text = (line * (N // len(line) + 1))[:N]
assert len(pc(text)) < 4096
add("text", pc(text), text)

two = mix(3, 24000)       # close under LZMA_MAX: the slowest group a disc can hold
assert 24000 <= len(pc(two)) <= mlcd.LZMA_MAX, len(pc(two))
add("two_legs", pc(two), two)

# The leg's edge: streams a few bytes over one leg (2,000 tries at most around the random share that gives one leg),
# and of those the one whose decode reads nearest to 16,384 bytes from below (edge: no second leg) and from above (over)
lo, hi = 15000, 17000
while hi - lo > 1:
    mid = (lo + hi) // 2
    lo, hi = (mid, hi) if len(pc(mix(5, mid))) <= LEG else (lo, mid)
r = random.Random(11)
cand = {}
for _ in range(2000):
    d = mix(r.randrange(1 << 30), hi + r.randrange(-8, 9))
    s = pc(d)
    if LEG < len(s) <= LEG + 12:
        cand.setdefault(len(s), (s, d))
        if len(cand) == 12:
            break
reads = {}
for s, d in cand.values():
    m.decode(s, N)
    reads.setdefault(m.decode.read, (s, d))
edge, over = max(x for x in reads if x <= LEG), min(x for x in reads if x > LEG)
assert edge >= LEG - 4 and over <= LEG + 4, sorted(reads)
add("edge", *reads[edge])
add("over", *reads[over])

third = random.Random(9).randbytes(N)
assert len(pc(third)) > 2 * LEG
add("third_leg", pc(third), third)
assert sizes[0] <= LEG and sizes[1] <= LEG and LEG < sizes[2] <= 2 * LEG and sizes[5] > 2 * LEG, sizes

bad, _ = m.code_tokens(bytes(100), [0x61, (3, 50)])        # a match 50 back after one byte
add("bad_dist", bad, None)

code = mix(21, 2000)[:5000]
stream, _ = m.encode(code)
for name, data in (("s_code", code), ("s_stream", stream)):
    (run / f"{name}.hex").write_text("\n".join(f"{b:02x}" for b in data) + "\n")
(run / "sizes.txt").write_text(" ".join(str(x) for x in sizes + [len(code), len(stream)]) + "\n")
