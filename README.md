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

## What is new in 0.6.2

| Core | New | What it does |
|---|---|---|
| Both | Compressed games | The cartridge core takes `.mlz` files and the CD core `.mlcd` discs; see [below](#compressed-games-with-millielz) |
| Both | Autofire | L or R can be a turbo key: while it is held, A to D repeat 10, 15 or 30 times a second |
| Cartridge | One file per game | A game can be a single `.neo` or `.mlz` file, with a loading bar while the core reads it |
| Cartridge | One game list | Clone sets are in the main list again, and the `_alternatives` folder is gone |

Save states made with 0.6.1 do not load in 0.6.2. Saves made inside a game, on the memory card, are not affected.

Older versions: the [changelog](docs/changelog.md) has 0.6.1 and everything before.

## Installing

Download the two core zips, `uniplexed.NeoMillie_<version>.zip` and `uniplexed.NeoMillieCD_<version>.zip`, from
[Releases](https://github.com/uniplexed/neomillie/releases) and unzip each to the root of the SD card, merging folders.
Then add your own files. New to this? [Getting started](docs/getting-started.md) goes from an empty card to a game.

Cartridges go in `Assets/ng/common/`:

- The BIOS and system files, `uni-bios_4_0.rom`, `000-lo.lo` and `sfix.sfix`, go directly in that folder.
- The game ROMs go in the same folder, one subfolder per game, in the Darksoft layout.

Cartridges, in `Assets/ng/common/`: `uni-bios_4_0.rom`, `000-lo.lo`, `sfix.sfix`, and one folder per game in the Darksoft
layout. ROMs and BIOS you already use with the Neo Geo Overdrive core work as they are. A game can also be one `.neo` or
`.mlz` file in `Assets/ng/uniplexed.NeoMillie/`. On the Pocket open openFPGA, then Neo Geo, and pick a game. The
[manual](docs/manual.md#cartridge-games) says what goes in each game's folder and how to find its name. MAME zips do not
work. If you have never set up a Neo Geo core, [Getting started](docs/getting-started.md) goes from an empty card to a
cartridge game. The list shows every supported game; to list only the games on your card, use the NeoMillie Games plugin below, or
run `uniplexed-NeoMillie-games.py` from the card's root (see the [manual](docs/manual.md#listing-only-your-games)).

Discs go in `Assets/ngcd/common/`:

- The BIOS and system files, `uni-bioscd.rom` (the UniBIOS CD, 524,288 bytes) and `000-lo.lo`, go directly in that folder.
- The games go in the same folder, one subfolder per disc, each with its `.cue` and `.bin`.

On the Pocket open openFPGA, then Neo Geo CD, then NeoMillieCD, and pick the `.cue` on the Disc entry of Core Settings.

> **Load the `.cue` of a disc.** The Disc entry lists only `.cue` files, and the `.cue` is what makes the music play
> correctly in every game. If your disc is not already a `.cue` with one `.bin` or `.mlcd`, convert it first with NeoMillie
> Converter or the NeoMillieCD Discs plugin.

The [manual](docs/manual.md#what-you-need) lists each file.

The [manual](docs/manual.md#what-you-need) lists each file.

## Loading a game

**Cartridge games.** On the Pocket open openFPGA, then Neo Geo, and pick a game from the list. The core loads the BIOS and
the game's ROMs and starts. If a game does not appear to load, check that its folder has the name the game's entry
expects ([the manual](docs/manual.md#the-folders-name) explains how to find it).

**Discs.** Open openFPGA, then Neo Geo CD, then NeoMillieCD. The BIOS shows its own screen. Open the Pocket's menu, go to
Core Settings and pick the disc's `.cue` on the Disc entry. The BIOS finds the disc and starts it. To change discs, pick
another `.cue` the same way; for a game that asks for another disc, use Lid Open in the menu.

To leave a core, use Quit in the Pocket's menu. The Pocket writes your saves to the SD card then.

## Compressed games with MillieLZ

You can keep your games compressed, and the core unpacks them by itself. The Pocket has no processor that a core can use
for this, so we built [MillieLZ](https://github.com/uniplexed/millielz), a lossless compression technology that runs
entirely in the FPGA. It has its own repository and is not tied to the Neo Geo. If you develop for the Pocket, you can use
it in your core.

A cartridge game becomes one `.mlz` file, and a CD a `.cue` with an `.mlcd` file. The games come out exactly as they went
in. On 242 cartridge games the files went from 7.9 GB to 3.2 GB. Darksoft folders and BIN/CUE discs keep working.

## Converting your games

| Tool | Where it runs |
|---|---|
| NeoMillie Converter, attached to each release for Windows, macOS and Linux | On your computer. It does cartridges and discs |
| [NeoMillie Games](https://github.com/uniplexed/neomillie-games-plugin) | In pupdate or Pocket Sync. It lists only your games and compresses them |
| [NeoMillieCD Discs](https://github.com/uniplexed/neomillie-cd-plugin) | In pupdate or Pocket Sync. It converts the discs on your card |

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
- Changing the cartridge game from the menu freezes the picture when both games are `.mlz` or `.neo` files: choose Quit
  first.
- Save states are tested on few games: Art of Fighting 3 in the cartridge core, The King of Fighters '99 and
  Pulstar in the CD core. A state of the CD core takes several seconds to save or load.
- A read of the SD card can take around 450 ms. It slows a load, and in simulation it leaves a silent gap in the disc's
  music. The console does not pause for it.
- The CD core reports no disc for a CUE of more than 9,408 bytes, a CUE with a second `FILE`, a `WAVE` file or a
  `MODE1/2048` track, an ISO of 2,048-byte sectors, and a BIN that is not beside its CUE. NeoMillie Converter converts those.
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

Only the NeoMillie Converter's Windows program is signed. It is built from this repository by the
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

