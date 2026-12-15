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
are now there. --all moves every hidden game back. Version 0.6.1 kept clone sets, and their memory cards in
Saves/ng/{core}/, in an _alternatives/ subfolder: the script moves them up to the single list, dropping a JSON already
there and leaving a card whose name is taken, with a line that names it. A JSON that is not a game entry, or whose
data_path is not a folder under Assets/ng/common, stays where it is. SD defaults to the folder this script is in, the
card's root when it comes from the zip. Run it again after adding games or unzipping a new version. Python 3.8 or
newer, standard library. The NeoMillie Games plugin for pupdate and Pocket Sync follows the same rules and shares the
hidden folder, so either can undo the other.
"""
import argparse
import json
import os
import pathlib
import sys
import tempfile

CORE = "uniplexed.NeoMillie"
HIDDEN = "uniplexed-NeoMillie-hidden"
ALT = "_alternatives"            # 0.6.1 subfolder for clone sets, now merged into the main list
COMMON = "Assets/ng/common"


def listing(d):
    """{lower-case name: (name, is folder)} of d's entries, compared without case as the Pocket's exFAT card does;
    None when d is not there."""
    try:
        with os.scandir(d) as it:
            return {e.name.lower(): (e.name, e.is_dir()) for e in it}
    except FileNotFoundError:
        return None


def jsons(entries):
    """The names of the .json files in a listing, leaving out dot files such as macOS's ._ companions."""
    return [n for k, (n, is_dir) in sorted(entries.items())
            if not is_dir and k.endswith(".json") and not n.startswith(".")]


def refuse(text):
    raise ValueError(text)


def finite(text):
    x = float(text)
    if x in (float("inf"), float("-inf")):
        raise ValueError(text)
    return x


def instance(data):
    """(data_path, file names) of an instance JSON, or None when the bytes are not one. Strict, so that this script
    and the plugin, whose parser takes less, agree on every file."""
    try:
        v = json.loads(data.decode("utf-8"), parse_constant=refuse, parse_float=finite)
        json.dumps(v, ensure_ascii=False).encode("utf-8")           # a lone surrogate is not text
        inst = v["instance"]
        path, files = inst["data_path"], [s["filename"] for s in inst["data_slots"]]
    except (ValueError, KeyError, TypeError, RecursionError):
        return None
    if not isinstance(inst["data_slots"], list) or not all(isinstance(x, str) for x in [path] + files):
        return None
    return path, files


class Run:
    """One pass over a card: the counts for its last line and the lines it prints on the way."""

    def __init__(self, sd, out=print):
        self.sd, self.out = sd, out
        self.shown = self.hidden = self.other = self.problems = self.checked = self.total = 0
        self.games = False       # the listing of Assets/ng/common, read when the first game needs it

    def problem(self, path, what):
        self.problems += 1
        self.out(f"Problem: {path}: {what}")

    def change(self, path, what, do, *args):
        """One change to the card; when it fails a line names the path and the run goes on."""
        try:
            do(*args)
            return True
        except OSError as e:
            self.problem(path, f"{what}: {e}")
            return False

    def rename(self, a, b):
        return self.change(a, f"could not be moved to {b}", os.rename, a, b)

    def listing(self, d):
        try:
            return listing(d)
        except OSError as e:
            self.problem(d, f"could not be listed: {e}")
            return None

    def progress(self):
        self.checked += 1
        if self.checked % 25 == 0:
            self.out(f"{self.checked} of {self.total} checked")

    def game_folder(self, data_path):
        """The listing of the folder data_path names under common, None when it is not there. The path is followed
        through the listings, one name at a time; raises ValueError with the reason when it would leave common or
        goes through a file."""
        parts = data_path.split("/")
        if data_path.startswith("/") or "\\" in data_path or ".." in parts:
            raise ValueError(f"its data_path, {json.dumps(data_path, ensure_ascii=False)}, is not a folder in {COMMON}")
        at = self.sd / COMMON
        try:
            if self.games is False:
                self.games = listing(at)
            entries = self.games
            for part in parts:
                if part in ("", "."):
                    continue
                if entries is None:
                    break
                name, is_dir = entries.get(part.lower(), (None, False))
                if name is None:
                    return None
                if not is_dir:
                    raise ValueError(f"its data_path, {json.dumps(data_path, ensure_ascii=False)}, names a file, "
                                     "not a folder")
                at = at / name
                entries = listing(at)
        except OSError as e:
            raise ValueError(f"{at} could not be listed: {e}")
        return entries

    def check(self, path):
        """'complete' when every file the instance JSON loads is in its folder, 'incomplete', 'not an entry' when
        the JSON cannot be read as an instance, or 'problem' (already reported): the last two stay where they are."""
        self.progress()
        try:
            with open(path, "rb") as f:
                data = f.read((1 << 20) + 1)
        except OSError as e:
            self.problem(path, f"could not be read: {e}")
            return "problem"
        inst = instance(data) if len(data) <= 1 << 20 else None    # an instance JSON is far smaller than 1 MiB
        if inst is None:
            return "not an entry"
        try:
            have = self.game_folder(inst[0]) or {}
        except ValueError as e:
            self.problem(path, str(e))
            return "problem"
        # a folder with a file's name is not that file
        return "complete" if all(have.get(f.lower(), ("", True))[1] is False for f in inst[1]) else "incomplete"

    def flatten(self, base, top):
        """Move the JSONs that 0.6.1 put in base/_alternatives/ up to base, dropping those already there."""
        if top.get(ALT, ("", False))[1] is not True:
            return
        alt = self.listing(base / ALT)
        if alt is None:
            return
        for n in jsons(alt):
            there = top.get(n.lower())
            if there is None:
                if self.rename(base / ALT / n, base / n):
                    top[n.lower()] = (n, False)
                    del alt[n.lower()]
            elif there[1]:
                self.problem(base / ALT / n, "a folder has its name in the list, so it stays")
            elif self.change(base / ALT / n, "could not be removed", os.remove, base / ALT / n):
                del alt[n.lower()]
        if not alt and self.change(base / ALT, "could not be removed", os.rmdir, base / ALT):
            del top[ALT]


