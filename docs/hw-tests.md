# Hardware tests

All results come from one Analogue Pocket in 2026-11, as reported by its owner, with the date where it is known. The 0.6.0 tests
ran on firmware 2.7; the earlier ones did not record it. The counter figures come from a 68K wait counter used in
development, which is not part of the released cores.

## Memory test core

This core tests the Pocket's memory chips and the way the core talks to them. It needs no ROMs and no PC, and shows five bands
on screen:

| Band | Test |
|---|---|
| 1 | Both PSRAM chips, both dies, every word, walking and random patterns |
| 2 | The SDRAM, all 64 MB in 4-word bursts, then data left alone for over 5 seconds and read back, with the refresh commands counted and timed |
| 3 | All the memory clients at once at the real rates, checking data and the video deadlines |
| 4 | Whether an access to another address cancels the PSRAM's register sequence on word 3FFFFFh |
| 5 | The test file from the SD card, through the bridge and the loader |

Build 493a551, `RD_WAIT` 8, 2026-11-01: 786 seconds and 29 loops, 0 errors in every band. Worst waits in clocks: fix 21, sprite 20,
68K 20, Z80 40. Largest SDRAM refresh gap 728 clocks, against a limit of 754. An access to another address aborts the 3FFFFFh
sequence on all four dies, so the sequence needs no guard. The save file's read lag is none, and saves are written to
`Saves/ng/<core>/`. `RD_WAIT` 8 covers the PSRAM's tAA with 1.25 ns spare, by the budget in `pocket.sdc`.

## Cartridge core, NeoMillie

| Check | Result |
|---|---|
| UniBIOS menu with a game loaded | Reached, picture and text right |
| Metal Slug | All of level 1, sound good, some slowdown in sprite-heavy places |
| KOF '98 | Runs, reported ok |
| Garou | Large sprites right, `prom1` at 0x800000 works |
| Art of Fighting 1 | No sprite fault in the title; the jukebox plays several songs in stereo |
| Memory card | Metal Slug 3 saves to the card and reads it back after a power cycle; a UniBIOS setting also survives. `backup.bak` is written on Quit |
| MVS and AES | The change from the menu with a game running works both ways, no sound glitch. AES persists across a power cycle |
| Reset Core | The game restarts with correct sprites and sound, and does not reload |
| Menu | Opening it does not reset the game. It shows the core's state: MVS on first boot, PAL, width, scaler |
| PAL | Centred, 16 lines cut at top and bottom, no flicker. The game slows slightly, as on MiSTer |
| 304 wide | No garbage at the edges, and changing the scaler keeps the width |
| Picture position | No difference from `Mazamars312.NeoGeo` |
| P2 coin | A second controller's Select gives a P2 credit, in the dock |
| Z80 and sound | Music keeps time, no sound test crashes |
| Core list | The core lists and loads with an empty `url` in `core.json` |
| Slowdown | Metal Slug 1, level 1, against `Mazamars312.NeoGeo` 0.8.1 (2023-01-17) with no overclock: no faults; by feel the `RD_WAIT` 8 build was slower |
| Real-time clock | Not checked: no clock screen found in the UniBIOS |

Other games that ran well: Metal Slug 3 (SMA, CMC), Metal Slug X (first mission), SVC Chaos (PVC), KOF 2003 (PVC), Samurai
Shodown V (one fight), Samurai Shodown V Special (64 MB of C ROM, two fights), The Super Spy (the logo shows on 3 of 3 starts).
Metal Slug 3's save works in MVS and AES modes, left with Quit (2026-11-09).

### NeoMillie 0.6.0, 2026-11-14

The owner played these games on a test build of 0.6.0 with the 68K Clock at 24 MHz and reported no fault in the picture:
Metal Slug X, Metal Slug 3, Metal Slug 2, The King of Fighters '94, Fatal Fury 3, Samurai Shodown V Special and Neo Fight.
Metal Slug 3 is the first game with the NEO-SMA chip run since the chip's bank switch began to take its registered write data.
In the counter's eight runs, all at 24 MHz, frames with no idle 68K cycle are 0.25% to 0.45% of a run of play.

At 24 MHz an earlier build drew the BIOS's and the games' backgrounds wrong, with lines and distortion. The video chip holds one
VRAM write and takes it up to 43 clocks of 48 MHz later, and an overclocked 68K's next write replaced the one still waiting. An
overclocked 68K's access to the video chip now waits until 48 clocks after the last one's strobe.

The Pocket does not load an `interact.json` of 12,465 bytes: "Load error in interact", "General error". The same menu written
with no white space, 4,061 bytes, loads, and so does one of 11,547 bytes. Analogue's documentation does not give the limit.
The release package now writes the file with no white space.

### NeoMillie 0.6.1, 2026-12-06

The release package, with save states and the renamed menu items, passed the owner's run on the Pocket: all ok, reported by the
owner. Save states were tried with Art of Fighting 3.

### 68K wait counter

