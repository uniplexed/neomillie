# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""The window's checks: python converter_gui.py --selftest

They drive the window's own methods (add, start, rename, the Cancel button's command) and read the rows, with no clicks:
a synthetic cartridge and a synthetic disc go through the same code a person's clicks reach. Without a display they say
so and stop.
"""
import json
import os
import shutil
import tempfile
import threading
import time
import zipfile
from pathlib import Path

import cartconv
import cdconv
import make_logo
from cartconv import formats as F

KEYS = ("APPDATA", "XDG_CONFIG_HOME", "HOME", "USERPROFILE")
FILES = {"prom": b"p" * 3000, "crom0": b"c" * 5000, "srom": bytes(range(256)) * 2, "m1rom": b"m" * 300,
         "vroma0": b"v" * 2000}


def game(d, name, files=FILES):
    (d / name).mkdir(parents=True, exist_ok=True)
    for n, v in files.items():
        (d / name / n).write_bytes(v)
    return d / name


def rows(tab):
    return [(tab.tree.set(i, "name"), tab.tree.set(i, "status")) for i in tab.tree.get_children()]


def settle(app, limit=120):
    """Let the worker finish and the window take its events."""
    t = time.time()
    while app.busy or not app.events.empty():
        app.drain()
        app.update()
        time.sleep(0.01)
        assert time.time() - t < limit, "the window's conversion did not end"
    app.drain()
    app.update()


def remove_all(tab):
    tab.tree.selection_set(tab.tree.get_children())
    tab.remove()
    assert not tab.rows and not tab.tree.get_children()


def convert(app, tab):
    tab.start()
    settle(app)
    return rows(tab)


class Stub:
    """cartconv.convert for a while: games named 'wait*' hold until the window's Cancel, 'boom*' fail with a bug."""
    def __init__(self):
        self.started = threading.Event()
        self.real = cartconv.convert

    def __call__(self, source, dest, name, fmt, **kw):
        if name.startswith("boom"):
            raise RuntimeError("boom")
        if name.startswith("wait"):
            self.started.set()
            t = time.time()
            while not kw["cancel"].is_set():
                time.sleep(0.01)
                assert time.time() - t < 60
            raise cartconv.Cancelled("cancelled")
        return self.real(source, dest, name, fmt, **kw)


def check_helpers(gui, d):
    p = Path("E:/")
    sub = Path("Assets/ng/uniplexed.NeoMillie")
    assert gui.sd_dest(p, True, sub) == p / sub and gui.sd_dest(p, False, sub) == p
    assert gui.sd_dest(p / sub, True, sub) == p / sub, "a folder that is already the layout stays"
    assert gui.sd_dest(Path("E:/ASSETS/NG/UNIPLEXED.NEOMILLIE"), True, sub) == Path("E:/ASSETS/NG/UNIPLEXED.NEOMILLIE")
    tail = Path("NeoMillieCD/converter.json")      # the folder of the disc converter, so its settings are still read
    for k in KEYS:
        os.environ[k] = str(d)
    assert gui.config_path("Windows") == d / tail
    assert gui.config_path("Darwin") == d / "Library/Application Support" / tail
    assert gui.config_path("Linux") == d / tail
    del os.environ["XDG_CONFIG_HOME"]
    assert gui.config_path("Linux") == d / ".config" / tail
    os.environ["XDG_CONFIG_HOME"] = str(d)
    assert gui.load_config() == {}
    gui.save_config({"dest": "E:/", "ffmpeg": "C:/ff/ffmpeg.exe"})
    assert gui.load_config() == {"dest": "E:/", "ffmpeg": "C:/ff/ffmpeg.exe"}
    gui.config_path().write_text("{not json")
    assert gui.load_config() == {}
    gui.config_path().unlink()
    a, b = make_logo.png(False, 48), make_logo.png(True, 48)
    assert a != b, "Millie without the disc is the window's icon"


