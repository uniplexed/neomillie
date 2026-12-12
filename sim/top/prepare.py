# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Fills the run directory of sim/top: fx68k's microcode, read by name, and the test ROM set."""
import pathlib
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
run = pathlib.Path(sys.argv[1])
for name in ("microrom.mem", "nanorom.mem"):
    shutil.copy(ROOT / "upstream/NeoGeo_MiSTer/rtl/cpu/FX68K" / name, run / name)
if subprocess.run([sys.executable, str(ROOT / "tools/make_test_roms.py"), str(run)]).returncode:
    sys.exit(1)

# The same game as an .mlz in slot 0 (TOP_MLZ): the words of loads.hex in the game's five windows become g.mlz, the others
# (BIOS, LO, fix) stay in loads_rest.hex
sys.path.insert(0, str(ROOT / "tools"))
from cartconv import formats as cc  # noqa: E402

WINDOWS = {"P": (0x10000000, 0x10A00000), "S": (0x10C00000, 0x10D00000), "M": (0x10F80000, 0x11000000),
           "V1": (0x20000000, 0x30000000), "C": (0x40000000, 0x50000000)}
data = {r: {} for r in WINDOWS}
rest = []
for line in (run / "loads.hex").read_text().splitlines():
    a, w = (int(x, 16) for x in line.split())
    for r, (lo, hi) in WINDOWS.items():
        if lo <= a < hi:
            data[r][a - lo] = w
            break
    else:
        rest.append(line)
parts = {}
for r, words in data.items():
    n = max(words) + 4 if words else 0
    b = bytearray(n)
    for off, w in words.items():
        b[off:off + 4] = w.to_bytes(4, "big")
    parts[r] = bytes(b)
parts["V2"] = b""
(run / "loads_rest.hex").write_text("\n".join(rest) + "\n")
(run / "g.mlz").write_bytes(cc.mlz_bytes(parts, 0, "toprom", {}))
