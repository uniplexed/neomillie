# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Checks save state files the Pocket kept from a debug core's save state probe (rtl/test/ss_probe.sv).

    python tools/check_ss_probe.py FILE [FILE ...]
    python tools/check_ss_probe.py --selftest

The Pocket's file may wrap the blob in its own data, so the blob is found by its magic, NGSS, in either byte order. For each
file: the blob's size and save number, whether the whole blob is there and every pattern word is right, and what the probe
measured before that save (the previous save's bridge reads and read time, the last load's result). Layout 2, the second
run's probe, adds the save's busy delay, the previous save's read order and the last load's write order and pace, and its
pattern starts at word 24. The exit status is 1 when a file's blob is not whole at the size its header gives.
"""
import struct
import sys

MAGIC = 0x4E475353
CLK = 74_250_000


def pattern(i):
    return (((i ^ 0xC3A55A) & 0xFFFFFF) << 8) | ((i & 0xFF) ^ 0x5A)


def check(data):
    """Returns the lines of the report for one file's bytes."""
    for order in (">", "<"):
        at = data.find(struct.pack(order + "I", MAGIC))
        if at >= 0:
            break
    else:
        return ["no NGSS magic: not a probe blob"]
    head = struct.unpack_from(order + "24I", data + bytes(96), at)
    size, number, layout = head[1], head[2], head[3]
    first = 24 if layout >= 2 else 8
    out = [f"blob at byte {at}, {'big' if order == '>' else 'little'} endian, layout {layout}",
           f"save {number}, size {size} bytes ({size / 1048576:g} MB)"]
    have = (len(data) - at) // 4
    words = size // 4
    if have < words:
        out.append(f"TRUNCATED: {have * 4} of {size} bytes in the file")
    bad = [i for i in range(first, min(have, words)) if struct.unpack_from(order + "I", data, at + 4 * i)[0] != pattern(i)]
    out.append(f"pattern: {len(bad)} wrong words" + (f", first at word {bad[0]}" if bad else ", all right"))
    if have > words:
        out.append(f"{(have - words) * 4} bytes after the blob in the file")
    reads, clocks, result, written = head[4], head[5], head[6] >> 24, head[7]
    if reads:
        secs = clocks * 256 / CLK
        out.append(f"previous save: {reads} bridge reads ({reads * 4} bytes), last read {secs:.3f} s after its start")
    else:
        out.append("previous save: none, or not read")
    out.append("last load: " + {0: "none", 1: f"ok, {written} words", 2: f"ERROR, {written} words written"}.get(result, "?"))
    if layout >= 2:
        delay, loads, w_first, w_ooo, w_min, w_max, w_span, w_to8, r_jumps, r_to, r_from, r_after = head[8:20]
        out.append(f"this save: busy {delay / CLK:.2f} s before its ok; loads so far {loads}")
        if result:
            out.append(f"last load's writes: first word {w_first}, {w_ooo} out of order, gaps {w_min} to {w_max} clocks "
                       f"({w_min / CLK * 1e6:.2f} to {w_max / CLK * 1e6:.2f} us), {w_span * 256 / CLK:.3f} s first to last, "
                       + ("word 8 never written" if w_to8 == 0xFFFFFFFF else f"word 8 {w_to8 / CLK * 1e6:.1f} us after the first"))
        out.append(f"previous save's reads: {r_jumps} out of order"
                   + (f" (first: word {r_to} after word {r_from})" if r_jumps else "") + f", {r_after} after its last word")
    return out


def whole(data):
    """True when the file holds the whole blob at its header's size with every pattern word right."""
    r = check(data)
    return not any("TRUNCATED" in x or "no NGSS" in x for x in r) and any("all right" in x for x in r)


def selftest():
    def blob(size, number, order=">", lead=b"", cut=0, flip=None, layout=1):
        head = [MAGIC, size, number, layout, 4096, 200, 1 << 24, 4096]
        if layout >= 2:
            head += [148_500_000, 3, 0, 1, 90, 400, 23, 720, 1, 744, 999, 3, 0, 0, 0, 0]
        words = head + [pattern(i) for i in range(len(head), size // 4)]
        if flip is not None:
            words[flip] ^= 1
        raw = b"".join(struct.pack(order + "I", w) for w in words)
        return lead + raw[:len(raw) - cut]

    r = check(blob(1024, 3))
    assert "size 1024 bytes" in r[1] and "all right" in r[2] and "4096 bridge reads" in r[3] and r[4].startswith("last load: ok"), r
    r = check(blob(1024, 1, "<", lead=b"HEADER\0\0"))
    assert "little endian" in r[0] and "byte 8" in r[0] and "all right" in r[2], r
    r = check(blob(1024, 1, cut=16))
    assert any("TRUNCATED" in x for x in r), r
    r = check(blob(1024, 1, flip=100))
    assert "1 wrong words, first at word 100" in " ".join(r), r
    assert check(b"\0" * 64) == ["no NGSS magic: not a probe blob"]
    r = check(blob(4096, 2, layout=2))
    j = " ".join(r)
    assert "all right" in j and "busy 2.00 s" in j and "1 out of order, gaps 90 to 400" in j and "word 744 after word 999" in j, r
    assert whole(blob(4096, 2, layout=2)) and not whole(blob(4096, 2, layout=2, cut=4))
    assert not whole(blob(4096, 2, layout=2, flip=30))
    print("PASS check_ss_probe selftest")


def main(argv):
    if argv == ["--selftest"]:
        selftest()
        return 0
    if not argv:
        sys.exit(__doc__)
    bad = 0
    for name in argv:
        print(name)
        with open(name, "rb") as f:
            data = f.read()
        for line in check(data):
            print("  " + line)
        bad += not whole(data)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
