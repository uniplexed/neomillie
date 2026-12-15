# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""The command of tools/cart_convert.py."""
import argparse
import multiprocessing
import pathlib

import cartconv
from cartconv import ConvertError

USAGE = "python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite] [--lithogen PATH]"


def main(argv):
    if argv == ["--selftest"]:
        from cartconv import selftest
        selftest.run()
        return 0
    ap = argparse.ArgumentParser(prog="cart_convert.py", usage=USAGE + "\n       python cart_convert.py --selftest",
                                 description="Cartridge games as .mlz or .neo files, or as Darksoft folders.")
    ap.add_argument("paths", nargs="+", metavar="SOURCE... DEST")
    ap.add_argument("--format", choices=cartconv.FORMATS, help="mlz (the default), neo, or darksoft")
    ap.add_argument("--overwrite", action="store_true", help="write over a game already in DEST")
    ap.add_argument("--name", help="the output's name, with one game only")
    ap.add_argument("--lithogen", help="the path of lithogen, which turns a MAME .zip into a game (else the PATH)")
    ap.add_argument("--set", dest="set_name", help="the set's name for the game list's settings, with one game only")
    a = ap.parse_args(argv)
    if len(a.paths) < 2:
        ap.error("needs at least one SOURCE and a DEST")
    dest = pathlib.Path(a.paths[-1])
    fmt = a.format
    if dest.suffix.lower() in (".neo", ".mlz"):         # DEST is the file
        if len(a.paths) != 2 or a.name:
            ap.error("a DEST that is a file takes one SOURCE and no --name")
        if fmt and fmt != dest.suffix.lower()[1:]:
            ap.error(f"--format {fmt}, and DEST ends in {dest.suffix}")
        fmt, found, names, dest = dest.suffix.lower()[1:], [pathlib.Path(a.paths[0])], [dest.stem], dest.parent
    else:
        fmt = fmt or "mlz"
        found = cartconv.find_games(pathlib.Path(p) for p in a.paths[:-1])
        if not found:
            ap.error("no games found")
        if (a.name or a.set_name) and len(found) > 1:
            ap.error(f"--name and --set take one game, and {len(found)} were found")
        names = [a.name] if a.name else None
    failed = False
    for source, name, error in cartconv.assign_names(found, names, fmt):
        try:
            if error:
                raise ConvertError(error)
            r = cartconv.convert(source, dest, name, fmt, overwrite=a.overwrite, set_name=a.set_name,
                                tools={"lithogen": a.lithogen} if a.lithogen else None)
        except (ConvertError, OSError) as e:
            print(f"{source}: {e}", flush=True)
            failed = True
            continue
        if r.skipped:
            print(f"{name}: already there", flush=True)
        else:
            print(f"{name}: {r.sizes[0]:,} bytes in the regions, {r.sizes[1]:,} written"
                  + ("" if r.known else ", not in the game list"), flush=True)
    return 1 if failed else 0


def run(argv):
    multiprocessing.freeze_support()
    return main(argv)