def check_layout(gui, app):
    assert app.title() == "NeoMillie Converter"
    assert [app.notebook.tab(t, "text") for t in app.notebook.tabs()] == ["Cartridges", "Discs"]
    assert [i.width() for i in app.icons] == [256, 48, 32]
    assert app.cart.kind.has_tools is True and app.disc.kind.has_tools is True
    assert app.cart.tools_frame.winfo_exists() and app.disc.tools_frame.winfo_exists()
    assert set(app.cart.kind.tool_labels) == {"lithogen"}
    for tab in (app.cart, app.disc):        # the same options in both
        for w in ("tree", "dest", "sd_layout", "overwrite", "convert_button", "cancel_button", "file_bar", "total_bar"):
            assert hasattr(tab, w), (tab, w)
        assert str(tab.cancel_button["state"]) == "disabled" and str(tab.convert_button["state"]) == "normal"
    assert app.cart.kind.fmt.get() == "mlz" and app.disc.kind.mlcd.get() is False


def check_cartridges(gui, app, d):
    tab, sd = app.cart, d / "sd"
    src = d / "src"
    known = game(src, "kof99")
    unknown = game(src, "mystery")
    (src / "bad.mlz").write_bytes(F.mlz_bytes(F.from_files(FILES))[:-100])
    tab.add([known, unknown, src / "bad.mlz"])
    tab.add([known])                            # a game twice is one row
    assert rows(tab) == [("King of Fighters '99, The - Millennium Battle", "pending"), ("mystery", "pending"),
                         ("bad", "pending")], rows(tab)
    assert [tab.tree.set(i, "format") for i in tab.tree.get_children()] == ["Folder", "Folder", "MLZ"]
    tab.dest.set(str(sd))
    tab.sd_layout.set(True)
    out = sd / "Assets/ng/uniplexed.NeoMillie"
    got = convert(app, tab)
    assert [s for _, s in got][:2] == ["done", "done, not in the game list"], got
    assert got[2][1].startswith("error: ") and "bad.mlz" in got[2][1], got
    first = tab.tree.get_children()[0]
    assert tab.history[first] == ["pending", "converting", "done"], tab.history[first]
    assert sorted(p.name for p in out.iterdir()) == ["King of Fighters '99, The - Millennium Battle.mlz", "mystery.mlz"]
    assert F.read_mlz((out / "mystery.mlz").read_bytes())[0] == F.from_files(FILES)
    assert F.read_mlz((out / "King of Fighters '99, The - Millennium Battle.mlz").read_bytes())[1] == {0x400: 1, 0x408: 1}
    assert tab.file_bar["value"] == 0 and abs(tab.total_bar["value"] - 1) < 1e-9
    again = convert(app, tab)
    assert [s for _, s in again][:2] == ["already there"] * 2 and again[2] == got[2], again
    tab.overwrite.set(True)
    assert [s for _, s in convert(app, tab)][:2] == ["done", "done, not in the game list"]
    tab.overwrite.set(False)
    # the format: .neo, then a Darksoft folder, whose names are the sets
    tab.kind.fmt.set("neo")
    app.update()
    assert [s for _, s in rows(tab)] == ["pending"] * 3, "a new format starts over"
    assert [s for _, s in convert(app, tab)][:2] == ["done", "done, not in the game list"]
    assert (out / "mystery.neo").is_file() and F.read_neo((out / "mystery.neo").read_bytes()) == F.from_files(FILES)
    tab.kind.fmt.set("darksoft")
    app.update()
    assert [n for n, _ in rows(tab)] == ["kof99", "mystery", "bad"], rows(tab)
    assert [s for _, s in convert(app, tab)][:2] == ["done", "done, not in the game list"]
    assert (sd / "Assets/ng/common/kof99/prom").read_bytes() == FILES["prom"]
    # a name that was edited stays, and a clash is the later row's error
    tab.kind.fmt.set("mlz")
    app.update()
    ids = tab.tree.get_children()
    tab.rename(ids[1], "Mine")
    tab.rename(ids[0], "mine")
    assert [n for n, _ in rows(tab)][:2] == ["mine", "Mine"], rows(tab)
    got = convert(app, tab)
    assert got[0][1] == "done" and got[1][1].startswith("error: same name as"), got
    assert (out / "mine.mlz").is_file() and len(list(out.glob("*.mlz"))) == 3


