# Upstream changes and this project's own code

What NeoMillie takes from other projects, what it changes in it, and what it writes itself. Credits and licences are in
[THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md). Update this page in the same commit as any upstream port, pin change
or new block of own code.

## Pins

Last checked on 2026-12-06.

| Upstream | Pinned at | Latest upstream at that check |
|---|---|---|
| [NeoGeo_MiSTer](https://github.com/MiSTer-devel/NeoGeo_MiSTer) (submodule) | `ffaab14` | same |
| [core-template](https://github.com/open-fpga/core-template) (submodule) | v1.3.0 | same |
| [jt12](https://github.com/jotego/jt12) (overlay in `rtl/jt12/`) | see the ports below | `aad286d`, ported |
| [jt49](https://github.com/jotego/jt49) (NeoGeo_MiSTer's copy) | NeoGeo_MiSTer's | `947e2e1`, not taken |
| [Main_MiSTer](https://github.com/MiSTer-devel/Main_MiSTer) `megacdd.cpp` (`sim/cdd/mister/`) | `7912f76` | `6e943e5`, no change to the drive's logic |

## Ported from upstream

Both cores get every change to a shared chip.

| Upstream change | What it does here | Checked with | First release |
|---|---|---|---|
| jt12 `a91e893`, shared parts of `a779100` | CSM timing, timer flags, SSG-EG release | Bit-identical to the old copy outside those cases over 9.4M clocks of random register traffic | 0.6.0 |
| Main_MiSTer's work RAM fill | The CD core's 68K work RAM starts as `0xAA`; Double Dragon CD reads it before writing it | Pocket | 0.6.0 |
| MiSTer's ABC key (joystick bit 11) | L/R Buttons can send A+B+C | Pocket | 0.6.0 |
| jt12 `524c074`, `dc9be7c` | ADPCM-B fetch moves on the 8 MHz enable | `sim/jt10_drvb`: same samples as MiSTer's file, on time, stalled and late | 0.6.1 |
| jt12 `aad286d` | Prescaler and slot counters restart when reset is released | `sim/jt10_drvb` with new hashes, matching MiSTer's ADPCM-B driver with the new divider | 0.6.1 |

## Looked at and not taken

| Upstream change | Why not |
|---|---|
| jt12 `eaab7e1` (registered enable) | Only worth it if jt12 shows up in a timing failure |
| jt12 `d495f64`, `25e5524`, `3a4c423`, `4cf1c5b` | YM2203, YM2610B and mixer changes; the defaults keep the YM2610 |
| jt49 `a627bd9`, `47301ed` | Period 0 mutes, which breaks PSG DAC playback. A jt49 update needs `MUTE_NULL_PERIOD=0` |
| jt49 `6f1247f`, `947e2e1` | Only change `COMP=5/6` |
| T80 undocumented flag fixes (ZX-Spectrum_MISTer), Mega CD's SP across reset | Neo Geo sound drivers cannot see them |

## Upstream files this project edits

Everything else from NeoGeo_MiSTer is compiled unmodified from the submodule. In the copies, edits are tagged `POCKET`
(the jt12 files carry upstream's changes and are listed in `rtl/jt12/jt10.qip`).

| File here | From | What changed |
|---|---|---|
| `rtl/top/neogeo_pocket.sv` | `neogeo.sv` | MiSTer's framework replaced by the Pocket layer: loader, memory mux, video, audio, menu. Adds the 68K clock choices, Fast Loading and the save state hooks; chips a build cannot use are left out, and so is the CD build's `Z80RAM`, which its Z80 never reads |
| `rtl/cd/cd.sv`, `rtl/cd/lc8951.v` | the CD board model | No read bank flip while a DMA runs; sector pacing for Fast Loading; observation ports for the wait counter |
| `rtl/pocket/neo_sma_pocket.sv` | `neo_sma.sv` | The bank port's write data is registered, for timing; `sim/sma` compares both |
| `rtl/jt12/*` | jt12, through NeoGeo_MiSTer | The ports in the table above |

## Ported by rewriting

| File here | Source |
|---|---|
| `rtl/cd/cdd_drive.sv`, `cd_defs.svh` | `megacdd.cpp`, function by function, in hardware; `sim/cdd` compares both |
| `rtl/pocket/pocket_mem_mux.sv`, `sdram_ctrl.sv` | `sdram_mux.sv`, the client side of `ddram.sv`, `sdram.sv` |
| Parts of `rtl/pocket/apf_loader.sv` | The ROM conversions of `neogeo_loader.cpp` |
| The header table in `rtl/pocket/cart_file.sv` and `tools/cartconv/quirks.py` | `neo_quirks` in `neogeo_loader.cpp`: the protection settings of a `.neo` without NeoMillie's settings block. Differences on purpose: The King of Fighters '99 and 2000 also get the wait state; Metal Slug 3 with 5 MB of P gets CMC; The King of Fighters 2000 gets SMA only with 9 MB of P; NGH 0x151 is read as 0x251; SNK vs. Capcom also with 9 MB of P; an NGH of 0 is read from P at 0x108. `sim/cartneo` checks each row |

Neo Geo Overdrive for Pocket is the working reference for the Pocket layer. What was reimplemented or adapted from it
is listed file by file in [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).

## Own code

| Area | Files |
|---|---|
| Pocket layer | `rtl/pocket/`: loader and settings, memory mux, PSRAM, SRAM and SDRAM control, clocks, video and audio out, BIOS model |
| CD drive without an ARM | `rtl/cd/`: `cd_mount.sv` (CUE and TOC), `cd_host.sv`, `cd_fetch.sv` (read ahead), `cd_ring.sv` and `cd_ring_wr.sv` (Fast Loading), `cd_pick.sv` (which of the two serves a sector), `millielz_audio.sv` (audio of compressed `.mlcd` discs, decoded in `cd_host.sv`), `cd_mlz.sv` (their data groups). This reader of `.mlcd` files is made to the CD core's measure and shares its buffers, its ring and its decompressor; MillieLZ's `millielz_cd_apf.sv` stays the reference design |
| Save states | `rtl/ss/` and `tools/ss_gen.py`, which builds the netlist with scan chains. `rtl/millielz/millielz.sv` is the CD core's LZMA engine (raw LZMA1, 4 KB dictionary); it clears its tables after reset, so its stream depends only on the data, `tools/millielz_model.py` gives it byte for byte, and `tools/check_ss_lz.py` checks a save against that model and Python's `lzma`. `rtl/cd/cd_ss_mlz.sv` compresses the CD core's save state with it: it sits between the Pocket and an unchanged `ss_engine.sv` and stages the blob in free SDRAM. `core_top.v` instantiates it only with `NEOGEO_CD`; the cartridge core compiles the same text as before |
| Hardware tests | `rtl/test/`: memory test, 68K wait counter, save state probe |
| Tools | `tools/`: build and packaging, simulation, disc converter (`cdconv/`), game list, generated pictures and diagrams |
| Test benches | `sim/` |
