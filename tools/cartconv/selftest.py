# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""The cartridge converter's checks on made-up games: python cart_convert.py --selftest

Each case_* gets its own empty folder. The games are random bytes in the Darksoft layout, never a ROM.
"""
import contextlib
import io
import os
import random
import shutil
import stat
import struct
import sys
import tempfile
import threading
import zipfile
from pathlib import Path

import cartconv
from cartconv import ConvertError, Cancelled, formats as F, games, quirks

RND = random.Random(1)
rb = lambda n: bytes(RND.randrange(256) for _ in range(n))
text = lambda n: (b"neo geo " * (n // 8 + 1))[:n]
FILES = {"prom": text(2048) + rb(40), "prom1": rb(32), "srom": rb(256), "m1rom": rb(300), "vroma0": text(3000) + rb(9),
         "crom0": text(4096) + rb(100)}
PARTS = F.from_files(FILES)
KOF99 = {0x400: 1, 0x408: 1}
SMALL = [(w, f) for w in (None,) for f in ("mlz", "neo", "darksoft")]


def raises(f, *args, **kw):
    """The ConvertError message of f(*args), or None when it did not raise."""
    try:
        f(*args, **kw)
    except ConvertError as e:
        return str(e)
    return None


def make_folder(d, name, files=FILES):
    (d / name).mkdir(parents=True, exist_ok=True)
    for n, v in files.items():
        (d / name / n).write_bytes(v)
    return d / name


def make_zip(d, name, files=FILES):
    with zipfile.ZipFile(d / f"{name}.zip", "w") as z:
        for n, v in files.items():
            z.writestr(f"{name}/{n}", v)
    return d / f"{name}.zip"


def sources(d, set_name="kof99"):
    """The same game as a folder, a zip, a .neo and an .mlz; the last two with the settings block."""
    src = d / "src"
    src.mkdir(exist_ok=True)
    (src / f"{set_name}.neo").write_bytes(F.neo_bytes(PARTS, 0x1234, "named", KOF99))
    (src / "other.mlz").write_bytes(F.mlz_bytes(PARTS, 0x1234, "named", KOF99))
    return {"folder": make_folder(src, set_name), "zip": make_zip(src, set_name), "neo": src / f"{set_name}.neo",
            "mlz": src / "other.mlz"}


def leftovers(d):
    """Every file and folder under d, relative."""
    return sorted(p.relative_to(d).as_posix() for p in d.rglob("*"))


def read_out(r, fmt):
    """(parts, settings) of what convert wrote."""
    if fmt == "darksoft":
        return F.from_files({p.name: p.read_bytes() for p in r.path.iterdir()}), None
    return F.read_any(r.path.read_bytes())


class Counting:
    """A cancel event that turns true at its n-th look."""
    def __init__(self, n):
        self.n = n

    def is_set(self):
        self.n -= 1
        return self.n < 0


def case_formats(d):
    parts = {"P": text(1024) + rb(40), "S": rb(512), "M": rb(300), "V1": rb(2048), "V2": b"", "C": text(4096) + rb(100)}
    HEADER, BLOCK, END = F.HEADER, F.BLOCK, F.END
    neo = F.neo_bytes(parts, 0x1234, "test game")
    assert F.read_neo(neo) == parts, "round trip"
    assert len(neo) == HEADER + sum(map(len, parts.values()))
    assert neo[:4] == b"NEO\x01" and neo[BLOCK:BLOCK + 4] == bytes(4), "no block unless settings are given"
    for i, r in enumerate(F.REGIONS):
        assert struct.unpack_from("<I", neo, 4 + 4 * i)[0] == len(parts[r]), r
    assert struct.unpack_from("<I", neo, 40)[0] == 0x1234 and neo[44:53] == b"test game" and neo[53] == 0
    pos = HEADER
    for r in ("P", "S", "M", "V1"):
        assert neo[pos:pos + len(parts[r])] == parts[r], r
        pos += len(parts[r])
    c = neo[pos:]
    assert c != parts["C"] and len(c) == len(parts["C"])
    assert F.swap_c(bytes([0, 1, 2, 3])) == bytes([0, 2, 1, 3])
    assert c[:4] == bytes([parts["C"][0], parts["C"][2], parts["C"][1], parts["C"][3]])

    # the block of a .neo: stored sizes are its sizes, the pairs come sorted, and END ends them
    nb = F.neo_bytes(parts, 0, "t", {0x408: 1, 0x400: 5, 0x40C: 2})
    assert nb[BLOCK:BLOCK + 8] == b"MLZ\x01" + bytes(4)
    assert struct.unpack_from("<6I", nb, BLOCK + 8) == tuple(len(parts[r]) for r in F.REGIONS)
    assert struct.unpack_from("<8I", nb, BLOCK + 32) == (0x400, 5, 0x408, 1, 0x40C, 2, END, 0)
    assert F.read_neo(nb, True) == (parts, {0x400: 5, 0x408: 1, 0x40C: 2})

    # an .mlz: header, padding, stored sizes, what is raw
    ml = F.mlz_bytes(parts, 0x1234, "test game", {0x400: 5})
    assert ml[:4] == b"MLZC" and struct.unpack_from("<6I", ml, 4) == tuple(len(parts[r]) for r in F.REGIONS)
    st = struct.unpack_from("<6I", ml, BLOCK + 8)
    assert st[1] == len(parts["S"]) and st[2] == len(parts["M"]) and st[4] == 0, st      # S, M raw; V2 empty
    assert st[3] == len(parts["V1"]), "V1 is noise: raw"
    assert st[0] < len(parts["P"]) and st[5] < len(parts["C"]), st                         # P and C shrink
    assert (len(ml) - HEADER) % BLOCK == 0
    pos = HEADER
    for n in st[:4]:
        assert not any(ml[pos + n:pos + n + F.pad(n)])
        pos += n + F.pad(n)
    assert pos + st[5] + F.pad(st[5]) == len(ml), "offsets: the regions follow each other, padded"
    assert F.decompress(ml[HEADER:HEADER + st[0]], len(parts["P"])) == parts["P"], "P is a plain LZMA1 stream"
    assert F.read_mlz(ml) == (parts, {0x400: 5}), "mlz round trip"
    for a in (neo, ml):                 # every format to every other and back
        p, s = F.read_any(a)
        assert p == parts
        assert F.read_neo(F.neo_bytes(p, 0, "x", s)) == parts and F.read_mlz(F.mlz_bytes(p, 0, "x", s))[0] == parts
    # V1 + V2 that shrink: one stream in V1's field; that do not: both raw, as in a .neo
    pv = dict(parts, V1=text(3000), V2=text(2500) + rb(7))
    mv = F.mlz_bytes(pv, 0, "v", {})
    sv = struct.unpack_from("<6I", mv, BLOCK + 8)
    assert sv[3] < len(pv["V1"]) + len(pv["V2"]) and sv[4] == 0, sv
    assert F.read_mlz(mv)[0] == pv and F.read_neo(F.neo_bytes(pv))["V2"] == pv["V2"]
    pn = dict(parts, V1=rb(600), V2=rb(300))
    sn = struct.unpack_from("<6I", F.mlz_bytes(pn, 0, "v", {}), BLOCK + 8)
    assert sn[3] == 600 and sn[4] == 300 and F.read_mlz(F.mlz_bytes(pn, 0, "v", {}))[0] == pn
    # a region that does not shrink is raw, one that is empty has size 0
    pz = dict(parts, S=b"", C=rb(64))
    sz = struct.unpack_from("<6I", F.mlz_bytes(pz, 0, "z", {}), BLOCK + 8)
    assert sz[1] == 0 and sz[5] == 64 and F.read_mlz(F.mlz_bytes(pz, 0, "z", {}))[0] == pz
    # a coder is asked once, for P, V and C in that order, and its streams are used
    asked = []
    F.mlz_bytes(parts, 0, "c", {}, coder=lambda ds: asked.append([len(x) for x in ds]) or [F.compress(x) for x in ds])
    assert asked == [[len(parts["P"]), len(parts["V1"]), len(parts["C"])]], asked
    # prom1: P is prom then prom1 from a folder, and a P over 8 MB goes back to two files
    big = {"prom": rb(64), "prom1": rb(32), "srom": rb(16), "m1rom": rb(8), "vroma0": rb(24), "crom0": rb(40)}
    pp = F.from_files(big)
    assert pp["P"] == big["prom"] + big["prom1"] and pp["C"] == big["crom0"] and pp["V2"] == b""
    fo = F.to_files(dict(pp, P=bytes(0x800000) + big["prom1"]))
    assert len(fo["prom"]) == 0x800000 and fo["prom1"] == big["prom1"]
    # cut, damaged and foreign files
    junk = bytearray(ml)
    junk[HEADER:HEADER + 64] = rb(64)
    badpad = bytearray(ml)
    badpad[HEADER + st[0]] = 1
    for fn, data in ((F.read_neo, neo[:-1]), (F.read_neo, neo[:HEADER - 1]), (F.read_neo, neo + b"\0"),
                     (F.read_neo, b"NE"), (F.read_neo, b"XYZ" + neo[3:]), (F.read_neo, ml), (F.read_mlz, ml[:-1]),
                     (F.read_mlz, ml[:-BLOCK]), (F.read_mlz, ml + bytes(BLOCK)), (F.read_mlz, ml[:HEADER - 1]),
                     (F.read_mlz, neo), (F.read_mlz, bytes(5000)), (F.read_mlz, b"MLZC" + bytes(HEADER)),
                     (F.read_mlz, bytes(junk)), (F.read_mlz, bytes(badpad))):
        try:
            fn(data)
        except ValueError:
            continue
        raise AssertionError(f"{fn.__name__} accepted a bad file")
    # a stream stops at the next look of stop(), and reports its progress
    ticks = []
    F.compress(text(3 << 20), tick=ticks.append)
    assert ticks == [1 << 20, 2 << 20, 3 << 20], ticks
    assert raises_cancel(lambda: F.compress(text(3 << 20), stop=Counting(2).is_set))
    assert F.compress(b"") == F.compress(b"", stop=lambda: True)         # nothing to look at, nothing to stop


def raises_cancel(f):
    try:
        f()
    except Cancelled:
        return True
    return False


P9, P8, P5 = 9437184, 8388608, 5242880
NAME_A = b"x" * 27 + b"A"                  # byte 27 of the name is A
NAME_S = b"x" * 15 + b"S"                  # byte 15 is S
# MiSTer's table as the task gave it, written out in registers: C1_WAIT 0x400 is rom_wait * 4 + p_wait, PCHIP_MAIN 0x404
# is pvc, PCHIP_SUB 0x408 is sma, CMC 0x40C, CART 0x410 is hw, MS5P 0x500, XRAM 0x504
QUIRKS = [      # NGH, size of P, size of S, name, the registers, None for nothing
    (0x022, 0, 0, b"", {}), (0x050, 0, 0, b"", {0x400: 4}), (0x052, 0, 0, b"", {0x410: 1}),
    (0x047, 0, 0, b"", {0x410: 1}), (0x006, 0, 0, b"", {0x410: 2}),
    (0x263, 0, 524288, b"", {0x40C: 1}), (0x263, 0, 524289, b"", None), (0x263, 0, 0, b"", None),
    (0x253, P9, 0, b"", {0x40C: 1, 0x408: 2}), (0x253, P9, 0, NAME_A, {0x408: 3, 0x40C: 1}),
    (0x253, P8, 0, b"", None), (0x253, P8, 0, NAME_A, {0x408: 3, 0x40C: 1}),
    (0x251, P9, 0, b"", {0x400: 1, 0x408: 1}), (0x251, P8, 0, b"", None),
    (0x257, P9, 0, b"", {0x400: 1, 0x40C: 2, 0x408: 5}), (0x257, P5, 0, b"", {0x40C: 2}),
    (0x151, P9, 0, b"", {0x400: 1, 0x408: 1}), (0x151, P5, 0, b"", None),
    (0x271, P9, 0, b"", {0x40C: 2, 0x404: 1}), (0x271, P8, 0, b"", None),
    (0x055, 0, 0, b"", {0x400: 5}), (0x266, 0, 0, b"", {0x40C: 2}),
    (0x256, P9, 0, b"", {0x40C: 1, 0x408: 4}), (0x256, P8, 0, b"", None), (0x256, P5, 0, b"", {0x40C: 1}),
    (0x268, P8, 0, b"", {0x404: 1}), (0x268, P5, 0, b"", {0x500: 1}), (0x268, P9, 0, b"", None),
    (0x269, P8, 0, b"", {0x40C: 2, 0x404: 1}), (0x269, P8, 0, NAME_S, {0x404: 1}), (0x269, P9, 0, b"", {0x40C: 2, 0x404: 1}),
    (0x269, P9, 0, NAME_S, {0x404: 1}),
    (0x008, 0, 0, b"", {0x504: 1}), (0x3E7, 0, 0, b"", {0x504: 1}), (0x999, 0, 0, b"", None), (0, 0, 0, b"", None),
]


def blank(p=0, v1=0, v2=0, s=0, **kw):
    """A game of that many bytes of zeros in P, V1, V2 and S."""
    parts = {"P": bytes(p), "S": bytes(s), "M": b"", "V1": bytes(v1), "V2": bytes(v2), "C": b""}
    return cartconv.Game(parts, kw.pop("stem", "unknown"), kw.pop("have", None), kw.pop("ngh", 0), "", kw.pop("raw", b""))


def with_ngh(size, ngh):
    """P of that size with the 68K header's NGH word at 0x108, as the file holds it: low byte first."""
    p = bytearray(size)
    p[0x100:0x108] = b"EN-OEG\x00O"
    p[0x108:0x10A] = struct.pack("<H", ngh)
    return bytes(p)


