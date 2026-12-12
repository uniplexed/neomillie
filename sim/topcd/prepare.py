# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Fills the run directory of sim/topcd: fx68k's microcode, read by name, the CD's test ROM set and two discs, and
the first disc twice more as .mlcd. mlzl: group 0 (sectors 0 to 15) stored raw, group 1 an LZMA stream of two legs.
mlzr: group 1 stored raw. Sector 16, which the program reads, is the first disc's in both; sectors 17 to 31 differ.
data_end.txt: the byte offset in the .mlcd where the audio blocks start."""
import pathlib
import random
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
sys.dont_write_bytecode = True
from cdconv import mlcd  # noqa: E402

SECTOR = 2352
run = pathlib.Path(sys.argv[1])
for name in ("microrom.mem", "nanorom.mem"):
    shutil.copy(ROOT / "upstream/NeoGeo_MiSTer/rtl/cpu/FX68K" / name, run / name)
# The bench's host reads a card path below this directory. The second disc's CUE is longer, as its BIN's name is:
# a mount with the size of the first reads it short
for folder, options in (("disc", []), ("other 'disc', 2", ["--spaces", "--salt", "165"])):
    subprocess.run([sys.executable, str(ROOT / "tools/make_test_disc.py"), str(run / "Assets/ngcd/common" / folder), *options], check=True)

def noise(sectors, rng):
    """The user bytes of these sectors random: they do not compress."""
    for s in sectors:
        data[s * SECTOR + 16:s * SECTOR + 2064] = rng.randbytes(2048)


common = run / "Assets/ngcd/common"
for folder in ("mlzl", "mlzr"):
    data = bytearray((common / "disc/disc.bin").read_bytes())
    rng = random.Random(21)
    if folder == "mlzl":
        noise(range(16), rng)
        # 374 blocks of noise among 106 of one value: a stream over one leg and under the limit, as sim/cdmlz's
        blocks = [rng.randbytes(64) if i < 374 else bytes([rng.randrange(4)]) * 64 for i in range(480)]
        rng.shuffle(blocks)
        for k, s in enumerate(range(17, 32)):
            data[s * SECTOR + 16:s * SECTOR + 2064] = b"".join(blocks[32 * k:32 * k + 32])
    else:
        noise(range(17, 32), rng)
    out = common / folder
    out.mkdir(parents=True, exist_ok=True)
    (out / "plain.bin").write_bytes(data)
    mlcd.write(out / "plain.bin", 32, out / "disc.mlcd")
    (out / "disc.cue").write_bytes((common / "disc/disc.cue").read_bytes().replace(b'"disc.bin"', b'"disc.mlcd"'))

    f = (out / "disc.mlcd").read_bytes()
    ix = int.from_bytes(f[8:12], "big")
    entry = lambda lba: int.from_bytes(f[ix + 4 * lba:ix + 4 * lba + 4], "big")
    kind, off = [entry(s) >> 30 for s in (0, 16)], [entry(s) & (1 << 30) - 1 for s in (0, 16, 34)]
    (out / "data_end.txt").write_text(f"{off[2]:x}\n")
    if folder == "mlzl":
        assert kind == [mlcd.Z_RAW, mlcd.Z_LZMA], kind
        assert 24000 < off[2] - off[1] <= mlcd.LZMA_MAX, off[2] - off[1]
        print(f"mlzl: group 1 is a stream of {off[2] - off[1]} bytes")
    else:
        assert kind[1] == mlcd.Z_RAW, kind

sys.exit(subprocess.run([sys.executable, str(ROOT / "tools/make_test_roms.py"), "--cd", str(run)]).returncode)
