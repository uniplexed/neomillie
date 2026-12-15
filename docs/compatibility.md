# Compatibility

## What has been tested

All on one Pocket. "Build" is the version a row was run on.

### Discs

All with `uni-bioscd.rom`.

| Disc | Setting | Result | Build |
|---|---|---|---|
| The King of Fighters '95 | CD/CDZ on | Plays with music | 0.4.1 |
| The King of Fighters '97 | CD/CDZ on | A fight reached, music fine | 0.5.1 |
| The King of Fighters '97 | CD/CDZ off | A fight reached | 0.5.1 |
| The King of Fighters '98 | CD/CDZ on | Plays, sounds fine | 0.5.1 |
| The King of Fighters '99 | CD/CDZ on and off, Fast Loading on and off, 12, 16 and 24 MHz | Plays in every combination tried | 0.6.0 test build |
| Metal Slug | CD/CDZ off | Works | 0.4.0 |
| Metal Slug 2 | CD/CDZ on | Plays, sounds fine. Slower under heavy load than on the cartridge core | 0.5.1 |
| Samurai Shodown RPG | CD/CDZ on and off | Loads on the first Start Game, up to the fight after choosing a character | 0.5.1 |
| Samurai Shodown IV | CD/CDZ on | Plays, sounds fine | 0.5.1 |
| Last Blade 2 | CD/CDZ off | Works | 0.5.0 |
| Art of Fighting | CD/CDZ on | Plays, sounds fine | 0.5.1 |
| Twinkle Star Sprites | CD/CDZ on | Plays, sounds fine | 0.5.1 |
| Aero Fighters 3 | CD/CDZ on | Plays, sounds fine | 0.5.1 |
| Pulstar | CD/CDZ on | Works | 0.5.1 |
| Fatal Fury 3 | CD/CDZ on, Fast Loading on, 12 and 24 MHz | Works. Its black screens after "Fight" are the game's own, as the [manual](manual.md#things-a-game-does-that-look-like-faults) explains | 0.6.0 test build |

Metal Slug and Metal Slug 2 feel slower on CD than on the cartridge core, and their music and sound differ slightly.

### Cartridge games

Metal Slug (all of level 1), Metal Slug 3 (memory card save and read-back after a power cycle, in MVS and AES modes), Metal
Slug X (first mission), The King of Fighters '98, The King of Fighters 2003, Garou, SVC Chaos, Samurai Shodown V (one
fight), Samurai Shodown V Special (two fights), The Super Spy and Art of Fighting (jukebox with stereo). Also changing
AES/MVS both ways with a game running, PAL on and off, the second player's coin and Reset Core.

On a test build of 0.6.0, with the CPU Overclock at 24 MHz: Metal Slug 2, Metal Slug 3, Metal Slug X, The King of Fighters
'94, Fatal Fury 3 and Samurai Shodown V Special, with no fault in the picture reported.

Every run is in [hw-tests.md](hw-tests.md), the log of hardware tests. Known issues are in the [README](../README.md).

With 0.6.2, from `.mlz` files: Puzzle De Pon, NAM-1975, The King of Fighters '98, The King of Fighters '99 and Metal Slug
5. Pulstar also runs from an `.mlcd` disc on the CD core, with save states and with Fast Loading on and off.

### 0.6.3

- Cartridge core, `.neo` files from other tools: eight made by lithogen 0.1.0 from MAME sets (Metal Slug, NAM-1975, The
  King of Fighters '97 and '99, Garou, Metal Slug 5, SVC Chaos, Puzzle De Pon! R!) and three from a Geolith set (The
  King of Fighters 2000, Metal Slug 3, Ghost Pilots). Each one runs, taking its settings from the file's header.
- Cartridge core, changing games from the menu: between `.mlz`, `.neo` and Darksoft games in any order, also right after a
  memory card save (once that change stopped at 15 %, a known issue in the [README](../README.md)).
- Both cores: a save state of 2020 Super Baseball made with 0.6.2 loads in 0.6.3.
- CD core: every disc of the test set runs with Fast Loading on, and the disc's music plays with Fast Loading off.

### BIOS for the cartridge core

| File | State |
|---|---|
| `uni-bios_4_0.rom` | The supported one. Every test above |
| `sp-s2.sp1` | Can be picked in the menu, with AES/MVS on. Starts a game; nothing more tested |
| `neo-epo.sp1` | Can be picked in the menu, with AES/MVS off. Starts a game; nothing more tested |

With an original BIOS, Region does nothing: such a BIOS has its region built in. A BIOS picked in the menu stays picked until Reset All to Defaults, which brings the UniBIOS back once you Quit and open the core again.

### BIOS for the CD core

| File | State |
|---|---|
| `uni-bioscd.rom` | The supported one. Every test above |
| `top-sp1.bin` | Can be picked in the menu. Works with CD/CDZ off. With CD/CDZ on it sees the tray as open |
| `front-sp1.bin` | Can be picked in the menu. Loads Metal Slug |
| `neocd.bin` | Boots, then stops at its disc protection check on protected discs: the drive does not answer the command that check needs |
