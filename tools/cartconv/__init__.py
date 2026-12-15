# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Cartridge games for the NeoMillie core: Darksoft folders and .zip sets, MAME .zip sets (through lithogen), .neo and
.mlz files, to .mlz, .neo or a Darksoft folder. The files are in formats.py, the game list's settings in games.py (generated), the command in cli.py.

A game is converted whole in memory (a 100 MB game is fine) and written as NAME.EXT.part, or into .NAME.partial for a
Darksoft folder; the file is read back and compared with the source, and only then renamed. An error or a cancel leaves
nothing behind. The source is only read.
"""
import multiprocessing
import os
import re
import shutil
import struct
import subprocess
import tempfile
import zipfile
from concurrent.futures import ProcessPoolExecutor, wait
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Tuple

from cdconv.disc import NO_WINDOW, find_tool, install_hint

from . import formats, games, quirks
from .formats import Cancelled, ConvertError

EXTENSIONS = (".neo", ".mlz", ".zip")
FORMATS = ("mlz", "neo", "darksoft")
NEEDED = ("prom", "crom0")          # what makes a folder or a zip a game
RESERVED = {"CON", "PRN", "AUX", "NUL"} | {f"{p}{n}" for p in ("COM", "LPT") for n in range(1, 10)}


@dataclass
class Result:
    path: Path
    skipped: bool
    sizes: Tuple[int, int]      # the regions' bytes, the bytes written
    known: bool                 # settings were found: the file's, the game list's or the NGH table's
    how: str = ""               # which: "file", "name", "ngh" or "v2"; empty when none


@dataclass
class Game:
    parts: Dict[str, bytes]
    stem: str                   # the set name, as the source is called
    have: Optional[dict]        # the settings the file carries, None without a block
    ngh: int = 0
    own: str = ""               # the name in the file's header
    name_raw: bytes = b""       # its 33 bytes, which the NGH table looks into


def is_game_folder(p: Path) -> bool:
    names = {f.name.lower() for f in p.iterdir() if f.is_file()}
    return all(n in names for n in NEEDED)


def is_game_zip(p: Path) -> bool:
    try:
        with zipfile.ZipFile(p) as z:
            names = {Path(i.filename).name.lower() for i in z.infolist() if not i.is_dir()}
    except (OSError, zipfile.BadZipFile):
        return False
    return all(n in names for n in NEEDED)


def is_mame_zip(p: Path) -> bool:
    """A .zip that is not a Darksoft set: a MAME romset, which lithogen turns into a .neo."""
    return p.suffix.lower() == ".zip" and zipfile.is_zipfile(p) and not is_game_zip(p)


def needs(source: Path) -> set:
    """The external tools a game needs."""
    return {"lithogen"} if is_mame_zip(Path(source)) else set()


def _zip_with_crc(zip_path: Path, crc: int, skip: list) -> Optional[Path]:
    """A zip beside zip_path, not in skip, that holds a file with this CRC-32."""
    for p in sorted(zip_path.parent.glob("*.zip")):
        if p == zip_path or p in skip:
            continue
        try:
            with zipfile.ZipFile(p) as z:
                if any(i.CRC == crc for i in z.infolist()):
                    return p
        except (OSError, zipfile.BadZipFile):
            pass
    return None


def run_lithogen(zip_path: Path, workdir: Path, lithogen: Optional[str]) -> Path:
    """lithogen's .neo of a MAME zip, in workdir. A split-set clone finds its parent beside it; a set whose parent
    lithogen does not know is found by the CRC of the ROM it misses."""
    if not lithogen:
        raise ConvertError(f"{zip_path.name}: a MAME set needs lithogen, on the PATH or beside this program "
                           f"({install_hint('lithogen')})")
    out = workdir / f"{zip_path.stem}.neo"
    base = [lithogen, "-o", str(out)]

    def run(extra):
        r = subprocess.run(base + extra + [str(zip_path)], capture_output=True, text=True, errors="replace", **NO_WINDOW)
        say = (r.stderr.strip() or r.stdout.strip()).replace(f"{zip_path}: ", "")
        return r.returncode == 0 and out.is_file(), say
    ok, say = run([])
    parents = []
    while not ok and len(parents) < 4:
        # "missing ROM: NAME (crc XXXXXXXX)": the zip beside this one that holds that CRC is its parent
        m = re.search(r"missing ROM: .*\(crc ([0-9a-fA-F]{8})\)", say)
        found = m and _zip_with_crc(zip_path, int(m.group(1), 16), parents)
        if not found:
            break
        parents.append(found)
        ok, say = run([x for p in parents for x in ("-p", str(p))])
    if not ok:
        raise ConvertError(f"{zip_path.name}: lithogen failed: {say or 'no message'}")
    return out


def find_games(paths: Iterable[Path]) -> List[Path]:
    """Files as given. A folder is one game when it holds prom and crom0, and is not searched further; else it is
    searched for such folders, .neo and .mlz files and .zip files (Darksoft or MAME sets), below it."""
    out, seen = [], set()

    def add(p):
        if p not in seen:
            seen.add(p)
            out.append(p)

    def walk(folder):
        if is_game_folder(folder):
            return add(folder)
        for c in sorted(folder.iterdir(), key=lambda c: c.name.lower()):
            if c.is_dir():
                walk(c)
            elif c.suffix.lower() in (".neo", ".mlz") or (c.suffix.lower() == ".zip" and zipfile.is_zipfile(c)):
                add(c)
    for p in map(Path, paths):
        walk(p) if p.is_dir() else add(p)
    return out


def lookup(name: str):
    """(set, title, settings) of a set in the game list, by its name or its title in any case, else None."""
    t = games.GAMES
    if name in t:
        return (name,) + t[name]
    low = name.casefold()
    for k, (title, w) in t.items():
        if low in (k.casefold(), title.casefold()):
            return k, title, w
    return None


def norm(name: str) -> str:
    """A name for comparing: no part after ' - ' or a bracket, no case, no punctuation."""
    name = re.sub(r"\s*[(\[].*$", "", re.split(r"\s+-\s+", name, maxsplit=1)[0])
    return re.sub(r"[\W_]+", "", name.casefold())


def similar(name: str):
    """[(set, title, settings)] of the sets whose name or title is the name by norm()."""
    n = norm(name)
    return [(k,) + v for k, v in games.GAMES.items() if n and n in (norm(k), norm(v[0]))]


def set_of(source: Path) -> str:
    """The set a source is: its folder's or file's name, or the set it is called by its title, or one set like it."""
    s = Path(source)
    stem = s.name if s.is_dir() else s.stem
    found = lookup(stem)
    if found:
        return found[0]
    near = similar(stem)
    return near[0][0] if len(near) == 1 else stem


def ngh_of(game: Game) -> int:
    """The header's NGH number, or the word at 0x108 of P, low byte first as the 68K ROM file holds it; 0 if neither."""
    p = game.parts["P"]
    if game.ngh or p[0x100:0x106] != b"EN-OEG" or p[0x107:0x108] != b"O":
        return game.ngh
    return struct.unpack_from("<H", p, 0x108)[0]


