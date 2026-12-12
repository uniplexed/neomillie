# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""The compressed disc file (.mlcd, format MLZ) the NeoMillieCD core reads, see rtl/cd/cd_host.sv and rtl/cd/cd_mlz.sv.

All integers are big-endian. A sector is 2,352 bytes. n is the image's sector count, d the data track's: sectors 0 to
d - 1 are data, the rest audio.

  bytes 0-3     "MLZ" and a zero byte (4D 4C 5A 00)
  4-7           n
  8-11          ix, the index's byte offset, a multiple of 2,048, under 2^30
  12-15         d, 1 to n
  16-2,047      zero
  2,048 on      the data groups, group g = sectors 16g to 16g + 15, g from 0 to ceil(d / 16) - 1, with nothing between
  then          the audio blocks of sectors d to n - 1
  then          zeros up to ix
  ix on         the index: 512 * ceil(n / 512) words {kind[31:30], offset[29:0]}, offset a byte position in the file
  then          37,632 zero bytes, and nothing else

A data group is one of:
  kind 3  a raw LZMA1 stream (lc = lp = pb = 0, dictionary 4,096) of at most 24,624 bytes. It decodes to 32,832 bytes:
          bytes 12 to 2,063 of each of the 16 sectors, in order; a sector at or past d is 2,052 zeros. The decoder stops
          after 32,832 bytes, so an end mark after them is allowed.
  kind 1  the 16 sectors whole, 37,632 bytes; a sector at or past d is 2,352 zeros.
A group is stored as kind 1 when its stream is longer than 24,624 bytes, or when one of its sectors holds anything and
its byte 15 (the mode) is not 1.