def case_quirks(d):
    for ngh, p, s, name, want in QUIRKS:
        assert quirks.settings(ngh, p, s, name) == want, (hex(ngh), p, s, name, quirks.settings(ngh, p, s, name))
    # the table's registers are the ones the game list's XML attributes give, through make_game_jsons.registers
    try:
        import make_game_jsons as mg
    except ImportError:
        return
    import itertools
    for rom_wait, p_wait, sma, pvc, cmc, hw, ms5p, xram in itertools.product((0, 1), (0, 1, 3), (0, 2, 5), (0, 1), (0, 2),
                                                                             (0, 1, 2), (0, 1), (0, 1)):
        a = dict(rom_wait=rom_wait, p_wait=p_wait, sma=sma, pvc=pvc, cmc=cmc, ct0=int(hw == 1), link=int(hw == 2), ms5p=ms5p,
                 xram=xram)
        got = quirks.registers(rom_wait=rom_wait, p_wait=p_wait, sma=sma, pvc=pvc, cmc=cmc, hw=hw, ms5p=ms5p, xram=xram)
        assert got == mg.registers(a), a


def case_settings_order(d):
    sf = cartconv.settings_for
    # a game with its own V2 region, as other tools' .neo files hold NAM-1975: the V2 registers come from that file's
    # sizes, over the ones the list gives for the Darksoft layout
    assert sf(blank(stem="nam1975", v1=0x80000, v2=0x180000))[0] == {0x30C: 1, 0x310: 0x80000, 0x314: 0x1FFFFF}
    # 1. the file's own block, over the name and the NGH
    g = blank(stem="kof99", have={0x400: 3}, ngh=0x251)
    assert sf(g) == ({0x400: 3}, "file")
    assert sf(blank(stem="kof99", have={})) == ({}, "file"), "an empty block is an answer"
    # 2. the set name, any case; the title; the title ignoring punctuation and what follows ' - ' or a bracket
    assert sf(blank(stem="KOF99")) == (KOF99, "name")
    assert sf(blank(stem="mslug")) == ({}, "name"), "a known game that needs none"
    assert sf(blank(stem="Metal Slug 5")) == ({0x404: 1}, "name")
    assert sf(blank(stem="metal slug 5")) == ({0x404: 1}, "name")
    assert sf(blank(stem="Metal Slug 4 (Hack)")) == ({0x40C: 1}, "name"), "mslug4 and mslug4h agree"
    assert sf(blank(stem="Metal Slug 4 - Final")) == ({0x40C: 1}, "name")
    assert sf(blank(stem="Metal-Slug 4!")) == ({0x40C: 1}, "name")
    assert sf(blank(stem="Metal Slug 3 [x]")) == (None, ""), "mslug3 and mslug3h disagree, and there is no NGH"
    assert sf(blank(stem="Metal Slug 3 [x]"), "kof99") == (KOF99, "name"), "a set given is exact"
    assert sf(blank(stem="nothing like it")) == (None, "")
    # 3. the NGH: the header's, else the word of the 68K header; the name first when the name has an answer
    g = blank(p=P9, stem="Metal Slug 3 [x]", ngh=0x256)
    assert sf(g) == ({0x40C: 1, 0x408: 4}, "ngh")
    g = blank(p=0, stem="Metal Slug 3 [x]", ngh=0x256)
    assert sf(g) == (None, ""), "the table asks for P of 9 MB"
    g = cartconv.Game(dict(blank().parts, P=with_ngh(P9, 0x256)), "Metal Slug 3 [x]", None)
    assert sf(g) == ({0x40C: 1, 0x408: 4}, "ngh"), "the word at 0x108, low byte first"
    g = cartconv.Game(dict(blank().parts, P=with_ngh(P9, 0x5602)), "Metal Slug 3 [x]", None)
    assert sf(g) == (None, ""), "and not high byte first"
    g = cartconv.Game(dict(blank().parts, P=with_ngh(P8, 0x269)), "weird", None, 0, "", NAME_S)
    assert sf(g) == ({0x404: 1}, "ngh"), "the name's byte 15"
    g = cartconv.Game(dict(blank().parts, P=with_ngh(P8, 0x269)), "weird", None, 0x251)
    assert sf(g) == (None, ""), "a header's NGH is the one, not the P's"
    assert sf(cartconv.Game(dict(blank().parts, P=b"\1" * 20), "weird", None)) == (None, ""), "a P too short for a header"
    # 4. a game with a V2 region, when nothing above gave the registers
    g = blank(v1=0x200000, v2=0x70000)
    assert sf(g) == ({0x30C: 1, 0x310: 0x200000, 0x314: 0x7FFFF}, "v2")
    assert sf(blank(v1=0x200000, v2=0x80000))[0][0x314] == 0x7FFFF and sf(blank(v1=0x200000, v2=0x80001))[0][0x314] == 0xFFFFF
    assert sf(blank(v1=0x200000, v2=0x70000, stem="kof99")) == ({0x400: 1, 0x408: 1, 0x30C: 1, 0x310: 0x200000, 0x314: 0x7FFFF},
                                                              "name"), "added to what the name gave"
    assert sf(blank(v1=0x200000, v2=0x70000, stem="nam1975")) == (games.GAMES["nam1975"][1], "name"), "not over the list's"
    assert sf(blank(v1=0x200000, v2=0x70000, have={0x30C: 1}))[0] == {0x30C: 1, 0x310: 0x200000, 0x314: 0x7FFFF}
    assert sf(blank(v1=0x1000000, v2=0x70000)) == (None, ""), "V1 past the 16 MB the offset can name"
    assert sf(blank(v1=0x200000)) == (None, "")


