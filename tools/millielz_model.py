# SPDX-License-Identifier: GPL-3.0-or-later
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.

"""Model of the CD core's common compression engine: raw LZMA1 with lc = lp = pb = 0 and a 4 KB dictionary.

encode() is what a hardware coder would send: the earlier LZSS's match finder (ss_lzc) (one candidate per 3-byte hash, greedy), the last
distance tried as well, coded as literals, matches and long repeats of the last distance. decode() is a whole LZMA
decoder that also counts the range coder's steps, one per bit decoded, which is what the hardware's time is made of.

    python tools/millielz_model.py --selftest
    python tools/millielz_model.py --saves FILE...     raw blobs or layout 3 Pocket files: size and steps
    python tools/millielz_model.py --discs CUE...      data track in groups of 16 sectors, user bytes only
"""

import lzma
import os
import random
import struct
import sys
from multiprocessing import Pool

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

DICT = 4096
FILTERS = [{'id': lzma.FILTER_LZMA1, 'dict_size': DICT, 'lc': 0, 'lp': 0, 'pb': 0}]
RAW, USER, GROUP = 2352, 2048, 16


def hw_tokens(data, look=64, win=DICT):
    """Literals and (length, distance) pairs: the earlier LZSS's finder (ss_lzc) with a lookahead of look, and the last distance tried."""
    head = [0] * 1024
    out, pos, n, last = [], 0, len(data), 0
    maxd = win - look - 14
    while pos < n:
        avail = min(look, n - pos)
        m = back = 0
        if avail >= 3:
            h = (data[pos] << 2) ^ (data[pos + 1] << 1) ^ data[pos + 2]
            d = (pos - head[h]) & 0xFFF
            head[h] = pos & 0xFFF
            if 0 < d <= min(pos, maxd):
                back, c = d, pos - d
                while m < avail and data[c + m] == data[pos + m]:
                    m += 1
            if last and last <= pos:
                c, r = pos - last, 0
                while r < avail and data[c + r] == data[pos + r]:
                    r += 1
                if r >= 2 and r + 1 >= m:
                    m, back = r, last
        if m >= 3 or (m == 2 and back == last):
            out.append((m, back))
            pos += m
            last = back
        else:
            out.append(data[pos])
            pos += 1
    return out


class Coder:
    """LZMA's range coder, the coding side. steps counts the bits coded."""
    def __init__(self):
        self.p, self.low, self.range, self.cache, self.pend, self.out, self.steps = {}, 0, 0xFFFFFFFF, 0, 1, bytearray(), 0

    def shift(self):
        if self.low < 0xFF000000 or self.low >> 32:
            carry = self.low >> 32
            self.out.append((self.cache + carry) & 0xFF)
            self.out += bytes([(0xFF + carry) & 0xFF]) * (self.pend - 1)
            self.pend = 0
            self.cache = self.low >> 24 & 0xFF
        self.pend += 1
        self.low = (self.low & 0x00FFFFFF) << 8

    def bit(self, ctx, b):
        p = self.p.get(ctx, 1024)
        bound = (self.range >> 11) * p
        if b:
            self.low += bound
            self.range -= bound
            self.p[ctx] = p - (p >> 5)
        else:
            self.range = bound
            self.p[ctx] = p + ((2048 - p) >> 5)
        self.steps += 1
        while self.range < 1 << 24:
            self.range <<= 8
            self.shift()

    def direct(self, v, n):
        for i in range(n - 1, -1, -1):
            self.range >>= 1
            if v >> i & 1:
                self.low += self.range
            self.steps += 1
            while self.range < 1 << 24:
                self.range <<= 8
                self.shift()

    def tree(self, name, n, v):
        m = 1
        for i in range(n - 1, -1, -1):
            b = v >> i & 1
            self.bit((name, m), b)
            m = m * 2 + b

    def rtree(self, name, n, v):
        m = 1
        for i in range(n):
            b = v >> i & 1
            self.bit((name, m), b)
            m = m * 2 + b

    def length(self, name, ln):
        ln -= 2
        if ln < 8:
            self.bit((name, 'c'), 0)
            self.tree((name, 'lo'), 3, ln)
        elif ln < 16:
            self.bit((name, 'c'), 1)
            self.bit((name, 'c2'), 0)
            self.tree((name, 'mid'), 3, ln - 8)
        else:
            self.bit((name, 'c'), 1)
            self.bit((name, 'c2'), 1)
            self.tree((name, 'hi'), 8, ln - 16)

    def flush(self):
        for _ in range(5):
            self.shift()
        return bytes(self.out)


def encode(data, look=64):
    """(stream, coder steps) of data as the hardware would code it."""
    return code_tokens(data, hw_tokens(data, look))


