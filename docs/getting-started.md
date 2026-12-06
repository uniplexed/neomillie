# Getting started: from an empty SD card to a cartridge game

This is the whole path for someone who has the Pocket and nothing else. NeoMillie ships no games and no BIOS. You
bring those, and this page says what shape they need to be in. For discs, see the [manual](manual.md#disc-images).

## 1. Install the core

1. Download `uniplexed.NeoMillie_<version>.zip` from [Releases](https://github.com/uniplexed/neomillie/releases).
2. Unzip it to the root of the SD card, merging folders.

The zip puts one JSON file per supported game in `Assets/ng/uniplexed.NeoMillie/`. Those files are the game list the
Pocket shows. You do not generate them: they come built from MiSTer's `romsets.xml`. Each one names the folder its game
expects and the files in it.

## 2. Add the BIOS files

Put these in `Assets/ng/common/` (create the folder if it is not there):

| File | What it is |
|---|---|
| `uni-bios_4_0.rom` | The UniBIOS 4.0 |
| `000-lo.lo` | The LO ROM |
| `sfix.sfix` | The BIOS's text layer |

## 3. Add a game

The core reads a game as a folder of decrypted ROM files in the Darksoft layout. The folder goes in
`Assets/ng/common/`, and its name is the game's short name, for example `mslug` for Metal Slug. The files have no
extension:

    Assets/ng/common/
        uni-bios_4_0.rom
        000-lo.lo
        sfix.sfix
        mslug/
            prom  srom  m1rom  vroma0  crom0

Games with a second program ROM also have `prom1`. Garou, The King of Fighters 2003 and Metal Slug 3 are some of
them.

To find the folder name for a game:

1. Open its JSON in `Assets/ng/uniplexed.NeoMillie/` in a text editor. Clone sets (other releases, bootlegs and hacks)
   are in `_alternatives/` inside it.
2. `data_path` is the folder name. `data_slots` lists the files that folder needs.

The core does not read MAME zips or `.neo` files, and there is no converter. Many later games are encrypted in MAME's
sets, and the files here must already be decrypted, as Darksoft sets are.

If you already use the Neo Geo Overdrive core, its BIOS files and game folders work here as they are.

## 4. Show only the games you have

The list holds every supported game, with or without its folder. To trim it to your card, run the script the zip leaves
at the card's root. It needs Python 3.8 or newer (on Windows the command may be `py`). From the card's root:

    python uniplexed-NeoMillie-games.py

It moves the JSON of each game with a missing file to `uniplexed-NeoMillie-hidden/` and prints how many games are left.
Run it again after adding games, and after unzipping a new version of the core, which brings the full list back. It also moves a clone set's memory card saved by 0.6.1 or earlier into
`_alternatives/`, where the Pocket now looks for it.
`--all` shows every game again.

## 5. Play

On the Pocket open openFPGA, then Neo Geo, and pick a game. If it stops with an error naming a slot, a file is missing
from the game's folder. `PROG` is `prom`, `PROG1` is `prom1`, `SROM` is `srom`, `MROM` is `m1rom`, `VROM` is `vroma0` and
`CROM` is `crom0`.

## If you want the game list without the zip

Most people can skip this. The JSON files come from `tools/make_game_jsons.py`, which reads the `romsets.xml` of the
`upstream/NeoGeo_MiSTer` submodule. `tools/package.py` normally calls it, but it also needs a built bitstream. To write
only the JSON files, from the repository root:

    git submodule update --init upstream/NeoGeo_MiSTer
    python -c "import sys, pathlib; sys.path.insert(0, 'tools'); from make_game_jsons import json_files; d = pathlib.Path('games'); d.mkdir(exist_ok=True); [((d / n).parent.mkdir(exist_ok=True), (d / n).write_bytes(b)) for n, b in json_files()]"

That writes 266 files to `games/`, 86 of them clone sets in `games/_alternatives/`; copy all of it to
`Assets/ng/uniplexed.NeoMillie/`. No ROM is read or needed. The sets the
XML describes as MAME file lists are left out, because the slots cannot load them.

## More

- [Manual](manual.md#cartridge-games): every file, the menus, saves and problems.
- [Compatibility](compatibility.md): the games and BIOS files tried on a Pocket.
