# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""The NeoMillie Converter: python converter_gui.py, or the NeoMillie Converter program.

Two tabs with the same options: Cartridges (Darksoft folders and .zip sets, MAME .zip sets through lithogen, .neo and
.mlz, to .mlz, .neo or a Darksoft folder) and Discs (disc images to the CD core's CUE and BIN, or .mlcd). Add files or folders, pick the destination (with
SD card layout on, the SD card's root), and Convert. The engines are the cartconv and cdconv packages, the same as
cart_convert.py and cd_convert.py use, one game at a time in a worker thread. The settings are kept in converter.json, in
the system's folder for settings, where the disc converter kept them. --selftest runs the engines' checks, then the
window's, and exits non-zero on a failure.
"""
import base64
import contextlib
import json
import multiprocessing
import os
import pathlib
import platform
import queue
import sys
import threading
import tkinter as tk
from pathlib import Path
from tkinter import filedialog, ttk

sys.dont_write_bytecode = True     # no __pycache__ in tools/
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import cartconv  # noqa: E402
import cdconv  # noqa: E402
import make_logo  # noqa: E402
from cdconv.disc import Cancelled, ConvertError, find_tool, install_hint  # noqa: E402

TITLE = "NeoMillie Converter"
CONFIG_DIR = "NeoMillieCD"          # the disc converter's folder: its converter.json is still read
CART_CARD = Path("Assets/ng/uniplexed.NeoMillie")
CART_COMMON = Path("Assets/ng/common")
DISC_CARD = Path("Assets/ngcd/common")
TOOLS = ("ffmpeg", "chdman")
CART_TOOLS = ("lithogen",)
CART_FORMATS = (("mlz", "Compressed (.mlz)"), ("neo", "One file (.neo)"), ("darksoft", "Darksoft folder"))


def config_path(system: str = platform.system()) -> Path:
    home = Path.home()
    if system == "Windows":
        base = Path(os.environ.get("APPDATA") or home / "AppData/Roaming")
    elif system == "Darwin":
        base = home / "Library/Application Support"
    else:
        base = Path(os.environ.get("XDG_CONFIG_HOME") or home / ".config")
    return base / CONFIG_DIR / "converter.json"


def load_config() -> dict:
    try:
        cfg = json.loads(config_path().read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return cfg if isinstance(cfg, dict) else {}


def save_config(cfg: dict) -> None:
    p = config_path()
    try:
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(json.dumps(cfg, indent=1), encoding="utf-8")
    except OSError:
        pass        # settings are a convenience; a read-only home must not stop a conversion


def sd_dest(dest: Path, sd_layout: bool, subdir: Path) -> Path:
    if not sd_layout or [p.lower() for p in dest.parts[-len(subdir.parts):]] == [p.lower() for p in subdir.parts]:
        return dest
    return dest / subdir


class Tools:
    """The Tools box of a tab: where each external program is, from converter.json, beside this program or the PATH."""
    has_tools = True
    tools = ()

    def build_tools(self, tab, frame):
        box = ttk.LabelFrame(tab, text="Tools", padding=8)
        box.pack(fill="x", padx=8, pady=(8, 0), after=frame)
        tab.tools_frame = box
        for n, name in enumerate(self.tools):
            self.tool_labels[name] = ttk.Label(box, wraplength=520, justify="left")
            self.tool_labels[name].grid(row=n, column=0, sticky="w")
            ttk.Button(box, text="Locate…", command=lambda t=name: self.locate(tab, t)).grid(row=n, column=1, padx=4)
        box.columnconfigure(0, weight=1)
        self.find_tools(tab)

    def find_tools(self, tab):
        for name in self.tools:
            path = find_tool(name, self.cfg.get(name))
            self.tool_paths[name] = path
            self.tool_labels[name].configure(text=f"{name}: {path}" if path else f"{name}: missing. {install_hint(name)}")
        tab.mark_needs()

    def locate(self, tab, name):
        path = filedialog.askopenfilename(parent=tab, title=f"Locate {name}")
        if path:
            self.cfg[name] = path
            self.find_tools(tab)

    def tool_options(self):
        return {t: p for t, p in self.tool_paths.items() if p}


class CartKind(Tools):
    """What the Cartridges tab does differently: the games it finds, how it names and converts them."""
    title = "Cartridges"
    tools = CART_TOOLS
    file_label = "Game"
    cancelled, failed = cartconv.Cancelled, cartconv.ConvertError

    def __init__(self, cfg):
        self.fmt = tk.StringVar(value=cfg.get("cart_format", "mlz") if cfg.get("cart_format") in cartconv.FORMATS else "mlz")
        self.keys = {"dest": "cart_dest", "sd": "cart_sd_layout"}
        self.cfg = cfg
        self.tool_paths, self.tool_labels = {}, {}

    def add_types(self):
        return [("Games", " ".join(f"*{e}" for e in cartconv.EXTENSIONS)), ("All files", "*")]

    def find(self, paths):
        return cartconv.find_games(paths)

    def label(self, source):
        return "Folder" if source.is_dir() else source.suffix.lstrip(".").upper()

    def assign(self, sources, names):
        return cartconv.assign_names(sources, names, self.fmt.get())

    def subdir(self):
        return CART_COMMON if self.fmt.get() == "darksoft" else CART_CARD

    def sd_text(self):
        return f"SD card layout (adds {self.subdir().as_posix()})"

    def build(self, tab, frame):
        """The format and the tool box, in the Output frame, from its row 2."""
        box = ttk.Frame(frame)
        box.grid(row=2, column=0, columnspan=2, sticky="w")
        ttk.Label(box, text="Format").pack(side="left", padx=(0, 8))
        for value, text in CART_FORMATS:
            ttk.Radiobutton(box, text=text, value=value, variable=self.fmt).pack(side="left", padx=4)
        self.fmt.trace_add("write", lambda *_: tab.options_changed())
        self.build_tools(tab, frame)

    def blocked(self, source):
        return sorted(t for t in cartconv.needs(source) if not self.tool_paths.get(t))

    @contextlib.contextmanager
    def context(self, opts):
        if opts["fmt"] != "mlz":
            yield None
            return
        with cartconv.make_pool() as pool:
            yield pool

    def options(self):
        return {"fmt": self.fmt.get(), "tools": self.tool_options()}

    def run(self, source, dest, name, overwrite, opts, progress, cancel, pool):
        r = cartconv.convert(source, dest, name, opts["fmt"], overwrite=overwrite, progress=progress, cancel=cancel,
                             pool=pool, tools=opts["tools"])
        return "already there" if r.skipped else "done" if r.known else "done, not in the game list"

    def save(self, cfg):
        cfg["cart_format"] = self.fmt.get()


class DiscKind(Tools):
    title = "Discs"
    tools = TOOLS
    file_label = "Disc"
    cancelled, failed = Cancelled, ConvertError

    def __init__(self, cfg):
        self.mlcd = tk.BooleanVar(value=bool(cfg.get("mlcd", False)))
        self.keys = {"dest": "dest", "sd": "sd_layout"}
        self.cfg = cfg
        self.tool_paths, self.tool_labels = {}, {}

    def add_types(self):
        return [("Disc images", " ".join(f"*{e}" for e in cdconv.EXTENSIONS)), ("All files", "*")]

    def find(self, paths):
        return cdconv.find_discs(paths)

    def label(self, source):
        return source.suffix.lstrip(".").upper()

    def assign(self, sources, names):
        given = []
        for s, n in zip(sources, names):
            try:
                given.append(n if n is not None else cdconv.default_name(s))
            except ConvertError:
                given.append(s.stem)
        return cdconv.assign_names(sources, given)

    def subdir(self):
        return DISC_CARD

    def sd_text(self):
        return f"SD card layout (adds {DISC_CARD.as_posix()})"

    def build(self, tab, frame):
        ttk.Checkbutton(frame, text="Compressed (.mlcd, NeoMillieCD core only)", variable=self.mlcd).grid(
            row=2, column=0, sticky="w")
        self.build_tools(tab, frame)

    def blocked(self, source):
        return sorted(t for t in cdconv.needs(source) if not self.tool_paths.get(t))

    @contextlib.contextmanager
    def context(self, opts):
        yield None

    def options(self):
        return {"mlcd": self.mlcd.get(), "tools": self.tool_options()}

    def run(self, source, dest, name, overwrite, opts, progress, cancel, pool):
        r = cdconv.convert(source, dest, name, overwrite=overwrite, tools=opts["tools"], progress=progress,
                           cancel=cancel, mlcd=opts["mlcd"])
        return "already there" if r.skipped else "done"

    def save(self, cfg):
        cfg["mlcd"] = self.mlcd.get()


class Tab(ttk.Frame):
    """One tab: the list, the output, the progress bars and the buttons, for the kind of game it holds."""

    def __init__(self, app, kind):
        super().__init__(app.notebook)
        self.app, self.kind = app, kind
        self.rows = {}              # iid -> {"source": Path, "name": str, "edited": bool}
        self.history = {}           # iid -> the statuses it has had
        self.cancel = threading.Event()
        self.worker = None
        self.editor = None
        self.tools_frame = None

        bar = ttk.Frame(self, padding=(8, 8, 8, 0))
        bar.pack(fill="x")
        ttk.Button(bar, text="Add files…", command=self.add_files).pack(side="left")
        ttk.Button(bar, text="Add folder…", command=self.add_folder).pack(side="left", padx=4)
        ttk.Button(bar, text="Remove", command=self.remove).pack(side="left")

        frame = ttk.Frame(self, padding=8)
        frame.pack(fill="both", expand=True)
        self.tree = ttk.Treeview(frame, columns=("name", "format", "status"), show="headings", selectmode="extended")
        for col, text, width in (("name", "Name", 220), ("format", "Format", 70), ("status", "Status", 320)):
            self.tree.heading(col, text=text)
            self.tree.column(col, width=width, stretch=col != "format")
        scroll = ttk.Scrollbar(frame, orient="vertical", command=self.tree.yview)
        self.tree.configure(yscrollcommand=scroll.set)
        self.tree.pack(side="left", fill="both", expand=True)
        scroll.pack(side="right", fill="y")
        self.tree.bind("<Double-1>", self.edit_name)

        cfg, keys = app.cfg, kind.keys
        out = ttk.LabelFrame(self, text="Output", padding=8)
        out.pack(fill="x", padx=8)
        self.dest = tk.StringVar(value=cfg.get(keys["dest"], ""))
        ttk.Entry(out, textvariable=self.dest).grid(row=0, column=0, sticky="ew")
        ttk.Button(out, text="Browse…", command=self.browse).grid(row=0, column=1, padx=(4, 0))
        self.sd_layout = tk.BooleanVar(value=cfg.get(keys["sd"], True))
        self.overwrite = tk.BooleanVar(value=False)
        self.sd_text = tk.StringVar(value=kind.sd_text())
        ttk.Checkbutton(out, textvariable=self.sd_text, variable=self.sd_layout).grid(row=1, column=0, sticky="w")
        ttk.Checkbutton(out, text="Overwrite", variable=self.overwrite).grid(row=1, column=1, sticky="w")
        out.columnconfigure(0, weight=1)
        kind.build(self, out)

        run = ttk.Frame(self, padding=8)
        run.pack(fill="x")
        self.file_bar = ttk.Progressbar(run, maximum=1.0)
        self.total_bar = ttk.Progressbar(run, maximum=1.0)
        ttk.Label(run, text=kind.file_label).grid(row=0, column=0, sticky="w")
        self.file_bar.grid(row=0, column=1, sticky="ew", padx=4)
        ttk.Label(run, text="Total").grid(row=1, column=0, sticky="w")
        self.total_bar.grid(row=1, column=1, sticky="ew", padx=4, pady=(4, 0))
        self.convert_button = ttk.Button(run, text="Convert", command=self.start)
        self.convert_button.grid(row=0, column=2, rowspan=2, padx=(4, 0))
        self.cancel_button = ttk.Button(run, text="Cancel", command=self.cancel.set, state="disabled")
        self.cancel_button.grid(row=0, column=3, rowspan=2, padx=(4, 0))
        run.columnconfigure(1, weight=1)

    # The list

    def set_status(self, iid, text):
        if self.tree.exists(iid):
            self.tree.set(iid, "status", text)
            seen = self.history.setdefault(iid, [])
            if not seen or seen[-1] != text:
                seen.append(text)

    def add(self, paths):
        known = {r["source"] for r in self.rows.values()}
        for source in self.kind.find(paths):
            if source in known:
                continue
            iid = self.tree.insert("", "end", values=("", self.kind.label(source), ""))
            self.rows[iid] = {"source": source, "name": "", "edited": False}
            self.set_status(iid, "pending")
            known.add(source)
        self.refresh_names()

    def refresh_names(self):
        """The default names again, as the format and the other rows give them; an edited name stays."""
        iids = list(self.tree.get_children())
        named = self.kind.assign([self.rows[i]["source"] for i in iids],
                                 [self.rows[i]["name"] if self.rows[i]["edited"] else None for i in iids])
        for iid, (source, name, _) in zip(iids, named):
            row = self.rows[iid]
            if not row["edited"]:
                row["name"] = name or source.stem
            self.tree.set(iid, "name", row["name"])
        self.mark_needs()

    def add_files(self):
        self.add(Path(p) for p in filedialog.askopenfilenames(parent=self, title="Add files", filetypes=self.kind.add_types()))

    def add_folder(self):
        folder = filedialog.askdirectory(parent=self, title="Add folder")
        if folder:
            self.add([Path(folder)])

    def remove(self):
        if self.worker:
            return
        for iid in self.tree.selection():
            self.tree.delete(iid)
            del self.rows[iid]
            self.history.pop(iid, None)
        self.refresh_names()

    def rename(self, iid, name):
        self.rows[iid].update(name=name, edited=True)
        self.set_status(iid, "pending")
        self.refresh_names()

    def edit_name(self, event):
        iid = self.tree.identify_row(event.y)
        if not iid or self.tree.identify_column(event.x) != "#1" or self.worker:
            return
        x, y, w, h = self.tree.bbox(iid, "#1")
        self.editor = ttk.Entry(self.tree)
        self.editor.insert(0, self.rows[iid]["name"])
        self.editor.select_range(0, "end")
        self.editor.place(x=x, y=y, width=w, height=h)
        self.editor.focus_set()

        def done(save):
            if save and self.editor:
                self.rename(iid, self.editor.get())
            if self.editor:
                self.editor.destroy()
            self.editor = None
        self.editor.bind("<Return>", lambda e: done(True))
        self.editor.bind("<FocusOut>", lambda e: done(True))
        self.editor.bind("<Escape>", lambda e: done(False))

    def options_changed(self):
        """A new format: the names and the layout change, and what was done is to be done again."""
        self.sd_text.set(self.kind.sd_text())
        if not self.worker:
            for iid in self.rows:
                self.set_status(iid, "pending")
        self.refresh_names()

    def mark_needs(self):
        for iid in self.rows:
            missing = self.kind.blocked(self.rows[iid]["source"])
            status = self.tree.set(iid, "status")
            if missing:
                self.set_status(iid, "needs " + " and ".join(missing))
            elif status.startswith("needs "):
                self.set_status(iid, "pending")

    # Output

    def browse(self):
        folder = filedialog.askdirectory(parent=self, title="Destination", initialdir=self.dest.get() or None)
        if folder:
            self.dest.set(folder)

    def save(self):
        cfg, keys = self.app.cfg, self.kind.keys
        cfg[keys["dest"]], cfg[keys["sd"]] = self.dest.get(), self.sd_layout.get()
        self.kind.save(cfg)

    # Conversion

    def start(self):
        if self.app.busy or self.worker or not self.rows:
            return
        if not self.dest.get():
            self.browse()
            if not self.dest.get():
                return
        self.app.save()
        self.mark_needs()
        iids = [i for i in self.tree.get_children() if not self.tree.set(i, "status").startswith("needs ")]
        named = self.kind.assign([self.rows[i]["source"] for i in iids],
                                 [self.rows[i]["name"] if self.rows[i]["edited"] else None for i in iids])
        jobs = []
        for iid, (source, name, error) in zip(iids, named):
            if error:
                self.set_status(iid, f"error: {error}")
            else:
                self.set_status(iid, "pending")
                self.tree.set(iid, "name", name)
                jobs.append((iid, source, name))
        if not jobs:
            return
        self.cancel.clear()
        dest = sd_dest(Path(self.dest.get()), self.sd_layout.get(), self.kind.subdir())
        self.worker = threading.Thread(target=self.work, args=(jobs, dest, self.overwrite.get(), self.kind.options()),
                                       daemon=True)
        self.app.busy = self
        self.app.buttons()
        self.worker.start()

    def work(self, jobs, dest, overwrite, opts):
        """The worker thread: talks to the window only through the queue."""
        put, kind = self.app.events.put, self.kind
        with kind.context(opts) as pool:
            for n, (iid, source, name) in enumerate(jobs):
                if self.cancel.is_set():
                    put(("status", self, iid, "cancelled"))
                    continue
                put(("status", self, iid, "converting"))

                def progress(f, n=n):
                    put(("progress", self, f, (n + f) / len(jobs)))
                try:
                    status = kind.run(source, dest, name, overwrite, opts, progress, self.cancel, pool)
                except kind.cancelled:
                    status = "cancelled"
                except kind.failed as e:
                    status = f"error: {e}"
                except Exception as e:      # a bug or an OS error must reach the row, not kill the thread silently
                    status = f"error: {type(e).__name__}: {e}"
                put(("status", self, iid, status))
                put(("progress", self, 0.0, (n + 1) / len(jobs)))
        put(("finished", self))


class App(tk.Tk):
    def __init__(self):
        super().__init__()
        self.title(TITLE)
        self.minsize(640, 520)
        # Millie's icon instead of Tk's feather; kept on self, as Tk drops an image nothing refers to
        self.icons = [tk.PhotoImage(data=base64.b64encode(make_logo.png(False, n))) for n in (256, 48, 32)]
        self.iconphoto(True, *self.icons)
        self.cfg = load_config()
        self.events = queue.Queue()
        self.busy = None            # the tab that is converting: the others wait
        self.notebook = ttk.Notebook(self)
        self.notebook.pack(fill="both", expand=True)
        self.cart, self.disc = Tab(self, CartKind(self.cfg)), Tab(self, DiscKind(self.cfg))
        for tab in (self.cart, self.disc):
            self.notebook.add(tab, text=tab.kind.title)
        self.protocol("WM_DELETE_WINDOW", self.close)
        self.poll_id = self.after(100, self.poll)

    def buttons(self):
        for tab in (self.cart, self.disc):
            tab.convert_button.configure(state="disabled" if self.busy else "normal")
            tab.cancel_button.configure(state="normal" if tab is self.busy else "disabled")

    def drain(self):
        try:
            while True:
                event = self.events.get_nowait()
                tab = event[1]
                if event[0] == "status":
                    tab.set_status(event[2], event[3])
                elif event[0] == "progress":
                    tab.file_bar["value"], tab.total_bar["value"] = event[2], event[3]
                elif event[0] == "finished":
                    tab.worker = None
                    self.busy = None
                    self.buttons()
        except queue.Empty:
            pass

    def poll(self):
        self.drain()
        self.poll_id = self.after(100, self.poll)

    def save(self):
        for tab in (self.cart, self.disc):
            tab.save()
        save_config(self.cfg)

    def destroy(self):
        self.after_cancel(self.poll_id)     # else Tk reports the pending poll as an invalid command
        super().destroy()

    def close(self):
        for tab in (self.cart, self.disc):
            tab.cancel.set()
        self.save()
        for tab in (self.cart, self.disc):
            if tab.worker:
                tab.worker.join(timeout=10)    # the game in progress cleans up after itself
        self.destroy()


def main(argv) -> int:
    if argv == ["--selftest"]:
        try:
            from cdconv import selftest as cd_selftest
            from cartconv import selftest as cart_selftest
            import converter_selftest
            cd_selftest.run()
            cart_selftest.run()
            converter_selftest.run(sys.modules[__name__])
        except Exception as e:      # a windowed build has no console: the exit code is what CI reads
            print(f"selftest failed: {type(e).__name__}: {e}")
            import traceback
            traceback.print_exc()
            return 1
        print("gui ok")
        return 0
    App().mainloop()
    return 0


if __name__ == "__main__":
    multiprocessing.freeze_support()    # the coders' worker processes, in a frozen program
    sys.exit(main(sys.argv[1:]))