def case_neo_for_others(d):
    """What MiSTer and a NeoSD read is the .neo's header and regions, never our block: the NGH number, and V2 apart."""
    files = dict(FILES, prom=with_ngh(0x800, 0x251), vroma0=rb(0x200000 + 0x180000))
    src = make_folder(d / "src", "nam1975", files)
    r = cartconv.convert(src, d / "o", "a", "neo")
    neo = r.path.read_bytes()
    assert struct.unpack_from("<I", neo, 40)[0] == 0x251, "the NGH number, from P"
    assert struct.unpack_from("<2I", neo, 16) == (0x200000, 0x180000), "V2 is its own region"
    back = cartconv.convert(r.path, d / "o2", "a", "darksoft")
    assert (back.path / "vroma0").read_bytes() == files["vroma0"], "and joins again as a folder"


def case_settings_convert(d):
    src = d / "src"
    r = cartconv.convert(make_folder(src, "Metal Slug 4 (Hack)"), d / "o", "a", "mlz")
    assert r.known and r.how == "name" and F.read_mlz(r.path.read_bytes())[1] == {0x40C: 1}
    big = dict(PARTS, P=with_ngh(P9, 0x251))
    (src / "weird.neo").write_bytes(F.neo_bytes(big, 0, "weird"))
    r = cartconv.convert(src / "weird.neo", d / "o", "b", "mlz")
    assert r.how == "ngh" and F.read_mlz(r.path.read_bytes())[1] == {0x400: 1, 0x408: 1}, r
    (src / "weird2.neo").write_bytes(F.neo_bytes(PARTS, 0x256, "weird"))
    r = cartconv.convert(src / "weird2.neo", d / "o", "c", "mlz")
    assert not r.known and F.read_mlz(r.path.read_bytes())[1] == {}, "0x256 asks for a P of 9 MB"


