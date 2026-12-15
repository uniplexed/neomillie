# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""The per-game settings MiSTer picks by NGH number, for a game that is not in the game list by name.

After the table `neo_quirks` in MiSTer's neogeo_loader.cpp (Main_MiSTer, GPL), read on 2026-12-12, with its conditions on
the sizes of P and S and on two bytes of the name. Where this differs, so that the files other tools write work: The
King of Fighters '99 and 2000 also get the wait state the game list (from MiSTer's romsets.xml) gives them; Metal Slug 3
with 5 MB of P (the cartridge without SMA) gets its CMC setting, as that list has it; The King of Fighters 2000 gets SMA
only with 9 MB of P; the Korean '99's number, 0x151, is read as 0x251; and SNK vs. Capcom also with 9 MB of P.

MiSTer's quirks are fields of its configuration: rwait and pwait (rom_wait and p_wait), cmc, sma, pvc, hw (1 PRO-CT0, 2
Link), xram and ms5p; "mir" has no register here. tools/make_game_jsons.py turns the same fields, from the XML, into the
registers of apf_regs.svh; this file's registers() is the same mapping, and the self-test keeps the two equal.
"""
P9, P8, P5 = 9437184, 8388608, 5242880      # 9 MB, 8 MB, 5 MB of P
KEYS = ("rom_wait", "p_wait", "sma", "pvc", "cmc", "ct0", "link", "ms5p", "xram")
REGS = (0x400, 0x404, 0x408, 0x40C, 0x410, 0x500, 0x504)     # C1_WAIT, PCHIP_MAIN, PCHIP_SUB, CMC, CART, MS5P, XRAM


def registers(**fields):
    """{register: value} of the fields, as make_game_jsons.registers gives them."""
    a = dict.fromkeys(KEYS, 0)
    hw = fields.pop("hw", 0)
    a.update(fields, ct0=int(hw == 1), link=int(hw == 2))
    wait = a["rom_wait"] << 2 | a["p_wait"]
    out = {}
    for reg, v in zip(REGS, (wait, a["pvc"], a["sma"], a["cmc"], a["ct0"] or a["link"] * 2, a["ms5p"], a["xram"])):
        if v:
            out[reg] = v
    return out


def settings(ngh, p, s, name):
    """The registers MiSTer's table gives the game with that NGH, size of P and of S (bytes) and name (the header's 33
    bytes), {} for a game of the table that needs none, None for an NGH that is not in it or a game whose sizes do not
    fit the row."""
    r = registers
    if ngh == 0x022:
        return {}                                       # mir
    if ngh == 0x050:
        return r(rom_wait=1)
    if ngh in (0x052, 0x047):
        return r(hw=1)
    if ngh == 0x006:
        return r(hw=2)
    if ngh == 0x263:
        return r(cmc=1) if s == 524288 else None
    if ngh == 0x253:
        if name[27:28] == b"A":
            return r(sma=3, cmc=1)                      # at any size of P
        return r(cmc=1, sma=2) if p == P9 else None
    if ngh in (0x251, 0x151):                           # 0x151: the Korean '99
        return r(sma=1, p_wait=1) if p == P9 else None
    if ngh == 0x257:
        return r(cmc=2, sma=5, p_wait=1) if p == P9 else r(cmc=2)    # without 9 MB: the set with no SMA
    if ngh == 0x271:
        return r(cmc=2, pvc=1) if p == P9 else None
    if ngh == 0x055:
        return r(rom_wait=1, p_wait=1)                  # and mir
    if ngh == 0x266:
        return r(cmc=2)
    if ngh == 0x256:
        if p == P5:
            return r(cmc=1)                             # the cartridge without SMA, as the game list has it
        return r(cmc=1, sma=4) if p == P9 else None
    if ngh == 0x268:
        if p == P8:
            return r(pvc=1)
        return r(ms5p=1) if p == P5 else None
    if ngh == 0x269:
        if name[15:16] == b"S":
            return r(pvc=1)                             # at any size of P
        return r(cmc=2, pvc=1) if p in (P8, P9) else None          # P9: a PCB set with a blank megabyte
    if ngh in (0x008, 0x3E7):
        return r(xram=1)
    return None