def check_cancel_and_bugs(gui, app, d):
    from cdconv import selftest as cds
    tab = app.cart
    remove_all(tab)
    app.disc.add([cds.make_ref_cue(d / "disc0")])
    app.disc.dest.set(str(d / "sdd0"))
    src = d / "src2"
    for n in ("aaa", "wait1", "wait2", "zzz"):
        game(src, n)
    stub = Stub()
    cartconv.convert = stub
    try:
        tab.dest.set(str(d / "sd2"))
        tab.sd_layout.set(False)
        tab.add([src / n for n in ("aaa", "wait1", "wait2", "zzz")])
        tab.start()
        assert stub.started.wait(30)
        assert str(tab.convert_button["state"]) == "disabled" and str(app.disc.convert_button["state"]) == "disabled", \
            "a conversion in one tab blocks Convert in the other"
        assert str(tab.cancel_button["state"]) == "normal"
        app.disc.start()
        assert app.busy is tab and rows(app.disc) == [("x", "pending")], "the other tab starts nothing meanwhile"
        tab.cancel_button.invoke()
        settle(app)
        remove_all(app.disc)
        assert [s for _, s in rows(tab)] == ["done, not in the game list", "cancelled", "cancelled", "cancelled"], rows(tab)
        assert sorted(p.name for p in (d / "sd2").iterdir()) == ["aaa.mlz"], "a cancel leaves no file"
        assert str(app.disc.convert_button["state"]) == "normal" and str(tab.cancel_button["state"]) == "disabled"
        assert tab.cancel.is_set() is True
        # a bug in one game of three is that row's error, and the others go on
        remove_all(tab)
        for n in ("one", "boom", "three"):
            game(src, n)
        tab.add([src / n for n in ("one", "boom", "three")])
        got = convert(app, tab)
        assert [s for _, s in got] == ["done, not in the game list", "error: RuntimeError: boom", "done, not in the game list"], got
        assert tab.cancel.is_set() is False, "Cancel is armed again for the next run"
    finally:
        cartconv.convert = stub.real


def check_mame(gui, app, d):
    """A MAME zip: it waits for lithogen when none is found, and converts through the path the window keeps."""
    from cartconv import selftest as cs
    tab = app.cart
    remove_all(tab)
    before = (tab.dest.get(), tab.sd_layout.get(), tab.overwrite.get(), tab.kind.fmt.get())
    tab.kind.fmt.set("mlz")
    tab.overwrite.set(False)
    tab.dest.set(str(d / "sdm"))
    tab.sd_layout.set(False)
    z = cs.mame_zip(d / "src", "kof99")
    tab.kind.cfg.pop("lithogen", None)
    tab.kind.tool_paths["lithogen"] = None
    tab.add([z])
    assert rows(tab)[0][1] == "needs lithogen", rows(tab)
    assert "missing" in tab.kind.tool_labels["lithogen"].cget("text") or tab.kind.tool_paths["lithogen"]
    tab.kind.cfg["lithogen"] = str(cs.fake_lithogen(d / "fake"))
    tab.kind.find_tools(tab)
    assert tab.kind.tool_paths["lithogen"] == tab.kind.cfg["lithogen"] and rows(tab)[0][1] == "pending", rows(tab)
    got = convert(app, tab)
    assert [s for _, s in got] == ["done"], got
    out = next((d / "sdm").glob("*.mlz"))
    assert F.read_mlz(out.read_bytes())[0] == cs.PARTS
    app.save()
    assert json.loads(gui.config_path().read_text())["lithogen"] == tab.kind.cfg["lithogen"]
    remove_all(tab)
    tab.kind.cfg.pop("lithogen")
    tab.kind.find_tools(tab)
    tab.dest.set(before[0])
    tab.sd_layout.set(before[1])
    tab.overwrite.set(before[2])
    tab.kind.fmt.set(before[3])


