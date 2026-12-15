# Changelog

The 0.6.3 changes are in the [README](../README.md#what-is-new-in-063).

## What is new in 0.6.2

| Core | New | What it does |
|---|---|---|
| Both | Compressed games | The cartridge core takes `.mlz` files and the CD core `.mlcd` discs; see [Compressed games](../README.md#compressed-games-with-millielz) |
| Both | Autofire | L or R can be a turbo key: while it is held, A to D repeat 10, 15 or 30 times a second |
| Cartridge | One file per game | A game can be a single `.neo` or `.mlz` file, with a loading bar while the core reads it |
| Cartridge | One game list | Clone sets are in the main list again, and the `_alternatives` folder is gone |

Save states made with 0.6.1 do not load in 0.6.2. Saves made inside a game, on the memory card, are not affected.

## What is new in 0.6.1

### In both cores

| New | What it does |
|---|---|
| Save states | The Pocket's own Save State and Load State work in both cores. The CD core's state is about 7 MB and takes about 30 seconds |
| CPU Overclock | The 68K Clock item has this name now. It takes the place of the Neo Geo Overdrive core's CPU overclock |
| Region | Restarts the core when it changes, in both cores |
| BIOS from the menu | A BIOS picked in Core Settings stays picked; the cartridge core takes `sp-s2.sp1` and `neo-epo.sp1`, the CD core `top-sp1.bin` and `neocd.bin` |
| Sound chip | jotego's reset timing for the YM2610 (jt12 `aad286d`) |

### In the CD core

| New | What it does |
|---|---|
| Fast Loading (beta) | CD Turbo 4x is on by default and has this name now. Turn it off to load as the original console does |
| Lid Open | The console's lid, for changing discs with a game running |
| Disc first | The Disc entry is first in Core Settings, and a save state takes the game's name |

## What is new in 0.6.0

The two cores now share one version number and one release.

### In both cores

| New | What it does |
|---|---|
| CPU Overclock | Runs the console's main processor at 12 MHz as the original, or at 16 or 24 MHz. Scenes that slow down on a real console slow down less. It takes the place of the Neo Geo Overdrive core's CPU overclock (24 MHz there); here 12 MHz is the default. Called 68K Clock in 0.6.0 |
| L/R Buttons | L and R press A+B and C+D, and either one can press A+B+C instead |
| Screen X Position, Screen Y Position | Move the picture up to 32 pixels sideways and 16 lines up or down |
| Stereo Mix | Blends the left and right channels by 25%, 50% or all the way to mono |
| Mute | Silences any of the sound chip's sources: FM, the two kinds of samples and the square wave channels |
| ADPCM-A Channel | Mutes one of the six sample channels, or plays one alone |
| Sound chip | jotego's current YM2610: corrected CSM timing, timer flags and SSG-EG release |
| Menu | The items come in the same order on both cores: system, video, audio, controls |
| Manual | A user manual in English, Spanish, French, German, Italian and Japanese, with a picture of each menu |

### In the cartridge core

| New | What it does |
|---|---|
| MVS DIP | The arcade board's switches: the settings menu, free play and freeze |
| Region | Japan, USA or Europe, through the UniBIOS |
| Memory Card Unplugged | Makes the console see no memory card |
| Games with the SMA chip | A timing fix in the chip's bank switch, which The King of Fighters '99, Garou, Metal Slug 3 and The King of Fighters 2000 use. Metal Slug 3 was played on a Pocket with it |
| Load Game | The entry that picks a game now has that name in the Pocket's menu, where it read Load Game JSON Setup |

### In the CD core

| New | What it does |
|---|---|
| Fast Loading (beta) | Reads the disc's data at four times single speed, with CD/CDZ on or off. On by default from 0.6.1; turn it off to load as the original console does. The disc's music still plays at normal speed. Called CD Turbo 4x in 0.6.0 |
| Read ahead | The core keeps five sectors read ahead of the drive, in a six-sector buffer, so a slow read of the SD card is felt less often |
| PAL Output | The 50 Hz picture, which only the cartridge core had |
| Sample uploads | A game that copies sounds to the sample memory with the screen off, as Fatal Fury 3 does after "Fight", now takes the time the console's own processor would: 47 frames at 12 MHz, measured on a Pocket, where 0.5.3 took 51 |

Seven loads of The King of Fighters '99 added up, timed by the core on one Pocket:

| CD/CDZ | Fast Loading | CPU Overclock | Seven loads |
|---|---|---|---|
| Off | Off | 12 MHz | 66.3 s |
| On | Off | 12 MHz | 38.4 s |
| On | On | 12 MHz | 27.8 s |
| On | On | 24 MHz | 23.6 s |

## Disc converter

The NeoMillieCD Converter turns a disc in another format into the one CUE and one BIN the core reads. Besides the
Python script it now has a window, built for Windows x64, macOS on Apple Silicon and Linux x64. It reads a CUE with BIN, ISO, WAV,
big-endian or compressed audio, and CloneCD, Alcohol 120%, Nero, DiscJuggler and CHD images, one disc or a whole folder at
a time. A failed or cancelled disc leaves nothing behind, and a disc already converted is skipped unless you ask to
overwrite it.

The window programs are PyInstaller builds that carry their own Python, Tcl/Tk and libraries, so you install nothing.
That makes each zip 7 to 9 MB. The licences are in each zip, in `THIRD-PARTY-LICENSES.txt`.

![The NeoMillieCD Converter converting a folder of discs](img/converter-step4-converting.png)

## Earlier versions

- NeoMillieCD 0.5.3 stopped holding a sector back while the decoder's interrupt was masked, which a real console does not
  do. The 68000's work RAM starts as 0xAA, as on MiSTer, and the memory card is written on Reset Core as well as on Quit.
- NeoMillieCD 0.5.2 fixed memory card saves, which 0.5.0 and 0.5.1 did not write to the SD card. Saves made on those two
  versions cannot be recovered.
- NeoMillieCD 0.5.1 brought the two automatic modes: CD/CDZ picks the console and its speed, and the UniBIOS follows.
- NeoMillie 0.5.1 gave the cartridge core a new memory layout. On Metal Slug X the 68000 loses 0.000% of its clocks waiting
  for memory. Saves are written on Reset Core as well as on Quit.

