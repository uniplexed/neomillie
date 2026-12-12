# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Fills the run directory of sim/cdmlz, all under Assets/ngcd/common/mlz. plain.bin: tools/make_test_disc.py
--data-sectors 520, with the user bytes of sectors 64 to 95 random (two groups that do not compress: stored raw) and
those of sectors 96 to 111 a mix whose stream is over one leg of 16,384 bytes, then 6 stereo sectors whose channels
differ and 3 noise sectors (audio stored raw). Data sectors 0-519, audio from 520: silence, sine and noise, so every
kind of .mlcd sector. Made from it by tools/cdconv/mlz.py: disc.mlcd; d513.mlcd, the same BIN with a data track of 513
sectors (a last group of one sector, and sectors 513 to 519 as audio); and bad.mlcd, disc.mlcd with group 2's stream
replaced by one whose first match points before the start and group 3's by one longer than two legs.
"""
import lzma
import math
import pathlib
import random
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from cdconv import mlcd as mlz_mod  # noqa: E402

run = pathlib.Path(sys.argv[1])
SECTOR = 2352

with tempfile.TemporaryDirectory() as d:
    subprocess.run([sys.executable, str(ROOT / "tools/make_test_disc.py"), d, "--data-sectors", "520"], check=True,
                   stdout=subprocess.DEVNULL)
    disc = (pathlib.Path(d) / "disc.bin").read_bytes()

mlz = run / "Assets" / "ngcd" / "common" / "mlz"
mlz.mkdir(parents=True, exist_ok=True)
rng = random.Random(7)
stereo = bytearray()        # 6 sectors whose channels differ: two tones and a random walk, coded in every stereo mode
walk = 0
for i in range(6 * 588):
    walk = max(-30000, min(30000, walk + rng.randrange(-900, 901)))
    left = round(12000 * math.sin(i / 9.0)) + (walk if i >= 4 * 588 else 0)
    right = round(7000 * math.sin(i / 23.0 + 1)) if i < 2 * 588 else left - round(300 * math.sin(i / 5.0))
    for v in (left, right):
        stereo += max(-32768, min(32767, v)).to_bytes(2, "little", signed=True)
data = bytearray(disc)
r2 = random.Random(21)
for sec in range(64, 96):
    data[sec * SECTOR + 16:sec * SECTOR + 2064] = r2.randbytes(2048)
blocks = [r2.randbytes(64) if i < 300 else bytes([r2.randrange(4)]) * 64 for i in range(512)]
r2.shuffle(blocks)
for k, sec in enumerate(range(96, 112)):
    data[sec * SECTOR + 16:sec * SECTOR + 2064] = b"".join(blocks[32 * k:32 * k + 32])
plain = bytes(data) + bytes(stereo) + bytes(rng.randrange(256) for _ in range(3 * SECTOR))
(mlz / "plain.bin").write_bytes(plain)
mlz_mod.write(mlz / "plain.bin", 520, mlz / "disc.mlcd")
mlz_mod.write(mlz / "plain.bin", 513, mlz / "d513.mlcd")

# The kinds the bench counts on, from the file
f = (mlz / "disc.mlcd").read_bytes()
ix = int.from_bytes(f[8:12], "big")
entry = [int.from_bytes(f[ix + 64 * g:ix + 64 * g + 4], "big") for g in range(33)]
kind, off = [e >> 30 for e in entry], [e & (1 << 30) - 1 for e in entry]
assert kind[4] == kind[5] == mlz_mod.Z_RAW and kind[6] == mlz_mod.Z_LZMA, kind
assert all(k == mlz_mod.Z_LZMA for g, k in enumerate(kind) if g not in (4, 5)), kind
assert 16384 + 256 < off[7] - off[6] <= mlz_mod.LZMA_MAX, off[7] - off[6]
assert off[3] - off[2] < 16384

sys.dont_write_bytecode = True
import millielz_model  # noqa: E402
stream, _ = millielz_model.code_tokens(bytes(100), [0x61, (3, 50)])      # a match 50 back after one byte
bad = bytearray(f[:off[2]] + stream + f[off[2] + len(stream):])
# and group 3 points at a stream of two legs and more, put after the file's end: random bytes, coded
long = lzma.compress(random.Random(9).randbytes(mlz_mod.GROUP_BYTES), format=lzma.FORMAT_RAW, filters=mlz_mod.FILTERS_PC)
assert len(long) > 32768
for sec in range(48, 64):
    bad[ix + 4 * sec:ix + 4 * sec + 4] = (mlz_mod.Z_LZMA << 30 | len(bad)).to_bytes(4, "big")
(mlz / "bad.mlcd").write_bytes(bytes(bad) + long + bytes(mlz_mod.TAIL))
