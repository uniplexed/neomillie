# How the cores are built

NeoMillie runs Neo Geo cartridge games on the Analogue Pocket as an AES console or an MVS arcade board, and NeoMillieCD
runs Neo Geo CD discs. The console's chips are MiSTer's RTL, compiled from the `upstream/NeoGeo_MiSTer` submodule. This
project adds the layer around them: how files reach the core, where each ROM and RAM lives on the Pocket's memory chips,
and a CD drive rebuilt on top of the Pocket's file reads. This layer does in hardware what MiSTer's ARM processor does in
software, because the Pocket has no ARM coprocessor.

The user manual is in [manual.md](manual.md). The memory map, with addresses and timing, is in [memory.md](memory.md).

## The cartridge core

![The parts of the cartridge core and what passes between them](img/parts-cart.svg)

The Pocket's system reads the files from the SD card and hands them to the loader. The entry you pick in the game list is
a small JSON file: it names the game's ROM files and sets the chips that game's cartridge had, such as its bank switching
or its protection. The loader copies each ROM to the memory chip that suits it and the console starts.

While the game runs, three parts of the console read memory all the time: the 68K its program, the video chip its sprites
and text, and the sound side its samples and the Z80's program. One arbiter decides who gets each chip. The video chip
goes first, because a sprite or a text tile that arrives late shows on screen as a wrong pixel. The 68K can wait a cycle,
and it seldom does: on Metal Slug X it loses 0.000% of its clocks.

Every menu item is a register the Pocket writes. Most act at once. AES/MVS, Region and CPU Overclock restart the console,
as does Reset Core, since a real one could not change them while running.

## The CD core

![The parts of the CD core and what passes between them](img/parts-cd.svg)

The console is the same, without the cartridge. In its place the core models a CD drive. On MiSTer the drive's
processor is software on the ARM. The Pocket has no ARM to run it, and its disc is a `.bin` file on the SD card with a
way to ask for a piece of it.

The disc mount reads the `.cue` and builds the table of tracks. The drive model answers the BIOS as the drive's own
processor did: it seeks, plays, reports its position and delivers 75 sectors a second at single speed, 150 at double. The
sector fetch asks the Pocket for the sectors the drive will need and stays five ahead of it, because one read of the SD
card can take longer than a sector lasts. With Fast Loading a second path takes over. Each read brings 16 sectors into a
ring of 256 kept in SDRAM, and the drive delivers up to 300 sectors a second, paced to the program: a sector waits while
the decoder's interrupt is masked, and comes at the 2x pace while a program keeps it open.

Fast Loading is on by default. With it off the first path is the only one, and the disc is read as the original consoles
read it: at single speed with CD/CDZ off, at double speed with it on. CD/CDZ, Region, Fast Loading and CPU Overclock
restart the console. Lid Open keeps the console running: it holds the drive's lid open while another disc is picked,
then closes it.

A data sector goes to the decoder, which the BIOS reads to copy the program, the graphics and the samples to their
memories. An audio sector goes straight to the sound output as the disc's music.

The memory holds different things than on a cartridge. The program, the sprites, the text layer and the samples all
live in RAM the BIOS fills from the disc, which is why a game can swap them while it runs.

### Compressed discs

