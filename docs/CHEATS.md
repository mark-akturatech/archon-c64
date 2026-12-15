# Archon Cheats

All addresses are for the original game and not for the source code in this project (the source code is relocatable, so the addresses are different). Each cheat was tested using VICE.

To use a cheat, load the game, open the VICE monitor (`ALT+H`) and enter `> address value`. For example, `> 8ad7 01 01 01` writes `$01` to `$8AD7`, `$8AD8` and `$8AD9`. Enter `x` to return to the game.

The cheats apply to both players unless noted.

## Board

| Cheat | Address | Change to | Original |
| --- | --- | --- | --- |
| Spells can be cast any number of times (player) | `$6813` | `FD` | `FE` |
| Spells can be cast any number of times (AI) | `$7A07` | `FD` | `FE` |
| Get all spells back (light) | `$BEFA` | `FD FD FD FD FD FD FD` | |
| Get all spells back (dark) | `$BF01` | `FD FD FD FD FD FD FD` | |
| Release imprisoned light piece | `$BD24` | `FF` | |
| Release imprisoned dark piece | `$BD25` | `FF` | |
| Stop the board color from changing | `$8155` | `EA EA EA` | `20 78 65` |

The board color can be set using `$BF40` before stopping it from changing. `00` is black, `0E` is white. The values in between are `02`, `06`, `08` and `0C`.

The player controlled by the AI can be changed at any time during a game using `$BCC0`. `00` is no AI, `55` is light and `AA` is dark.

## Battle Arena

| Cheat | Address | Change to | Original |
| --- | --- | --- | --- |
| Attacks don't cause any damage | `$9A50` | `E9 00 EA` | `FD 07 BD` |
| Winner doesn't lose any strength | `$7E68` | `4C 7C 7E` | `B0 12 48` |
| Walk through all barriers | `$94B3` | `A9 00 EA` | `BD F8 BC` |
| Weapons recharge instantly | `$8AD7` | `01` (20 times) | see below |
| Golem, Troll and Earth Elemental move at full speed | `$7C29` | `00` | `40` |

Note that a battle can't end if attacks don't cause any damage.

## Icons

The following tables contain a value for each type of icon. See [INTERESTING.md](INTERESTING.md) for the original values and limits.

| Table | Address |
| --- | --- |
| Projectile speed | `$8A8B` |
| Damage | `$8A9F` |
| Strength (change before starting a game) | `$8AB3` |
| Number of moves | `$8AC7` |
| Recharge time | `$8AD7` |

Add the following to the address of the table:

```
UC, WZ, AR, GM, VK, DJ, PH, KN, BK, SR, MC, TL, SS, DG, BS, GB, AE, FE, EE, WE
00, 01, 02, 03, 04, 05, 06, 07, 08, 09, 0A, 0B, 0C, 0D, 0E, 0F, 10, 11, 12, 13
```

For example, `> 8aa6 22` changes the damage of a Knight (`$8A9F` + `$07`) to `$22`, which will kill anything with a single hit.

## Pieces

Each piece on the board has an ID. The pieces are numbered from the starting positions:

```
Light                        Dark
00 Valkyrie   01 Archer      12 Manticore  13 Banshee
02 Golem      03 Knight      14 Goblin     15 Troll
04 Unicorn    05 Knight      16 Goblin     17 Basilisk
06 Djinni     07 Knight      18 Goblin     19 Shapeshifter
08 Wizard     09 Knight      1A Goblin     1B Sorceress
0A Phoenix    0B Knight      1C Goblin     1D Dragon
0C Unicorn    0D Knight      1E Goblin     1F Basilisk
0E Golem      0F Knight      20 Goblin     21 Troll
10 Valkyrie   11 Archer      22 Manticore  23 Banshee
```

### Change the strength of a piece

Add the piece ID to `$BDFD` and write the new strength. For example, `> be05 11` sets the strength of the Wizard (`$BDFD` + `$08`) to `$11`.

### Revive a piece

1. Set the strength of the piece as above.
2. Find an empty square. The board starts at `$BD7C` and contains a byte for each square (9 for each row, starting from the top left). Empty squares contain `80`.
3. Write the piece ID to the square.

For example, `> be17 05` and then `> bd7c 1a` revives a Goblin and places it in the top left corner. The piece is displayed the next time that the board is drawn.

### Win the game

Set the strength of all of the opposing pieces to `00`. The game ends at the start of the next turn.

- Dark pieces: `> be0f 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00`
- Light pieces: `> bdfd 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00`