def neo_parts(parts, settings):
    """The regions as other readers of .neo want them: they never read our block, so an ADPCM-B ROM that the settings
    place inside V1 goes in V2. The core lays V2 right after V1, so it reads the same either way."""
    at = (settings or {}).get(0x310, 0)
    if parts["V2"] or not (settings or {}).get(0x30C) or not 0 < at < len(parts["V1"]):
        return parts
    return dict(parts, V1=parts["V1"][:at], V2=parts["V1"][at:])


def settings_for(game: Game, set_name: Optional[str] = None):
    """(registers, how) for a game: the file's own block; else the game list's, by the set's name, or by a name like
    it that fits sets of one answer; else MiSTer's table by NGH (the header's, or the word at 0x108 of P, low byte
    first as the 68K ROM file holds it); and then, when the game has a V2 region, the V2 registers
    from the sizes of V1 and V2 where the registers are missing or are for another V1 (a block's own stay). (None, "") when nothing fits."""
    got, how = None, ""
    if game.have is not None:
        got, how = dict(game.have), "file"
    else:
        found = lookup(set_name or game.stem)
        near = similar(set_name or game.stem)
        if found:
            got, how = dict(found[2]), "name"
        elif near and all(n[2] == near[0][2] for n in near):
            got, how = dict(near[0][2]), "name"
    if got is None:
        got = quirks.settings(ngh_of(game), len(game.parts["P"]), len(game.parts["S"]), game.name_raw)
        how = "ngh" if got is not None else ""
    v1, v2 = len(game.parts["V1"]), len(game.parts["V2"])
    if v2 and 0 < v1 < 1 << 24:
        extra = {0x30C: 1, 0x310: v1, 0x314: (1 << (v2 - 1).bit_length()) - 1}
        # a block's registers were written for this file, and the list's hold while its V1 is the list's; a list offset
        # that is not this file's V1 size is for another layout (Darksoft's), and the sizes win
        theirs = game.have is None and (got or {}).get(0x310, v1) != v1
        new = {**(got or {}), **extra} if theirs else {**extra, **(got or {})}
        if new != got:
            got = new
            how = how or "v2"
    return got, how