# the sets of the game list that are games of the table, with their NGH and the size of P the table asks of them; the
# numbers are SNK's catalogue numbers, which the .neo header holds
NGH_SETS = {"kof99": (0x251, P9), "garou": (0x253, P9), "mslug3": (0x256, P9), "kof2000": (0x257, P9),
            "mslug4": (0x263, P8), "matrim": (0x266, P8), "mslug5": (0x268, P8), "ms5plus": (0x268, P5),
            "svc": (0x269, P8), "kof2003": (0x271, P9), "kof94": (0x055, P8), "ridhero": (0x006, P8),
            "fatfury2": (0x047, P8), "jockeygp": (0x008, P8)}


def by_ngh(name):
    """What the pipeline gives a game of this set of the list, known only by its NGH: the sizes are the set's."""
    ngh, p = NGH_SETS[name]
    w = games.GAMES[name][1]
    v1, v2 = (w[0x310], w[0x314] + 1) if 0x310 in w else (0, 0)
    return cartconv.settings_for(blank(p=p, s=524288 if ngh == 0x263 else 0, v1=v1, v2=v2, stem="who knows", ngh=ngh))[0]


def ngh_report():
    """[(set, game list's registers, the table's)] of the sets where they differ."""
    return [(n, games.GAMES[n][1], by_ngh(n)) for n in sorted(NGH_SETS) if n in games.GAMES and by_ngh(n) != games.GAMES[n][1]]


def case_ngh_and_name(d):
    got = ngh_report()
    assert not got, got
    assert len([n for n in NGH_SETS if n in games.GAMES]) >= 12, "the sets of the table are in the list"


def case_games_table(d):
    t = games.GAMES
    assert t["mslug"] == ("Metal Slug - Super Vehicle-001", {})
    assert t["kof99"][1] == KOF99 and t["nam1975"][1] == {0x30C: 1, 0x310: 0x200000, 0x314: 0x1FFFFF}
    assert len(t) > 150 and all(isinstance(k, str) and isinstance(v[0], str) for k, v in t.items())
    assert cartconv.lookup("KOF99")[0] == "kof99", "the set name in any case"
    assert cartconv.lookup("Metal Slug - Super Vehicle-001")[0] == "mslug", "or the title"
    assert cartconv.lookup("nosuchgame") is None


