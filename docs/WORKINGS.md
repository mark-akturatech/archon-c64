# How Archon Works

## Introduction

This document provides an overview of how the game works and where to find the code. See the source code comments for more detail.

| File | Contents |
| --- | --- |
| `main.asm` | Entry point, main game loop, graphics setup and interrupt handling |
| `src/common.asm` | Sprites, music, keyboard and timing routines used everywhere |
| `src/intro.asm` | Title screen |
| `src/board_walk.asm` | Animation of the icons walking on to the board |
| `src/game.asm` | Turns, joystick input, moving icons, phases and win conditions |
| `src/board.asm` | Draws the board, messages and icon sounds |
| `src/magic.asm` | Spells |
| `src/challenge.asm` | Battle arena |
| `src/ai.asm` | Computer player |
| `src/resources.asm` | Graphics, text, music and sound effects |

A few things are used throughout the source:

- The main code sets up the screen and then waits. A raster interrupt occurs each time the screen is drawn, and this interrupt plays sounds, reads the joystick and moves the sprites.
- Players are stored as a color. `$55` is light and `$AA` is dark. The same value is used as a flag (`BPL` is light, `BMI` is dark) and as the character data that colors the border of the board. `$00` is used if there is no AI player.
- There are 36 pieces on the board, but only 16 types of icon. Each piece has an ID that depends on the starting position. `data__piece_icon_offset_list` converts the piece ID to an icon type, and the icon type is used to look up the strength, speed, weapon, sprites and so on.

## Common Utilities

### Copy sprite

Only 54 of the 64 bytes in each sprite are stored, as an icon isn't as tall as a full sprite. The frames for facing left aren't stored at all. `add_sprite_set_to_graphics` copies all of the frames needed for an icon in to graphics memory when the icon is picked up, and mirrors the right facing frames to create the left facing frames. Icons are animated by changing the sprite pointer.

There is room for four sets of sprites: an icon for each player (24 frames each) and a weapon for each player (7 frames each).

### Play sound