def sync(sd, show_all, out=print):
    """Moves each JSON to where it belongs, saying what it does through out, and returns the Run with its counts.
    Raises FileNotFoundError when the core's list is not on the card; anything else odd is a line and the run goes
    on."""
    try:
        in_ng = listing(sd / "Assets" / "ng") or {}
    except OSError:
        in_ng = {}
    core, is_dir = in_ng.get(CORE.lower(), (CORE, False))
    shown, hidden = sd / "Assets" / "ng" / core, sd / HIDDEN
    list_now = listing(shown) if is_dir else None
    if list_now is None:
        raise FileNotFoundError(f"{shown} is not on the card: give the SD card's root, where Assets is")
    run = Run(sd, out)
    if in_ng.get("common", ("", False))[1] is not True:
        run.games = None
    run.flatten(shown, list_now)
    can_hide = True                 # without a hidden folder that can be listed nothing is hidden or brought back
    try:
        hidden_now = listing(hidden)
    except OSError as e:
        run.problem(hidden, f"could not be listed: {e}")
        hidden_now, can_hide = None, False
    if hidden_now is not None:
        run.flatten(hidden, hidden_now)

    saves = sd / "Saves" / "ng" / CORE
    try:
        has_saves = (listing(sd / "Saves" / "ng") or {}).get(CORE.lower(), ("", False))[1] is True
    except OSError:
        has_saves = False
    top = run.listing(saves) if has_saves else None
    if top is not None and top.get(ALT, ("", False))[1] is True:
        alt = run.listing(saves / ALT)
        if alt is not None:
            for key, (n, is_dir) in sorted(alt.items()):
                if is_dir:
                    continue
                if key in top:              # never overwrite or rename a memory card
                    out(f"Memory card left where it is, its name is taken: {saves / ALT / n}")
                elif run.rename(saves / ALT / n, saves / n):
                    top[key] = (n, False)   # the Pocket keeps a game's memory card beside its JSON
                    del alt[key]
            if not alt:
                run.change(saves / ALT, "could not be removed", os.rmdir, saves / ALT)

    in_hidden, in_list = jsons(hidden_now or {}), jsons(list_now)
    run.total = len(in_hidden) + (0 if show_all else len(in_list))
    for n in in_hidden:
        there = list_now.get(n.lower())
        if there is not None:
            run.progress()
            if there[1]:
                run.problem(hidden / n, "a folder has its name in the list, so it stays hidden")
            elif run.change(hidden / n, "could not be removed", os.remove, hidden / n):
                del hidden_now[n.lower()]       # a new version of the core brought it back: keep the new copy
            continue
        if show_all:
            run.progress()
            what = "complete"
        else:
            what = run.check(hidden / n)
        if what == "complete":
            if run.rename(hidden / n, shown / n):
                del hidden_now[n.lower()]
                list_now[n.lower()] = (n, False)
                run.shown += 1
        elif what == "incomplete":
            run.hidden += 1
        elif what == "not an entry":
            run.other += 1
    if not show_all:
        for n in in_list:
            what = run.check(shown / n)
            if what == "complete":
                run.shown += 1
            elif what == "not an entry":
                run.other += 1
            elif what == "incomplete" and can_hide:
                if hidden_now is None:
                    if not run.change(hidden, "could not be created", os.mkdir, hidden):
                        can_hide = False
                        continue
                    hidden_now = {}
                if run.rename(shown / n, hidden / n):
                    del list_now[n.lower()]
                    hidden_now[n.lower()] = (n, False)
                    run.hidden += 1
    if hidden_now is not None and not hidden_now:
        run.change(hidden, "could not be removed", os.rmdir, hidden)
    if show_all:
        run.shown, run.hidden = len(jsons(list_now)), len(jsons(hidden_now or {}))
    return run


