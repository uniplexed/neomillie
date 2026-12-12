# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Disc image conversion for the NeoMillieCD core: every reader gives a track list, one writer makes NAME.bin and NAME.cue.

A disc is written to DEST/.NAME.partial/ and renamed to DEST/NAME/ only when complete, so an error or a cancel
never leaves a disc that looks whole. With mlcd, the BIN is then compressed into NAME.mlcd (mlcd.py), checked
sector by sector and removed.
"""
import os
import shutil
import wave
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, Iterable, List, Optional, Set, Tuple

from . import alcohol, chd, clonecd, cue, discjuggler, nero
from . import mlcd as mlcd_mod
from .disc import SECTOR, ConvertError, check_space, default_name, find_tool, safe_name, track_sectors, write_bin

EXTENSIONS = (".cue", ".ccd", ".mds", ".nrg", ".cdi", ".chd")


@dataclass
class Result:
    out: Path
    sectors: int
    gaps: int
    skipped: bool
    mlcd_bytes: Optional[int] = None


def inside(path: Path, folder: Path) -> bool:
    """Whether path is in folder, compared by the file system, so case and links do not matter."""
    if not folder.exists():
        return False
    return any(p.exists() and os.path.samefile(p, folder) for p in Path(path).resolve().parents)


def tool(name: str, tools: Optional[Dict[str, str]]) -> Optional[str]:
    return find_tool(name, (tools or {}).get(name))


def find_discs(paths: Iterable[Path]) -> List[Path]:
    """Files as given; folders searched with their subfolders. A .ccd beside a .cue of the same stem is left out."""
    out = []
    for p in map(Path, paths):
        if not p.is_dir():
            out.append(p)
            continue
        found = sorted(f for f in p.rglob("*") if f.is_file() and f.suffix.lower() in EXTENSIONS)
        cues = {(f.parent, f.stem.lower()) for f in found if f.suffix.lower() == ".cue"}
        out += [f for f in found if not (f.suffix.lower() == ".ccd" and (f.parent, f.stem.lower()) in cues)]
    return out


def assign_names(sources: List[Path], names: Optional[List[str]] = None) -> List[Tuple[Path, str, Optional[str]]]:
    """Each source with its name, and an error for a name that cannot be used or that an earlier source took."""
    out, seen = [], {}
    for n, src in enumerate(sources):
        try:
            name = safe_name(names[n]) if names else default_name(src)
        except ConvertError as e:
            out.append((src, "", str(e)))
            continue
        first = seen.setdefault(name.lower(), src)
        out.append((src, name, None if first is src else f"same name as {first.as_posix()}"))
    return out


def needs(source: Path) -> Set[str]:
    """The external tools a disc needs."""
    ext = Path(source).suffix.lower()
    if ext == ".chd":
        return {"chdman"}
    try:
        return {"ffmpeg"} if ext == ".cue" and cue.compressed(Path(source)) else set()
    except Exception:
        return set()        # the conversion reports what is wrong with it


def load(source: Path, workdir: Path, tools: Optional[Dict[str, str]] = None, cancel=None) -> List:
    ext = source.suffix.lower()
    if ext == ".cue":
        return cue.load(source)
    if ext == ".chd":
        return chd.load(source, workdir, tool("chdman", tools), cancel)
    if ext == ".ccd":
        return clonecd.load(source)
    if ext == ".mds":
        return alcohol.load(source)
    if ext == ".nrg":
        return nero.load(source)
    if ext == ".cdi":
        return discjuggler.load(source)
    raise ConvertError(f"{source}: not a disc image this converter reads")


def convert(source: Path, dest: Path, name: str, overwrite: bool = False, tools: Optional[Dict[str, str]] = None,
            progress=None, cancel=None, mlcd: bool = False) -> Result:
    """Convert one disc into dest/name. An existing dest/name is skipped unless overwrite is set. With mlcd, the
    disc is NAME.mlcd and NAME.cue, the BIN only a step on the way."""
    source, dest = Path(source), Path(dest)
    name = safe_name(name)
    out = dest / name
    if inside(source, out):
        raise ConvertError(f"{out}: would overwrite the source. Pick another DEST or --name")
    if out.exists() and not overwrite:
        return Result(out, 0, 0, True)
    partial = dest / f".{name}.partial"
    if partial.exists():
        shutil.rmtree(partial)
    partial.mkdir(parents=True)
    try:
        tracks = load(source, partial / ".work", tools, cancel)
        if any(inside(t.source, out) for t in tracks):
            raise ConvertError(f"{out}: would overwrite the source. Pick another DEST or --name")
        ffmpeg = tool("ffmpeg", tools)
        size = sum(track_sectors(t, ffmpeg) for t in tracks) * SECTOR
        check_space(dest, 2 * size if mlcd else size)     # the .mlcd is written beside the BIN
        part = (lambda f: progress(f / 2)) if mlcd and progress else progress
        at, gaps = write_bin(tracks, partial, name, ffmpeg, part, cancel)
        shutil.rmtree(partial / ".work", ignore_errors=True)
        mlcd_bytes = None
        if mlcd:
            with ProcessPoolExecutor() as pool:
                mlcd_bytes = mlcd_mod.from_bin(partial, name, pool, (lambda f: progress(0.5 + f / 2)) if progress
                                             else None, cancel)
        if out.exists():
            shutil.rmtree(out)
        partial.rename(out)
    except (OSError, EOFError, wave.Error) as e:
        # A file that cannot be read, or a WAV that is not one
        shutil.rmtree(partial, ignore_errors=True)
        raise ConvertError(f"{source}: {e}") from e
    except BaseException:
        shutil.rmtree(partial, ignore_errors=True)
        raise
    return Result(out, at, gaps, False, mlcd_bytes)