def clean_name(name: str) -> str:
    """What FAT and exFAT refuse becomes a space; no spaces or dots at the ends, nothing a system takes for a device."""
    out = " ".join(re.sub(r'[\\/:*?"<>|\x00-\x1f]', " ", name).split()).strip(" .")[:200].rstrip(" .")
    if not out:
        raise ConvertError(f"{name!r}: nothing usable as a name")
    head, dot, tail = out.partition(".")
    return head + "_" + dot + tail if head.rstrip().upper() in RESERVED else out


def default_name(source: Path) -> str:
    """The game list's title for a known set, else the folder's or file's name."""
    s = Path(source)
    stem = s.name if s.is_dir() else s.stem
    found = lookup(stem)
    return clean_name(found[1] if found else stem)


def assign_names(sources: List[Path], names: Optional[list] = None, fmt: str = "mlz"):
    """(source, name, error) of each. names has the row's own name or None for the default. A default name that two
    games share gets its set's name in brackets; an edited name that repeats is an error, as is the later of two the
    same."""
    rows = []
    for n, src in enumerate(sources):
        given = names[n] if names else None
        try:
            if given is not None:
                rows.append([src, clean_name(given), None, True])
            else:
                rows.append([src, clean_name(set_of(src)) if fmt == "darksoft" else default_name(src), None, False])
        except ConvertError as e:
            rows.append([src, "", str(e), True])
    count = {}
    for src, name, error, _ in rows:
        count[name.lower()] = count.get(name.lower(), 0) + (not error)
    for r in rows:
        s = set_of(r[0])
        if not r[3] and not r[2] and count[r[1].lower()] > 1 and s.lower() != r[1].lower() and fmt != "darksoft":
            r[1] = clean_name(f"{r[1]} ({s})")
    seen = {}
    for r in rows:
        if r[2]:
            continue
        first = seen.setdefault(r[1].lower(), r[0])
        if first is not r[0]:
            r[2] = f"same name as {first.as_posix()}"
    return [(r[0], r[1], r[2]) for r in rows]


def load(source: Path, tools: Optional[Dict[str, str]] = None) -> Game:
    """The game in a folder, a .zip, a .neo or an .mlz; a ValueError, OSError or BadZipFile says what is wrong. A MAME
    zip goes through lithogen, from tools["lithogen"] or the PATH."""
    p = Path(source)
    if is_mame_zip(p):
        with tempfile.TemporaryDirectory() as tmp:
            return load(run_lithogen(p, Path(tmp), find_tool("lithogen", (tools or {}).get("lithogen"))))
    if p.is_dir() or p.suffix.lower() == ".zip":
        if p.is_dir():
            files = {f.name.lower(): f.read_bytes() for f in p.iterdir() if f.is_file()}
        else:
            with zipfile.ZipFile(p) as z:
                files = {Path(i.filename).name.lower(): z.read(i) for i in z.infolist() if not i.is_dir()}
        if not all(n in files for n in NEEDED):
            raise ValueError("no game files: a game needs prom and crom0")
        return Game(formats.from_files(files), p.name if p.is_dir() else p.stem, None)
    if p.suffix.lower() not in (".neo", ".mlz"):
        raise ValueError("not a game this converter reads: a folder, .zip, .neo or .mlz")
    data = p.read_bytes()
    parts, have = formats.read_any(data)
    return Game(parts, p.stem, have, struct.unpack_from("<I", data, 40)[0],
                data[44:77].split(b"\0")[0].decode("ascii", "replace"), data[44:77])


def _write(path: Path, data: bytes) -> None:
    Path(path).write_bytes(data)


_stop = None


def _init(event):
    global _stop
    _stop = event


def _job(data):
    return formats.compress(data, _stop.is_set if _stop else None)


def make_pool():
    """Worker processes for convert's pool: a region's stream is one piece of work, so P, V and C run side by side.
    pool.stop is how a cancel reaches the workers."""
    stop = multiprocessing.Event()
    pool = ProcessPoolExecutor(max_workers=3, initializer=_init, initargs=(stop,))
    pool.stop = stop
    return pool


