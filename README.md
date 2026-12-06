<p align="center"><img src="docs/img/neomillie-both.svg" alt="Millie, the NeoMillie logo, between a Neo Geo CD and a Neo Geo AES" width="320"></p>

# NeoMillie

<p align="center"><a href="https://www.paypal.com/donate/?hosted_button_id=A72RAVHX98628"><img src="https://img.shields.io/badge/Donate-PayPal-00457C?style=for-the-badge&logo=paypal&logoColor=white" alt="Donate with PayPal"></a></p>

<p align="center">NeoMillie is free. If it is useful to you, <a href="https://www.paypal.com/donate/?hosted_button_id=A72RAVHX98628">a donation</a> helps keep it going.</p>

NeoMillie plays Neo Geo AES, MVS and CD games on the Analogue Pocket, as two openFPGA cores. The console's chips are MiSTer's Neo Geo RTL,
ported with a new hardware layer for the Pocket: the loader, the memory chips, video, audio and the menu. This layer
replaces what MiSTer's ARM processor does in software, since the Pocket has no ARM coprocessor. For the same reason the CD
core rebuilds in hardware the CD drive that MiSTer runs as ARM software.

| Core | What it runs |
|---|---|
| `uniplexed.NeoMillie` | Cartridge games, as a home console (AES) or an arcade board (MVS) |
| `uniplexed.NeoMillieCD` | Neo Geo CD discs, as the original Neo Geo CD at single speed or as a CDZ at double speed |

The user manual explains every setting: [English](docs/manual.md), [Español](docs/manual.es.md), [Français](docs/manual.fr.md), [Deutsch](docs/manual.de.md), [Italiano](docs/manual.it.md), [日本語](docs/manual.ja.md).

No BIOS, ROMs or discs are included, and none will be: you need your own. The cores are tested on one Pocket, so reports
in the issues help. Say which core, version, BIOS, game and settings.

## What is new in 0.6.1

### In both cores

| New | What it does |
|---|---|
| Save states | The Pocket's own Save State and Load State work in both cores. The CD core's state is about 7 MB and takes about 30 seconds |
| CPU Overclock | The 68K Clock item has this name now. It takes the place of the Neo Geo Overdrive core's CPU overclock |
| Region | Restarts the core when it changes, in both cores |
| BIOS from the menu | A BIOS picked in Core Settings stays picked; the cartridge core takes `sp-s2.sp1` and `neo-epo.sp1`, the CD core `top-sp1.bin` and `neocd.bin` |
| Sound chip | jotego's reset timing for the YM2610 (jt12 `aad286d`) |

### In the cartridge core

| New | What it does |
|---|---|
| Clone sets apart | Other releases, bootlegs and hacks of a game are in an `_alternatives` folder of the game list, as in jotego's cores. If you installed 0.6.1 before 2026-12-06, run `uniplexed-NeoMillie-games.py` once after unzipping the new zip: it removes the old copies and moves those games' memory cards |

### In the CD core

| New | What it does |
|---|---|
| Fast Loading (beta) | CD Turbo 4x is on by default and has this name now. Turn it off to load as the original console does |
| Lid Open | The console's lid, for changing discs with a game running |
| Disc first | The Disc entry is first in Core Settings, and a save state takes the game's name |

Older versions: the [changelog](docs/changelog.md) has 0.6.0, the disc converter and everything before.

## Installing