A disc can also be an `.mlcd` file, compressed with [MillieLZ](https://github.com/uniplexed/millielz). MillieLZ has a reader
of its own for such files, meant as a reference for other cores. The CD core is nearly full, with
under 200 of its 16,600 logic blocks (ALMs) free, and the reference reader needs about 1,600, so this core spreads the
work over parts that were already there:

- The disc mount recognises the file and finds its index.
- `cd_host`, which makes the file requests, also looks up the index. It keeps the compressed data in the same buffer that
  holds sectors when a disc is not compressed.
- Data goes through Fast Loading's ring in SDRAM, with Fast Loading on or off. The ring reads 16 sectors at a time, which is
  why the file compresses them in groups of 16. Music takes the ordinary path and is unpacked in `cd_host`.
- One decompressor serves the disc and the save states. Saving or loading a state stops the console and takes the
  decompressor, and the group that was being unpacked is read again afterwards.

It also relies on what Neo Geo CD discs look like: one data track at the start, then music. The sync pattern and the error
correction of each sector are left out, as the console never reads them here.

## Defaults

Most defaults match a real console. The cartridge core starts as the arcade board, and the CD core starts with Fast
Loading on, which no console had.

| Setting | Cartridge core | CD core |
|---|---|---|
| Console | AES/MVS on: MVS | CD/CDZ off: the first Neo Geo CD |
| Region | From the BIOS | US |
| CPU Overclock | 12 MHz, the original | 12 MHz, the original |
| Fast Loading | | On |
| PAL Output | Off, 60 Hz | Off, 60 Hz |
| Stereo Mix, sound mutes | None | None |
| L/R Buttons | A+B / C+D | A+B / C+D |
| Turbo Rate | 15/s | 15/s |

`pocket/neogeo/interact.json` and `pocket/neogeocd/interact.json` hold them.

## Save states

MiSTer's chips have no way to read their registers back, so `tools/ss_gen.py` builds a copy of the console's netlist in
which the flip-flops are also linked into shift chains. When the Pocket asks for a save, the engine in `rtl/ss/` waits for
a quiet moment, freezes the console, shifts the registers out, and hands them over together with the contents of the
on-chip RAMs and of the external memories. A load writes all of it back and releases the console. The Pocket reads the
result at about 4.4 s per MB, about 32 s for the CD core's 7.3 MB.

That figure is for the raw blob. The CD core hands the Pocket a compressed blob instead, as described next. The
cartridge core hands over the raw blob, since its save path carries no compressor; that blob is the chains, the on-chip
RAMs and the 64 KB MVS backup RAM (its size was not recorded).

### Compressed save states

Only the CD core compresses its save state, with MillieLZ. `rtl/top/core_top.v` instantiates `cd_ss_mlz` only under
`NEOGEO_CD`; the cartridge build compiles the same text as before.

![Compressed save state data path of the CD core](img/ss-cd.svg)

#### The raw blob

`rtl/ss/ss_engine.sv` builds it as a view of the frozen console, in big-endian 32-bit words (layout 2):
words 0 to 7 are the header (magic `NGSS`, layout 2, size, tag, then zeros), then the three scan chains (`CLK_48M`, its
falling edge, `CLK_96M`), then each saved M10K RAM, then the bulk regions in external memory. The tag is the CRC-32 of
the netlist's map. In the CD core the bulk regions are program RAM (2^20 16-bit words, CRAM0), PCM RAM (2^19, CRAM1),
sprite RAM (2^21, SDRAM) and fix RAM (2^16, SRAM): 7,471,104 bytes, computed from `rtl/ss/ss_core.sv`. The whole raw
blob is about 7.67 MB. In the saves checked on 2026-12-09 and 2026-12-10 the stream decoded to exactly 7,671,180
bytes, which is the raw size minus the 32-byte header. The exact raw size of the current tree was not re-read.

#### The shim

`rtl/cd/cd_ss_mlz.sv` sits between the Pocket's bridge and an unchanged `ss_engine`. To the engine it
is the Pocket: it reads or writes the raw blob one word at a time. To the Pocket it serves and takes the compressed
blob, which it keeps in SDRAM starting at word `0x400000` (16-bit words, past the CD ring), reached through the engine's
`ss_bk` port while the console is frozen. The engine itself, `millielz`, is one instance in `rtl/cd/cd_mlz.sv`, which
also uses it to decode the groups of an `.mlcd` disc. It belongs to the save state while `ss_busy` is high. A disc group
being decoded when the console freezes is dropped and read again after the release.

#### Compressed blob, layout 4

Big-endian 32-bit bridge words:

| Word | Content |
|---|---|
| 0 | `NGSS` |
| 1 | 4, the layout |
| 2 | blob size in bytes: 32 plus the stream's bytes, a multiple of 4 |
| 3 | the engine's tag |
| 4 | the raw blob's size in bytes |
| 5 | the sum, modulo 2^32, of every 16-bit stream word |
| 6, 7 | 0 |
| 8 on | the stream |

The stream is one raw LZMA1 stream (lc = lp = pb = 0, 4 KB dictionary, no header, no end mark) of the raw blob's bytes
32 to the end. The decoder knows where it ends from the raw size in word 4: it makes `raw size - 32` bytes. Four stream
bytes go in a bridge word, the first in bits 31 to 24, with zero padding to a whole word. In staging two stream bytes
make a 16-bit word, the first in bits 7 to 0; the sum adds those words, padding included. The encoder is `millielz`
itself and its stream is the one `tools/millielz_model.py` gives byte for byte, which Python's `lzma` also decodes
(`tools/check_ss_lz.py` checks both on saves from the Pocket).

#### Save, step by step


1. The Pocket sends the save command. The shim starts the engine's save (`e_start`) and the coder, and answers busy.
2. The engine waits for a quiet clock (the 68K between bus cycles, the memory mux idle), freezes the console, shifts the
   chains into its buffer and answers done to the shim.
3. The shim reads the engine's word 3 (the tag), then words 8 to the last, one every `GAP` = 57 `CLK_48M` clocks
   (1.19 us, the bridge's pace). Each word's four bytes go into the coder, first byte in bits 31 to 24.
4. The coder's bytes are paired into 16-bit words and written to SDRAM staging, only between two engine accesses, never
   during one. The sum and the count of stream words are kept as they go.
5. Keep-alives hold the console frozen: from the last raw word on, a write to engine word 4 (which the engine ignores in
   a save) at least once every 256 clocks and then every `PING` = 2^25 clocks (0.7 s).
6. After the last raw word the shim raises `in_end`, waits for the coder to finish, pads the stream to an even number of
   16-bit words, and sets the size. Then it answers ok. The compression therefore finishes before the done.
7. The Pocket reads the blob. Words 0 to 7 are made from the shim's registers; each later word is two staging words.
8. Release: after the Pocket reads the last word (128 clocks later, `TAIL`), or after about 2.8 s without a read (`IDLE` =
   2^27 `CLK_48M` clocks), the shim reads the engine's last word, which releases the console 256 clocks on.

#### How the size reaches the Pocket

While the save is busy, `savestate_size` is `savestate_maxloadsize`. When the
shim answers ok, the size changes to the real blob size and stays steady before and while ok is up. The probe core
(`docs/hw-tests.md`, 2026-12-08) showed that the Pocket takes the size answered with the done, smaller or larger than
the size shown while busy, and that it waits through at least 5 s of busy and gives up between 5 and 8 s.

#### The bound

`savestate_maxloadsize` is 32 bytes plus 9 bits for each raw byte, rounded up to whole bridge words, about
8.63 MB (computed from the 7.67 MB raw size, not read from a build). Data that does not compress costs LZMA a little
over 8 bits a byte. A stream that reaches the bound is staged no further; the save answers err once every raw word is
read, and the console is released as after a save.

#### Load, step by step


1. A load starts with the Pocket's write of word 0 (the command may come before or after the writes).
   The shim writes engine word 0 and raises the engine's load, which freezes the console. It keeps the header in
   registers.
2. Each stream word (from word 8) is staged as two 16-bit SDRAM writes and added to the sum. One word may wait while
   another is written; a write that finds one still waiting fails the load, as does a word at or past the bound or
   `IDLE` with no write.
3. When the count of words in word 2 has arrived, the shim checks the magic, layout 4, the raw size (word 4 against the
   engine's size), the tag (word 3 against the engine's own tag, read from it) and the sum, all before any RAM is
   written. Word 2 itself must be a multiple of 4, at least 36 and at most the bound.
4. The shim writes engine words 1 and 3, then decodes: it reads staging only between engine accesses, feeds the
   decoder, collects four bytes and writes them as the engine's next word (words 8 on). The engine then writes its RAMs
   and, when it has every word, shifts the chains in, restores and releases the console.
5. The shim passes the engine's answer on to the load command.

#### Refusal

After a failed check the shim writes nothing more to the engine. The engine times out (about 2.8 s of its
own `IDLE`, 2^28 `CLK_96M` clocks), releases the console untouched and answers err. A stream that ends early leaves a
partial state, as a cut raw load does. The engine also refuses a wrong tag. A save from a different build of the
netlist therefore does not load, including one with a renumbered block in `neogeo_pocket.sv`. 0.6.1's saves do not load
in 0.6.2. 0.6.2's load in 0.6.3: `tools/ss_gen.py --order-like` keeps the chain order of the last release's maps in
`tools/ss_order/`, so the tag stays the same.

#### Sizes and times measured on the Pocket

From `docs/hw-tests.md`, firmware 3.0; the raw blob takes about 32 s:

| Save | Blob | Of raw | Pocket read at 4.4 s/MB |
|---|---|---|---|
| Fatal Fury 3 | 3,496,548 bytes | 45.6% | 15.4 s |
| Metal Slug 2 | 3,574,992 bytes | 46.6% | 15.7 s |
| The King of Fighters '99 | 2,986,812 bytes | 38.9% | 13.1 s |

The 4.4 s per MB is the probe's measure. The compression before the done was 2.76 to 2.78 s in simulation on two of
those blobs (3.04 s on data that does not compress), so a save is about 16 s for the KOF '99 one. In testing it worked
and felt quicker; it was not timed. The engine's reads set a lower bound for the compression: about 1.9 million words at 1.19 us is about 2.3 s
(computed). The release notes give 3 to 3.6 MB. Load times were
not measured on the Pocket; the probe saw the Pocket write about three times faster than it reads.

#### Resources

`millielz` alone is 628 to 700 ALMs, 9 M10K and 1 DSP (`synth/cdlzma_fit`, trimmed). In the full CD
build of 2026-12-11 `cd_ss_mlz` was 669.8 ALMs and `cd_mlz` with the engine 757.2; the whole core was 16,426 ALMs
before the 2026-12-12 renames and 16,406 after (`neogeocd`, seed 1), with 289 M10K, timing met, against the budget of
16,600 ALMs and 292 M10K. The compressed save needs no M10K of its own: the staging is SDRAM, free once the console is frozen.

#### Limits

One stream, no blocks, so a damaged byte is found only by the sum or by a decode error, never partly
loaded. The staging area is in free SDRAM and holds at most the bound. The Pocket abandons a save busy for more than
about 5 to 8 s, which leaves little room over the 2.8 s of compression. The sim benches are `sim/sscdmlz` (the shim
against the real engine, with save, load and refusal cases) and `sim/sscd`.

## Where to look in the source

| Part | Files |
|---|---|
| The console's chips | `upstream/NeoGeo_MiSTer/rtl/`, and `rtl/top/neogeo_pocket.sv`, the Pocket's version of MiSTer's top level |
| Loader and settings | `rtl/pocket/apf_loader.sv`, `rtl/pocket/apf_regs.svh` |
| Memory arbiter and chip controllers | `rtl/pocket/pocket_mem_mux.sv`, `cram_ctrl.sv`, `sdram_ctrl.sv`, `sram_port.sv` |
| Picture out | `rtl/pocket/video_out.sv` |
| Save states | `rtl/ss/`, `rtl/cd/cd_ss_mlz.sv`, `rtl/cd/cd_mlz.sv`, `rtl/millielz/millielz.sv`, `tools/ss_gen.py`, `tools/ss_netlist_cart.sh`, `tools/ss_netlist_cd.sh`, which `tools/build.py` runs |
| CD drive | `rtl/cd/`: `cd_mount.sv`, `cd_host.sv`, `cd_fetch.sv`, `cd_ring.sv`, `cd_ring_wr.sv`, `cd_pick.sv`, `cd_mlz.sv`, `cdd_drive.sv`, `lc8951.v`, `cd.sv` |
| Menus and slots | `pocket/neogeo/` and `pocket/neogeocd/` |
| Test benches | `sim/`, run with `python tools/sim.py <bench>` |

`tools/make_diagrams.py` draws the diagrams on this page, and `tools/make_menu_images.py` draws the manual's menu
pictures from the cores' own menu files.

[upstream.md](upstream.md) lists what is ported from upstream projects and what is this project's own code.
