# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""The cores' icon: Millie, a dog, with the core's console beside her. python tools/make_icon.py --selftest

icon_bytes(cd) is the file icon.bin of a core folder, in Analogue's format (packaging-a-core, "Graphical Asset
Formats"): 36 x 36 pixels of 16 bits, brightness in the upper 8 bits (fully on is 0xFF00), stored rotated 90
degrees counter-clockwise. The brightness byte comes first in the file, as in Analogue's template icon.
On the Pocket's light menu fully on is dark ink and 0 is the menu's own background, so a dark mark takes a high value.
Millie and her outline are the same as in MillieX68000's icon, so the cores' icons match; the cartridge core has a
Neo Geo AES beside her, the CD core a Neo Geo CD top loader with its disc. The art is drawn here as text, one
character a pixel, so no image library is needed; make_logo.py colours the same marks for the project's logo.
"""
import sys

SIZE = 36
# Value of each mark: "." is off and the outside, "K" her outline, eyes and nose, "#" her cream fur, faint, "+" and "-"
# her tan ears and their darker strands, "*" an eye's glint, "h" the harness, "t" her tongue. The consoles: "k" their
# outline, "a" the body, "s" its lighter top and stripes, "c" the cartridge, "b" and "l" its label, "d", "e" and "g" the disc
LEVEL = {".": 0, "K": 255, "#": 30, "+": 120, "-": 175, "*": 0, "h": 225, "t": 145,
         "k": 255, "a": 225, "s": 145, "c": 190, "b": 255, "l": 90, "d": 120, "e": 175, "g": 0}

MILLIE = [
    "....................................",
    ".............KKKKKKKKKK.............",
    "............KK#KK##KK#KK............",
    "......KKKK..K##########K..KKKK......",
    "....KKK++KKKK##########KKKK++KKK....",
    "...KK+++++K##############K+++++KK...",
    "...K++++++################++++++K...",
    "..KK+++++##################+++++KK..",
    "..K++++++##################++++++K..",
    "..K+++-+####################++-++K..",
    "..K+++-+####################++-++K..",
    "..K+++-+###KKKK######KKKK###++-++K..",
    "..K+++++###K*KK######K*KK###+++++K..",
    "..K++-+####KKKK######KKKK####++-+K..",
    "..K++-++###KKKK######KKKK###+++-+K..",
    "..K++-++###KKKK######KKKK###+++-+K..",
    ".KK+++++#########KK#########+++++KK.",
    "KK+++-+#########KKKK#########++-++KK",
    "K++++-+#########KKKK#########++-+++K",
    "K++++-+##########KK##########++-+++K",
    "K++++++#######K##KK##K#######++++++K",
    "KK++-++########K####K########+++-+KK",
    ".KK+-++#########KKKK#########+++-KK.",
    "..KKK+KKK########tt########KKKKKKK..",
    "....KKK.KKKKKKKKKttKKKKKKKKK.KKK.K..",
    ".........KKK############KK..........",
    ".......KKKhh############hK..........",
    "......KK###hh##########hhK..........",
    ".....KK#####hh########hh#K..........",
    ".....K#######hh######hh##K..........",
    ".....K########hh####hh###K..........",
    ".....K#########hh##hh####K..........",
    ".....K########hhhhhhhh###K..........",
    ".....K########hhhhhhhh###K..........",
    ".....K########hhhhhhhh###K..........",
    ".....KK##########hh##########KK.....",
]

# Each console is a patch with its top left at (x, y), in front of her right side; "." keeps Millie's pixel
AES = ([
    "...kkkkkkkk..",
    "...kcccccck..",
    "...kbcbllck..",
    "...kbcbllck..",
    "...kbccccck..",
    "..kkcccccckk.",
    ".kaaaaaaaaaak",
    "kassaaaaaaaak",
    "ksssssssssssk",
    "kaaaaaaaaaaak",
    "ksassaasassak",
    "kkkkkkkkkkkkk",
], 22, 23)
NEOGEOCD = ([
    ".kkkkkkkkk",
    "kaakkkkkaak",
    "kaasssssaak",
    "kaasssssaak",
    "keaaaaaaaak",
    "kssaaaaassk",
    "kaasssssaak",
    "kkkkkkkkkkk",
    "ksskkkkkssk",
    ".kkkkkkkkk",
], 22, 25)
DISC = ([
    ".kkk.",
    "kdgdk",
    "kegek",
    "kdedk",
    ".kkk.",
], 30, 30)


def art(cd):
    """Rows of marks, top to bottom; cd=True is the CD core's icon."""
    rows = [list(r) for r in MILLIE]
    for marks, px, py in (NEOGEOCD, DISC) if cd else (AES,):
        for j, r in enumerate(marks):
            for i, c in enumerate(r):
                if c != ".":
                    rows[py + j][px + i] = c
    return rows


def pixels(cd):
    """Rows of brightness values, top to bottom, not yet rotated."""
    return [[LEVEL[c] for c in r] for r in art(cd)]


def icon_bytes(cd):
    """The 2,592 bytes of icon.bin."""
    rows = pixels(cd)
    out = bytearray()
    for y in range(SIZE):               # rotated 90 degrees counter-clockwise: new (x, y) is old (SIZE-1-y, x)
        for x in range(SIZE):
            out += bytes((rows[x][SIZE - 1 - y], 0))
    return bytes(out)


def selfcheck():
    assert len(MILLIE) == SIZE and all(len(r) == SIZE for r in MILLIE)
    for marks, px, py in (AES, NEOGEOCD, DISC):
        assert all(px + len(r) <= SIZE for r in marks) and py + len(marks) <= SIZE
    assert set("".join(MILLIE + AES[0] + NEOGEOCD[0] + DISC[0])) <= set(LEVEL)
    cart, cd = icon_bytes(False), icon_bytes(True)
    assert len(cart) == len(cd) == SIZE * SIZE * 2 == 2592
    assert cart != cd
    # her left eye's glint is off at (12, 12), in an eye fully on; rotated counter-clockwise it is at x = 12, y = SIZE-1-12
    assert MILLIE[12][12] == "*" and MILLIE[13][13] == "K"
    at = ((SIZE - 1 - 12) * SIZE + 12) * 2
    assert cart[at:at + 2] == bytes((0, 0)) and cart[((SIZE - 1 - 13) * SIZE + 13) * 2] == 255
    # the consoles keep the right margin of MillieX68000's towers: nothing of theirs in the last column
    assert all(art(cd)[y][SIZE - 1] == "." for cd in (False, True) for y in range(23, SIZE - 1))


def main(argv):
    if argv != ["--selftest"]:
        sys.exit("usage: make_icon.py --selftest")
    selfcheck()
    print("make_icon: ok")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