def check_discs(gui, app, d):
    from cdconv import selftest as cds
    tab = app.disc
    cue = cds.make_ref_cue(d / "disc")
    tab.add([cue.parent])
    assert [(n, s) for n, s in rows(tab)] == [("x", "pending")] and tab.tree.set(tab.tree.get_children()[0], "format") == "CUE"
    sd = d / "sdd"
    tab.dest.set(str(sd))
    tab.sd_layout.set(True)
    assert convert(app, tab) == [("x", "done")]
    assert (sd / "Assets/ngcd/common/x/x.bin").read_bytes() == cds.ref_bin()
    assert convert(app, tab) == [("x", "already there")]
    tab.kind.mlcd.set(True)
    tab.overwrite.set(True)
    assert convert(app, tab) == [("x", "done")]
    assert (sd / "Assets/ngcd/common/x/x.mlcd").is_file() and not (sd / "Assets/ngcd/common/x/x.bin").exists()
    tab.rename(tab.tree.get_children()[0], "y")
    assert convert(app, tab) == [("y", "done")] and (sd / "Assets/ngcd/common/y/y.mlcd").is_file()
    assert set(tab.kind.tool_paths) == {"ffmpeg", "chdman"}
    # a disc that needs a tool that is missing waits, with the reason
    tab.kind.tool_paths["chdman"] = None
    (d / "disc/z.chd").write_bytes(b"x")
    tab.add([d / "disc/z.chd"])
    assert rows(tab)[1] == ("z", "needs chdman"), rows(tab)


def check_disc_formats(gui, app, d):
    """The window as a person uses it, with every image format: add the folder, SD card layout on, Convert; again; then
    a Cancel."""
    from cdconv import selftest as cds
    tab = app.disc
    remove_all(tab)
    tab.kind.mlcd.set(False)
    tab.overwrite.set(False)
    tab.dest.set(str(d / "sdf"))
    tab.sd_layout.set(True)
    tab.add([cds.all_formats(d)])
    rows_ = convert(app, tab)
    assert len(rows_) == len(cds.FORMATS) + 3, rows_
    assert sorted(n for n, s in rows_ if s == "done") == sorted(list(cds.FORMATS) + ["Same"]), rows_
    assert ("Broken", "error: Broken.cue: missing.bin not found") in rows_, rows_
    assert sum(s.startswith("error: same name as") for _, s in rows_) == 1, rows_
    common = d / "sdf/Assets/ngcd/common"
    cds.check_all_formats(common, d)
    again = convert(app, tab)
    assert all(s2 == ("already there" if s == "done" else s) for (_, s), (_, s2) in zip(rows_, again)), again
    for p in common.iterdir():
        shutil.rmtree(p)
    tab.start()
    tab.cancel.set()
    settle(app)
    got = rows(tab)
    assert all(s in ("cancelled", "done") or s.startswith("error") for _, s in got), got
    assert all(not p.name.startswith(".") for p in common.iterdir()), list(common.iterdir())
    assert len(list(common.iterdir())) == sum(s == "done" for _, s in got)


def check_config(gui, app, d):
    app.cart.kind.fmt.set("neo")
    app.disc.kind.mlcd.set(True)
    app.close()
    cfg = json.loads(gui.config_path().read_text())
    assert cfg["future"] == 1 and cfg["cart_format"] == "neo" and cfg["mlcd"] is True and cfg["dest"] == "OLD", cfg
    assert cfg["cart_dest"] == str(d / "sd2") and cfg["cart_sd_layout"] is False and cfg["sd_layout"] is True, cfg
    app2 = gui.App()
    try:
        assert app2.cart.kind.fmt.get() == "neo" and app2.cart.dest.get() == cfg["cart_dest"]
        assert app2.disc.dest.get() == "OLD" and app2.disc.kind.mlcd.get() is True
    finally:
        app2.destroy()


def run(gui):
    import tkinter as tk
    saved = {k: os.environ.get(k) for k in KEYS}
    try:
        with tempfile.TemporaryDirectory() as root:
            d = Path(root)
            check_helpers(gui, d / "h")
            for k in KEYS:
                os.environ[k] = str(d / "home")        # the owner's converter.json stays as it is
            gui.config_path().parent.mkdir(parents=True)
            gui.config_path().write_text(json.dumps({"dest": "OLD", "future": 1}))     # a file the disc converter wrote
            try:
                app = gui.App()
            except tk.TclError as e:
                print(f"selftest: no display ({e}), the window not checked")
                return
            try:
                check_layout(gui, app)
                check_cartridges(gui, app, d)
                check_cancel_and_bugs(gui, app, d)
                check_mame(gui, app, d)
                check_discs(gui, app, d)
                check_disc_formats(gui, app, d)
                app.disc.dest.set("OLD")
                app.disc.sd_layout.set(True)
                check_config(gui, app, d)
            finally:
                try:
                    app.destroy()
                except tk.TclError:
                    pass
    finally:
        for k, v in saved.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
    print("window ok")
