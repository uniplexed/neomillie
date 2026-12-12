# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Fills the run directory of sim/millielz_audio: blocks.bin, the coded sectors as tools/disc_lz_measure.py's audio_encode
writes them, each behind its length in a 16-bit little-endian word, and pcm.bin, the 2,352 bytes each must give back.

Synthetic sectors cover every stereo mode, order and escape. ADEC_CUE=disc.cue adds every 256th audio sector of that
disc, for a check on real music.
"""
import os
import pathlib
import sys

import numpy as np

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import disc_lz_measure as m  # noqa: E402

run = pathlib.Path(sys.argv[1])
rng = np.random.default_rng(1)
t = np.arange(588)


def stereo(left, right):
    return np.stack([left, right], 1).astype('<i2').tobytes()


def clip(x):
    return np.clip(np.round(x), -32768, 32767)


sectors = []
for i in range(40):
    a, f = rng.uniform(100, 30000), rng.uniform(0.001, 0.3)
    left = clip(a * np.sin(f * t + i))
    kind = i % 5
    right = (left if kind == 0 else clip(left * 0.9 + rng.normal(0, 30, 588)) if kind == 1
             else clip(a * np.sin(f * 1.7 * t)) if kind == 2 else rng.integers(-32768, 32768, 588) if kind == 3
             else clip(np.cumsum(rng.normal(0, 400, 588))))
    sectors.append(stereo(left, right))
sectors.append(stereo(np.where(t & 8, 32767, -32768), np.where(t & 4, -32768, 32767)))      # escapes, wrap
sectors.append(stereo(np.zeros(588), np.r_[np.zeros(587), 1]))                              # near silence

cue = os.environ.get("ADEC_CUE")
if cue:
    tracks, path = m.sector_kinds(cue)
    total = os.path.getsize(path) // m.RAW
    starts = [s for s, _ in tracks] + [total]
    with open(path, 'rb') as f:
        for (s, data), e in zip(tracks, starts[1:]):
            for lba in range(s, e, 256) if not data else ():
                f.seek(lba * m.RAW)
                sectors.append(f.read(m.RAW))

blocks, pcm = bytearray(), bytearray()
for sec in sectors:
    enc = m.audio_encode(sec)
    if len(enc) in (0, m.RAW):
        continue
    assert m.audio_decode(enc, m.RAW) == sec
    blocks += len(enc).to_bytes(2, 'little') + enc
    pcm += sec
(run / "blocks.bin").write_bytes(blocks)
(run / "pcm.bin").write_bytes(pcm)
print(f"{len(pcm) // m.RAW} coded sectors")