def code_tokens(data, tokens):
    """(stream, coder steps) of tokens; data is read only for the byte at the last distance before a literal."""
    e, st, pos, rep0 = Coder(), 0, 0, 0
    for t in tokens:
        if not isinstance(t, tuple):
            e.bit(('m', st), 0)
            if st >= 7:
                mb, sym, offs = data[pos - rep0], 1, 0x100
                for i in range(7, -1, -1):
                    mbit, b = (mb >> i & 1) << 8, t >> i & 1
                    e.bit(('l', offs + (mbit & offs) + sym), b)
                    sym = sym * 2 + b
                    if mbit >> 8 != b:
                        offs = 0
            else:
                e.tree('l', 8, t)
            st = 0 if st < 4 else st - 3 if st < 10 else st - 6
            pos += 1
            continue
        m, back = t
        e.bit(('m', st), 1)
        if back == rep0:
            e.bit(('r', st), 1)
            e.bit(('g0', st), 0)
            e.bit(('r0l', st), 1)
            e.length('rl', m)
            st = 8 if st < 7 else 11
        else:
            e.bit(('r', st), 0)
            e.length('ml', m)
            d = back - 1
            if d < 4:
                slot = d
            else:
                nb = d.bit_length()
                slot = 2 * (nb - 1) + (d >> (nb - 2) & 1)
            e.tree(('s', min(m - 2, 3)), 6, slot)
            if slot >= 4:
                fb = (slot >> 1) - 1
                low = d - ((2 | slot & 1) << fb)
                if slot < 14:
                    e.rtree(('sp', slot), fb, low)
                else:
                    e.direct(low >> 4, fb - 4)
                    e.rtree('al', 4, low & 15)
            st = 7 if st < 7 else 10
            rep0 = back
        pos += m
    return e.flush(), e.steps


def decode(stream, n):
    """(the n bytes the stream holds, coder steps), or (None, steps) for a stream that is not one. decode.read is then
    how many of the stream's bytes were read, which is what the hardware asks for."""
    p, out, steps = {}, bytearray(), 0
    rng, code, at = 0xFFFFFFFF, int.from_bytes(stream[1:5], 'big'), 5
    stream = stream + bytes(8)

    def bit(ctx):
        nonlocal rng, code, at, steps
        if rng < 1 << 24:
            rng <<= 8
            code = (code << 8 | stream[at]) & 0xFFFFFFFF
            at += 1
        q = p.get(ctx, 1024)
        bound = (rng >> 11) * q
        steps += 1
        if code < bound:
            rng = bound
            p[ctx] = q + ((2048 - q) >> 5)
            return 0
        code -= bound
        rng -= bound
        p[ctx] = q - (q >> 5)
        return 1

    def direct(k):
        nonlocal rng, code, at, steps
        v = 0
        for _ in range(k):
            if rng < 1 << 24:
                rng <<= 8
                code = (code << 8 | stream[at]) & 0xFFFFFFFF
                at += 1
            rng >>= 1
            steps += 1
            b = code >= rng
            if b:
                code -= rng
            v = v * 2 + b
        return v

    def tree(name, k):
        m = 1
        for _ in range(k):
            m = m * 2 + bit((name, m))
        return m - (1 << k)

    def rtree(name, k):
        m, v = 1, 0
        for i in range(k):
            b = bit((name, m))
            m = m * 2 + b
            v |= b << i
        return v

    def length(name):
        if not bit((name, 'c')):
            return 2 + tree((name, 'lo'), 3)
        if not bit((name, 'c2')):
            return 10 + tree((name, 'mid'), 3)
        return 18 + tree((name, 'hi'), 8)

    st, rep = 0, [1, 1, 1, 1]            # LZMA starts with every repeat distance at 1
    while len(out) < n:
        if at > len(stream):
            return None, steps
        if not bit(('m', st)):
            if st >= 7:
                mb, sym = out[-rep[0]], 1
                while sym < 0x100:
                    mbit = mb >> 7 & 1
                    mb = mb << 1 & 0xFF
                    b = bit(('l', ((1 + mbit) << 8) + sym))
                    sym = sym * 2 + b
                    if mbit != b:
                        break
                while sym < 0x100:
                    sym = sym * 2 + bit(('l', sym))
                out.append(sym & 0xFF)
            else:
                out.append(tree('l', 8))
            st = 0 if st < 4 else st - 3 if st < 10 else st - 6
            continue
        if not bit(('r', st)):
            ln = length('ml')
            slot = tree(('s', min(ln - 2, 3)), 6)
            if slot < 4:
                d = slot
            else:
                fb = (slot >> 1) - 1
                d = (2 | slot & 1) << fb
                d += rtree(('sp', slot), fb) if slot < 14 else (direct(fb - 4) << 4) + rtree('al', 4)
            rep = [d + 1] + rep[:3]
            st = 7 if st < 7 else 10
        else:
            if not bit(('g0', st)):
                if not bit(('r0l', st)):
                    if not 0 < rep[0] <= len(out):
                        return None, steps
                    out.append(out[-rep[0]])
                    st = 9 if st < 7 else 11
                    continue
            elif not bit(('g1', st)):
                rep = [rep[1], rep[0], rep[2], rep[3]]
            elif not bit(('g2', st)):
                rep = [rep[2], rep[0], rep[1], rep[3]]
            else:
                rep = [rep[3], rep[0], rep[1], rep[2]]
            ln = length('rl')
            st = 8 if st < 7 else 11
        if not 0 < rep[0] <= min(len(out), DICT):
            return None, steps
        for _ in range(ln):
            out.append(out[-rep[0]])
    decode.read = at
    return bytes(out[:n]), steps