def case_find(d):
    full = {"prom": b"p", "crom0": b"c"}
    make_folder(d, "root/a", full)
    make_folder(d, "root/a/inner", full)            # inside a game: not searched
    make_folder(d, "root/b/c", {"PROM": b"p", "CROM0": b"c"})
    make_folder(d, "root/notagame", {"prom": b"p"})
    make_folder(d, "root/notagame/deep", full)       # below a folder that is not a game: found
    (d / "root/x.neo").write_bytes(b"x")
    (d / "root/y").mkdir()
    (d / "root/y/z.MLZ").write_bytes(b"x")
    (d / "root/readme.txt").write_bytes(b"x")
    make_zip(d / "root", "g", full)
    make_zip(d / "root", "junk", {"readme.txt": b"x"})
    got = [p.relative_to(d / "root").as_posix() for p in cartconv.find_games([d / "root"])]
    assert got == ["a", "b/c", "g.zip", "junk.zip", "notagame/deep", "x.neo", "y/z.MLZ"], got      # junk.zip: a MAME set
    assert cartconv.find_games([d / "root/a"]) == [d / "root/a"], "a game given as a folder is one game"
    assert cartconv.find_games([d / "root/readme.txt", d / "root/junk.zip"]) == [d / "root/readme.txt", d / "root/junk.zip"], \
        "files given by name are taken as they are"
    assert cartconv.find_games([d / "root/x.neo", d / "root"])[0] == d / "root/x.neo" and \
        len(cartconv.find_games([d / "root/x.neo", d / "root"])) == 7, "no game twice"
    assert cartconv.find_games([d / "empty"]) == [d / "empty"], "a path that does not exist is left to convert"


def case_names(d):
    n = cartconv.default_name
    assert n(Path("x/kof99")) == "King of Fighters '99, The - Millennium Battle"
    assert n(Path("x/KOF99.zip")) == "King of Fighters '99, The - Millennium Battle"
    assert n(Path("x/Metal Slug - Super Vehicle-001.mlz")) == "Metal Slug - Super Vehicle-001"
    assert n(Path("x/mystery game")) == "mystery game" and n(Path("x/mystery.neo")) == "mystery"
    assert cartconv.set_of(Path("x/Metal Slug - Super Vehicle-001.mlz")) == "mslug" and cartconv.set_of(Path("x/KOF99")) == "kof99"
    c = cartconv.clean_name
    assert c('A: b*c?d"e<f>g|h/i\\j') == "A b c d e f g h i j" and c("  Game. ") == "Game" and c("CON") == "CON_"
    assert c("x" * 300) == "x" * 200
    for bad in ("", " . ", "???"):
        assert raises(c, bad), bad
    a = cartconv.assign_names
    two = [Path("a/Game"), Path("b/Game")]
    got = a(two)
    assert [(x[1], x[2]) for x in got] == [("Game", None), ("Game", "same name as b/Game".replace("b/Game", "a/Game"))], got
    old = dict(games.GAMES)
    try:
        games.GAMES.update(aaa=("Same: Title", {}), bbb=("Same? Title", {}))
        got = a([Path("x/aaa"), Path("x/bbb"), Path("x/kof99")])
        assert [(x[1], x[2]) for x in got] == [("Same Title (aaa)", None), ("Same Title (bbb)", None),
                                               ("King of Fighters '99, The - Millennium Battle", None)], got
        got = a([Path("x/aaa"), Path("x/bbb")], ["Same Title", None])
        assert [(x[1], x[2]) for x in got] == [("Same Title", None), ("Same Title (bbb)", None)], "an edited name stays"
        assert a([Path("x/aaa"), Path("x/bbb")], ["Same Title", "same title"])[1][2], "two edited ones are an error"
    finally:
        games.GAMES.clear()
        games.GAMES.update(old)
    got = a([Path("x/one"), Path("x/two")], ["Mine", "mine"])
    assert got[0][2] is None and got[1][2] == "same name as x/one", got
    assert a([Path("x/one")], ["???"])[0][2], "a name that is nothing usable is the row's error"
    assert [x[1] for x in a([Path("x/kof99"), Path("x/Foo.zip")], fmt="darksoft")] == ["kof99", "Foo"], "folders are the sets"


def case_convert_matrix(d):
    srcs = sources(d)
    for kind, src in srcs.items():
        for fmt in ("mlz", "neo", "darksoft"):
            out = d / f"out-{kind}-{fmt}"
            seen = []
            r = cartconv.convert(src, out, "Game", fmt, progress=seen.append)
            ext = {"mlz": "Game.mlz", "neo": "Game.neo", "darksoft": "Game"}[fmt]
            assert r.path == out / ext and not r.skipped and r.known, (kind, fmt, r)
            assert leftovers(out) == sorted([ext] + (["Game/" + n for n in F.to_files(PARTS)] if fmt == "darksoft" else [])), \
                (kind, fmt, leftovers(out))
            parts, settings = read_out(r, fmt)
            assert parts == PARTS, (kind, fmt)
            if fmt != "darksoft":
                assert settings == KOF99, (kind, fmt, settings)
            assert seen == sorted(seen) and seen[-1] == 1.0 and all(0 <= x <= 1 for x in seen), seen
            assert r.sizes == (sum(map(len, PARTS.values())), sum(p.stat().st_size for p in out.rglob("*") if p.is_file())), r.sizes
    # a P over 8 MB written as prom and prom1 again; the NGH and name of a .neo are kept
    big = dict(PARTS, P=bytes(0x800000) + FILES["prom1"])
    (d / "big.neo").write_bytes(F.neo_bytes(big, 0x42, "Big Game", {}))
    r = cartconv.convert(d / "big.neo", d / "bigout", "Big", "darksoft")
    assert sorted(p.name for p in r.path.iterdir()) == ["crom0", "m1rom", "prom", "prom1", "srom", "vroma0"]
    assert (r.path / "prom1").read_bytes() == FILES["prom1"] and (r.path / "prom").stat().st_size == 0x800000
    r = cartconv.convert(d / "big.neo", d / "bigout", "Big", "mlz")
    h = r.path.read_bytes()[:F.HEADER]
    assert struct.unpack_from("<I", h, 40)[0] == 0x42 and h[44:52] == b"Big Game"
    # the set name given beats the file's
    r = cartconv.convert(srcs["mlz"], d / "o2", "X", "neo", set_name="mslug")
    assert F.read_neo(r.path.read_bytes(), True)[1] == KOF99 and r.how == "file", "a file's own settings come first"
    r = cartconv.convert(srcs["folder"], d / "o3", "X", "neo", set_name="mslug")
    assert F.read_neo(r.path.read_bytes(), True)[1] == {} and r.known and r.how == "name", "then the set's, from --set"


