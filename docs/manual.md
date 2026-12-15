# NeoMillie user manual

[English](manual.md) | [Español](manual.es.md) | [Français](manual.fr.md) | [Deutsch](manual.de.md) | [Italiano](manual.it.md) | [日本語](manual.ja.md)

For NeoMillie and NeoMillieCD 0.6.3 on the Analogue Pocket.

NeoMillie plays Neo Geo games on the Analogue Pocket. It is ported from the MiSTer project's Neo Geo RTL, which
recreates the console's chips in the FPGA. NeoMillie plays cartridge games as a home console (AES) or an arcade board
(MVS), and NeoMillieCD plays Neo Geo CD discs. Both are openFPGA cores. You supply your own
BIOS, games and discs.

## Contents

1. [What you need](#what-you-need)
2. [Starting a game](#starting-a-game)
3. [Controls](#controls)
4. [The menu of the cartridge core](#the-menu-of-the-cartridge-core)
5. [The menu of the CD core](#the-menu-of-the-cd-core)
6. [Cartridge games](#cartridge-games)
7. [Disc images](#disc-images)
8. [Load times and speed](#load-times-and-speed)
9. [Saves](#saves)
10. [Things a game does that look like faults](#things-a-game-does-that-look-like-faults)
11. [When something goes wrong](#when-something-goes-wrong)

## What you need

Download the two zips from [Releases](https://github.com/uniplexed/neomillie/releases) and unzip each to the root of the
SD card, merging folders. Then add your own files. If you have never set up a Neo Geo core, [Getting started](getting-started.md) goes from
an empty card to a cartridge game, in English.

For cartridge games, in `Assets/ng/common/`:

| File | What it is |
|---|---|
| `uni-bios_4_0.rom` | The UniBIOS 4.0 |
| `000-lo.lo` | The LO ROM |
| `sfix.sfix` | The BIOS's text layer |
| One folder per game | The game's ROMs in the Darksoft layout: `srom`, `prom`, `crom0`, `m1rom`, `vroma0`, and `prom1` if the game has one |

A game's folder has the name its entry in the core's list expects. If you already use the Neo Geo Overdrive core, your
BIOS and game folders work here as they are. [Cartridge games](#cartridge-games) says how to find each folder's name.

For discs, in `Assets/ngcd/common/`:

| File | What it is |
|---|---|
| `uni-bioscd.rom` | The UniBIOS CD, exactly 524,288 bytes. The core loads it by name |
| `000-lo.lo` | The LO ROM |
| One folder per disc | The disc's `.cue` with its `.bin` beside it, for example `Metal Slug/Metal Slug.cue` and `Metal Slug.bin` |

A disc has to be one CUE with one BIN. [Disc images](#disc-images) says how to convert the other formats.

Both cores start the UniBIOS. They can also run an original BIOS: put its file beside the UniBIOS and pick it on the
BIOS entry of Core Settings. The Pocket keeps the pick for the next time, and Reset All to Defaults goes back to the
UniBIOS once you Quit and open the core again (Reset Core keeps the BIOS already loaded). The core uses the BIOS as it
is, so the BIOS has to match the console the menu is set to:

| Core | Setting | BIOS |
|---|---|---|
| Cartridge | AES/MVS on (MVS) | `sp-s2.sp1` |
| Cartridge | AES/MVS off (AES) | `neo-epo.sp1` |
| CD | CD/CDZ off | `top-sp1.bin` |
| CD | CD/CDZ on | `neocd.bin` |

With an original BIOS the cartridge core's Region does nothing, and `neocd.bin` stops at the protection check of
protected discs. With an original BIOS, only starting a game has been checked, so reports are welcome.

## Starting a game

Cartridge core: on the Pocket open openFPGA, then Neo Geo, and pick a game from the list. The core loads the BIOS and the
game's ROMs and starts.

CD core: open openFPGA, then Neo Geo CD, then NeoMillieCD. The BIOS loads and shows its own screen. Open the Pocket's
menu, go to Core Settings and pick the disc's `.cue` on the Disc entry. The BIOS finds the disc and starts it. To change
discs, pick another `.cue` the same way. For a game that asks for another disc, use Lid Open in the menu.

> **Load the `.cue` of a disc made with the NeoMillie Converter.** The Disc entry lists only `.cue` files, and the `.cue`
> is what makes the music play correctly in every game. If your disc is not already a `.cue` with one `.bin`, convert it
> first ([Disc images](#disc-images)).

To leave either core, open the Pocket's menu and choose Quit. The Pocket writes your saves to the SD card then, so end a
session with Quit.

## Controls

| Pocket | Neo Geo |
|---|---|
| D-pad | Joystick |
| A, B, X, Y | A, B, C, D |
| Start | Start |
| Select | Select on the home console, and a coin in arcade mode |
| L | A and B together, A, B and C together, or turbo |
| R | C and D together, A, B and C together, or turbo |

What L and R do is set by [L/R Buttons](#lr-buttons). A second controller, through the Dock, is player 2.

## The menu of the cartridge core

With a game running, open the Pocket's menu and go to Core Settings. The Pocket lists the core's items in the order below,
numbered as in the picture. On the Pocket they form one list; the group names are this manual's.

![The cartridge core's menu, with each item's default](img/menu-cart.svg)

Most items take effect at once. Four restart the game when you change them: Reset Core, AES/MVS, Region and CPU Overclock.
Save first.

The Pocket remembers every item for the next time, except MVS DIP, Memory Card Unplugged, Mute and ADPCM-A Channel, which
go back to their defaults each time you open the core.

### System

1. Reset Core. Restarts the console. Before it does, the core writes the memory card to the SD card, and in MVS mode the
   backup RAM as well, so a reset keeps the save.

2. AES/MVS. On is the arcade board (MVS), off is the home console (AES). On is the default. The UniBIOS follows this
   item by itself: the SYSTEM item in the UniBIOS's own menu has no effect here. In MVS mode Select inserts a coin and the
   game keeps its settings and high scores in the backup RAM. Changing it restarts the game.

3. Region. Japan, USA or Europe, or From the BIOS to leave the choice to the UniBIOS's own setting. From the BIOS is the
   default. Games use the region to choose their language, and some to show or hide blood. It works with the UniBIOS
   only: an original BIOS has its region built in, and this item does not change it. Changing it restarts the game.

4. MVS DIP. The arcade board's DIP switches. Settings opens the board's test and settings menu, Freeplay lets you play
   with no coins, and Freeze stops the game while it is on. The list also offers each pair and all three together. If
   Settings does nothing, use Reset Core with it on.

5. Memory Card Unplugged. Makes the console see no memory card. Use it for a game that asks about the card at every
   start when you do not want it to.

6. CPU Overclock. The speed of the console's main processor: 12 MHz as the original, 16 MHz or 24 MHz. A faster
   processor gets more work done in each frame, so scenes that slow down on a real console slow down less. The game's
   pace follows the screen's 60 frames a second, and sound and picture timing stay as they are. Changing it restarts
   the game. It replaces the CPU overclock of the Neo Geo Overdrive core: 24 MHz is
   the processor speed of that core's switch, 16 MHz is a step in between, and here the original 12 MHz is the default.
   Overdrive also lets the processor write video memory directly. This core keeps the console's video chip in between
   and makes a faster processor wait for it. Some games do not take a faster processor well: Pulstar loses all its sound
   above 12 MHz, so play it at 12 MHz.

### Video

7. PAL Output. Runs the console's picture at the PAL standard's 50 frames a second, as a European console did. Off, the
   default, is 60. Games run a little slower with it on. The picture keeps its 224 lines.

8. 320/304 H Video Output. On shows all 320 columns the console draws. Off, the default, shows the middle 304, which
   hides the columns at the edges where many games leave garbage.

9. Video Scaler output. The shape of the picture on the Pocket's screen: 19:15, 160:144, 4:3 or 16:9. The first is the
   default. The 16:9 choice is meant for a television through the Dock.

10. Screen X Position. Moves the picture left or right, from -32 to 32 pixels. A positive number moves it right.

11. Screen Y Position. Moves the picture up or down, from -16 to 16 lines. A positive number moves it down.

### Audio

12. Stereo Mix. Blends the left and right channels: None, 25%, 50% or 100%, which is mono. Some games put a sound hard
    on one side, which is tiring on headphones. A little mix softens that.

13. Mute. Silences one or more of the sound chip's four sources: FM music, the short samples (A), the long samples (B)
    and the square wave channels (PSG). The list has every combination.

14. ADPCM-A Channel. The short samples play on six channels. This item mutes one of them, or plays one alone (Solo).

Mute and ADPCM-A Channel are for listening to how a game builds its sound. Leave both on None to play.

### Controls

<a id="lr-buttons"></a>

15. L/R Buttons. What the shoulder buttons press.

| Setting | L | R |
|---|---|---|
| A+B / C+D, the default | A and B | C and D |
| ABC / C+D | A, B and C | C and D |
| A+B / ABC | A and B | A, B and C |
| Turbo / C+D | turbo | C and D |
| A+B / Turbo | A and B | turbo |

Turbo / C+D and A+B / Turbo make one shoulder button a turbo key. While you hold it, each of A, B, C and D that you
also hold presses and releases over and over, at the speed set by Turbo Rate. When you let go of the turbo key they are
plain buttons again, so holding A alone still charges a shot. Turbo acts only on the buttons you hold.

16. Turbo Rate. How fast turbo presses: 10, 15 or 30 times a second. 15 is the default. A game that does not read the
    buttons on every frame can miss presses at 30; pick a slower rate for it.

## The menu of the CD core

In place of AES/MVS, MVS DIP and Memory Card Unplugged, the CD core has four items of its own: three at the top, and
Lid Open after CPU Overclock. The rest are the same items as in the cartridge core and do the same.

![The CD core's menu, with each item's default](img/menu-cd.svg)

Reset Core, CD/CDZ, Region, Fast Loading and CPU Overclock restart the game. After a restart the BIOS starts again and
the disc stays in. The Pocket remembers everything except Lid Open, Mute and ADPCM-A Channel.

1. Reset Core. Restarts the console, after writing the memory card to the SD card.

2. CD/CDZ. Which console the core is. Off, the default, is the first Neo Geo CD, which reads the disc at single speed.
   On is the CDZ, which reads at double speed and so loads in about half the time. The UniBIOS follows this item by
   itself. Changing it restarts the game.

3. Region. US, EU, JP or AS (Asia). US is the default. It is the region the console itself reports, and games use it as
   the cartridge core's Region. Changing it restarts the game.

4. Fast Loading. Reads the disc's data at four times the single speed, with CD/CDZ on or off. Music from the
   disc still plays at normal speed. It is tested with the UniBIOS only: if a game misbehaves with
   it, turn it off first. On is the default. To load as the original console does, turn it off: the disc is then read
   at single speed with CD/CDZ off, as on the first Neo Geo CD, and at double speed with CD/CDZ on, as on the CDZ.
   Leave CPU Overclock at 12 MHz (original) for the console's own processor speed. Changing it restarts the game.

5. CPU Overclock. As in the cartridge core. On a disc it also shortens the loads a little, as part of a load is the
   processor's own work. Some games do not take it well: Pulstar loses its sound effects above 12 MHz, so play it at
   12 MHz.

6. Lid Open. The console's lid, for changing discs with a game running. Turn it on, pick the other disc's `.cue` on the
   Disc entry of Core Settings, then turn it off. The console sees the lid open and close, as a real Neo Geo CD does, and
   the drive reads the new disc; what follows is up to the BIOS and the game. It is off each time you open the core.

Items 7 to 16 are PAL Output, 320/304 H Video Output, Video Scaler output, Screen X Position, Screen Y Position, Stereo
Mix, Mute, ADPCM-A Channel, L/R Buttons and Turbo Rate, as described above. Two things differ on a disc. Stereo Mix also blends the
disc's music. Mute leaves the disc's music playing, and its B source has no effect, as the Neo Geo CD has no long
samples.

## Cartridge games

The core reads a game as a folder of decrypted ROM files in the Darksoft layout, inside `Assets/ng/common/`. These are
the folders the Neo Geo Overdrive core uses, and the unzipped Darksoft folders MiSTer's Neo Geo core takes. The files
have no extension:

| File | What it holds |
|---|---|
| `prom` | The 68000's program |
| `prom1` | The rest of the program, only in the games that have one |
| `srom` | The game's text layer |
| `m1rom` | The Z80's sound program |
| `vroma0` | The sound samples |
| `crom0` | The sprites |

### The folder's name

Each game in the core's list is a JSON file in `Assets/ng/uniplexed.NeoMillie/`, named after the game. A clone set
(another release, a bootleg or a hack) is in its `_alternatives/` folder, which the Pocket lists as a folder. Open it in a
text editor: `data_path` is the name of the folder the game expects, and `data_slots` lists the files it loads. The
name is the set's short name, usually MAME's:

| Game | Folder |
|---|---|
| Metal Slug | `mslug` |
| Metal Slug X | `mslugx` |
| Metal Slug 3 | `mslug3` |
| The King of Fighters '98 | `kof98` |
| Garou - Mark of the Wolves | `garou` |

The SD card then looks like this:

    Assets/ng/common/
        uni-bios_4_0.rom
        000-lo.lo
        sfix.sfix
        mslug/
            prom  srom  m1rom  vroma0  crom0
        mslug3/
            prom  prom1  srom  m1rom  vroma0  crom0

The list shows every game the core supports, whether its folder is on the card or not. If you start a game whose folder
is missing or incomplete, the Pocket stops with an error that names the slot without a file: `PROG` for `prom`, `PROG1`
for `prom1`, `SROM` for `srom`, `MROM` for `m1rom`, `VROM` for `vroma0` and `CROM` for `crom0`.

### Listing only your games

To see only the games on your card, run `uniplexed-NeoMillie-games.py`, which the core's zip puts at the root of the
card. It needs Python 3.8 or newer (on Windows the command may be `py` instead of `python`). From the card's root:

    python uniplexed-NeoMillie-games.py

It moves the JSON of each game that lacks a file to `uniplexed-NeoMillie-hidden/` at the card's root, and says how many
games are left in the list. Run it again after adding games: those whose files are now on the card come back. A new
version of the core unzipped over the card brings back the whole list, so run it again after an update. It also moves a
clone set's memory card saved by 0.6.1 or earlier into `_alternatives/`, where the Pocket now looks for it. To list every
game again:

    python uniplexed-NeoMillie-games.py --all

### What the core reads, and what needs a tool first

| Your games | On the card as they are | With a tool first | Why |
|---|---|---|---|
| Darksoft folders | Yes | Optional: the games plugin or the converter makes `.mlz` files, which take less room | |
| Darksoft `.zip` files | No | The converter or the games plugin makes `.mlz` or `.neo` files | The core reads files; a zip's contents go through the converter |
| `.mlz` | Yes | Made by the converter or the games plugin | |
| `.neo` made by the converter | Yes, with the exact settings of the game list | | |
| `.neo` from other tools | Yes, if decrypted: settings from the file's header | Optional: the converter or the games plugin adds the game list's settings | The header tells most games apart, not all of them (see below) |
| MAME `.zip` sets | No | The converter, with lithogen installed (see below) | Each set splits a game into its own chip files, and many are encrypted |
| Encrypted `.neo` files | No | None: start from the MAME zip with lithogen | Decrypting needs a whole region at once, done once on a PC |
| Files for MiSTer or a NeoSD | | The converter with `--format neo`, from any of the above | `.mlz` is NeoMillie's own format |

### MAME sets

NeoMillie Converter takes MAME zips. It reads them with [lithogen](https://github.com/carmiker/lithogen), a free tool
(BSD licence) that decrypts a set and writes it as one `.neo` file, and then turns that file into an `.mlz`, a `.neo` or
a Darksoft folder, as it does for any other game. You install lithogen yourself, the way you install chdman for CHD
discs. The *Tools* box on the Cartridges tab shows where the converter found it, or says it is missing and where to get
it, and *Locate…* lets you pick it. The script takes `--lithogen PATH` for the same:

    python cart_convert.py "path/to/MAME romset" DEST --lithogen path/to/lithogen

A clone that needs its parent zip, such as Puzzle De Pon! R!, finds it among the zips beside it.

The games plugin cannot convert MAME zips. pupdate and Pocket Sync run a plugin in a sandbox that cannot start another
program, and lithogen is one. Use NeoMillie Converter for them.

You can also run lithogen yourself and copy its `.neo` files to `Assets/ng/uniplexed.NeoMillie/`, or compress them with
the games plugin or the converter:

    lithogen -o out/ "path/to/MAME romset"

lithogen 0.1.0 was tested on 170 MAME zips:

- 157 became `.neo` files, identical to other tools' files for the same games. Eight of them, encrypted ones included
  (The King of Fighters '97 and '99, Garou, Metal Slug and Metal Slug 5, SNK vs. Capcom, NAM-1975, Puzzle De Pon! R!),
  were tested on the Pocket.
- 12 were skipped because lithogen does not know those sets, most of them homebrew.
- Puzzle De Pon! R! needs its parent zip named when you run lithogen yourself:
  `lithogen -p puzzledp.zip -o out/ puzzldpr.zip`.
- Super Bubble Pop comes out with a wrong program and does not run.

Report lithogen's faults to its author.

### One file per game: `.mlz` and `.neo`

A game can be one file instead of a folder of chip files. There are two kinds:

- `.neo`: the whole game in one plain file, in the layout MiSTer uses.
- `.mlz`: the same game compressed with [MillieLZ](https://github.com/uniplexed/millielz). It is smaller, and the core
  unpacks it while it loads.

Each runs from the file alone. Games in Darksoft folders keep working as they are. The Pocket loads the file
with its loading bar, and then the core draws its own bar while it unpacks the game.

You can pick another game from the core's menu.

The Cartridges tab of the NeoMillie Converter makes them. It takes Darksoft folders, Darksoft `.zip` sets, MAME zips
(with lithogen installed), `.neo` and `.mlz` files. *Add folder…* finds games below the folder too: a folder with `prom`
and `crom0` counts as one game and the search stops there. The tab has the same buttons and options as the Discs tab,
and one more choice, the format:

- *Compressed (.mlz)*, the default;
- *One file (.neo)*;
- *Darksoft folder*, to turn a `.neo` or an `.mlz` back into chip files.

With *SD card layout* on, pick the root of the SD card. An `.mlz` or `.neo` goes to `Assets/ng/uniplexed.NeoMillie/`
and a Darksoft folder to `Assets/ng/common/<set>/`.

The name of a file is the game list's title when the game is in the list, such as `Metal Slug - Super Vehicle-001`, and
the folder's or file's name when it is not. Characters that FAT and exFAT refuse become spaces. If two names are then
the same, the set's name is added in brackets. Double-click a name to change it.

Some games, such as Metal Slug 5, need settings of their own to run. The converter puts them in the file. It knows a game
by its name in the list, and if the file is called something else, by the catalogue number inside the ROM. When a row says
*done, not in the game list*, the game was converted but got no settings, so it runs only if it needs none.

Each file is written under a temporary name, read back and compared with the source, and only then renamed. After an
error or *Cancel* the destination holds only complete files. A game already at the destination is skipped unless
*Overwrite* is on. Your files are only read. The converter holds one game in memory at a time, up to about 100 MB, and compresses its parts in parallel.

The script does the same:

    python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite]

MAME sets and encrypted `.neo` files are not read (see [MAME sets](#mame-sets)). For a Darksoft folder the format is
`darksoft` and DEST is the folder that holds the games, `Assets/ng/common` on the card.

### `.neo` files from other tools

A `.neo` made by another tool works as it is. Copy it to `Assets/ng/uniplexed.NeoMillie/` and pick it. It has to meet
two conditions:

- Its data is decrypted, the form that MiSTer and NeoSD use. A file that still holds encrypted data does not run.
- It is within the core's sizes: 9 MB of program, 512 KB each of fix and Z80 ROM, 16 MB of sound (ADPCM-A and B
  together) and 64 MB of graphics.

Eight files made by lithogen (listed under [MAME sets](#mame-sets)) and three from a Geolith set (The King of Fighters
2000 and Metal Slug 3 without SMA, and Ghost Pilots) have been tested on the Pocket.

The core takes each game's protection settings from the file's header (the catalogue number, the sizes and the name), as
MiSTer does. It also handles some files that MiSTer's table misses: Metal Slug 3 and The King of Fighters 2000 in their
versions without the SMA chip, the Korean King of Fighters '99 and the 9 MB SVC Chaos PCB set. When the header has no
catalogue number, the core reads it from the program.

Two limits:

- A hack, bootleg or prototype with protection that the header does not identify may not start.
- Fatal Fury 3, Real Bout Fatal Fury 2, The King of Fighters '96 AES, '97, '98 AES and 2001 AES, and Ninja Combat have
  a graphics wait on the real cartridge that the header does not give, so these files run without it, as on MiSTer.
  The King of Fighters '97 played normally that way on a Pocket.

The converter can add the exact settings of the game list to such a file. Give it the set's name:

    python cart_convert.py "game.neo" DEST --format neo --set kof97

The games plugin does the same when it compresses a `.neo` named after the set, such as `kof97.neo`. lithogen writes
those names.

### Using your files elsewhere

A `.neo` made by the converter or by `cart_convert.py` has the same layout as other `.neo` files. NeoMillie keeps its
settings in a part of the header that MiSTer does not read. These files have not been tested on a MiSTer or a NeoSD.

An `.mlz` is read by NeoMillie only, and the games plugin writes `.mlz` files. To make files for another device, use the
converter or the script with `--format neo`. Both also turn an `.mlz` back into a `.neo`:

    python cart_convert.py "game.mlz" DEST --format neo

## Disc images

The core reads a disc as one `.cue` naming one `.bin` or `.mlcd`, with tracks of type `MODE1/2352` and `AUDIO`.

Every other form needs converting first with the Discs tab of the NeoMillie Converter, attached to each
[release](https://github.com/uniplexed/neomillie/releases). The Cartridges tab, for games, is described under
[One file per game](#one-file-per-game-mlz-and-neo). The converter reads:

- a `.cue` with BIN, ISO or WAV files, one per track or shared, big-endian audio (`MOTOROLA`), or MP3, OGG, FLAC, APE or
  Opus audio;
- CloneCD (`.ccd` with its `.img`), Alcohol 120% (`.mds` with its `.mdf`, version 1), Nero (`.nrg`) and DiscJuggler
  (`.cdi`, versions 2, 3 and 3.5);
- CHD (`.chd`).

It reads your files without changing them and writes one folder per disc with one CUE and one BIN. A disc is written
under a temporary name and renamed only when complete, so only complete discs appear at the destination. A disc
already at the destination is skipped unless you ask to overwrite it. It refuses `MODE2` tracks and discs with more than
one session, which Neo Geo CD games do not use.

With *Compressed* in the window, or `--mlcd` for the script, a disc becomes one `.mlcd` in place of the BIN. The three
discs measured came to between half and two thirds of their size. Everything the game reads or plays is kept, the
music included. Fast Loading works as with a BIN. The converter writes the
BIN first, compresses it, checks the `.mlcd` against it sector by sector and then removes it, so the destination needs
room for both while a disc is converted. Only the NeoMillieCD core reads `.mlcd` files: keep the BIN for other cores and
emulators.

The compression is [MillieLZ](https://github.com/uniplexed/millielz), which we made for FPGA cores on the Pocket. Other cores can use it
too.

### The window

Download the zip for your system and unzip it:

| System | File |
|---|---|
| Windows x64 | `NeoMillie-Converter-windows-x64.zip` |
| macOS on Apple Silicon | `NeoMillie-Converter-macos-arm64.zip` |
| Linux x64 | `NeoMillie-Converter-linux-x64.zip` |

Each program is a PyInstaller build that carries its own Python interpreter, the Tcl/Tk toolkit that draws the window,
and the libraries Python uses, such as zlib. The Linux program also
carries the X11, fontconfig and FreeType libraries the window needs. It runs as downloaded, which is why each
zip is 7 to 9 MB, against 56 KB for the scripts. ffmpeg and chdman come separately: see [ffmpeg and
chdman](#ffmpeg-and-chdman). The licences of everything inside are in `THIRD-PARTY-LICENSES.txt`, in each zip.

The programs are unsigned. The first time, Windows SmartScreen asks: choose *More info*, then *Run anyway*. On macOS,
open the app once, close the message that it cannot be checked, then in System Settings, Privacy & Security, choose
*Open Anyway*. Intel Macs use the script below with Python.

#### Step by step

1. Open the program and pick the *Discs* tab. The window starts empty. The *Cartridges* tab has the same buttons and
   options for games.

   ![The converter's window, empty](img/converter-step1-empty.png)

2. Add your discs. *Add discs…* picks image files (`.cue`, `.chd`, `.ccd`, `.mds`, `.nrg`, `.cdi`); *Add folder…*
   picks a folder and finds every disc in it and in its subfolders. Each disc gets a row with its name, its format and
   its status. The name is what the disc's folder and files will be called on the SD card: double-click it to change it.
   *Remove* takes the selected rows out of the list.
3. Pick where the discs go with *Browse…*. With *SD card layout* on, pick the root of the SD card and each disc goes to
   `Assets/ngcd/common/`, where the core looks for it. With it off, the discs go into the folder you pick. A disc
   already there is skipped, unless *Overwrite* is on. *Compressed (.mlcd, NeoMillieCD core only)* writes an `.mlcd`
   in place of the BIN, as described above.

   ![Four discs added, the SD card as the destination, a CHD that needs chdman](img/converter-step2-added.png)

4. Look at the status column. A disc that says *needs chdman* or *needs ffmpeg* waits for that program. Install it
   (see [ffmpeg and chdman](#ffmpeg-and-chdman)), or press *Locate…* beside the program's name under *Tools* and pick
   the program. The disc then turns to *pending*.

   ![chdman located: every disc is pending](img/converter-step3-tools.png)

5. Press *Convert*. The *Disc* bar follows the disc being converted, and *Total* the whole list. *Cancel* stops: the
   disc being converted is dropped whole, and the discs already done stay.

   ![Two discs done, the third converting](img/converter-step4-converting.png)

6. When every row says *done*, the discs are ready: one folder per disc, each with one `.cue` and one `.bin` or `.mlcd`. Put the
   SD card in the Pocket and, in the CD core's Core Settings, pick the disc's `.cue` on the Disc entry. A disc that
   failed says why in its row; the others are converted anyway.

   ![Every disc done](img/converter-step5-done.png)

The window remembers the destination, whether *SD card layout* and *Compressed* are on, and where ffmpeg and `chdman` are.

### The script

`NeoMillie-Converter-python.zip` holds the same converter as Python scripts, for any system with Python 3.8 or newer:

    python cd_convert.py SOURCE... DEST [--name NAME] [--overwrite] [--mlcd]
    python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite]
    python converter_gui.py

SOURCE is a disc image or a folder. For the core's layout, DEST is `<SD card>/Assets/ngcd/common`. Each disc's name is
the image's name up to its first bracket, so `Metal Slug (1996)(SNK)(Jp-US)[!]` becomes `Metal Slug`; `--name` sets
it for one disc. On Linux the window may need the distribution's `python3-tk`.

### ffmpeg and chdman

Both are separate downloads. The converter looks for each beside the converter and on the PATH, and in the window you can
point to them with *Locate…*.

| Needed for | Windows | macOS | Debian and Ubuntu |
|---|---|---|---|
| Compressed audio: ffmpeg | `winget install Gyan.FFmpeg` | `brew install ffmpeg` | `sudo apt install ffmpeg` |
| CHD: chdman | `chdman.exe` from [MAME](https://www.mamedev.org/) | `brew install rom-tools` | `sudo apt install mame-tools` |

## Load times and speed

Three settings change how long a disc takes to load. The times below are seven loads of The King of Fighters '99 added
up, timed by the core itself on one Pocket.

| CD/CDZ | Fast Loading | CPU Overclock | Seven loads |
|---|---|---|---|
| Off | Off | 12 MHz | 66.3 s |
| On | Off | 12 MHz | 38.4 s |
| Off | On | 12 MHz | 27.8 s |
| On | On | 12 MHz | 27.8 s |
| On | On | 16 MHz | 24.5 s |
| On | On | 24 MHz | 23.6 s |

Fast Loading is on by default. It saves the most time. For loads like the original console's, turn
it off and pick the console with CD/CDZ. The CPU Overclock shortens loads only a little; it is mainly for the slowdown in
busy scenes, and 12 MHz is the original.

## Saves

| Core | Save | File on the SD card |
|---|---|---|
| Cartridge | Memory card, one for each game | `Saves/ng/uniplexed.NeoMillie/`, named after the game, `.sav`; a clone set's in its `_alternatives/` |
| Cartridge, MVS mode | Backup RAM: the board's settings, high scores and bookkeeping | `Saves/ng/common/backup.bak` |
| CD | Memory card, one for all discs | `Saves/ngcd/common/uni-bioscd.sav` |

The Pocket writes these files when you choose Quit, when it goes to sleep and when you switch it off from its menu. The
core also writes them on Reset Core. A save made in a game is in the console's memory until one of those happens.

Saves from the Neo Geo Overdrive core do not load in this one, and there is no converter.

### Save states

Both cores support the Pocket's own save states. Choose Save State in the Pocket's menu to keep the game exactly where
it is, and Load State to come back to it. The state is named after the game; on the CD core, after the disc picked on
the Disc entry.

While a state is saved or loaded the game stops. The CD core's state is 3 to 3.6 MB in the games tested, and saving or
loading one takes a while; the disc's music goes quiet and returns afterwards. The cartridge core's state is far smaller.
States made with 0.6.2 load in 0.6.3. States made with 0.6.1 do not load in 0.6.2 or later.

A state holds the console's contents and leaves the files on the SD card as they are: load it with the same game, and
on the CD core with the same disc. The game's own save is written as described above.

## Things a game does that look like faults

Fatal Fury 3 on CD blacks the screen for most of a second right after the first "Fight" of a match, and again for a
shorter time when a round ends. The game does this itself: it switches the picture off while it swaps the announcer's
voices for the fighters', a quarter of a megabyte copied by the processor. A real console spends the same time. With the
CPU Overclock at 24 MHz the copy, and the black screen, are shorter.

The UniBIOS's SYSTEM item shows a console type and lets you change it; in these cores the console type comes from
AES/MVS on cartridges and CD/CDZ on discs.

The game restarts when you change AES/MVS, Region, CD/CDZ, Fast Loading or the CPU Overclock. The restart is how the new setting
takes effect.

## When something goes wrong

| What you see | What to check |
|---|---|
| The CD BIOS says there is no disc | The `.cue` names exactly one `.bin`, in the same folder and with the same spelling. Its tracks are `MODE1/2352` or `AUDIO`. A CUE with `WAVE` files, several `FILE` lines or `MODE1/2048` needs the [converter](#disc-images) |
| A disc stops loading or misbehaves with Fast Loading on | Turn Fast Loading off and try again |
| A cartridge game stops with an error about a slot with no file | Its folder in `Assets/ng/common/` has the name the list expects, and holds every file named in [Cartridge games](#cartridge-games) |
| A cartridge game stops partway on the loading bar after a change from the menu | Choose Quit and open the game again |
| A save is gone | The core was left without Quit. See [Saves](#saves) |
| Region has no effect on a cartridge | It needs the UniBIOS |
| The picture is cut at the left or right | Turn 320/304 H Video Output on, or move it with Screen X Position |

For anything else, open an issue at [github.com/uniplexed/neomillie](https://github.com/uniplexed/neomillie/issues) and
say which core, version, BIOS, game and settings.

How the cores are built is in [architecture.md](architecture.md).
