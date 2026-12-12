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
processor is software on the ARM, which the Pocket does not have, and the Pocket has no disc either, only a `.bin` file
on the SD card and a way to ask for a piece of it.

The disc mount reads the `.cue` and builds the table of tracks. The drive model answers the BIOS as the drive's own
processor did: it seeks, plays, reports its position and delivers 75 sectors a second at single speed, 150 at double. The
sector fetch asks the Pocket for the sectors the drive will need and stays five ahead of it, because one read of the SD
card can take longer than a sector lasts. With Fast Loading a second path takes over. Each read brings 16 sectors into a
ring of 256 kept in SDRAM, and the drive delivers up to 300 sectors a second, paced to the program: a sector waits while
the decoder's interrupt is masked, and comes at the 2x pace while a program keeps it open.

Fast Loading is on by default. With it off the first path is the only one, and the disc is read as the original consoles
read it: at single speed with CD/CDZ off, at double speed with it on. CD/CDZ, Region, Fast Loading and CPU Overclock
restart the console. Lid Open does not: it holds the drive's lid open while another disc is picked, then closes it.

A data sector goes to the decoder, which the BIOS reads to copy the program, the graphics and the samples to their
memories. An audio sector goes straight to the sound output as the disc's music.

The memory holds different things than on a cartridge. The program, the sprites, the text layer and the samples all
live in RAM the BIOS fills from the disc, which is why a game can swap them while it runs.

### Compressed discs

A disc can also be an `.mlcd` file, compressed with [MillieLZ](https://github.com/uniplexed/millielz). MillieLZ has a reader
of its own for such files, meant as a reference for other cores. This core does not use it. The CD core is nearly full, with
under 200 of its 16,600 logic blocks (ALMs) free, and the reference reader needs about 1,600. So the work is spread over
parts that were already there:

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

## Where to look in the source

| Part | Files |
|---|---|
| The console's chips | `upstream/NeoGeo_MiSTer/rtl/`, and `rtl/top/neogeo_pocket.sv`, the Pocket's version of MiSTer's top level |
| Loader and settings | `rtl/pocket/apf_loader.sv`, `rtl/pocket/apf_regs.svh` |
| Memory arbiter and chip controllers | `rtl/pocket/pocket_mem_mux.sv`, `cram_ctrl.sv`, `sdram_ctrl.sv`, `sram_port.sv` |
| Picture out | `rtl/pocket/video_out.sv` |
| Save states | `rtl/ss/`, `tools/ss_gen.py`, `tools/ss_netlist_cart.sh`, `tools/ss_netlist_cd.sh`, which `tools/build.py` runs |
| CD drive | `rtl/cd/`: `cd_mount.sv`, `cd_host.sv`, `cd_fetch.sv`, `cd_ring.sv`, `cd_ring_wr.sv`, `cd_pick.sv`, `cd_mlz.sv`, `cdd_drive.sv`, `lc8951.v`, `cd.sv` |
| Menus and slots | `pocket/neogeo/` and `pocket/neogeocd/` |
| Test benches | `sim/`, run with `python tools/sim.py <bench>` |

`tools/make_diagrams.py` draws the diagrams on this page, and `tools/make_menu_images.py` draws the manual's menu
pictures from the cores' own menu files.

[upstream.md](upstream.md) lists what is ported from upstream projects and what is this project's own code.
