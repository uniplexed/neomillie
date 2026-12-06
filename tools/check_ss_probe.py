# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Checks save state files the Pocket kept from a test build's save state probe (rtl/test/ss_probe.sv).

    python tools/check_ss_probe.py FILE [FILE ...]
    python tools/check_ss_probe.py --selftest

The Pocket's file may wrap the blob in its own data, so the blob is found by its magic, NGSS, in either byte order. For each
file: the blob's size and save number, whether the whole blob is there and every pattern word is right, and what the probe
measured before that save (the previous save's bridge reads and read time, the last load's result).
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
    head = struct.unpack_from(order + "8I", data, at)
    size, number, layout = head[1], head[2], head[3]
    out = [f"blob at byte {at}, {'big' if order == '>' else 'little'} endian, layout {layout}",
           f"save {number}, size {size} bytes ({size / 1048576:g} MB)"]
    have = (len(data) - at) // 4
    words = size // 4
    if have < words:
        out.append(f"TRUNCATED: {have * 4} of {size} bytes in the file")
    bad = [i for i in range(8, min(have, words)) if struct.unpack_from(order + "I", data, at + 4 * i)[0] != pattern(i)]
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
    return out


def selftest():
    def blob(size, number, order=">", lead=b"", cut=0, flip=None):
        words = [MAGIC, size, number, 1, 4096, 200, 1 << 24, 4096] + [pattern(i) for i in range(8, size // 4)]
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
    print("PASS check_ss_probe selftest")


def main(argv):
    if argv == ["--selftest"]:
        selftest()
        return 0
    if not argv:
        sys.exit(__doc__)
    for name in argv:
        print(name)
        with open(name, "rb") as f:
            for line in check(f.read()):
                print("  " + line)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
