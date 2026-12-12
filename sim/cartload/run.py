# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""python sim/cartload/run.py [WAY ...]: loads one game the three ways (dark, neo, mlz) in three runs of the bench at once, then
compares what the chips hold: SDRAM, CRAM1, CRAM0 without the ring's window and the SRAM, byte for byte, and the ROM masks,
settings and word sets of meta.txt. CART_GAME names the game (a .neo, an .mlz or a Darksoft folder); without it a synthetic
game is used (SYN_FRAC, its share of noise in percent). CART_TAG names the directories. With WAYs named, only those are run again, and the others' dumps of the last run are compared. It prints sizes, hashes and the load times, nothing of the game itself. Exit 1 on any difference, or when a
comparison covered no bytes."""
import hashlib
import os
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
WAYS = ("dark", "neo", "mlz")
TAG = os.environ.get("CART_TAG", "")      # names the build and run directories, so that two games can run at once
DUMPS = ("sdram", "cram1", "cram0", "sram")

procs = {}
for w in sys.argv[1:] or WAYS:
    env = dict(os.environ, SIM_TAG=f"_{w}{TAG}", SIM_ARGS=f"+way={w}")
    procs[w] = subprocess.Popen([sys.executable, str(ROOT / "tools" / "sim.py"), "cartload"], cwd=ROOT, env=env,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
bad = False
logs = {w: p.communicate()[0] for w, p in procs.items()}
for w in procs:
    for line in logs[w].splitlines():
        if line.startswith(("cartload", "FAIL", "run ", "prepare")) or "%Error" in line or "%Fatal" in line:
            print(f"[{w}] {line}")
    if procs[w].returncode != 0:
        print(f"[{w}] the run failed")
        bad = True
if bad:
    sys.exit(1)

d = {w: ROOT / "build" / "sim" / f"cartload_{w}{TAG}" / "run" for w in WAYS}
for name in DUMPS:
    h = {}
    for w in WAYS:
        data = (d[w] / f"dump_{name}.bin").read_bytes()
        h[w] = (len(data), hashlib.sha256(data).hexdigest()[:16])
    ok = len(set(h.values())) == 1 and h["dark"][0] > 0
    print(f"{name}: {h['dark'][0]} bytes compared, sha256 {h['dark'][1]}" if ok else f"{name}: DIFFERENT {h}")
    bad |= not ok
meta = {w: (d[w] / "meta.txt").read_text() for w in WAYS}
ok = len(set(meta.values())) == 1
print("meta (word set, masks, settings, key counts):", "identical" if ok else "DIFFERENT")
if not ok:
    for w in WAYS:
        print(f"[{w}]\n{meta[w]}")
bad |= not ok
print("PASS cartload" if not bad else "FAIL cartload")
sys.exit(1 if bad else 0)
