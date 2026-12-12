# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""The cartridge files: .neo and .mlz, and the Darksoft layout. The layout of the files is described in
tools/cart_convert.py's docstring and read by rtl/pocket/cart_file.sv.

Everything here works on bytes in memory: parts is {region: bytes} for the regions P, S, M, V1, V2 and C, with C in the
Darksoft byte order, and settings is {register: value} or None for a .neo without the block.
"""
import lzma
import struct


class ConvertError(Exception):
    """A game that cannot be converted; the message names the source and the problem."""


class Cancelled(ConvertError):
    pass


HEADER = 4096
BLOCK = 512
REGIONS = ("P", "S", "M", "V1", "V2", "C")
FILTERS = [{"id": lzma.FILTER_LZMA1, "dict_size": 4096, "lc": 0, "lp": 0, "pb": 0}]
PIECE = 1 << 20
MAX_PAIRS = 60
REG_MIN, REG_MAX = 0x300, 0x5FF
END = 0xFFFFFFFF


def swap_c(c):
    """Bytes 1 and 2 of every 4 exchanged; its own inverse."""
    c = bytearray(c)
    c[1::4], c[2::4] = c[2::4], c[1::4]
    return bytes(c)


def pad(n):
    return -n % BLOCK


def compress(data, stop=None, tick=None):
    """One raw LZMA1 stream. stop() is polled and tick(bytes done so far) called after every megabyte; a true stop raises
    Cancelled."""
    c = lzma.LZMACompressor(lzma.FORMAT_RAW, filters=[dict(FILTERS[0], mode=lzma.MODE_NORMAL, mf=lzma.MF_BT4,
                                                           nice_len=273)])
    view, out = memoryview(data), []
    for at in range(0, len(view), PIECE):
        if stop and stop():
            raise Cancelled("cancelled")
        out.append(c.compress(view[at:at + PIECE]))
        if tick:
            tick(min(at + PIECE, len(view)))
    out.append(c.flush())
    return b"".join(out)


def decompress(stream, n):
    try:
        out = lzma.LZMADecompressor(lzma.FORMAT_RAW, filters=FILTERS).decompress(stream, n)
    except lzma.LZMAError as e:
        raise ValueError(f"not an LZMA stream: {e}")
    if len(out) != n:
        raise ValueError("a stream ends before its data")
    return out


def header(magic, sizes, stored, ngh, name, settings):
    head = bytearray(HEADER)
    head[0:4] = magic
    head[4:28] = struct.pack("<6I", *sizes)
    head[40:44] = struct.pack("<I", ngh)
    head[44:77] = name.encode("ascii", "replace")[:32].ljust(33, b"\0")
    if stored is not None:
        pairs = sorted(settings.items())
        if len(pairs) > MAX_PAIRS:
            raise ValueError("more than 60 settings")
        for reg, _ in pairs:
            if not REG_MIN <= reg <= REG_MAX:
                raise ValueError(f"register {reg:#x} is not one a file may write")
        head[BLOCK:BLOCK + 4] = b"MLZ\x01"
        head[BLOCK + 8:BLOCK + 32] = struct.pack("<6I", *stored)
        flat = [x for p in pairs for x in p] + [END, 0]
        head[BLOCK + 32:BLOCK + 32 + 4 * len(flat)] = struct.pack(f"<{len(flat)}I", *flat)
    return bytes(head)


def neo_bytes(parts, ngh=0, name="", settings=None):
    """settings None: no block, a .neo as MiSTer's; a dict: the block, with those {register: value}."""
    body = [parts.get(r, b"") for r in REGIONS]
    sizes = [len(b) for b in body]
    body[5] = swap_c(body[5])
    head = header(b"NEO\x01", sizes, None if settings is None else sizes, ngh, name, settings or {})
    return head + b"".join(body)


def mlz_bytes(parts, ngh=0, name="", settings=None, coder=None):
    """coder(list of byte strings) gives their streams, in the same order: a caller may run them in parallel."""
    body = [parts.get(r, b"") for r in REGIONS]
    sizes = [len(b) for b in body]
    stored, out = list(sizes), list(body)           # raw unless a stream is smaller
    jobs = {i: body[i] for i in (0, 5) if body[i]}                  # P and C
    if body[3] or body[4]:                                          # V1 and V2, one stream
        jobs[3] = body[3] + body[4]
    jobs = dict(sorted(jobs.items()))                               # P, V, C
    streams = dict(zip(jobs, (coder or (lambda ds: [compress(d) for d in ds]))(list(jobs.values()))))
    for i, s in streams.items():
        if len(s) < len(jobs[i]):
            stored[i], out[i] = len(s), s
            if i == 3:
                stored[4], out[4] = 0, b""
    head = header(b"MLZC", sizes, stored, ngh, name, settings or {})
    return head + b"".join(o + bytes(pad(len(o))) for o in out)


