# Archon

![The board in the middle of a game. A water elemental has just been summoned and is flying in from the left.](resources/screenshots/water-elemental.png)

## Purpose

This project is the result of reverse engineering the iconic Commodore 64 game **Archon (c) 1983** by Free Fall Associates.

The reproduction code is intended to be a true replication of the source logic with the exception of original memory locations.

The code is fully relocatable and pays no heed to original memory locations. Original memory locations are provided as comments above each variable, constant or routine for reference.

Extensive comments have been provided to help understand the source code.

## Why?

Archon formed a large part of my childhood. I spent many hours playing Archon with my friends and the AI was way ahead of its time.

I was recently thinking about source code from games like Archon being lost forever and decided to do something about it.

It's likely no-one will ever see this code, but at least I can show my respect by faithfully replicating the source and making every effort to understand and document every byte.

Also, this is my first reverse engineering project and I wanted to spend time to develop standards and styles that can be carried over to other projects. I've refactored this code more than I can count, but I think the result was worth it.

## Additional Documentation

Additional documentation is provided in the following files:

- [CONVENTIONS.md](docs/CONVENTIONS.md) for the naming and layout conventions used in the source code.
- [TERMINOLOGY.md](docs/TERMINOLOGY.md) for a list of terms used within labels and source code comments.
- [INTERESTING.md](docs/INTERESTING.md) for interesting insights and functionality derived from the source code.
- [WORKINGS.md](docs/WORKINGS.md) for an overview of how the game works.
- [CHEATS.md](docs/CHEATS.md) for cheats that can be used with the original game.
- [BUGS.md](docs/BUGS.md) for bugs found in the original game.

## Screenshots

Taken in VICE from the program this source builds, while the computer played both sides.

![The title screen. Icons chase each other across the top, above the names of the authors.](resources/screenshots/title-screen.png)

![The board before the first move, with the options for the number of players and who goes first.](resources/screenshots/board-and-options.png)

![The Phoenix attacks by bursting into flames.](resources/screenshots/phoenix-attack.png)

![A fight in the battle arena. The bars at the sides show how much strength each icon has left, and the barriers change color and come and go.](resources/screenshots/battle-arena.png)

![The end of a game. The last dark icon is imprisoned, so the light side wins.](resources/screenshots/light-side-wins.png)

## Music and Sound

[resources/archon.sid](resources/archon.sid) contains the music and sound effects, exported from the game's own sound player and data. It can be played with any SID player, such as VICE's `vsid`. [resources/archon.songlengths](resources/archon.songlengths) contains the length of each song.

The music was written by Tommy V. Dunbar, who co-founded the band The Rubinoos. Paul Reiche III asked him for some "action" music. Dunbar wrote it on guitar and sent a cassette and the sheet music, which someone else then had to program. He tells the story, and plays his original recording, in [this interview](https://spelpappan.se/2014/01/ever-heard-the-original-recording-of-the-archon-theme/).

| Song | Sound |
| --- | --- |
| 1 | Title music |
| 2 | Game over music |
| 3, 4 | Light and dark strike hits its target |
| 5, 6 | Light and dark turn starts, or weapon is ready to fire again in the arena |
| 7 | Projectile fired |
| 8 | Knight or Goblin attacks |
| 9 | Phoenix attacks |
| 10 | Banshee attacks |
| 11 | Golem, Troll or Earth Elemental moves |
| 12 | Valkyrie, Djinni, Shapeshifter, Banshee, Air or Fire Elemental moves |
| 13 | Dragon or Water Elemental moves |
| 14 | Basilisk moves |
| 15 | Unicorn or Manticore moves |
| 16 | Wizard, Archer, Knight, Sorceress or Goblin moves |
| 17 | Phoenix moves |
| 18 | Teleport |

The movement sounds (11 to 17) loop for as long as the icon is moving.

## Development Environment

Source code was replicated within Visual Studio Code using the [KickAss (C64)](https://marketplace.visualstudio.com/items?itemName=CaptainJiNX.kickass-c64&ssr=false#review-details) extension.

## Build

Build `main.asm` using [Kick Assembler](http://theweb.dk/KickAssembler/Main.html#frontpage) V5.24 or later. Run the assembler from the root directory of the project as assets are imported relative to this directory.

Kick Assembler is just amazing. It is feature packed and bullet proof.

Archon uses the SID chip to generate random numbers, so sound emulation must be enabled when running the game in an emulator. The AI will hang if the SID always returns the same number.

## Source Version

The disassembly was made from a **cracked** single-file release of Archon, not from the original disk. The original disk loads with its own (slow) track loader. The cracked version replaces this with a packed PRG and its own unpacker (see [Entry Point](#entry-point)).

Thanks to Piergiorgio "Zibri" Zambrini for pointing this out. If you want to see how the original disk loads and how its copy protection works, read his write-up [A time travel to 1984](https://github.com/Zibri/A-Time-Travel-to-1984), in which he cracks the original disk.

The snapshot used was taken after the crack's loader had finished unpacking and the game had finished moving its resources into place. Neither the loader nor the original track loader is part of this project. What remains is the game code itself as Free Fall Associates wrote it, which was the goal: the main interest was understanding the game logic, and the AI in particular.

The crack left the text `MON$C` in memory at `$9FFB`, written over five bytes of the AI code. The AI still runs, but the number of tries isn't set before it picks a random move. 44 other copies of the game have the correct code there, so this source uses the correct code (see `ai.asm`). The rest of the code hasn't been compared with an uncracked copy.

## Entry Point

The cracked PRG file is compressed. Running it executes a small BASIC program (`1986 SYS2088`) that calls a loader. The loader moves the file to the top of memory, decompresses it to the final memory locations and then starts the game at `$6100`. [unp64](https://github.com/ricardoquesada/unp64) identifies the compressor as `Cobra`, a modified version of the MC-Cracken Compressor.

The loader is not included in the source code. The code starts at `$6100`, which is the `entry` label in `main.asm`. The code from `$6100` to `$612B` is only run once. It sets the default game options, moves resources out of the graphics memory area (4400-4800 and 5000-6000) as this area is used for the screen and sprites, and configures the graphics and interrupts. The main game loop starts at `$612C`.

We used a snapshot with a breakpoint at `$6129` (after the resources are moved) so that everything is in the final memory location, and started the disassembly at `$6100`.