Read from the save file, one opening of the core per game, each left with Quit, read lag none, last error 0. With the memory
layout of NeoMillie 0.5.1 (S and M1 copies in the SRAM, work RAM in M10K, two read caches):

| Game, AES mode | Frames | 68K clocks lost | Worst frame |
|---|---|---|---|
| Metal Slug X, first mission | 17,235 | 0 of all 68K clocks, 0.000% | 0 |
| KOF '98 | 23,864 | 0 | 0 |
| Garou | 14,383 | 33,348 of 11,664,626,882, 0.0003% | 40 clocks, behind a fix read |
| KOF 2003 | 11,365 | 28 of 9,217,004,738 | 8 clocks, behind a fix read |

No read waited for the Z80 in any of the three games with a counter. The owner saw no fault in picture or sound.

## CD core, NeoMillieCD

### BIOS boot, no disc, 2026-11-03

| Check | Result |
|---|---|
| The core lists and launches | Pass |
| `top-sp1.bin`, `neocd.bin`, `front-sp1.bin`, `uni-bioscd.rom` | Each reaches its no-disc screen; `uni-bioscd.rom`'s menu is reachable |
| Region | Changes the BIOS language or logo |
| CD/CDZ | The CDZ BIOS screen differs |
| Memory card manager in the BIOS menu | Formats a card, and the card is kept across a power cycle |

With `top-sp1.bin` and no disc, the 68K wait counter over about 4 minutes: 13,890 frames, 638,301,928 BIOS and PROG RAM cycles,
0 clocks lost, every cycle arriving with CRAM0 idle. PROG RAM stays in CRAM0.

### Discs

| Check | Result |
|---|---|
| Metal Slug loads, level 1 and a mid-game load | Pass. The counter reads 0 lost of 519,855,971 cycles, worst frame 0, 12,182 frames, 0 failed sectors |
| Time from the `.cue` pick to the game's logo, Metal Slug, by hand with `uni-bioscd.rom` (2026-11-04) | 37 s with CD/CDZ off at 1x, 18 s with CD/CDZ on at 2x |
| KOF '97 | Loads and plays, music plays, at 1x and at 2x |
| Another disc picked with a game running | The CD screen, then the new game loads |
| Region and CD/CDZ changes | The game loads after each |
| Samurai Shodown RPG | Loads on the first Start Game in both modes (2026-11-08) |
| KOF '99, '97, '95, Pulstar | Work at 2x |
| Fatal Fury 3 | Works. Its black screens are the game's own: see below |
| KOF '98, Art of Fighting, Samurai Shodown IV, Twinkle Star Sprites, Metal Slug 2, Aero Fighters 3 | Play at 2x and sound fine. Converted with `cd_convert.py` from one BIN per track and from a CHD |

### NeoMillieCD 0.6.0, 2026-11-13 to 15

On test builds of 0.6.0, with `uni-bioscd.rom`. Seven loads of The King of Fighters '99 added up, timed by the core:

| CD/CDZ | CD Turbo 4x | 68K Clock | Seven loads | Failed sectors |
|---|---|---|---|---|
| Off | Off | 12 MHz | 66.3 s | 0 |
| On | Off | 12 MHz | 38.4 s | 0 |
| Off | On | 12 MHz | 27.8 s | 0 |
| On | On | 12 MHz | 27.8 s | 0 |
| On | On | 16 MHz | 24.5 s | 0 |
| On | On | 24 MHz | 23.6 s | 0 |

Fatal Fury 3 blacks the screen after the first "Fight" of a match and at a round's end. The game turns video, the fix layer and
the sprites off through the BIOS, and has the BIOS copy sounds to PCM RAM: 262,144 bytes after "Fight", two blocks of 114,688
at a round's end. The copy is a 68K loop in the BIOS of 62 clocks for 2 bytes, the same in `neocd.bin` and in `uni-bioscd.rom`,
so a console at 12 MHz takes 40.6 frames over the first, about 47 with the game's own frames around it. The core took 51 frames
at 12 MHz and 36 at 24 MHz, with exactly 262,144 writes counted. Now that a 68K write to PCM RAM no longer waits for the memory
chip, it takes 47 frames at 12 MHz, and 43 at a round's end. The cartridge version has no such black screen.

Samurai Shodown RPG with CD Turbo 4x stayed black for half a minute after a reset, which looked like a failure to load. Its
directory is 88 sectors, 3,833 files, and the BIOS scans nearly all of it. The scan masks the decoder's interrupt for about 9 ms
a sector, three sectors' time at 4x, and for every sector that went by unseen the BIOS sought again, 22 frames each. With CD
Turbo 4x a sector now waits, for 50 ms at most, while that interrupt is masked. At 1x and 2x nothing waits, as on a console.