def pc_encode(data):
    """The stream a PC makes: liblzma's own coder, every kind of match."""
    return lzma.compress(data, format=lzma.FORMAT_RAW, filters=[dict(FILTERS[0], mode=lzma.MODE_NORMAL, mf=lzma.MF_BT4,
                                                                      nice_len=273)])


def pc_decode(stream, n):
    return lzma.LZMADecompressor(lzma.FORMAT_RAW, filters=FILTERS).decompress(stream, n)


def test_data():
    """The self-test's data sets, also used by sim/millielz: empty, one byte, zeros, a ramp, noise, a mix."""
    rnd = random.Random(1)
    return [b'', b'a', bytes(5000), bytes(range(256)) * 40, rnd.randbytes(3000),
            b''.join(rnd.choice([b'abc', b'neo geo', bytes(rnd.randrange(1, 300)), rnd.randbytes(rnd.randrange(1, 9))])
                     for _ in range(4000))]


def selftest():
    cases = test_data()
    checks = 0
    for d in cases:
        s, steps = encode(d)
        assert decode(s, len(d)) == (d, steps), 'own decoder'
        assert pc_decode(s, len(d)) == d, 'liblzma reads the hardware stream'
        got, _ = decode(pc_encode(d), len(d))
        assert got == d, 'own decoder reads liblzma'
        checks += 3
    assert decode(b'\0' + bytes([255] * 40), 100)[0] != bytes(100)
    print(f'millielz_model: {checks} checks passed')


def raw_blob(path):
    """A save's raw bytes past the header: a raw blob, or a layout 3 Pocket file decoded."""
    data = open(path, 'rb').read()
    for order in ('>', '<'):
        at = data.find(struct.pack(order + 'I', 0x4E475353))
        if at >= 0:
            break
    words = struct.unpack_from(f'{order}8I', data, at)
    if words[1] != 3:
        return data[at + 32:at + words[2]] if order == '>' else data[32:]
    from check_ss_lz import lz_unpack
    n = (words[2] - 32) // 4
    stream = b''.join(struct.pack('>I', w) for w in struct.unpack_from(f'{order}{n}I', data, at + 32))
    return lz_unpack(stream, words[4] - 32)


def save_job(path):
    from disc_lz_measure import lz_bytes
    d = raw_blob(path)
    s, steps = encode(d)
    assert pc_decode(s, len(d)) == d
    return path, len(d), lz_bytes(d), len(s), steps, len(pc_encode(d))


def disc_job(args):
    path, first, count = args
    with open(path, 'rb') as f:
        f.seek(first * RAW)
        raw = f.read(count * RAW)
    user = b''.join(raw[i + 16:i + 16 + USER] for i in range(0, len(raw), RAW))
    s = pc_encode(user)
    got, steps = decode(s, len(user))
    assert got == user
    return len(user), len(s), steps


def main(argv):
    if argv[:1] == ['--selftest']:
        return selftest()
    with Pool() as pool:
        if argv[:1] == ['--saves']:
            for path, n, lz, sz, steps, pc in pool.map(save_job, argv[1:]):
                print(f'{os.path.basename(path)[-28:]:28} raw {n}  LZSS {100 * lz / n:.1f}%  engine {100 * sz / n:.1f}% '
                      f'({sz} bytes)  {steps / n:.2f} steps/byte  liblzma {100 * pc / n:.1f}%')
        elif argv[:1] == ['--discs']:
            from disc_lz_measure import sector_kinds
            for cue in argv[1:]:
                tracks, path = sector_kinds(cue)
                end = tracks[1][0] if len(tracks) > 1 else os.path.getsize(path) // RAW
                jobs = [(path, s, min(GROUP, end - s)) for s in range(0, end, GROUP * 5)]      # one group in five
                got = pool.map(disc_job, jobs, chunksize=4)
                n, sz, steps = (sum(g[i] for g in got) for i in range(3))
                full = [g for g in got if g[0] == GROUP * USER]
                over = sum(1 for g in full if g[1] > 0.75 * g[0])
                kept = [g for g in full if g[1] <= 0.75 * g[0]]
                worst = max((g[2] for g in kept), default=0)
                print(f'{os.path.basename(cue)[:-4][:24]:24} groups {len(got):5}  {100 * sz / n:5.1f}%  '
                      f'{steps / n:.2f} steps/byte  over 75%: {over}  worst kept group {worst} steps '
                      f'({worst / (GROUP * USER):.2f}/byte)')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