def _same(a: Path, b: Path) -> bool:
    try:
        return os.path.samefile(a, b)
    except OSError:
        return False


def _clash(source: Path, out: Path) -> bool:
    """Whether writing out would write over the source, or into its folder."""
    if _same(source, out):
        return True
    return out.is_dir() and any(_same(p, out) for p in Path(source).resolve().parents)


def convert(source, dest, name, fmt, overwrite=False, progress=None, cancel=None, pool=None, set_name=None,
            tools=None) -> Result:
    """Convert one game into dest: dest/name.mlz, dest/name.neo, or the folder dest/name. An existing one is skipped
    unless overwrite is set. progress gets 0 to 1; a set cancel raises Cancelled. tools maps lithogen to its path."""
    source, dest = Path(source), Path(dest)
    if fmt not in FORMATS:
        raise ConvertError(f"{fmt!r}: the format is mlz, neo or darksoft")
    name = clean_name(name)
    out = dest / name if fmt == "darksoft" else dest / f"{name}.{fmt}"
    if _clash(source, out):
        raise ConvertError(f"{out}: would overwrite the source. Pick another folder or name")
    if out.exists() and not overwrite:
        return Result(out, True, (0, 0), True)
    top = [0.0]

    def tell(f):
        top[0] = max(top[0], min(f, 1.0))
        if progress:
            progress(top[0])

    def stop():
        return cancel is not None and cancel.is_set()

    def check():
        if stop():
            raise Cancelled("cancelled")
    part = dest / f".{name}.partial" if fmt == "darksoft" else dest / f"{name}.{fmt}.part"
    try:
        tell(0.0)
        game = load(source, tools)
        settings, how = settings_for(game, set_name)
        raw = sum(map(len, game.parts.values()))
        dest.mkdir(parents=True, exist_ok=True)
        free = shutil.disk_usage(dest).free
        if free < raw:
            raise ConvertError(f"{dest}: needs {raw:,} bytes free, has {free:,}")
        check()
        tell(0.05)
        title = game.own or name
        if fmt == "mlz":
            blob = formats.mlz_bytes(game.parts, game.ngh, title, settings, _coder(pool, stop, tell, raw))
            expect = (game.parts, settings or {})
        elif fmt == "neo":
            parts = neo_parts(game.parts, settings)
            blob = formats.neo_bytes(parts, ngh_of(game), title, settings)
            expect = (parts, settings)
        else:
            blob = formats.to_files(game.parts)
        check()
        tell(0.8)
        if part.is_dir():
            shutil.rmtree(part)
        if fmt == "darksoft":
            part.mkdir()
            for n, data in blob.items():
                _write(part / n, data)
            back = {f.name: f.read_bytes() for f in part.iterdir()}
            same, written = back == blob, sum(map(len, back.values()))
        else:
            _write(part, blob)
            back = part.read_bytes()
            try:
                same, written = formats.read_any(back) == expect, len(back)
            except ValueError as e:
                raise ConvertError(f"{out}: does not read back as the source: {e}") from e
        if not same:
            raise ConvertError(f"{out}: does not read back as the source")
        check()
        tell(0.95)
        if fmt == "darksoft":
            if out.exists():
                shutil.rmtree(out)
        part.replace(out)
        tell(1.0)
    except (OSError, zipfile.BadZipFile, struct.error, ValueError) as e:      # what is wrong with the source or the disk
        _clean(part)
        raise ConvertError(f"{source}: {e}") from e
    except BaseException:
        _clean(part)
        raise
    return Result(out, False, (raw, written), settings is not None, how)


def _clean(part: Path) -> None:
    if part.is_dir():
        shutil.rmtree(part, ignore_errors=True)
    else:
        try:
            part.unlink()
        except OSError:
            pass


def _coder(pool, stop, tell, total):
    """The function mlz_bytes gives its regions to: one stream each, in the pool when there is one."""
    def run(datas):
        if pool is None:
            done, out = 0, []
            for d in datas:
                out.append(formats.compress(d, stop, lambda n, base=done: tell(0.05 + 0.75 * (base + n) / total)))
                done += len(d)
            return out
        futures = [pool.submit(_job, d) for d in datas]
        while True:
            _, pending = wait(futures, timeout=0.1)
            if stop():
                event = getattr(pool, "stop", None)
                if event:
                    event.set()
                wait(futures)
                if event:
                    event.clear()
                raise Cancelled("cancelled")
            if not pending:
                return [f.result() for f in futures]
    return run