Loading a saved game of Samurai Shodown RPG with CD Turbo 4x then failed: an illegal instruction, a load that never ended, or a
reboot. The game builds its own list of the disc's files at start, with the decoder's interrupt open from the first directory
sector to the last, and reads each sector where the BIOS put it. At 4x the next sector came in while it was still reading, the
names in the part overwritten were missing from its list, and a later load of one of them read from LBA 0. With CD Turbo 4x a
program that keeps the interrupt open from one sector to the next now gets them at 2x; the BIOS's loaders, which mask it, keep
4x. On 2026-11-15 the save loaded every time, once at 24 MHz and three times at 12 MHz.

Metal Slug and Metal Slug 2 feel slower on CD than on the AES core, with more slowdown only under heavy load, and the music and
sound differ slightly.

### NeoMillieCD 0.6.1, 2026-12-06

The release package, with save states, Fast Loading on by default and the renamed menu items, passed the owner's run on the
Pocket: all ok, reported by the owner. Save states were tried with The King of Fighters '99 and Pulstar; a state takes about
30 seconds. Fast Loading was run with The King of Fighters '98 and '95 and with Samurai Shodown RPG (combat and saving ok), and
the CDZ runs at 2x were closed the same day. The Disc entry then listed `.cue` and `.bin`; the package lists only `.cue`.

### BIOS and console model

The core sets the UniBIOS's console model from CD/CDZ: a top loader with it off, a CDZ with it on, whatever the UniBIOS's own
SYSTEM item says. Bit 12 of FF011C reports a closed tray with the opposite sense on a CDZ and on a top loader, so
`top-sp1.bin` with CD/CDZ on, and `neocd.bin` with it off, each see an open tray.

`neocd.bin` runs the CDZ disc protection check after its boot logo. Metal Slug and KOF '97 carry a "NEO-GEO" block in
`CPY/BIB/ABS.TXT` with flags 03 and expected code 02, and the check at C0D260 needs the drive to answer TOC sub-command 7 with
9,7,0,2. The drive does not answer it, so the check fails. `uni-bioscd.rom` is the same BIOS with the block skipped.

### Memory card

The card is `Saves/ngcd/common/uni-bioscd.sav`, 8 KB. A save made in Samurai Shodown RPG is written on Quit and loaded when the
core opens again, and a second save in another of the game's slots is kept in the same file. The save shows and loads after
Reset Core.

## Fit of the release builds

On the 5CEBA4F23C8, of 18,480 ALMs and 308 M10K, with a budget of 16,600 ALMs and 292 M10K, no negative slack, all clocks met:

| Build | ALMs | M10K |
|---|---|---|
| NeoMillie 0.5.1 | 8,994 | 280 |
| NeoMillieCD 0.5.3 | 11,527 | 281 |
| NeoMillie 0.6.0 | 9,246 | 280 |
| NeoMillieCD 0.6.0 | 12,846 | 281 |
| NeoMillie 0.6.1, with save states | 11,807 | 273 |
| NeoMillieCD 0.6.1, with save states | 16,076 | 276 |

### Clone sets in `_alternatives` on the Pocket (2026-12-06)

Firmware 2.7, NeoMillie 0.6.1 bitstream with the new game list: 180 JSON files at the top of
`Assets/ng/uniplexed.NeoMillie/` and 86 clone sets in its `_alternatives/` (`tools/make_game_jsons.py`). Run by the
owner, files checked over USB SD Access.

| What | Result |
|---|---|
| `_alternatives` shows as a folder in the core's list | pass |
| The King of Fighters '98 (NGH-2420) starts from it and plays | pass |
| Memory card of a clone | written to `Saves/ng/uniplexed.NeoMillie/_alternatives/`, the same subfolder as its JSON. A clone's card saved by 0.6.1 sits at the top and is no longer found: `uniplexed-NeoMillie-games.py` moves it |
| Save state of a clone | written to `Memories/Save States/uniplexed.NeoMillie/`, no subfolder, named after the game |

### Compressed discs on the Pocket (2026-12-07)

The CD core with `.nmz` support (build of e1262a6, packaged as a test zip, before the autofire change), on the SD with
two discs converted by `python tools/disc_lz_measure.py --write`: Pulstar (664 MB to 442 MB) and Metal Slug 2 (692 MB to
494 MB). Both `.nmz` files were checked on the PC first: every sector `nmz_read` rebuilds equals the source BIN (data
sectors on bytes 12 to 2,063), 295,742 and 308,505 sectors, no mismatch. Reported by the owner:

| Disc | CPU Overclock | Result |
|---|---|---|
| Metal Slug 2, `.nmz` | 12 MHz and 24 MHz | plays, music and sound effects |
| Pulstar, `.nmz` | 12 MHz | plays, music and sound effects |
| Pulstar, `.nmz` | overclocked (speed not stated) | music plays, sound effects seem missing |
| Pulstar, plain BIN | overclocked (speed not stated) | the same: music plays, sound effects seem missing |

Pulstar on the cartridge core, MVS, overclocked (speed not stated): all sound is gone (owner, 2026-12-07).