See [Sound](#sound).

### Check key

`check_option_keypress` handles `F3`, `F5` and `F7` on the options page. `check_stop_keypress` handles `RUN/STOP` (skips the introduction) and `Q` (restarts the game at the options page). `Q` works nearly everywhere as it is also checked while the game is waiting.

### Wait

`wait_for_jiffy` waits for a number of jiffies (1/60th of a second). `wait_for_key_or_task_completion` and `game.wait_for_state_change` wait until the interrupt handler sets `flag__cancel_interrupt_state`. The interrupt does this when an animation has finished or a square has been selected.

## Title Screen

The music data contains a special command (`$FD`) that moves the introduction to the next state. This keeps the animations in time with the music. The states are:

1. Scroll the Archon and Free Fall logos up the screen.
2. Draw the Free Fall logo using characters and start cycling the colors of the Archon logo.
3. Show the authors.
4. Bounce the Archon logo around the screen.
5. Show the icons chasing each other.
6. End the introduction.

The icons then walk (or fly) on to the board and the options are displayed. If nobody selects an option, the countdown timer expires and the computer plays a game against itself.

## Game Loop

`main.game_state_loop` is called at the start of the introduction, the options page and the game. It restores the stack, turns off the sound, clears the screen and clears all of the variables. The game can therefore jump back here from anywhere (eg when `Q` is pressed).

There are three interrupt handlers: introduction, board and battle arena. `main.ptr__raster_interrupt_fn` points to the one that is currently used, and it is replaced by smaller handlers for short animations.

Each turn (`game.entry`) does the following:

1. Draw the board.
2. Check if the game has been won. A player wins by occupying all five magic squares, by killing all of the opposing pieces, or if the only piece that the opponent has left is imprisoned.
3. After both players have had a turn, change the phase and heal the pieces. See [Board](#board). The game also ends in a stalemate here if no battles have occurred for 12 rounds once both players have less than 3 pieces (this is only checked if the AI is playing).
4. Wait for the player (or AI) to select a piece.
5. Wait for the player (or AI) to select a destination, or a spell.
6. Start a challenge if the destination contains an opposing piece.

## Graphics

The graphics live in the VIC memory bank at `$4000`:

| Address | Contents |
| --- | --- |
| `$4000` | Introduction characters (only half a set, as the screen uses the other half) |
| `$4400` | Screen |
| `$4800` | Board characters and icons |
| `$5000` | Sprites |
| `$6000` | Battle arena characters |

The icons on the board are characters and not sprites, as 36 icons would need too many sprites. Each square is 3 characters wide and 2 characters high. When a piece is picked up, it is removed from the board and replaced with a sprite, and is added back to the board when it arrives.

The flashing magic squares use a single sprite. It is moved to a different magic square each time.

## Sound

Each player has their own sound channel (voice 1 for light and voice 2 for dark). Voice 3 is only used for music. During the game, voice 3 plays silent noise which is read by the AI and the battle arena to generate random numbers.

Sounds and music are stored as patterns. A pattern is a list of notes and commands, such as to set the length of the notes. Music is a list of patterns for each voice. A pattern that is used many times is only stored once.

## Board

The occupancy of the board is an array of 81 bytes. Each byte contains the ID of the piece on the square or `$80` if empty. A second array contains the square colors: always dark, always light or varying.

The color of the varying squares depends on the phase. The phase is a counter that moves between `$00` (black) and `$0E` (white), and reverses direction at each end. It skips `$04` and `$0A`, which leaves 6 colors. The square color changes the strength of the pieces in a battle.

Pieces are healed as follows:
- All light pieces gain 1 strength when the board turns white. All dark pieces gain 1 strength when the board turns black.
- Pieces on magic squares gain 1 strength every round.

An imprisoned piece is released when the board reaches the strongest color for the piece.

### Moving

Some icons fly and some walk. A flying icon can move to any square in range. A walking icon must move one square at a time and can't pass through other pieces. Spell casters teleport. The number of moves and the type of movement is stored for each icon in `data__icon_num_moves_list`.

The joystick sets a number of pixels to move and the interrupt moves the sprite one pixel at a time until it reaches the next square. The game checks that a move is allowed before it starts.

### Magic

A spell is cast by selecting the spell caster twice. Each spell can be used once by each player. There is a routine for each spell, however the player has to select something for nearly all of them, such as the piece to heal or a destination for a teleport. These selections all use `spell_select_destination`. The type of selection is passed as an action, and the action determines which squares are allowed.

Spells can't be cast on a piece that is standing on one.

## Battle

Both icons are first slid from the square to either side of the screen. The strength of each icon is adjusted by the color of the square:
- A light piece gains 0 on a black square, up to 7 on a white square.
- A dark piece gains 7 on a black square, down to 0 on a white square.
- A piece defending the home square of its spell caster loses 1 for each spell that has been cast.

The Shapeshifter copies the type and initial strength of the opponent.

The arena then contains up to four moving sprites: two icons and two weapons. The interrupt handler does the following on each update:

1. Check if any of the sprites are touching each other or a barrier.
2. Reduce the strength of an icon if hit by a weapon. The battle ends if the strength reaches zero.
3. Change the state of the barriers every 4 seconds or so. There are three types of barrier and each is in a different state. Barriers disappear, slow down anything moving through them, or block everything.
4. Move each weapon.
5. Move each icon, or start an attack if the fire button is pressed.

There are three types of weapon. Projectiles fly across the screen. Swords and clubs are only displayed next to the icon for a short time. The Phoenix and Banshee turn themselves in to a weapon and harm anything that they touch. After attacking, each icon needs to wait for the weapon to recharge.

The winner keeps the strength that is left (but no more than it had before the battle) and slides back to the board. It is possible for both icons to be killed.

## AI

The AI replaces the joystick. It picks a piece, a destination, a spell or a direction, and the same code is then used to move and attack as for a human player.

### Board

`ai.calculate_move` is called once at the start of each AI turn. It only looks at the current turn and doesn't consider what the opponent may do next.

Spells are checked first. If a spell isn't selected, then each AI piece is given a score for staying where it is. Every square that each piece can reach is then scored, and the score for staying is subtracted. The move with the highest result is used. One is picked at random if there are many moves with the same score.

The score of a square is made up from the following:

- **Position**: A table contains the value of each square. The magic squares are worth the most, then the middle of the board.
- **Color**: 0 to 7 depending on how well the current color suits the AI.
- **Opponent**: If the square is occupied, the strength that the opponent has lost in earlier battles less the strength that the AI piece has lost. The AI therefore prefers to attack injured pieces. 3 is then subtracted to make the AI less likely to attack.
- **Home square**: The home square of a spell caster is easier to attack, and not as good to defend, after spells have been cast.
- **Magic square**: 6 is added if either player already occupies four of the magic squares. This is used to win the game or stop the opponent from winning.
- **End game**: Once either player has less than 5 pieces, strong pieces prefer to attack weak pieces, and the AI gets more aggressive the further it is ahead.

A walking piece needs to have a clear path. Up to three routes are tested for each destination. They are stored in a table as a list of offsets from the current square.

### Magic

The AI checks each of its unused spells in the following order and casts the first one that is worthwhile:

1. **Imprison**: Used on the opposing spell caster if not standing on a magic square. It can also be used on a strong piece on the AI side of the board or, at random, on one of the two strongest opposing pieces. The AI checks the phase to make sure that the piece won't be released straight away.
2. **Shift time**: Used when the phase is about to move in the wrong direction, or to change how long a piece is imprisoned.
3. **Summon elemental**: Used to attack the same pieces as the imprison spell.
4. **Teleport**: If the opposing spell caster isn't on a magic square, a piece from the back column is teleported to attack it. Otherwise, at random, a piece on the back column is used to attack a piece on the other side of the board.
5. **Exchange**: Never used.
6. **Revive**: Used to bring back one of the two strongest pieces (Djinni and Phoenix for light, Dragon and Shapeshifter for dark) if there is an empty square of the right color next to the spell caster.
7. **Heal**: Used if the spell caster or one of the strongest pieces has less than 6 strength.

Note that the first four spells will nearly always be used on an opposing spell caster that is not standing on a magic square.

### Battle

`ai.move_challenge_icon` is called on each interrupt instead of reading the joystick. Once the AI has decided to move, it moves 8 pixels before selecting another move. The AI does the following:

1. If touching a solid barrier, move in a random direction.
2. If the weapon is recharging, dodge and keep a safe distance.
3. If the opponent is in range and lined up horizontally, vertically or diagonally, then attack.
4. If the opponent has a weapon in the air, dodge it.
5. Otherwise, move closer or line up the next attack. An icon with a sword or club approaches an opponent that can shoot from an angle.

If the selected move is blocked then the AI continues in the last direction or picks a random direction.

There are three tables that control the strategy: the distance to attack from for each icon, the distance to keep from each type of opponent, and the size of the area to dodge for each type of opponent.

The AI also waits before each attack. The wait is longer if the AI has more pieces than the opponent, and shorter if fighting for a magic square. The Phoenix and Banshee never wait.