def case_unknown_set(d):
    src = make_folder(d / "src", "mystery")
    r = cartconv.convert(src, d / "o", "mystery", "mlz")
    assert not r.known and r.how == "" and F.read_mlz(r.path.read_bytes()) == (PARTS, {}), "an .mlz has a block, empty"
    r = cartconv.convert(src, d / "o", "mystery", "neo")
    assert not r.known and F.read_neo(r.path.read_bytes(), True) == (PARTS, None), "a .neo has none"
    (d / "src/own.neo").write_bytes(F.neo_bytes(PARTS, 0, "own", {0x400: 3}))
    r = cartconv.convert(d / "src/own.neo", d / "o", "own", "mlz")
    assert r.known and r.how == "file" and F.read_mlz(r.path.read_bytes())[1] == {0x400: 3}, "a file's own settings count"
    (d / "src/plain.neo").write_bytes(F.neo_bytes(PARTS, 0, "plain"))
    assert not cartconv.convert(d / "src/plain.neo", d / "o", "plain", "mlz").known


def fake_lithogen(d):
    """A lithogen that writes a known .neo for any set, says 'unknown romset' for 'nokind' and wants a -p for
    'needsparent'; it notes the folder it was told to write in. Returns the program's path."""
    d.mkdir(parents=True, exist_ok=True)
    (d / "fake.neo").write_bytes(F.neo_bytes(PARTS, 0x1234, "from lithogen", None))
    script = d / "fake_lithogen.py"
    script.write_text(f"""import shutil, sys, zlib
CRC = zlib.crc32(b"parent rom")
a = sys.argv[1:]
out, zip_, parents = a[a.index("-o") + 1], a[-1], a.count("-p")
name = zip_.replace("\\\\", "/").rsplit("/", 1)[1]
open({str(d / "seen.txt")!r}, "a").write(out + "\\n")
if name == "nokind.zip":
    sys.exit(print(zip_ + ": unknown romset: unknown romset 'nokind'", file=sys.stderr) or 1)
if name == "needsparent.zip" and not parents:
    sys.exit(print(zip_ + ": missing ROM file: missing ROM: x.m1 (crc %08x) for set needsparent" % CRC, file=sys.stderr) or 1)
shutil.copy({str(d / "fake.neo")!r}, out)
""")
    # In a frozen program sys.executable is the program itself, so the fake runs on a Python from the PATH
    py = shutil.which("python3") or shutil.which("python") if getattr(sys, "frozen", False) else sys.executable
    assert py, "the selftest of a frozen program needs a Python on the PATH for its fake lithogen"
    if os.name == "nt":
        prog = d / "lithogen.cmd"
        prog.write_text(f'@"{py}" "{script}" %*\r\n')
    else:
        prog = d / "lithogen"
        prog.write_text(f"#!/bin/sh\nexec '{py}' '{script}' \"$@\"\n")
        prog.chmod(prog.stat().st_mode | stat.S_IXUSR)
    return prog


def mame_zip(d, name):
    d.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(d / f"{name}.zip", "w") as z:
        z.writestr("201-p1.p1", b"x" * 64)
    return d / f"{name}.zip"


def case_mame_zip(d):
    prog = fake_lithogen(d)
    tools = {"lithogen": str(prog)}
    z = mame_zip(d, "kof99")
    assert not cartconv.is_game_zip(z) and cartconv.needs(z) == {"lithogen"} and cartconv.needs(make_zip(d, "g")) == set()
    for fmt in ("mlz", "neo"):
        r = cartconv.convert(z, d / "o", "k", fmt, tools=tools)
        parts, settings = read_out(r, fmt)
        assert parts == PARTS and r.known and r.how == "name" and settings == KOF99, (fmt, r, settings)
    r = cartconv.convert(z, d / "o", "k", "darksoft", tools=tools)
    assert read_out(r, "darksoft")[0] == PARTS
    seen = [Path(x) for x in (d / "seen.txt").read_text().split()]
    assert seen and not any(p.parent.exists() for p in seen), "lithogen's temp folder is removed"
    assert not [p for p in (d / "o").iterdir() if p.name.startswith(".") or p.suffix == ".part"]
    # the PATH is searched when no path is given
    old = os.environ["PATH"]
    os.environ["PATH"] = str(d) + os.pathsep + old
    try:
        assert F.read_any(cartconv.convert(z, d / "o2", "k", "neo").path.read_bytes())[0] == PARTS
    finally:
        os.environ["PATH"] = old
    # a clone whose parent lithogen does not know gets the zip beside it that holds the missing ROM
    mame_zip(d, "needsparent")
    assert "lithogen failed" in raises(cartconv.convert, d / "needsparent.zip", d / "o", "np", "mlz", tools=tools)
    with zipfile.ZipFile(d / "daddy.zip", "w") as dz:
        dz.writestr("x.m1", b"parent rom")
    assert cartconv.convert(d / "needsparent.zip", d / "o", "np", "mlz", tools=tools)
    # lithogen's own message comes through; nothing is left behind
    bad = mame_zip(d, "nokind")
    e = raises(cartconv.convert, bad, d / "o3", "nk", "mlz", tools=tools)
    assert e and "nokind.zip" in e and "unknown romset 'nokind'" in e and "lithogen" in e, e
    assert not (d / "o3").exists() or leftovers(d / "o3") == []
    # no lithogen: a clear error naming it and where to get it
    os.environ["PATH"] = str(d / "empty")
    try:
        e = raises(cartconv.convert, z, d / "o4", "k", "mlz")
    finally:
        os.environ["PATH"] = old
    assert e and "lithogen" in e and "github.com/carmiker/lithogen" in e, e