Pulstar shows some graphic artifacts on both cores and in every version tried, most of all when the screen changes; the
game plays fine (owner, 2026-12-07). They show at 12 MHz too, so the overclock is not the cause. They look like brief jumps of
colour on stray sprites, close to the artifacts a real 3DO shows, in the owner's words. Not yet known: whether MiSTer or a real console shows the same; the owner's MiSTer is on its way.

The missing effects follow the overclock, not the format. CD Turbo 4x did not act on `.nmz` discs in that build; format `NMZ2` adds it (next section).

### Autofire on the Pocket (2026-12-07)

Both 0.6.2 cores with autofire (build of e3d7877, the zips of `tools/package.py`, copied to the SD and checked byte for
byte): L/R Buttons Turbo / C+D and A+B / Turbo, Turbo Rate. The owner reports that turbo works on both cores.

### Fast Loading on compressed discs (2026-12-07)

The 0.6.2 CD core with format `NMZ2` and `cd_pick.sv` (build of 0f0e8bf, the zip of `tools/package.py`), with Pulstar
and Metal Slug 2 converted again to `NMZ2` (482 MB and 524 MB, every sector checked against the BIN), all copied to the
SD and checked byte for byte. The discs only showed up in the Disc list after the SD was ejected from the PC. With Fast
Loading on, the owner reports that both discs work.

### CD save states with cleared RAM (2026-12-07)