Index entries: for a data sector s, the kind and offset of group s / 16 (the same word for each of the group's sectors).
For an audio sector: kind 0 and offset 0 for silence, kind 1 for 2,352 raw bytes, kind 2 for a block coded as below, of
at most 2,272 bytes. Entries from n on are 0. No length is stored: the reader reads fixed lengths, and the zeros at the
end of the file keep every read inside it.

The core gives a sector of a kind 3 group with bytes 0 to 11 zero, bytes 12 to 2,063 from the stream and bytes 2,064 on
zero; a sector of a kind 1 group as stored. The LZMA stream is whatever a conforming coder gives: a group is right if it
decodes to the group's bytes and is no longer than 24,624.

The audio coder: per sector, the stereo mode (left/right, left/side or side/right, side = left - right modulo 2^16),
per channel a fixed predictor of order 0 to 3 and one Rice parameter, picked for the fewest bits (audio_encode).
"""
import lzma
import mmap
import os
import re
import sys
from array import array
from bisect import bisect_left
from concurrent.futures import Executor
from pathlib import Path
from typing import Callable, Optional

from .disc import SECTOR, Cancelled, ConvertError

MAGIC = b"MLZ\0"
Z_ZERO, Z_RAW, Z_AUDIO, Z_LZMA = range(4)
GROUP = 16                      # data sectors in a group
GROUP_BYTES = GROUP * 2052      # bytes 12 to 2,063 of each: what a kind 3 group decodes to
LZMA_MAX = 24624
TAIL = GROUP * SECTOR
# As tools/millielz_model.py's, repeated here: the converter is frozen without tools/
FILTERS = [{"id": lzma.FILTER_LZMA1, "dict_size": 4096, "lc": 0, "lp": 0, "pb": 0}]
FILTERS_PC = [dict(FILTERS[0], mode=lzma.MODE_NORMAL, mf=lzma.MF_BT4, nice_len=273)]
CODED_MAX = 2272
CAP = 24        # Rice: a run of this many ones is followed by the residual's 16 bits
CHUNK = 4096    # audio sectors coded per batch


def rice_cost(su, k):
    """Bits of the residuals su, sorted, in Rice(k), with the escape for those of CAP << k and above."""
    i = bisect_left(su, CAP << k)
    q = sum(map(k.__rrshift__, su[:i]))
    return q + i * (1 + k) + (len(su) - i) * (CAP + 16)


def best_k(u):
    """The lowest k of least cost, as an exhaustive search (the cost can have two minima). Every residual costs at
    least k + 1 bits, so a k whose floor reaches the best cost so far, and every k above it, are skipped."""
    su = sorted(u)
    k_best, c_best = 0, rice_cost(su, 0)
    for k in range(1, 16):
        if len(su) * (k + 1) >= c_best:
            break
        c = rice_cost(su, k)
        if c < c_best:
            k_best, c_best = k, c
    return k_best, c_best


def audio_plan(pcm):
    """Cheapest coding of a block of 16-bit stereo audio: bits, stereo mode, and per channel (order, k, first sample,
    zigzag residuals of the rest). Each channel takes the best fixed predictor of order 0 to 3, warmed up through the
    lower orders, and one Rice k."""
    s = array("h")
    s.frombytes(pcm[:len(pcm) // 4 * 4])
    if sys.byteorder == "big":
        s.byteswap()
    left, right = list(s[0::2]), list(s[1::2])
    side = [((a - b + 32768) & 0xFFFF) - 32768 for a, b in zip(left, right)]
    best = []
    for ch in (left, right, side):
        cands, e = [], ch
        for order in range(4):
            if order:
                e = e[:order] + [e[i] - e[i - 1] for i in range(order, len(e))]
            u = [2 * w if w >= 0 else -2 * w - 1 for w in (((v + 32768) & 0xFFFF) - 32768 for v in e[1:])]
            k, c = best_k(u)
            cands.append((c + 22, order, k, ch[0] & 0xFFFF, u))
        best.append(min(cands, key=lambda c: c[0]))
    mode, pair = min(enumerate(((0, 1), (0, 2), (2, 1))), key=lambda m: best[m[1][0]][0] + best[m[1][1]][0])
    chans = [best[i] for i in pair]
    return 2 + chans[0][0] + chans[1][0], mode, [c[1:] for c in chans]


def audio_encode(pcm):
    """A block of audio as the core reads it. The length says the kind: 0 is silence, len(pcm) is the block stored
    as it is, anything else is coded, bits LSB first: 2 bits of stereo mode; per channel 2 bits of order, 4 bits of k
    and the first sample; then the other samples, channel 0 and 1 in turn, each residual's zigzag u in Rice(k):
    u >> k ones, a zero and k low bits, or CAP ones and the 16 bits of u."""
    if not any(pcm):
        return b""
    bits, mode, chans = audio_plan(pcm)
    acc, n = mode, 2
    for order, k, first, _ in chans:
        acc |= (order | k << 2 | first << 6) << n
        n += 22
    for pair in zip(chans[0][3], chans[1][3]):
        for u, (_, k, _, _) in zip(pair, chans):
            q = u >> k
            if q < CAP:
                acc |= ((1 << q) - 1 | (u & ((1 << k) - 1)) << (q + 1)) << n
                n += q + 1 + k
            else:
                acc |= ((1 << CAP) - 1 | u << CAP) << n
                n += CAP + 16
    assert n == bits
    out = acc.to_bytes((n + 15) // 16 * 2, "little")
    return out if len(out) < len(pcm) else pcm


def audio_decode(block, size):
    """The decoder as the fabric runs it: bit by bit, with sums of 16 bits and no multiplier. Sample i's residual
    enters integrator stage min(order, i + 1) and runs down to stage 1, which is the sample."""
    if len(block) in (0, size):
        return block or bytes(size)
    acc, pos = int.from_bytes(block, "little"), 0

    def take(nbits):
        nonlocal pos
        v = (acc >> pos) & ((1 << nbits) - 1)
        pos += nbits
        return v
    mode = take(2)
    order, k, st = [0, 0], [0, 0], [[0] * 3, [0] * 3]
    for ch in (0, 1):
        order[ch], k[ch], st[ch][0] = take(2), take(4), take(16)
    out = bytearray()
    for i in range(size // 4):
        for ch in (0, 1) if i else ():
            q = 0
            while q < CAP and take(1):
                q += 1
            u = take(16) if q == CAP else q << k[ch] | take(k[ch])
            r = (u >> 1) ^ -(u & 1)
            s = st[ch]
            top = min(order[ch], i + 1)
            if top == 0:
                s[0] = r & 0xFFFF
            else:
                s[top - 1] = (s[top - 1] + r) & 0xFFFF
                for j in range(top - 2, -1, -1):
                    s[j] = (s[j] + s[j + 1]) & 0xFFFF
        c0, c1 = st[0][0], st[1][0]
        for v in ((c0, c1), (c0, (c0 - c1) & 0xFFFF), ((c0 + c1) & 0xFFFF, c1))[mode]:
            out += v.to_bytes(2, "little")
    return bytes(out)


def block(raw):
    """An audio sector's (kind, block)."""
    enc = audio_encode(raw)
    return (Z_ZERO, b"") if not enc else (Z_RAW, raw) if len(enc) > CODED_MAX else (Z_AUDIO, enc)


def _data_group(raw):
    """group() of a group's sectors as read from the BIN, short for the last one."""
    return group(raw + bytes(GROUP * SECTOR - len(raw)))


def group(sectors):
    """A group's (kind, stored bytes) from its 16 whole sectors, zero-padded by the caller."""
    secs = [sectors[i:i + SECTOR] for i in range(0, GROUP * SECTOR, SECTOR)]
    if all(x[15] == 1 or not any(x) for x in secs):
        stream = lzma.compress(b"".join(x[12:2064] for x in secs), format=lzma.FORMAT_RAW, filters=FILTERS_PC)
        if len(stream) <= LZMA_MAX:
            return Z_LZMA, stream
    return Z_RAW, sectors


def read(data, lba, cache=None):
    """A sector of an .mlcd as the core gives it. cache, a dict, keeps the last LZMA group decoded."""
    ix, d = int.from_bytes(data[8:12], "big"), int.from_bytes(data[12:16], "big")
    entry = int.from_bytes(data[ix + 4 * lba:ix + 4 * lba + 4], "big")
    kind, off = entry >> 30, entry & (1 << 30) - 1
    if lba < d:
        i = lba % GROUP
        if kind == Z_RAW:
            return data[off + i * SECTOR:off + (i + 1) * SECTOR]
        cache = {} if cache is None else cache
        if off not in cache:
            cache.clear()
            cache[off] = lzma.LZMADecompressor(lzma.FORMAT_RAW, filters=FILTERS).decompress(
                data[off:off + LZMA_MAX], GROUP_BYTES)
        return bytes(12) + cache[off][i * 2052:(i + 1) * 2052] + bytes(SECTOR - 2064)
    if kind == Z_ZERO:
        return bytes(SECTOR)
    if kind == Z_RAW:
        return data[off:off + SECTOR]
    # The coded stream ends by itself after 588 frames
    return audio_decode(data[off:off + SECTOR - 1], SECTOR)


def data_sectors(cue_text: str, n: int) -> int:
    """How many sectors the data track takes at the start of the BIN a CUE names; refuses any other layout."""
    tracks = []
    for line in cue_text.splitlines():
        w = line.split()
        if w[:1] == ["TRACK"]:
            tracks.append([None, w[2] != "AUDIO"])
        elif w[:1] == ["INDEX"] and tracks and tracks[-1][0] is None:
            m, s, f = map(int, w[2].split(":"))
            tracks[-1][0] = (m * 60 + s) * 75 + f
    if not tracks or not tracks[0][1] or tracks[0][0] != 0 or any(t[1] for t in tracks[1:]):
        raise ConvertError("an .mlcd needs the data as one track from the first sector, then audio only")
    return tracks[1][0] if len(tracks) > 1 else n


def write(bin_path: Path, d: int, out: Path, pool: Optional[Executor] = None,
          progress: Optional[Callable[[float], None]] = None, cancel=None) -> None:
    """The BIN at bin_path, whose first d sectors are data and the rest audio, as an .mlcd at out."""
    n = os.path.getsize(bin_path) // SECTOR
    if not d:
        raise ConvertError("an .mlcd needs a data track")
    index, off = [], 2048
    with open(bin_path, "rb") as src, open(out, "wb") as f:
        def stored(sizes, work, per, chunk, before, each):
            """work() of each piece read from the BIN, per pieces at a time, in the pool; progress in sectors."""
            for at in range(0, len(sizes), per):
                if cancel is not None and cancel.is_set():
                    raise Cancelled("cancelled")
                batch = [src.read(size) for size in sizes[at:at + per]]
                yield from pool.map(work, batch, chunksize=chunk) if pool else map(work, batch)
                if progress:
                    progress(min(n, before + (at + len(batch)) * each) / n)

        f.write(MAGIC + n.to_bytes(4, "big") + bytes(4) + d.to_bytes(4, "big") + bytes(2032))
        groups = -(-d // GROUP)
        lens = [min(GROUP, d - g * GROUP) * SECTOR for g in range(groups)]
        for g, (kind, blk) in enumerate(stored(lens, _data_group, 64, 1, 0, GROUP)):
            index += [kind << 30 | off] * (lens[g] // SECTOR)
            f.write(blk)
            off += len(blk)
        for kind, blk in stored([SECTOR] * (n - d), block, CHUNK, 64, d, 1):
            index.append(kind << 30 | (off if blk else 0))
            f.write(blk)
            off += len(blk)
        ix = -(-off // 2048) * 2048
        index += [0] * (-(-n // 512) * 512 - n)
        if ix + 4 * len(index) >= 1 << 30:
            raise ConvertError("too large for an .mlcd")
        f.write(bytes(ix - off))
        f.write(b"".join(e.to_bytes(4, "big") for e in index))
        f.write(bytes(TAIL))
        f.seek(8)
        f.write(ix.to_bytes(4, "big"))


def _check(args):
    mlcd_path, bin_path, first, count = args
    with open(bin_path, "rb") as f:
        f.seek(first * SECTOR)
        want = f.read(count * SECTOR)
    with open(mlcd_path, "rb") as f, mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as data:
        d, cache = int.from_bytes(data[12:16], "big"), {}
        for i in range(count):
            lba = first + i
            got, w = read(data, lba, cache), want[i * SECTOR:(i + 1) * SECTOR]
            # A data sector keeps bytes 12 to 2,063; the core reads no others
            if (got[12:2064] != w[12:2064]) if lba < d else (got != w):
                return lba
    return None


def check(mlcd_path: Path, bin_path: Path, pool: Optional[Executor] = None) -> None:
    """Every sector of the .mlcd against the BIN."""
    n = os.path.getsize(bin_path) // SECTOR
    step = 8192
    jobs = [(str(mlcd_path), str(bin_path), s, min(step, n - s)) for s in range(0, n, step)]
    for bad in pool.map(_check, jobs) if pool else map(_check, jobs):
        if bad is not None:
            raise ConvertError(f"{mlcd_path.name}: sector {bad} does not read back as in the BIN")


def from_bin(folder: Path, name: str, pool: Optional[Executor] = None,
             progress: Optional[Callable[[float], None]] = None, cancel=None) -> int:
    """folder/name.bin and name.cue, as write_bin leaves them, to name.mlcd and a CUE naming it; checks every sector
    and removes the BIN. Returns the .mlcd's size."""
    bin_path, cue_path, out = folder / f"{name}.bin", folder / f"{name}.cue", folder / f"{name}.mlcd"
    text = cue_path.read_text(encoding="utf-8")
    write(bin_path, data_sectors(text, os.path.getsize(bin_path) // SECTOR), out, pool, progress, cancel)
    check(out, bin_path, pool)
    with open(cue_path, "w", encoding="utf-8", newline="\n") as cue:
        cue.write(re.sub(r'FILE\s+"[^"]+"', lambda _: f'FILE "{name}.mlcd"', text, count=1))
    os.remove(bin_path)
    return os.path.getsize(out)