Download the two core zips, `uniplexed.NeoMillie_<version>.zip` and `uniplexed.NeoMillieCD_<version>.zip`, from
[Releases](https://github.com/uniplexed/neomillie/releases) and unzip each to the root of the SD card, merging folders.
Then add your own files. New to this? [Getting started](docs/getting-started.md) goes from an empty card to a game.

Cartridges go in `Assets/ng/common/`:

- The BIOS and system files, `uni-bios_4_0.rom`, `000-lo.lo` and `sfix.sfix`, go directly in that folder.
- The game ROMs go in the same folder, one subfolder per game, in the Darksoft layout.

The ROMs and BIOS you already use with the Neo Geo Overdrive core work as they are. On the Pocket open openFPGA, then
Neo Geo, and pick a game. The [manual](docs/manual.md#cartridge-games) says what goes in each game's folder and how to
find its name. The list shows every supported game; to list only the games on your card, run
`uniplexed-NeoMillie-games.py` from the card's root (see the [manual](docs/manual.md#listing-only-your-games)).

Discs go in `Assets/ngcd/common/`:

- The BIOS and system files, `uni-bioscd.rom` (the UniBIOS CD, 524,288 bytes) and `000-lo.lo`, go directly in that folder.
- The games go in the same folder, one subfolder per disc, each with its `.cue` and `.bin`.

On the Pocket open openFPGA, then Neo Geo CD, then NeoMillieCD, and pick the `.cue` on the Disc entry of Core Settings.

> **Load the `.cue` of a disc made with the NeoMillieCD Converter.** The Disc entry lists only `.cue` files, and the `.cue`
> is what makes the music play correctly in every game. If your disc is not already a `.cue` with one `.bin`, convert it
> first with the NeoMillieCD Converter.

The [manual](docs/manual.md#what-you-need) lists each file.

## Loading a game

**Cartridge games.** On the Pocket open openFPGA, then Neo Geo, and pick a game from the list. The core loads the BIOS and
the game's ROMs and starts. If a game does not appear to load, check that its folder has the name the game's entry
expects ([the manual](docs/manual.md#the-folders-name) explains how to find it).

**Discs.** Open openFPGA, then Neo Geo CD, then NeoMillieCD. The BIOS shows its own screen. Open the Pocket's menu, go to
Core Settings and pick the disc's `.cue` on the Disc entry. The BIOS finds the disc and starts it. To change discs, pick
another `.cue` the same way; for a game that asks for another disc, use Lid Open in the menu.

To leave a core, use Quit in the Pocket's menu. The Pocket writes your saves to the SD card then.

## Converting discs

The CD core reads one `.cue` that names one `.bin`. A disc in any other form needs converting first with the NeoMillieCD
Converter. It reads `.cue` with BIN, ISO, WAV or compressed audio, CloneCD, Alcohol 120%, Nero, DiscJuggler and CHD images.
It never changes your files: it writes one folder per disc with one `.cue` and one `.bin`.

1. Download the converter for your system from [Releases](https://github.com/uniplexed/neomillie/releases)
   (`NeoMillieCD-Converter-windows-x64.zip`, `-macos-arm64.zip` or `-linux-x64.zip`), unzip it and open the program.
   Windows may warn that it is not signed: choose *More info*, then *Run anyway*.
2. Press *Add discs...* to pick image files, or *Add folder...* to pick a folder with many discs. The name in each row
   becomes the disc's folder name; double-click it to change it.
3. Press *Browse...* and pick the root of your SD card, with *SD card layout* on. Each disc goes to `Assets/ngcd/common/`.
4. Press *Convert*. When every row says *done*, put the card in the Pocket and pick each `.cue` on the Disc entry.

A disc marked *needs chdman* or *needs ffmpeg* waits for that program (CHD images need chdman, compressed audio needs
ffmpeg). The manual says [where to get them](docs/manual.md#ffmpeg-and-chdman). If you have Python 3.8 or newer, the
`NeoMillieCD-Converter-python.zip` on the release does the same from the command line:

    python cd_convert.py SOURCE... DEST

Use `<SD card>/Assets/ngcd/common` as DEST. The [manual](docs/manual.md#disc-images) has the details and pictures of each step.

## Artwork

This is NeoMillieCD's banner on the Pocket, with Millie, the logo. NeoMillie ships no banner, because every Neo Geo core
shares the `ng` platform and its image comes from the openFPGA library.

<p><img src="docs/banners/neomilliecd-banner.png" alt="NeoMillieCD banner: Millie with a CD" width="420"></p>

## More

<details>
<summary><b>What has been tested</b></summary>

Everything was tested on one Pocket. [docs/compatibility.md](docs/compatibility.md) lists each disc, cartridge game and BIOS tried, with the build it ran on, and [docs/hw-tests.md](docs/hw-tests.md) logs every run.

The supported BIOS files are `uni-bios_4_0.rom` for cartridges and `uni-bioscd.rom` for discs. The original BIOS files can be picked in the menu and start games, but little else was tried with them.

</details>

<details>
<summary><b>Known issues and limits</b></summary>

- Fast Loading is on by default. For the original console's behaviour, turn it off in the menu: the disc is then read at
  single speed with CD/CDZ off and at double speed with it on, and CPU Overclock at 12 MHz is the console's own.
- Fast Loading is in beta and has been tested on a few discs. It imitates no real drive, so unlike the two real speeds
  it waits for the program: a sector is held back while the decoder's interrupt is masked (50 ms at most) and, after the unmask, until
  the BIOS has read its count of sectors left. A program that keeps the interrupt open from one sector to the next gets
  them at 2x. Samurai Shodown RPG builds its file list that way, and at 4x it lost names and loaded from the wrong place.
- Save states are new in 0.6.1 and tested on few games: Art of Fighting 3 in the cartridge core, The King of Fighters '99 and
  Pulstar in the CD core. A state of the CD core takes about 30 seconds to save or load.
- A read of the SD card can take around 450 ms. It slows a load, and in simulation it leaves a silent gap in the disc's
  music. The console does not pause for it.
- The CD core reports no disc for a CUE of more than 9,408 bytes, a CUE with a second `FILE`, a `WAVE` file or a
  `MODE1/2048` track, an ISO of 2,048-byte sectors, and a BIN that is not beside its CUE. The disc converter attached to
  each release converts those.
- A `PREGAP` before an audio track that follows another audio track plays the next track's first seconds early, as MiSTer
  does with one BIN.
- Not in the CD core: CHD files read directly, subcode, cheats, and any backup memory beyond the 8 KB card.
- Not in the cartridge core: multitap, spinner and mouse. Its real-time clock was not checked.
- Saves from the Neo Geo Overdrive core do not load here, and there is no converter.
- The cartridge core's game list comes from MiSTer's `romsets.xml`. Only the games named above were run on a Pocket.

</details>

<details>
<summary><b>How it is built</b></summary>

![Which chip holds each ROM and RAM in the two cores](docs/memory-layout.svg)

[docs/memory.md](docs/memory.md) has the addresses, how each chip is shared, the timing budgets and the saves.
[docs/architecture.md](docs/architecture.md) shows the parts of each core and how they work together.

![Neo Geo components and the Pocket memories they use in AES, MVS and CD modes](docs/memory-components.svg)

</details>

<details>
<summary><b>Supporting the project</b></summary>

NeoMillie is free and will stay free. If it is useful to you, a donation helps pay for the test hardware and the time each
release takes.

[![Donate with PayPal](https://www.paypalobjects.com/en_GB/i/btn/btn_donate_LG.gif)](https://www.paypal.com/donate/?hosted_button_id=A72RAVHX98628)

</details>

<details>
<summary><b>Building from source</b></summary>

    git clone --recurse-submodules https://github.com/uniplexed/neomillie

Simulation needs Verilator, from OSS CAD Suite in `tools/oss-cad-suite/`:

    python tools/sim.py <bench>        # runs sim/<bench>/tb_*.sv, prints PASS or FAIL

Building needs Quartus Prime Lite 25.1. `build.py` also checks the logic and memory budget, and `package.py` makes the SD
card package:

    python tools/build.py neogeo       # or neogeocd
    python tools/package.py neogeo <version>

</details>

<details>
<summary><b>Code signing policy</b></summary>

Free code signing provided by [SignPath.io](https://about.signpath.io), certificate by
[SignPath Foundation](https://signpath.org).

Only the NeoMillieCD Converter's Windows program is signed. It is built from this repository by the
[converter workflow](.github/workflows/converter.yml) on GitHub's own runners, from the source of the release it is
attached to. The Python, Tcl/Tk and other libraries inside it are upstream projects' files and are not signed by
NeoMillie. The cores run on the Analogue Pocket, not on Windows, and are not signed.

Roles, all held by the one maintainer, [uniplexed](https://github.com/uniplexed):

| Role | Who |
|---|---|
| Author, committer | [uniplexed](https://github.com/uniplexed) |
| Reviewer of pull requests from anyone else, before they are merged | [uniplexed](https://github.com/uniplexed) |
| Approver of each signing request | [uniplexed](https://github.com/uniplexed) |

Privacy: this program will not transfer any information to other networked systems unless specifically requested by
the user or the person installing or operating it. The converter reads and writes files on your computer and runs
ffmpeg or chdman there when you have them installed. It has no network code.

</details>

<details>
<summary><b>License and credits</b></summary>

GPL-3.0-or-later (see [`LICENSE`](LICENSE)), except where a file's header says otherwise: the CD drive files ported from
MiSTer's `megacdd.cpp` are GPL-3.0-only, which makes the CD core GPL-3.0-only as a whole, and `rtl/top/core_top.v` holds
a part of Analogue's core template under Analogue's EULA.

Neo Geo is a trademark of SNK. This project is not affiliated with or endorsed by SNK, Analogue or the authors of
UniBIOS.

**Credits**

Furrtek (Neo Geo core); srg320, Sorgelig, MiSTer-devel, paulb-nl and zakk4223 (MiSTer port, CD subsystem, the CD drive
model, the game list's data); terminator2k2 and Timothee Groleau (the game JSON set for the Overdrive, source of the V2
masks); jotego (jt12, jt49); Jorge Cwik (fx68k); Daniel Wallner (T80); Mazamars312 (Neo Geo Overdrive for Pocket, the
reference for the Pocket memory and loader design); neutralinsomniac (Pocket Mega CD, design reference only); Analogue
(APF framework, under Analogue's own terms). Details and licences are in
[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

Developed with [Claude Code](https://claude.com/claude-code).

</details>