def last_line(show_all, run):
    line = (f"{run.shown} JSON files in the list, {run.hidden} left in {HIDDEN}" if show_all else
            f"{run.shown} games in the list, {run.hidden} hidden in {HIDDEN}")
    if run.other:
        line += f", {run.other} files that are not game entries left as they are"
    if run.problems:
        line += f", {run.problems} problem" + ("" if run.problems == 1 else "s")
    return line


def selftest():
    def counts(sd, show_all, lines=None):
        run = sync(sd, show_all, (lines if lines is not None else []).append)
        return run.shown, run.hidden

    def game(sd, title, folder, files, sub=""):
        inst = {"instance": {"data_path": folder, "data_slots": [{"id": i, "filename": f} for i, f in enumerate(files)]}}
        (sd / "Assets" / "ng" / CORE / sub / f"{title}.json").write_text(json.dumps(inst), encoding="utf-8")

    with tempfile.TemporaryDirectory() as t:
        sd = pathlib.Path(t)
        (sd / "Assets" / "ng" / CORE).mkdir(parents=True)
        (sd / "Assets" / "ng" / "common" / "a").mkdir(parents=True)
        for f in ("prom", "srom"):
            (sd / "Assets" / "ng" / "common" / "a" / f).write_bytes(b"x")
        game(sd, "Game A", "a", ["prom", "srom"])
        game(sd, "Game B", "b", ["prom"])
        game(sd, "Game C", "a", ["prom", "prom1"])          # folder there, one file missing
        assert counts(sd, False) == (1, 2)
        assert sorted(p.name for p in (sd / HIDDEN).iterdir()) == ["Game B.json", "Game C.json"]
        assert counts(sd, False) == (1, 2)                     # nothing to do the second time
        (sd / "Assets" / "ng" / "common" / "a" / "prom1").write_bytes(b"x")
        assert counts(sd, False) == (2, 1)                     # a game added to the card comes back
        game(sd, "Game B", "b", ["prom"])                    # a new zip unzipped over the card
        assert counts(sd, False) == (2, 1) and (sd / HIDDEN / "Game B.json").exists()
        assert counts(sd, True) == (3, 0) and not (sd / HIDDEN).exists()
        core, saves = sd / "Assets" / "ng" / CORE, sd / "Saves" / "ng" / CORE
        game(sd, "Game D", "d", ["prom"])                    # 0.6.1 layout: clones in _alternatives,
        (core / ALT).mkdir()                                 # one also at the top from a newer zip
        game(sd, "Game D", "d", ["prom"], ALT)
        game(sd, "Game E", "a", ["prom"], ALT)
        (sd / HIDDEN / ALT).mkdir(parents=True)
        (core / "Game B.json").replace(sd / HIDDEN / ALT / "Game B.json")   # hidden by 0.6.1's script
        (saves / ALT).mkdir(parents=True)
        (saves / ALT / "Game E.sav").write_bytes(b"card")
        (saves / ALT / "Game D.sav").write_bytes(b"alt")
        (saves / "Game D.sav").write_bytes(b"top")           # name taken: both cards stay
        assert counts(sd, False) == (3, 2)
        assert not (core / ALT).exists() and not (sd / HIDDEN / ALT).exists()
        assert (sd / HIDDEN / "Game D.json").exists() and (sd / HIDDEN / "Game B.json").exists()
        assert (saves / "Game E.sav").read_bytes() == b"card" and (saves / "Game D.sav").read_bytes() == b"top"
        assert (saves / ALT / "Game D.sav").read_bytes() == b"alt"
        (sd / "Assets" / "ng" / "common" / "d").mkdir()
        (sd / "Assets" / "ng" / "common" / "d" / "prom").write_bytes(b"x")
        assert counts(sd, False) == (4, 1)

    with tempfile.TemporaryDirectory() as t:                 # files another tool or OS may leave in the list
        sd = pathlib.Path(t)
        core = sd / "Assets" / "ng" / CORE
        core.mkdir(parents=True)
        (sd / "Assets" / "ng" / "common" / "a").mkdir(parents=True)
        (sd / "Assets" / "ng" / "common" / "a" / "PROM").write_bytes(b"x")     # case differs, as exFAT allows
        game(sd, "Game A", "a", ["prom"])
        game(sd, "Game B", "b", ["prom"])
        (core / "._Game B.json").write_bytes(bytes([0, 5, 22, 7]))           # macOS AppleDouble companion
        (core / "Broken.json").write_text("{ not json", encoding="utf-8")
        (core / "Other.json").write_text('{"core": {}}', encoding="utf-8")
        (core / "Upper.JSON").write_text('{"instance": {"data_path": "z", "data_slots": [{"filename": "p"}]}}')
        (core / "No name.json").write_text('{"instance": {"data_path": "z", "data_slots": [{"id": 1}]}}')
        (core / "A folder.json").mkdir()
        run = sync(sd, False, lambda line: None)             # A shown; B, Upper hidden; the rest left in the list
        assert (run.shown, run.hidden, run.other, run.problems) == (1, 2, 3, 0)
        assert last_line(False, run) == f"1 games in the list, 2 hidden in {HIDDEN}, "                                         "3 files that are not game entries left as they are"
        assert all((core / n).exists() for n in ("._Game B.json", "Broken.json", "Other.json", "Game A.json",
                                                 "No name.json", "A folder.json"))
        run = sync(sd, True, lambda line: None)
        assert last_line(True, run) == f"6 JSON files in the list, 0 left in {HIDDEN}"

    with tempfile.TemporaryDirectory() as t:                 # what must not stop the pass, and what it must say
        sd = pathlib.Path(t)
        core, common, saves = sd / "Assets" / "ng" / CORE, sd / "Assets" / "ng" / "common", sd / "Saves" / "ng" / CORE
        core.mkdir(parents=True)
        (common / "a" / "prom").mkdir(parents=True)          # a folder with the file's name is not the file
        (common / "afile").write_bytes(b"x")
        game(sd, "Game A", "a", ["prom"])
        game(sd, "Path is a file", "afile", ["prom"])
        game(sd, "Path leaves", "../common/a", ["prom"])
        game(sd, "Path is absolute", "/a", ["prom"])
        game(sd, "Name taken", "none", ["prom"])
        (sd / HIDDEN / "Name taken.json").mkdir(parents=True)    # a folder holds the name: the move fails
        for i in range(30):
            game(sd, f"Missing {i:02}", "none", ["prom"])
        (saves / ALT).mkdir(parents=True)
        (saves / ALT / "Game D.sav").write_bytes(b"alt")
        (saves / "game d.SAV").write_bytes(b"top")           # name taken, in another case: both cards stay
        (saves / ALT / "Game E.sav").write_bytes(b"card")
        lines = []
        run = sync(sd, False, lines.append)
        assert (run.shown, run.hidden, run.other, run.problems) == (0, 31, 0, 4), lines
        assert last_line(False, run).endswith(", 4 problems")
        assert all((core / f"{n}.json").is_file() for n in ("Path is a file", "Path leaves", "Path is absolute",
                                                             "Name taken"))
        assert sum(l.startswith("Problem: ") for l in lines) == 4
        assert any("Path is a file.json" in l and "names a file" in l for l in lines)
        assert any(l.startswith("Problem: ") and "Name taken.json" in l for l in lines)
        assert "25 of 35 checked" in lines
        cards = [l for l in lines if l.startswith("Memory card left")]
        assert len(cards) == 1 and "Game D.sav" in cards[0] and ALT in cards[0], lines
        assert (saves / ALT / "Game D.sav").read_bytes() == b"alt" and (saves / "game d.SAV").read_bytes() == b"top"
        assert (saves / "Game E.sav").read_bytes() == b"card"
        (core / "Game A.json").mkdir()                       # a folder with a hidden JSON's name: the JSON is kept
        run = sync(sd, True, lines.append)
        assert (sd / HIDDEN / "Game A.json").is_file() and (run.problems, run.hidden) == (1, 1)

    with tempfile.TemporaryDirectory() as t:                 # a card without the core
        try:
            sync(pathlib.Path(t), False)
            raise AssertionError("no error")
        except FileNotFoundError:
            pass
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
    sys.stdout.reconfigure(errors="replace")     # a name the console cannot show must not stop the run
    print("Checking the games on the card...", flush=True)
    try:
        run = sync(a.sd, a.all, lambda line: print(line, flush=True))
    except FileNotFoundError as e:
        print(f"Error: {e}")
        return 1
    print(last_line(a.all, run))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