`uniplexed.NeoMillieCD` 0.6.2 test core, `synth/neogeocd` seed 5 (16,067 ALMs, 280 M10K, timing met), built from the
tree of the commit that adds this entry, on Pocket firmware 3.0. The save state no longer carries the CD build's Z80
area in CRAM0 or its `Z80RAM`, and the core clears program, PCM and sprite RAM once per core load. The owner reports
that the core starts, and that a save of Pulstar and one of KOF '99, each taken after a Quit, load back. Saves taken with
earlier builds do not load, as expected: their tag differs. Both new blobs are 7,724,636 bytes in the `.sta`. With
`ss_lz.sv`'s LZSS they keep 46.8% (Pulstar) and 60.6% (KOF '99), against 57.5% and 70.1% for the earlier saves of the
same games (`docs/roadmap.md`, item 3). Pulstar shows stray sprites at the changes between its opening screens, as
before (the item in the roadmap's Later list).

### Smaller CD ring and mount (2026-12-07)

`uniplexed.NeoMillieCD` 0.6.2 test core, `synth/neogeocd` seed 5 (15,484 ALMs, 280 M10K, timing met), built from the
tree of the commit that adds this entry: `cd_ring` derives its chunk tags, and `cd_mount` finds a raw BIN's sectors by
probing. Pocket firmware 3.0, Fast Loading on. The owner reports that all three pass: a `.cue` disc through several
loads and some play, an `.nmz` disc the same, and a save state that loads back, the save still slow, as no compression is built yet (about 32 s). The owner was offered KOF '99 or Metal
Slug 2 for the first, Metal Slug 2 NMZ or Pulstar NMZ for the second; which were played was not stated. A raw BIN cannot
be picked on the Pocket (the Disc slot takes `.cue` only), so the changed path of `cd_mount` is checked by `sim/cue` alone.

### Cartridge save states on firmware 3.0 (2026-12-08)

Checking the open report in `docs/roadmap.md` (item 5). `uniplexed.NeoMillie` 0.6.2 development build already on the
card (autofire; the save state engine as in 0.6.1), Pocket firmware 3.0. Asked for: save and load in play in Art of
Fighting 3, KOF 2000 and Metal Slug 5, and at the title screen if one failed. The owner reports that after many tries
all of them work. The freeze was not reproduced.

### Cartridge save states from `_alternatives` (2026-12-08)

The owner asked whether the report fails because 0.6.1 put clone sets in `Assets/ng/uniplexed.NeoMillie/_alternatives/`.
Same card, core and firmware as the run above. A copy of the King of Fighters '97 (Korean release) JSON was put in
`_alternatives/` next to the one in the main list (ROMs in `common/kof97k`). Save and load work from both places.
Launching from the subfolder is not the cause.

### Metal Slug X with its unpatched program ROM (2026-12-08)

The reporter of the open save state freeze (`docs/roadmap.md`, item 5) named Metal Slug X, on firmware 3.0 and 2.7.
The owner's Metal Slug X saves and loads; its `mslugx/prom` is a patched one, with the original beside it as
`old_prom` (3,246 bytes differ). Test entry `_alternatives/Metal Slug X (old prom test).json` on `common/mslugx_oldprom`
(the same set with `old_prom` as `prom`), core NeoMillie 0.6.2 (`uniplexed.NeoMillie`, 2026-12-07), firmware 3.0. The
game stops at SNK's "for use with original SNK boards only" screen: the core does not pass Metal Slug X's protection
with the unpatched ROM, and the reporter, who gets to play, is not using it.

### Save state probe, second run: busy before the done (2026-12-08)

First task of the CD save state compression. Core NeoMillieDebug 0.6.2
(`uniplexed.NeoMillieDebug`, 2026-12-08, `NEOGEO_SS_PROBE`), firmware 3.0, Metal Slug X. Seven saves, seven loads, one
more save; files in `build/ssprobe-run2/`, read with `tools/check_ss_probe.py` (all whole, every pattern word right).

| Save | Busy before ok | Size at the done | File |
|---|---|---|---|
| 1 | 0 s | 1 MB | whole, 1 MB |
| 2 | 1 s | 3 MB | whole, 3 MB |
| 3 | 2 s | 1 MB | whole, 1 MB |
| 4 | 3 s | 3 MB | whole, 3 MB |
| 5 | 5 s | 1 MB | whole, 1 MB |
| 6 | 8 s | 3 MB | no file; save 7 reports that save 6 was never read |
| 7 | 0 s | 1 MB | whole, 1 MB |
| 8 | 1 s | 3 MB | whole, 3 MB |

- The Pocket waits through at least 5 s of busy and takes the size given with the done, smaller or larger than the
  2 MB shown during the busy. Somewhere between 5 and 8 s it gives up and reads nothing.
- Reads: 1 MB in 3.7 to 5.7 s, 3 MB in 14.1 to 15.1 s. Each 1 KB block starts by reading its first word twice (the
  bridge's read lag), one read after the last word. In order otherwise.
- Load 7 (1 MB): written from word 0, in order, gaps 1.4 us to 1.1 ms, 1.48 s first to last, word 8 11.2 us after the
  first. A load writes about three times faster than a save reads.
- What the owner saw: save 6 (8 s) went back to the game with no message and no file. Loads 1 to 3 (0, 1, 2 s) worked;
  loads 4 and 5 (3 and 5 s, refused by design) showed the Pocket's error and the game went on; load 6 (8 s) failed once,
  and the retry (load 7, 0 s) worked. No freeze anywhere.
- Gate of Task 1: passed. A busy of up to 5 s on a save or a load is served, the size can be given with the done, and
  load writes start at word 0 in order with word 8 11.2 us after the first. The plan's busy of about 2.2 s fits;
  keep it well under 5 s.

### Published 0.6.1 cartridge core, Metal Slug X (2026-12-08)

The runs of 2026-12-08 above for the open report were on a 0.6.2 development build, so the released one was still
untried. `uniplexed.NeoMillie` 0.6.1 (2026-12-06) was installed from a copy of the zip on the public release (same
SHA-256 as GitHub's, bitstream `3c5b5c4664645954`); only `Cores/uniplexed.NeoMillie/` was replaced, the card's game
list stayed. Firmware 3.0, the owner's patched `mslugx/prom`. Asked for: saves and loads in play, from the menu and by
shortcut, and again after a Quit, with the time a save takes. The owner reports that it saves and loads well; which
steps were run and the time were not stated. The freeze was not reproduced.

### CD save states compressed, first run (2026-12-08)

`synth/neogeocd` seed 5 with `rtl/cd/cd_ss_lz.sv` wired into `core_top.v` (uncommitted tree): 16,794 ALMs, over the
16,600 budget, and 290 M10K, timing met (worst setup slack +0.254 ns). Packaged as a separate core,
`uniplexed.NeoMillieCDLZ` 0.6.2 (2026-12-08, bitstream `dfc658336d7c9b8f`), beside the card's NeoMillieCD. Firmware
3.0. Reported by the owner: saves and loads work and take about 25 s. The card holds two saves of The King of
Fighters '97 and one of Fatal Fury 3; `tools/check_ss_lz.py` finds each whole and decoding to the full 7,671,180
bytes. Their blobs keep 58.5%, 58.9% and 66.9% of the raw size: 4.49 to 5.13 MB, 19.8 to 22.6 s at 4.4 s a MB, plus
about 2.4 s of compression before the done (`sim/sscd`), against about 34 s raw. On the same three blobs, as a
reference: entropy coding of the same LZSS tokens would keep 48.5% to 55.4%, zlib -9 39.0% to 46.2%, lzma 31.7% to
37.8%.

### CD save states with LZMA, first run (2026-12-09)

`uniplexed.NeoMillieCDLZ` 0.6.2 (2026-12-09, bitstream `15bf38283d150ee4`), stage 1 of
the common compression engine: `rtl/cd/cd_lzma.sv` behind `cd_ss_lz.sv`, blob
layout 4, `synth/neogeocd` seed 1 (16,340 ALMs, 289 M10K, timing met). It replaced the LZSS test core of 2026-12-08 in
the same folder. Firmware 3.0. Reported by the owner: saves and loads work, and take about as long as the LZSS core's
(about 25 s), maybe a little less; not timed with a stopwatch. Two new saves on the card, copied to
`build/pocket-runs/2026-12-09-lzma/` (the folder also holds the three layout 3 saves of 2026-12-08, which
`tools/check_ss_lz.py` now refuses by name):

| Save | Blob | Of the raw size | At 4.4 s a MB | Coder steps per raw byte |
|---|---|---|---|---|
| Fatal Fury 3 | 3,496,548 bytes | 45.6% | 15.4 s | 4.78 |
| Metal Slug 2 | 3,574,992 bytes | 46.6% | 15.7 s | 4.85 |

Both are whole; their streams decode to the full 7,671,180 bytes with the model and with Python's `lzma`, and each is
byte for byte the model's `encode()` of the bytes it decodes to. Fatal Fury 3's save of 2026-12-08 kept 66.9% (5.13 MB,
22.6 s at 4.4 s a MB).

Correction, 2026-12-10: the compression before the done was first given here as about 4 s, from the coder alone in
`sim/lzma`. Through `cd_ss_lz` it was 5.35 s on Fatal Fury 3's blob and 5.16 s on KOF '99's, as the coder waited for
its input. That is at the limit: the probe's run of 2026-12-08 found that the Pocket waits through 5 s and gives up
somewhere between 5 and 8 s.

### Faster CD save state compression (2026-12-10)

`uniplexed.NeoMillieCDLZ` 0.6.2 (2026-12-10, bitstream `2ee3fc732f7089b5`), the same folder: `cd_ss_lz.sv` asks for the
next engine word while the coder takes the last one, and `cd_lzma.sv` looks for the next token while it codes one, with
2 clocks a coded bit. The streams are unchanged. `synth/neogeocd` seed 1: 16,349 ALMs, 289 M10K, timing met. In
simulation the compression before the done is 2.78 s on Fatal Fury 3's blob, 2.76 s on KOF '99's and 3.04 s on data that
does not compress (it was 7.7 s). Firmware 3.0. Reported by the owner: it works, and a save feels quicker; not timed
with a stopwatch. The new save on the card, of The King of Fighters '99, is copied to
`build/pocket-runs/2026-12-10-speed/`: 2,986,812 bytes (38.9% of the raw size, 13.1 s at 4.4 s a MB), whole, decoding to
the full 7,671,180 bytes with the model and with Python's `lzma`, and byte for byte the model's `encode()` of them. With
the simulated 2.8 s of compression that is about 16 s.

### Cartridge core, `.neo` probe (2026-12-12)

`NeoMillieNEO` (`Cores/uniplexed.NeoMillieNEO`, 0.6.2, 2026-12-12), branch `claude/cart-neo` at 7bb4946: 11,919 ALMs,
273 M10K, timing met. Slot 0 is deferred and takes `json` and `neo`, slots 3 to 7 are optional. Three files made with
`tools/cart_convert.py` from the owner's Darksoft folders, each read back equal to its folder: Puzzle De Pon (3,411,968
bytes), Metal Slug (27,529,216) and KOF '98 (90,574,848). None needs settings.

| Question of the design | Result |
|---|---|
| Does slot 0 show and accept `.neo` beside the `.json` files? | yes |
| Does the host serve about 91 MB while the core holds the console in reset? | yes, KOF '98 and Metal Slug start |
| Does each game keep its own save after Quit? | yes |
| Does the Darksoft entry of Puzzle De Pon still load with slots 3 to 7 optional? | yes |

The owner's words: "cargo kof", "cargo metal slug tambien", and to the list of checks, pictures and sound included, "si a
todo paso". The host shows a short bar for slot 0, then the screen stays black while the core reads. No load time was
taken, and save states were not tried. The card holds one memory card file a game, named after the file picked:
`KOF 98.sav`, `Metal Slug.sav`, `Puzzle De Pon.sav`, and `Puzzle De Pon!.sav` for the Darksoft entry.

### Cartridge core, "ready to run" held until the `.neo` is in (2026-12-12)

`NeoMillieLOAD` (`Cores/uniplexed.NeoMillieLOAD`, 0.6.2, 2026-12-12), branch `claude/cart-neo-setup` at 7f936c1: the probe
above with `status_setup_done` raised only after `cart_file` has finished, to see whether the host keeps its own loading
screen. It does not work: the Pocket shows an error, in the owner's words "error in framework". Which game was picked and the
rest of the message were not noted. Dropped: the core raises setup done as before and draws its own bar.

### Cartridge core, `.mlz` and the loading bar (2026-12-12)

`NeoMillieMLZ` (`Cores/uniplexed.NeoMillieMLZ`, 0.6.2, 2026-12-12, bitstream `baff8dc96358b91d`), branch `claude/cart-mlz`:
14,023 ALMs, 283 M10K, timing met. Files made with the converter from the owner's Darksoft folders.

| Game | File | Result |
|---|---|---|
| Puzzle De Pon | 872,960 bytes | bar, then the game |
| The King of Fighters '98 | 38,791,680 bytes | starts and plays, opened after Quit |
| Metal Slug 5 (PVC, settings in the file) | 31.7 MB | starts and plays |
| The King of Fighters '99 (SMA, settings in the file) | 34.2 MB | starts and plays |

Changing game from the core's menu does nothing: a short load of the host's, no bar, and no new game. With slot 0 deferred
the host only announces the pick. Slot 0 stopped being user-reloadable after this run (25f04a6), so a game is changed with
Quit. The owner finds that the `.mlz` games load faster than the normal entries, in their words "cargan mas rapido que las
roms normales"; not timed. The card holds one memory card file for each of the four games. Not reported yet: NAM-1975, save
states, sleep and the menu during a load.

### CD core, a disc as `.mlcd` (2026-12-12)

`NeoMillieCDMLZ` (`Cores/uniplexed.NeoMillieCDMLZ`, 0.6.2, 2026-12-12, bitstream `a2b64046d76f4295`), branch
`claude/nmz-stage2` at d4a0912: 16,418 ALMs, 289 M10K, timing met. Pulstar as `.mlcd`, 377,453,312 bytes against 695,585,184
of the BIN, made by the converter. Reported by the owner: it works, with the same graphic artifacts as ever (stray sprites
at screen changes, seen before on both cores and with the plain BIN), so they do not come from the compression. A save state
made while the disc was loading and one made in play both load back, and the disc also loads and plays with Fast Loading
off (the owner's "1 si 2 si 3 si" to those three checks). Not tried: the wait counter's build on an `.mlcd`.

### Cartridge core, changing game from the menu (2026-12-12)

The released 0.6.1 changes game from the menu (owner). Two test cores with the `.mlz` bitstream `baff8dc96358b91d`, 0.6.2,
both with slot 0 not deferred and parameters 0x1D3: `NeoMillieSwapA` also had `size_maximum` 65536.

| From | To | `NeoMillieSwapB` |
|---|---|---|
| JSON entry | JSON entry | changes |
| JSON entry | `.mlz` | changes, with the host's bar |
| `.mlz` | JSON entry | changes |
| `.mlz` | `.mlz` | does not: the picture of the first game stays frozen |

`SwapA` froze the same way from `.mlz` to `.mlz`. Why the host treats that case differently is not known. Without
`deferload` the host also loads the whole file itself before the core reads it. The owner kept one file per game.

### Cartridge core, one `.mlz` to another: two fixes that did not work (2026-12-12)

Same test core, `NeoMillieMLZ`, from Puzzle De Pon to NAM-1975 without Quit.

| Build | Change | Result |
|---|---|---|
| d08630e | a header read that fails or is late is asked again | the core's bar, stopped |
| the same, with its state drawn under the bar (not released) | | one header read issued, never answered, no error code; the counters were fresh, so the bitstream had been loaded again |
| 0d9dfd8 | the header read waits for Reset Exit | the bar, empty |

Both changes were reverted, so 0.6.2 ships the reader the game tests above ran. The cause is not known.

### Cartridge core, `.neo` files with the NGH number and V2 apart (2026-12-13)

`NeoMillie` (`Cores/uniplexed.NeoMillie`, the released 0.6.2). Eight `.neo` files made from the card's `.mlz` games, with
the converter now writing the NGH number and, for NAM-1975, V2 as its own region (1.5 MB), each read back equal to its
`.mlz`. The test asked for was `NAM-1975.neo`, the first `.neo` with a V2 region run on the Pocket.

The owner's words: "funciono el .neo". Sound effects and voices were not reported separately. None of the files has been
tried on MiSTer or a NeoSD.

### Cartridge core, the freeze on changing from one `.mlz` game to another (2026-12-14)

`NeoMillie` (`Cores/uniplexed.NeoMillie`, the released 0.6.2, as installed on the card on 2026-12-13). During the frozen
picture after picking a second `.mlz` game from the core's menu, the Pocket's menu still opens. Quit works and leaves the
core; Reset Core does nothing visible. So the Pocket's own side is not hung: either it no longer answers the core's read
of the new file, or the core never gets the new file to read, and a reset alone does not bring it back.

### Cartridge core, `.neo` files from another tool, with no settings block (2026-12-14)

`NeoMillieNEO` (`Cores/uniplexed.NeoMillieNEO`, test build 0.6.3 dated 2026-12-14, bitstream of 2d17535: 14,122 ALMs, 283
M10K, timing met), on the owner's SD. Eight `.neo` files made by lithogen 0.1.0 (built here from its source) from the
owner's MAME romset zips, none with our block, so the core took every setting from the header: `mslug.neo` (no
protection), `nam1975.neo` (V2 as its own region), `kof99.neo` and `garou.neo` (SMA), `mslug5.neo` and `svc.neo` (PVC),
`kof97.neo` (no graphics wait, which the game list gives it) and `puzzldpr.neo` (made with its parent zip). Games
changed with Quit in between.

The owner's words: "funcion todos los juegos". Changing from one `.neo` to another from the core's menu freezes, the
known issue of one-file games. First load of a `.neo`: the Pocket's own bar runs briefly, then the core's.

The same core and card, then three `.neo` files from the owner's Geolith set (MAME based), which another tool made:
`The King of Fighters 2000 (not encrypted).neo` (5 MB of P, no SMA: the 0x257 row now gives CMC alone), `Metal Slug 3
(NGH-2560).neo` (5 MB of P, no SMA: CMC from the 0x256 row) and `Ghost Pilots (NGM-020 ~ NGH-020).neo` (V1 1.5 MB and V2
512 KB, split otherwise than our conversion). The owner's words: "funcionaron los tres de geolith".

### Cartridge core, changing from one `.neo` game to another with other slot parameters (2026-12-14)

Two copies of `NeoMillieNEO` (test build 0.6.3 dated 2026-12-14, bitstream of 2d17535), identical except data slot 0's
`parameters` in `data.json`, each with `mslug.neo` and `nam1975.neo` in its own Assets folder:

- `NeoMillieR1` (`Cores/uniplexed.NeoMillieR1`), `0x1DB` (read-only added): changing from `mslug.neo` to `nam1975.neo`
  from the core's menu freezes, as with `0x1D3`.
- `NeoMillieR2` (`Cores/uniplexed.NeoMillieR2`), `0x0D3` (no full bitstream reload on change): the same change works.
  The owner's words: "3 funciona".
- `NeoMillieR2`: a memory card save made in the game, then Quit, the core again and a load, keeps the save. The owner's
  words: "4 funciona".
- `NeoMillieR2`, with `Puzzle De Pon.mlz` and `NAM-1975.mlz` (0.6.2 files) added to its folder: changing from one `.mlz`
  game to another from the menu works. The owner's words: "mlz tambien funciona".
- `NeoMillieR2`, with three Darksoft games added (instance JSONs for Puzzle De Pon!, Metal Slug and V-Liner, their
  folders in `Assets/ng/common`): changing from the menu works from one JSON game to another, from a JSON game to
  `NAM-1975.mlz`, and from `Puzzle De Pon.mlz` to the Puzzle De Pon! JSON. The owner's words: "1 2 3 ok".
- `NeoMillieR2`, memory card saves across a change from the menu: after a save in `nam1975.neo`, changing to
  `mslug.neo` (which held its own save) stopped once at 15 % on the core's load bar, in the V region by the file's
  sizes. After Quit, opening `mslug.neo` loaded it with its save, and the same change without a save worked. The
  change after a save then worked in both directions in every repeat the owner ran ("todas cargaron bien, ninguna se
  quedó pegada"). The one stop has no explanation yet. The suspect is a race between the host's save transfer on the
  change and `cart_file`'s region reads.

### Both cores, 0.6.2 save states in 0.6.3 (2026-12-15)

The save states already on the card came from development builds (tags `BFA5362F` and `AE27F372` in the cartridge core,
three others in the CD core) and did not load in 0.6.3; they were deleted. The published 0.6.2 cores
(`Cores/uniplexed.NeoMillie` and `Cores/uniplexed.NeoMillieCD`, version 0.6.2 dated 2026-12-12, the release zips) then
made one save state each of 2020 Super Baseball: the cartridge game in NeoMillie (tag `4BEDBBBD`) and the CD game in
NeoMillieCD (tag `C55D262A`). With the 0.6.3 cores installed over them (version 0.6.3 dated 2026-12-15, bitstreams of
de49415, netlists ordered by `tools/ss_order/`, data slot 0 `0x0D3` in the cartridge core), both save states loaded. The
owner's words: "cargaron los dos bien". Loading the CD core's state felt quicker than a save; it was not timed. The
owner's words: "carga mas rapido lo senti en la prueba".

### Cartridge core 0.6.3, changing games from the menu (2026-12-15)

NeoMillie 0.6.3 dated 2026-12-15 (`Cores/uniplexed.NeoMillie`, bitstream of de49415, data slot 0 `0x0D3`): changing
from the core's menu works from a `.mlz` game to a Darksoft game, from the Darksoft game to SVC Chaos as a `.neo`, and
back. SVC Chaos loads and plays. The owner's words: "todo funcionó bien". Memory cards across a change were not
repeated: they passed with `NeoMillieR2`, which has the same slot parameters.

### CD core 0.6.3, Fast Loading on every disc (2026-12-15)

NeoMillieCD 0.6.3 dated 2026-12-15 (`Cores/uniplexed.NeoMillieCD`), Fast Loading on (the default, never changed on this
card), UniBIOS: every disc on the card loads and runs. The owner's words: "funcionan todos los discos". Fast Loading
leaves beta in 0.6.3.

### CD core 0.6.3, music with Fast Loading off (2026-12-15)

NeoMillieCD 0.6.3 dated 2026-12-15 (`Cores/uniplexed.NeoMillieCD`), UniBIOS, Fast Loading off: the disc's music plays.
The owner's words: "musica funciona". The original `neocd.bin` was not tried again; only the UniBIOS files are the
supported ones.

---

NeoMillie is free. If it is useful to you, [donate with PayPal](https://www.paypal.com/donate/?hosted_button_id=A72RAVHX98628).
