# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Cartridge games as one .mlz or .neo file each, or as Darksoft folders.

    python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite] [--name NAME] [--set SET] [--lithogen PATH]
    python cart_convert.py SOURCE OUT.mlz|OUT.neo
    python cart_convert.py --selftest

SOURCE is a Darksoft folder (prom, srom, m1rom, vroma0, crom0 and the rest), a .zip of one, a MAME romset .zip, a .neo
or an .mlz, or a folder searched for them: a folder with prom and crom0 is one game and is not searched further. Each game becomes
DEST/NAME.mlz (the default), DEST/NAME.neo or the folder DEST/NAME. NAME is the game list's title of a known set
("Metal Slug - Super Vehicle-001"), else the folder's or file's name; for darksoft it is the set's name, which the game
list's JSON files point at. For the core's layout on an SD card, DEST is <SD>/Assets/ng/uniplexed.NeoMillie for .mlz and
.neo, <SD>/Assets/ng/common for darksoft. A DEST that ends in .mlz or .neo is that file, from one SOURCE.

The settings the core needs go into an .mlz or .neo, from the first of these that has them: the file's own block; the
game list (tools/make_game_jsons.py) by the set's name, which is --set or the folder's, the zip's or the file's name,
also compared by title and ignoring case, punctuation and a part after " - " or in brackets, when the sets it fits agree;
MiSTer's table by NGH number (the .neo header's, else the word at 0x108 of P); and the V2 registers from the sizes of V1
and V2. A game needing none says nothing; one found by none of them says it is not in the game list.
A MAME .zip goes through lithogen (https://github.com/carmiker/lithogen), on the PATH, beside this script or given with
--lithogen; the .neo it makes is then converted like any other. A split-set clone finds its parent zip beside it.
The sources are only read. A game already in DEST is skipped unless --overwrite is given; one that fails leaves nothing
behind. Python 3.8 or newer, standard library only. The work is done by the cartconv package beside this script.

The file layout. Both .neo and .mlz start with the 4,096-byte .neo header: NEO and the version (.neo) or MLZC (.mlz), the
sizes of P, S, M, V1, V2 and C as little-endian words at 4..24, NGH at 40, name at 44. At byte 512 a block, in both
(rtl/pocket/cart_file.sv): MLZ and 1, a zero word, the stored sizes of P, S, M, V1, V2 and C (a .neo: its sizes), up to
60 pairs {register of apf_regs.svh, value} ended by a register of 0xFFFFFFFF. A .neo without the block runs with the
default settings. The regions follow in the order P, S, M, V1, V2, C. P is prom followed by prom1, V1 is vroma0, V2 is
empty for a folder. A .neo holds C with bytes 1 and 2 of every 4 swapped against crom0, which the core swaps back; an
.mlz holds C as crom0. An .mlz holds S and M raw, and P, V and C as one raw LZMA1 stream each (lc = lp = pb = 0, 4 KB
dictionary, as MillieLZ), or raw when the stream does not shrink. V1 and V2 are one stream, V1 followed by V2, its size
in V1's stored field and 0 in V2's; raw, each has its own size as in a .neo. A region is padded with zeros to a multiple
of 512 bytes, which its stored size does not count.
"""
import pathlib
import sys

sys.dont_write_bytecode = True     # no __pycache__ in tools/
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from cartconv import cli  # noqa: E402

if __name__ == "__main__":
    sys.exit(cli.run(sys.argv[1:]))
