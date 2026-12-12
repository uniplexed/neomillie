# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Show only the cartridge games that are on the SD card: python uniplexed-NeoMillie-games.py [SD] [--all]

The core's zip puts one instance JSON per supported game in Assets/ng/uniplexed.NeoMillie/, and the Pocket lists them
all, whether the game's folder is on the card or not. This script moves the JSON of every game whose folder in
Assets/ng/common/ lacks a file to uniplexed-NeoMillie-hidden/ at the card's root, and moves back the ones whose files
are now there. --all moves every hidden game back. SD defaults to the folder this script is in, the card's root when it
comes from the zip. Run it again after adding games or unzipping a new version. Python 3.8 or newer, standard library.
"""
import argparse
import json
import pathlib
import sys
import tempfile

CORE = "uniplexed.NeoMillie"
HIDDEN = "uniplexed-NeoMillie-hidden"


def has_files(sd, path):
    """True when every file the instance JSON loads is in its folder."""
    inst = json.loads(path.read_text(encoding="utf-8"))["instance"]
    folder = sd / "Assets" / "ng" / "common" / inst["data_path"]
    return all((folder / s["filename"]).is_file() for s in inst["data_slots"])


def sync(sd, show_all):
    """(shown, hidden) game counts after moving each JSON to where it belongs."""
    shown, hidden = sd / "Assets" / "ng" / CORE, sd / HIDDEN
    if not shown.is_dir():
        sys.exit(f"{shown} not found: give the SD card's root, where Assets is")
    if hidden.is_dir():
        for j in sorted(hidden.glob("*.json")):
            if (shown / j.name).exists():
                j.unlink()                  # a new version of the core brought it back: keep the new copy
            elif show_all or has_files(sd, j):
                j.replace(shown / j.name)
    if not show_all:
        for j in sorted(shown.glob("*.json")):
            if not has_files(sd, j):
                hidden.mkdir(exist_ok=True)
                j.replace(hidden / j.name)
    if hidden.is_dir() and not any(hidden.iterdir()):
        hidden.rmdir()
    n_hidden = len(list(hidden.glob("*.json"))) if hidden.is_dir() else 0
    return len(list(shown.glob("*.json"))), n_hidden


def selftest():
    def game(sd, title, folder, files):
        inst = {"instance": {"data_path": folder, "data_slots": [{"id": i, "filename": f} for i, f in enumerate(files)]}}
        (sd / "Assets" / "ng" / CORE / f"{title}.json").write_text(json.dumps(inst), encoding="utf-8")

    with tempfile.TemporaryDirectory() as t:
        sd = pathlib.Path(t)
        (sd / "Assets" / "ng" / CORE).mkdir(parents=True)
        (sd / "Assets" / "ng" / "common" / "a").mkdir(parents=True)
        for f in ("prom", "srom"):
            (sd / "Assets" / "ng" / "common" / "a" / f).write_bytes(b"x")
        game(sd, "Game A", "a", ["prom", "srom"])
        game(sd, "Game B", "b", ["prom"])
        game(sd, "Game C", "a", ["prom", "prom1"])          # folder there, one file missing
        assert sync(sd, False) == (1, 2)
        assert sorted(p.name for p in (sd / HIDDEN).iterdir()) == ["Game B.json", "Game C.json"]
        assert sync(sd, False) == (1, 2)                     # nothing to do the second time
        (sd / "Assets" / "ng" / "common" / "a" / "prom1").write_bytes(b"x")
        assert sync(sd, False) == (2, 1)                     # a game added to the card comes back
        game(sd, "Game B", "b", ["prom"])                    # a new zip unzipped over the card
        assert sync(sd, False) == (2, 1) and (sd / HIDDEN / "Game B.json").exists()
        assert sync(sd, True) == (3, 0) and not (sd / HIDDEN).exists()
    print("selftest passed")


def main(argv):
    ap = argparse.ArgumentParser(description="Show only the cartridge games whose files are on the SD card.")
    ap.add_argument("sd", nargs="?", default=pathlib.Path(__file__).resolve().parent, type=pathlib.Path,
                    help="the SD card's root (default: this script's folder)")
    ap.add_argument("--all", action="store_true", help="show every game again")
    ap.add_argument("--selftest", action="store_true", help=argparse.SUPPRESS)
    a = ap.parse_args(argv)
    if a.selftest:
        selftest()
        return 0
    shown, hidden = sync(a.sd, a.all)
    print(f"{shown} games in the list, {hidden} hidden in {a.sd / HIDDEN}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