def case_overwrite(d):
    srcs = sources(d)
    for fmt in ("mlz", "neo", "darksoft"):
        r = cartconv.convert(srcs["folder"], d / "o", "G", fmt)
        before = {p: p.read_bytes() for p in r.path.rglob("*") if p.is_file()}
        stamp = [p.stat().st_mtime_ns for p in before]
        again = cartconv.convert(srcs["zip"], d / "o", "G", fmt)
        assert again.skipped and again.path == r.path and again.sizes == (0, 0), fmt
        assert [p.stat().st_mtime_ns for p in before] == stamp, "nothing written"
        for p in before:
            p.write_bytes(b"old")
        again = cartconv.convert(srcs["zip"], d / "o", "G", fmt, overwrite=True)
        assert not again.skipped and {p: p.read_bytes() for p in again.path.rglob("*") if p.is_file()} == before, fmt
        assert not [p for p in (d / "o").iterdir() if p.name.startswith(".") or p.name.endswith(".part")]


def case_cancel(d):
    srcs = sources(d)
    for fmt in ("mlz", "neo", "darksoft"):
        for kind in ("folder", "neo"):
            n = 0
            while True:
                out = d / f"c-{fmt}-{kind}-{n}"
                try:
                    cartconv.convert(srcs[kind], out, "G", fmt, cancel=Counting(n))
                except Cancelled:
                    assert not out.exists() or leftovers(out) == [], (fmt, kind, n, leftovers(out))
                    n += 1
                    continue
                break
            assert n >= 2, (fmt, kind, "cancel is looked at between the steps", n)
    assert not cartconv.convert(srcs["folder"], d / "never", "G", "mlz", cancel=threading.Event()).skipped


def case_pool(d):
    srcs = sources(d)
    plain = cartconv.convert(srcs["folder"], d / "plain", "G", "mlz").path.read_bytes()
    with cartconv.make_pool() as pool:
        r = cartconv.convert(srcs["folder"], d / "pooled", "G", "mlz", pool=pool)
        assert r.path.read_bytes() == plain, "the pool changes nothing"
        for n in range(8):
            out = d / f"pc{n}"
            try:
                cartconv.convert(srcs["zip"], out, "G", "mlz", cancel=Counting(n), pool=pool)
            except Cancelled:
                assert not out.exists() or leftovers(out) == [], (n, leftovers(out))
        class InPool:
            """Cancel that turns true only when convert is waiting for the pool's streams."""
            def is_set(self):
                return sys._getframe(2).f_code.co_name == "run"
        out = d / "waiting"
        try:
            cartconv.convert(srcs["zip"], out, "G", "mlz", cancel=InPool(), pool=pool)
            raise AssertionError("a cancel while the pool works was not seen")
        except Cancelled:
            assert not pool.stop.is_set() and (not out.exists() or leftovers(out) == [])
        pool.stop.set()
        assert raises(cartconv.convert, srcs["folder"], d / "stopped", "G", "mlz", pool=pool), "workers that are told to stop"
        pool.stop.clear()
        assert cartconv.convert(srcs["folder"], d / "after", "G", "mlz", pool=pool).path.read_bytes() == plain, "usable after"


