# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Fills the run directory of sim/cartload with the game in the form +way= (in SIM_ARGS) asks for: d/*.bin and sets.txt
for dark, t/g.neo for neo, t/g.mlz for mlz, and t/json.json (the Darksoft way's slot 0). CART_GAME names a .neo, an .mlz or
a Darksoft folder, read only, and everything made from it stays in the run directory; without it a synthetic game is used."""
import os
import pathlib
import random
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import cartconv  # noqa: E402
from cartconv import formats as cc  # noqa: E402

run = pathlib.Path(sys.argv[1])
way = (re.search(r"\+way=(\w+)", os.environ.get("SIM_ARGS", "")) or [None, "dark"])[1]
game = os.environ.get("CART_GAME")
(run / "t").mkdir(parents=True, exist_ok=True)
(run / "d").mkdir(parents=True, exist_ok=True)
(run / "t" / "json.json").write_text('{"data": {"magic": "x"}}\n')


def synthetic():
    """SYN_FRAC percent of the 4 KB blocks of P, V and C are noise, the rest repeats: the stored share is about that, plus S and M"""
    rnd = random.Random(7)
    frac = int(os.environ.get("SYN_FRAC", "30")) / 100
    text = lambda n, period: (rnd.randbytes(period) * (n // period + 1))[:n]

    def mix(n):
        out = bytearray()
        while len(out) < n:
            k = rnd.randrange(1, 4)
            out += rnd.randbytes(rnd.randrange(1, 3000)) if k == 1 else bytes(rnd.randrange(1, 4000)) if k == 2 \
                else rnd.randbytes(rnd.randrange(3, 40)) * rnd.randrange(2, 60)
        return bytes(out[:n])

    def blocks(n):
        out = bytearray()
        while len(out) < n:
            out += rnd.randbytes(4096) if rnd.random() < frac else text(4096, rnd.randrange(8, 600))
        return bytes(out[:n])

    parts = {"P": blocks(600 * 1024), "S": rnd.randbytes(64 * 1024), "M": rnd.randbytes(32 * 1024),
             "V1": blocks(1024 * 1024), "V2": b"", "C": blocks(3 * 1024 * 1024)}
    return parts, "synthetic", 0, "synthetic", {0x30C: 1, 0x310: 0x200000, 0x314: 0x1FFFFF}


if game:
    g = cartconv.load(pathlib.Path(game))
    parts, stem = g.parts, g.stem
    sets = cartconv.settings_for(g)[0] or {}
    ngh, name = g.ngh, g.name_raw or stem
else:
    parts, stem, ngh, name, sets = synthetic()

if way == "dark":
    for r, data in (("P", parts["P"]), ("S", parts["S"]), ("M", parts["M"]), ("V1", parts["V1"] + parts["V2"]), ("C", parts["C"])):
        (run / "d" / f"{r}.bin").write_bytes(data)
    (run / "sets.txt").write_text("".join(f"{0xF0000000 + r:08x} {v:08x}\n" for r, v in sorted(sets.items())))
elif way == "neo":
    (run / "t" / "g.neo").write_bytes(cc.neo_bytes(parts, ngh, name, sets))
else:
    (run / "t" / "g.mlz").write_bytes(cc.mlz_bytes(parts, ngh, name, sets))
if way == "mlz" and not game:
    total = sum(len(v) for v in parts.values())
    print(f"cartload prepare: stored share {(run / 't' / 'g.mlz').stat().st_size / (total + 4096):.2f} of the .neo")
print(f"cartload prepare: {way}, {stem}, P {len(parts['P'])} S {len(parts['S'])} M {len(parts['M'])} "
      f"V {len(parts['V1']) + len(parts['V2'])} C {len(parts['C'])}, {len(sets)} settings")