def neo_block(data):
    """(stored sizes, settings) of the block at 512, or None when there is none."""
    if data[BLOCK:BLOCK + 4] != b"MLZ\x01":
        return None
    stored = struct.unpack_from("<6I", data, BLOCK + 8)
    words = struct.unpack_from("<120I", data, BLOCK + 32)
    settings = {}
    for i in range(0, 120, 2):
        if words[i] == END:
            return stored, settings
        if not REG_MIN <= words[i] <= REG_MAX:
            raise ValueError("a setting outside the registers a file may write")
        settings[words[i]] = words[i + 1]
    raise ValueError("the settings are not ended")


def read_neo(data, with_settings=False):
    if len(data) < HEADER or data[:3] != b"NEO":
        raise ValueError("not a .neo")
    sizes = struct.unpack("<6I", data[4:28])
    if len(data) != HEADER + sum(sizes):
        raise ValueError("size does not match the header")
    blk = neo_block(data)
    if blk and blk[0] != sizes:
        raise ValueError("the block's stored sizes are not the sizes")
    parts, pos = {}, HEADER
    for r, n in zip(REGIONS, sizes):
        parts[r] = data[pos:pos + n]
        pos += n
    parts["C"] = swap_c(parts["C"])
    return (parts, blk[1] if blk else None) if with_settings else parts


def read_mlz(data):
    """(parts, settings) of an .mlz; a file that is cut, padded wrong or not LZMA raises ValueError."""
    if len(data) < HEADER or data[:4] != b"MLZC":
        raise ValueError("not an .mlz")
    sizes = struct.unpack("<6I", data[4:28])
    blk = neo_block(data)
    if blk is None:
        raise ValueError("no block")
    stored, settings = blk
    raw_v = stored[3] == sizes[3] and stored[4] == sizes[4]
    if not raw_v and stored[4] != 0:
        raise ValueError("the stream of V1 and V2 has a stored size for V2")
    pos, chunks = HEADER, []
    for n in stored:
        end = pos + n
        if end + pad(n) > len(data) or any(data[end:end + pad(n)]):
            raise ValueError("a region is cut short or its padding is not zeros")
        chunks.append(data[pos:end])
        pos = end + pad(n)
    if pos != len(data):
        raise ValueError("size does not match the header")
    parts = {}
    for i, r in enumerate(REGIONS):
        if stored[i] == sizes[i] and (i not in (3, 4) or raw_v):
            parts[r] = chunks[i]
        elif i in (1, 2):
            raise ValueError("S and M are raw")
        elif i == 4:
            continue
        elif i == 3:
            both = decompress(chunks[3], sizes[3] + sizes[4])
            parts["V1"], parts["V2"] = both[:sizes[3]], both[sizes[3]:]
        elif sizes[i] == 0:
            raise ValueError("a stream for an empty region")
        else:
            parts[r] = decompress(chunks[i], sizes[i])
    return parts, settings


def read_any(data):
    """(parts, settings or None) of a .neo or an .mlz."""
    if data[:4] == b"MLZC":
        return read_mlz(data)
    if data[:3] != b"NEO":
        raise ValueError("not a .neo or an .mlz")
    return read_neo(data, True)


def from_files(files):
    """parts of {lower case name: bytes} in the Darksoft layout."""
    g = lambda n: files.get(n, b"")
    parts = {"P": g("prom") + g("prom1"), "S": g("srom"), "M": g("m1rom"), "V1": g("vroma0"), "V2": b"", "C": g("crom0")}
    if not any(parts.values()):
        raise ValueError("no game files (prom, srom, m1rom, vroma0, crom0)")
    return parts


def to_files(parts):
    """Darksoft files of parts: a P over 8 MB is prom and prom1."""
    p = parts["P"]
    out = {"prom": p[:0x800000], "srom": parts["S"], "m1rom": parts["M"], "vroma0": parts["V1"] + parts["V2"],
           "crom0": parts["C"]}
    if len(p) > 0x800000:
        out["prom1"] = p[0x800000:]
    return {k: v for k, v in out.items() if v}