def case_write_fails(d):
    srcs = sources(d)
    real = cartconv._write

    def half_then_full(path, data):
        real(path, data[:len(data) // 2])
        raise OSError(28, "No space left on device")

    def corrupt(path, data):
        real(path, data[:-1] + bytes([data[-1] ^ 1]))
    try:
        for fmt in ("mlz", "neo", "darksoft"):
            cartconv._write = half_then_full
            m = raises(cartconv.convert, srcs["folder"], d / f"full-{fmt}", "G", fmt)
            assert m and "No space left" in m and str(srcs["folder"]) in m, (fmt, m)
            assert leftovers(d / f"full-{fmt}") == [], (fmt, leftovers(d / f"full-{fmt}"))
            cartconv._write = corrupt
            m = raises(cartconv.convert, srcs["folder"], d / f"bad-{fmt}", "G", fmt)
            assert m and "read back" in m, (fmt, m)
            assert leftovers(d / f"bad-{fmt}") == [], (fmt, leftovers(d / f"bad-{fmt}"))
        # an old copy is still there when the new one fails
        cartconv._write = real
        r = cartconv.convert(srcs["folder"], d / "keep", "G", "mlz")
        was = r.path.read_bytes()
        cartconv._write = corrupt
        assert raises(cartconv.convert, srcs["neo"], d / "keep", "G", "mlz", overwrite=True)
        assert r.path.read_bytes() == was and leftovers(d / "keep") == ["G.mlz"]
    finally:
        cartconv._write = real


def case_source_is_output(d):
    srcs = sources(d)
    out = d / "src"
    m = raises(cartconv.convert, srcs["mlz"], out, "other", "mlz", overwrite=True)
    assert m and "would overwrite the source" in m, m
    assert raises(cartconv.convert, srcs["mlz"], out, "other", "mlz"), "also without overwrite: it is an error, not a skip"
    assert raises(cartconv.convert, srcs["neo"], out, "kof99", "neo")
    assert raises(cartconv.convert, srcs["folder"], out, "kof99", "darksoft")
    assert srcs["mlz"].read_bytes() == F.mlz_bytes(PARTS, 0x1234, "named", KOF99), "the source is untouched"
    m = raises(cartconv.convert, srcs["folder"], srcs["folder"].parent, "kof99", "darksoft", overwrite=True)
    assert m and "would overwrite the source" in m
    assert sorted(p.name for p in srcs["folder"].iterdir()) == sorted(FILES), "and its files are still there"


def case_refusals(d):
    src = d / "src"
    src.mkdir()
    good = F.mlz_bytes(PARTS, 0, "g", {})
    junk = bytearray(good)
    junk[F.HEADER:F.HEADER + 64] = rb(64)
    (src / "junk.mlz").write_bytes(bytes(junk))
    (src / "cut.neo").write_bytes(F.neo_bytes(PARTS)[:-5])
    (src / "random.mlz").write_bytes(b"hello" * 1000)
    (src / "text.txt").write_bytes(b"hello")
    (src / "fake.zip").write_bytes(b"not a zip")
    make_zip(src, "empty", {"readme.txt": b"x"})
    (src / "emptydir").mkdir()
    (src / "pdir").mkdir()
    (src / "pdir/readme.txt").write_bytes(b"x")
    cases = [("junk.mlz", "not an LZMA stream"), ("cut.neo", "size does not match the header"),
             ("random.mlz", "not a .neo or an .mlz"), ("text.txt", "not a game this converter reads"), ("fake.zip", "not a zip"),
             ("empty.zip", "lithogen"), ("emptydir", "no game files"), ("missing.neo", "No such file"),
             ("pdir", "no game files")]
    for name, why in cases:
        m = raises(cartconv.convert, src / name, d / "o", "G", "mlz")
        assert m and why.lower() in m.lower() and name in m, (name, m)
    assert leftovers(d / "o") == [], "a refused game leaves nothing"
    m = raises(cartconv.convert, src / "junk.mlz", d / "o", "G", "zip")
    assert m and "mlz, neo or darksoft" in m, m
    for bad in ("", "...", "??"):
        assert "usable" in (raises(cartconv.convert, src / "junk.mlz", d / "o", bad, "mlz") or ""), bad
    many = {0x300 + 4 * i: 1 for i in range(61)}
    for bad in ({0x100: 1}, many):
        try:
            F.neo_bytes(PARTS, 0, "m", bad)
        except ValueError:
            continue
        raise AssertionError("a bad settings block was written")
    # a settings table the converter was given that cannot be written
    old = dict(games.GAMES)
    try:
        games.GAMES["badreg"] = ("Bad", {0x100: 1})
        m = raises(cartconv.convert, make_folder(src, "badreg"), d / "o", "G", "mlz")
        assert m and "0x100" in m and "badreg" in m, m
    finally:
        games.GAMES.clear()
        games.GAMES.update(old)


def case_no_space(d):
    srcs = sources(d)
    real = cartconv.shutil.disk_usage
    cartconv.shutil.disk_usage = lambda p: type("U", (), {"free": 10})()
    try:
        m = raises(cartconv.convert, srcs["folder"], d / "full", "G", "mlz")
    finally:
        cartconv.shutil.disk_usage = real
    assert m and "bytes free" in m and leftovers(d / "full") == [], m


def run_cli(*args):
    from cartconv import cli
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        try:
            code = cli.main(list(args))
        except SystemExit as e:
            code = e.code if isinstance(e.code, int) else 2
    return code, out.getvalue() + err.getvalue()


def case_cli(d):
    srcs = sources(d)
    other = make_folder(d / "src", "mystery")
    out = d / "cli"
    code, o = run_cli(str(srcs["folder"]), str(srcs["zip"].parent / "nothing"), str(out))
    assert code == 1 and "nothing" in o, (code, o)       # one source is missing: the other still converts
    assert leftovers(out) == ["King of Fighters '99, The - Millennium Battle.mlz"], leftovers(out)
    code, o = run_cli(str(srcs["folder"].parent), str(out), "--format", "neo")
    assert code == 1 and "same name" in o, (code, o)     # four sources named the same, three of them refused
    code, o = run_cli(str(other), str(out), "--format", "darksoft")
    assert code == 0 and "mystery" in o and "not in the game list" in o and (out / "mystery/prom").is_file(), (code, o)
    assert "not in the game list" not in run_cli(str(srcs["folder"]), str(d / "cli2"))[1], "a known game says nothing"
    code, o = run_cli(str(other), str(out), "--format", "darksoft")
    assert code == 0 and "already there" in o, (code, o)
    code, o = run_cli(str(other), str(out), "--format", "darksoft", "--overwrite")
    assert code == 0 and "already there" not in o, (code, o)
    f = d / "one.neo"
    code, o = run_cli(str(srcs["mlz"]), str(f))          # a DEST that ends in .neo or .mlz is the file
    assert code == 0 and F.read_neo(f.read_bytes(), True) == (PARTS, KOF99), (code, o)
    code, o = run_cli(str(srcs["folder"]), str(d / "two.mlz"), "--set", "mslug")
    assert code == 0 and F.read_mlz((d / "two.mlz").read_bytes()) == (PARTS, {}), (code, o)
    code, o = run_cli(str(srcs["mlz"]), str(d / "three.mlz"), "--set", "mslug")
    assert code == 0 and F.read_mlz((d / "three.mlz").read_bytes()) == (PARTS, KOF99), "the file's own settings stay"
    assert (d / "three.mlz").read_bytes()[44:49] == b"named", "and its name"
    code, o = run_cli(str(srcs["folder"]), str(srcs["zip"]), str(d / "x.mlz"))
    assert code == 2 or code == 1, (code, o)
    assert run_cli(str(d / "emptyfolder"), str(d / "x"))[0] != 0
    assert run_cli("--no-such-option")[0] != 0
    assert run_cli(str(srcs["mlz"]), str(d / "t.mlz"), "--name", "X")[0] == 2
    code, o = run_cli(str(srcs["folder"]), str(srcs["zip"]), str(d / "m"), "--name", "X")
    assert code == 2 and "take one game" in o, (code, o)


def run():
    with tempfile.TemporaryDirectory() as root:
        cases = [(k, v) for k, v in globals().items() if k.startswith("case_")]
        for name, case in cases:
            d = Path(root) / name
            d.mkdir()
            case(d)
    print(f"selftest ok, {len(cases)} cases")
