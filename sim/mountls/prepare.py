# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Fills the run directory of sim/mountls with random mount cases: CUEs valid and mutated, raw BINs, junk, odd
sizes, odd paths, .mlcd headers, command errors and repicks. cases.txt has one line per case:
  data_hex size bin_len open_err getfile_err read_err_at repick_at hdr0 hdr1 hdr2 path_hex repick_clk
repick_at is a command number, repick_clk a clock after the request (0: none).
CASES (environment) sets the count, SEED the seed."""
import os
import pathlib
import random
import sys

run = pathlib.Path(sys.argv[1])
r = random.Random(int(os.environ.get("SEED", "1")))
N = int(os.environ.get("CASES", "3000"))
SECTOR = 2352
SYNC = bytes([0] + [0xFF] * 10 + [0])
KEYS = ["FILE", "TRACK", "INDEX", "PREGAP", "BINARY", "MODE1/2352", "AUDIO", "MODE1/2048", "MODE2/2352", "REM",
        "FIL", "FILEX", "XFILE", "TRAC", "TRACKS", "INDE", "PREGA", "BINAR", "BINARYY", "AUDI", "AUDIOX",
        "MODE1/235", "MODE1/23522", "XMODE1/2352", "XXXXXXFILE", "XXXXXTRACK", "XXXXMODE1/2352", "file", "Track",
        "MODE1/2352MODE1/2352", "AAAAAAAAAAAAAAAAAAAAAUDIO", "00:00:00", "99:59:74", "1:2:3", "1234:5:6", "::", ":"]
NOISE = " \t\r\n\":0123456789/ABFILNTRCKXDEPGYMOU"


def msf(r, base):
    """A time near base frames, fields of 1 to 4 digits, sometimes out of the usual range."""
    if r.random() < 0.03:
        m, s, f = r.randrange(1000), r.randrange(1000), r.randrange(1000)
    else:
        m, s, f = base // 4500, base // 75 % 60, base % 75
    def fld(v):
        k = r.choice([2, 2, 2, 1, 3, 4]) if r.random() < 0.05 else 2
        return str(v).zfill(k)[-4:] if k >= len(str(v)) else str(v)
    return f"{fld(m)}:{fld(s)}:{fld(f)}"


def name(r):
    n = r.randrange(1, 300) if r.random() < 0.05 else r.randrange(1, 40)
    return "".join(r.choice("abcXYZ019 _-.,'()") for _ in range(n)) + r.choice([".bin", ".BIN", ".img", ""])


def cue_text(r):
    eol = r.choice(["\n", "\r\n", "\r", "\n", "\r\n"])
    sp = lambda: r.choice([" ", " ", " ", "  ", "\t", " \t "])
    lines = []
    for _ in range(r.choice([0, 0, 0, 1, 3])):
        lines.append(r.choice(["REM GENRE Test", "CATALOG 0000000000000", 'TITLE "x y"', 'PERFORMER "Nobody"']))
    nfiles = r.choice([1] * 12 + [0, 2])
    ntracks = r.choice([1, 2, 3, 4, 5, 8, 12, 20]) if r.random() < 0.95 else r.choice([98, 99, 100])
    t = 1
    base = 0
    for fno in range(nfiles):
        nm = name(r)
        q = r.random() < 0.8 or " " in nm
        ftype = r.choice(["BINARY"] * 15 + ["MOTOROLA", "WAVE", "binary", ""])
        lines.append(f'FILE{sp()}' + (f'"{nm}"' if q else nm.replace(" ", "_")) + (sp() + ftype if ftype else "")
                     + (sp() if r.random() < 0.1 else ""))
        for _ in range(ntracks // nfiles if nfiles else 0):
            nn = str(t).zfill(r.choice([2] * 20 + [1, 3]))
            if r.random() < 0.01:
                nn = str(t + r.choice([-1, 1, 2]))
            ty = r.choice(["MODE1/2352"] * 3 + ["AUDIO"] * 4 + ["MODE1/2048", "MODE2/2352", "AUDIOX", ""]) \
                if r.random() < 0.04 else r.choice(["MODE1/2352", "AUDIO", "AUDIO"])
            lines.append(f"{sp()}TRACK{sp()}{nn}" + (sp() + ty if ty else "") + (sp() if r.random() < 0.1 else ""))
            if r.random() < 0.1:
                lines.append(f"{sp()}FLAGS DCP")
            if r.random() < 0.2:
                lines.append(f"{sp()}PREGAP{sp()}{msf(r, r.randrange(300))}")
            base += r.randrange(0, 5000)
            if r.random() < 0.3:
                lines.append(f"{sp()}INDEX{sp()}00{sp()}{msf(r, base)}")
                base += r.randrange(0, 200)
            if r.random() < 0.995:
                lines.append(f"{sp()}INDEX{sp()}{r.choice(['01'] * 40 + ['1', '001', '0001'])}{sp()}{msf(r, base)}"
                             + (sp() if r.random() < 0.1 else ""))
            if r.random() < 0.05:
                lines.append(f"{sp()}INDEX{sp()}02{sp()}{msf(r, base + 10)}")
            if r.random() < 0.02:
                lines.append(r.choice(["", "    INDEX 01 bogus", "    PREGAP", "    INDEX", "\tjunk !!! 12:34:56",
                                       "    INDEX 01 00:00", "    INDEX 01 00:00:00:00", "    PREGAP 00::00",
                                       "    INDEX 01 0a:00:00", "    INDEX x1 00:00:00"]))
            t += 1
    text = eol.join(lines) + (eol if r.random() < 0.8 else "")
    if r.random() < 0.3:
        s = list(text)
        for _ in range(r.randrange(1, 6)):
            pos = r.randrange(len(s) + 1)
            op = r.randrange(4)
            if op == 0 and s:
                del s[min(pos, len(s) - 1)]
            elif op == 1:
                s.insert(pos, r.choice(NOISE))
            elif op == 2:
                s[pos:pos] = list(r.choice(KEYS) + r.choice(" \t\n"))
            elif s:
                s[min(pos, len(s) - 1)] = r.choice(NOISE)
        text = "".join(s)
    data = text.encode("latin-1")
    if r.random() < 0.05:   # a byte outside text, past the sniffed 64
        p = r.randrange(64, max(65, len(data)))
        data = data[:p] + bytes([r.choice([0, 1, 0x7F, 0x80, 0xFF])]) + data[p:]
    if r.random() < 0.1:    # padded to a size around a piece boundary or the bank's end
        tgt = r.choice([64, 65, 2351, 2352, 2353, 4704, 4705, 7056, 7057, 9407, 9408, 9409, 9500])
        pad = tgt - len(data)
        if pad > 0 and r.random() < 0.5:   # whole lines before the rest: the tracks in the last piece
            text = ""
            while len(text) + 64 + len(eol) < pad:
                text += "REM " + "x" * 60 + eol
            rest = pad - len(text)
            text += " " * (rest - len(eol)) + eol if rest >= len(eol) else " " * rest
            data = text.encode() + data
        elif pad > 0:
            data += (eol.join(["REM " + "x" * 60] * (pad // 66 + 1)) + eol).encode()[:pad]
        elif tgt >= 64:
            data = data[:tgt]
    return data


def case(r):
    kind = r.random()
    if kind < 0.75:
        data = cue_text(r)
    elif kind < 0.85:   # raw: sync, then sectors
        n = r.randrange(0, 25) * SECTOR + r.choice([0, 0, 0, 1, 12, SECTOR - 1])
        data = SYNC + bytes(r.randrange(256) for _ in range(max(0, n - 12)))
        data = data[:max(n, r.choice([1, 11, 12, 13]))]
    elif kind < 0.87:   # over the bank, with a size whose low 14 bits are small: text, raw or a stray byte in the sniff
        n = r.randrange(1, 4) * 16384 + r.choice([0, 5, 11, 12, 40, 63, 64, 65, 2000])
        data = bytearray(SYNC if r.random() < 0.4 else b"REM ") + bytearray(b"x" * (n - 4))
        data = data[:n]
        if r.random() < 0.5:
            data[r.randrange(12, 80)] = r.choice([0, 1, 0xFF])
        data = bytes(data)
    elif kind < 0.9:    # junk
        data = bytes(r.randrange(256) for _ in range(r.randrange(1, 3000)))
    elif kind < 0.95:   # almost sync
        data = bytearray(SYNC + bytes(r.randrange(256) for _ in range(r.randrange(0, 3 * SECTOR))))
        data[r.randrange(12)] ^= 1 << r.randrange(8)
        data = bytes(data)
    else:               # tiny or empty
        data = bytes(r.choice(b"FILE \"a\" BINARY\n\x00\xff") for _ in range(r.randrange(0, 14)))
    size = len(data)
    sectors = r.choice([0, 1, 2, 30, 300, 1000, r.randrange(1, 200000), (1 << 20) - 1, 1 << 20, (1 << 20) + 7,
                        r.randrange(1, 5000)])
    bin_len = sectors * SECTOR + r.choice([0, 0, 0, 1, SECTOR - 1])
    hdr = [0, 0, 0]
    if r.random() < 0.2:
        cnt = r.choice([0, 1, 300, (1 << 20) - 1, 1 << 20, r.randrange(1, 1 << 20)])
        ix = r.choice([0, 2048, 2048 * r.randrange(1, 1 << 19), (1 << 30) - 2048, 1 << 30, 2049, r.randrange(1 << 32)])
        hdr = [0x4D4C5A00 if r.random() < 0.9 else r.choice([0x4E4D5A32, 0x4E4D5A31]), cnt, ix]
        bin_len = max(bin_len, r.choice([12, 12, 11, 4096]))
    open_err = r.choice([0] * 12 + [1, 3, 7])
    getfile_err = r.choice([0] * 15 + [2])
    read_err_at = r.choice([0] * 40 + [1, 2, 3, 4])
    repick_at = r.choice([0] * 12 + [1, 2, 3, 5, 9])
    repick_clk = r.randrange(1, 40000) if r.random() < 0.1 else 0
    if repick_clk:  # the two may be at different commands by then: no error or repick tied to a command number
        read_err_at = repick_at = 0
    d = r.random()
    if d < 0.05:
        path = b"x" * 512                                       # no NUL
    elif d < 0.1:
        path = (b"Assets/ngcd/common/" + b"d" * r.randrange(200, 300) + b"/disc.cue")[:511] + b"\0"
    elif d < 0.15:
        path = b"disc.cue\0"                                    # no '/'
    else:
        path = b"Assets/ngcd/common/" + name(r).encode() + b"/" + name(r).encode() + b".cue\0"
    path = (path + bytes(512))[:512]
    return data, size, bin_len, open_err, getfile_err, read_err_at, repick_at, hdr, path, repick_clk


with open(run / "cases.txt", "w") as f:
    for n in range(N):
        data, size, bin_len, oe, ge, re_, rp, hdr, path, rc = case(r)
        (run / f"d{n}.hex").write_text("\n".join(f"{b:02x}" for b in data or b"\0") + "\n")
        (run / f"p{n}.hex").write_text("\n".join(f"{b:02x}" for b in path) + "\n")
        f.write(f"d{n}.hex {size} {bin_len} {oe} {ge} {re_} {rp} {hdr[0]:08x} {hdr[1]:08x} {hdr[2]:08x} p{n}.hex {rc}\n")
