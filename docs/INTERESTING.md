# Archon Interesting Discoveries

## Developer Characteristics

This section describes what the code shows about the way Archon was written. We can't know what the authors were thinking, so any reason given here is only a possibility.

### One value, many jobs

The same byte is often made to do several things. The best example is the player color. `$55` is light and `$AA` is dark. The value works as a flag, as `BPL` is light and `BMI` is dark. It is also valid character data, so writing it to the border characters changes the color of the board border to show whose turn it is. The AI uses it again to test if a piece is its own, with one `EOR` and one `AND` against the icon type.

The check for a win works in a similar way. Each occupied magic square adds `$40` for light or `$80` for dark using `ORA`. If the result is `$C0` then both players are on the squares and nobody has won. No counting or comparing of players is needed.

### Rules live in tables

There is very little code for individual icons. Strength, speed, damage, weapon, number of moves, sprites and sounds are all lists with one entry for each type of icon. A second set of lists holds the state of each piece on the board, and one list converts a piece to its icon type. This is why so much of the game can be changed by editing a few bytes (see the tables below).

The AI is built the same way. The value of each square, the routes around other pieces, and the distance to keep from each opponent are all tables.

### Swap the routine, don't test the state

The interrupt handler jumps through a pointer. The introduction, board and battle arena each have their own handler, and short animations replace the pointer with a small handler of their own. The main code then waits for a flag to say that the animation is done. The same pattern is used for the game states and the steps of the introduction.

The introduction takes this one step further and is run by the music. A command in the music data moves the animation to the next step, so the pictures stay in time with the sound without any timing code.

### The computer uses the same controls

The AI doesn't have its own code to move or attack. It makes a choice and passes it to the code that handles the joystick. One effect is that the AI has to follow the same movement rules as a human player.

### Store less, calculate the rest

Only 54 of the 64 bytes in each sprite are stored, and there are no left facing sprites at all as they are mirrored when copied. A music pattern that is used many times is stored once. The outro music is just the first and last pattern of the intro music. Voice 3 isn't needed for music during the game, so it plays silent noise that is read as a random number.

Temporary memory is shared as well. Addresses such as `$BF1A`, `$BF24` and `$BF30` are used for completely different things in different parts of the game.

### Start clean

Every game state starts from the same place. The stack is restored, the sound is turned off, and the screen, sprites and variables are all cleared. This means that the game can jump out of anything at any time, which is how `Q` can restart the game from nearly anywhere.

### Coding habits

- Most loops count down to zero and end with `BPL`, so the last item is handled first. In our source, around 80% of the loops that count with X or Y count down.
- Flags are normally tested by sign (`BPL` and `BMI`) and not by comparing with a value.
- The same question isn't always answered the same way. Some code tests if an icon is dark by comparing it with the first dark icon, and other code tests a single bit. This may be a sign that parts were written at different times or by different people, but it doesn't prove either.

### Traces of the work

- The phase counter has 8 steps but two of them are skipped by extra code. The colors for both are still in the table and still work (see [Game play](#game-play)). It looks like the game once had 8 phases.
- There is a check for whether the AI should cast the exchange spell. It contains a single `RTS`.
- The battle code calculates double the strength adjustment, and the adjustment plus one, and never uses either.
- The interrupt address is set up in an odd way. Half of it is set by a tiny routine at the very end of the program (`$BC8B`), followed by two `NOP` instructions. The game state pointers are also copied to memory before they are used. Both would make it easy to hook in test code without moving anything else, but we don't know if that is why they are there.

## Intro

- Press `Q` will jump straight to options settings (skips icon walk on).
- Press `F3`, `F5` - will jump straight to options settings and select that option.
- Press `F7` will immediately start the game with default options (2 player, light first).
- The intro has its own character set (although only half a set). It is used to draw the EA and Free fall logos.
- The music played during the intro has special commands that cause the intro to advance to a different state at certain points in the music (eg animate the logo or display chase scene etc).

## Sprites

- Sprites are smaller than usual - 54 bytes instead of 64. This is because only 54 bytes are needed to render a sprite big enough to fit within a square. It also uses less memory.
- There are a lot of sprites. Each icon has several animation frames for each direction, the attack weapon/projectile and the attack stance.
- Each icon is made up of 15 sprites (except shapeshifter). Each direction (east, north, south) comprises 4 sprites making up animation frames for walking/flying etc, and attack frames for north, south, east, north east and south east.
- Note that there are no sprites for west direction - the sprite copy algorithm takes a parameter that allows the sprite to be horizontally mirrored on copy, thus providing west direction sprites.
- The shapeshifter only uses 10 sprites as it doesn't need any sprites for a challenge battle.
- The "ARCHON" sprite at the top of the board during gameplay is dynamically created using the character set dot data for each letter. Change address `$9274` to any 6 letters to display any string you like and it'll be displayed at the top of the board.

## Game play

- Press `Q` will quit the current game and return back to the options setting.
- The number of moves of each icon is shown below (address `$8AC7`):
  ```
  UC, WZ, AR, GM, VK, DJ, PH, KN, BK, SR, MC, TL, SS, DG, BS, GB
  04, C3, 03, 03, 83, 84, 85, 03, 03, C3, 03, 03, 85, 84, 83, 03
  ```
  +$80 is added if icon can fly (ie jump over other icons); +$40 is added if icon can cast spells (if $C0 means can fly and cast).
  The addresses can be modified however it cannot be increased above 5 as it will cause a buffer overrun.
  Interestingly, you can add flying and spell casting to any character you want. So change a sworder to $C5 and all sworders can now move 5 squares, cast spells (although there is only one spell usage table) and fly.
- Icons regenerate 1 lost hit point per round when on strongest board color (eg light on white and dark on black).
- Icons on magic squares regenerate 1 lost hit point after each round.
- It looks like the game was initially designed to have two additional colors in the board phases, but logic was introduced to skip two of them (in brackets below)...
  ```
  BLACK, BLUE, (RED), PURPLE, GREEN, (YELLOW), CYAN, WHITE
  ```
  The additional colors can be enabled by writing a `$00` to addresses `$6599` and `$65D0`.
- You can draw a game if the last two icons challenge and both kill each other in battle.
- You can stalemate a game if both players have 2 or less icons and a challenge hasn't occurred within 12 rounds.
  This only works in a game against the AI. The counter is started by the AI code, so two human players can't stalemate.
- Address `$8AFF` contains each initial icon for light and dark players. The icons are ordered light row 1, light row 2, etc and then dark row 1, dark row 2. So is VALKYRIE, ARCHER, GOLEM, KNIGHT, UNICORN, KNIGHT etc.
The addresses use the icon offset. You can change these without any consequence. Eg modify so you have unicorns instead of Knights or 5 Golems.
  The icon offsets are defined below:
  ```
  UC, WZ, AR, GM, VK, DJ, PH, KN, BK, SR, MC, TL, SS, DG, BS, GB
  00, 01, 02, 03, 04, 05, 06, 07, 08, 09, 0A, 0B, 0C, 0D, 0E, 0F
  ```
- The outro music (music played after the game has finished) just plays the first and last pattern of the intro music.

## Battle Arena

- The initial strength of each icon is shown below (address `$8AB3`):
  ```
  UC, WZ, AR, GM, VK, DJ, PH, KN, BK, SR, MC, TL, SS, DG, BS, GB, AE, FE, EE, WE
  09, 0A, 05, 0F, 08, 0F, 0C, 05, 06, 0A, 08, 0E, 0A, 11, 08, 05, 0C, 0A, 11, 0E
  ```
  The addresses can be modified however values above $11 can cause display issues.
- The damage caused by each icon is shown below (address `$8A9F`):
  ```
  UC, WZ, AR, GM, VK, DJ, PH, KN, BK, SR, MC, TL, SS, DG, BS, GB, AE, FE, EE, WE
  07, 0A, 05, 0A, 07, 06, 02, 05, 09, 08, 04, 0A, 00, 0B, 01, 05, 05, 09, 09, 06
  ```
  $00 is for shapeshifter as it inherits opponent damage.
  The addresses can be modified without issue up to $FF.
- The speed of an icon's projectile is shown below (address `$8A8B`):
  ```
  UC, WZ, AR, GM, VK, DJ, PH, KN, BK, SR, MC, TL, SS, DG, BS, GB, AE, FE, EE, WE
  07, 05, 04, 03, 03, 05, 40, 20, 07, 06, 03, 03, 00, 04, 40, 20, 04, 05, 03, 03
  ```
  $20 is a non directional weapon; $40 is a transformative weapon (eg scream); $01-$07 is the speed of a projectile
  $00 is for shapeshifter as it inherits opponent speed.
  The addresses can be modified however high projectile speeds may skip too many pixels during each frame and the projectile could jump over the opponent.
  This is a fun table to play with. You can modify a knight for example by changing to $0F and now the knight can throw its sword really fast.
- The icon attack recovery speed is shown below (address `$8AD7`):
  ```
  UC, WZ, AR, GM, VK, DJ, PH, KN, BK, SR, MC, TL, SS, DG, BS, GB, AE, FE, EE, WE
  3C, 50, 50, 64, 50, 5A, 64, 28, 3C, 50, 50, 64, 00, 78, 64, 28, 46, 3C, 64, 64
  ```
  The speed is the count of jiffies (1/60th second) to wait before the icon can attack again.
  The value can be changed without issue, however the wait time should be longer than it takes to fire across the screen.
  Setting a Knight to 01 makes it a pretty tough opponent.
- Shapeshifters will assume the initial strength of the icon they are fighting. This means they don't really need to heal and have an advantage over pieces with damage. However, if a Shapeshifter challenges an elemental, the Shapeshifter will have a strength of 10, which is less than most elementals.
- Pieces will receive a negative strength adjustment when defending the caster magic square based on the number of spells already cast by the spell caster. The caster magic square is the square that the spell caster initially starts the game on. I think the idea here is that the spell caster weakens the square as they cast spells, making the square harder to defend.

## AI

- Spells are first tested in the following priority order at the start of each AI turn:
  1. Imprison:
  2. Shift Time:
  3. Summon Elemental:
  4. Teleport:
  5. Exchange: AI never selects exchange spell.
  6. Revive:
    Dark: The spell caster must be next to an empty dark square (or varying square in the dark half of the phase cycle) and Dragon or Shapeshifter have been killed (Dragon has priority over Shapeshifter).
    Light: The spell caster must be next to an empty light square (or varying square in the light half of the phase cycle) and Djinni or Phoenix have been killed (Djinni has priority over Phoenix).
  7. Heal:
- The AI tries to occupy squares on the board based on a preference array stored at `$721F`. The higher the number, the more desirable the location. The table prefers occupation of the magic squares (caster squares have highest desirability) and then the middle area of the board. 
- AI first calculates a defend score that is then adjusted by a challenge score. The play with the highest score is then selected. Adjusting `$6EBD` to a lower value will tune the AI to prefer defense over offense. A higher value will increase AI aggression.
- If your spell caster isn't on a magic square, it is the first target that the AI looks at for the imprison, summon elemental and teleport spells. Keep it on a magic square.
- The AI waits longer before each attack in battle if it has more pieces than you. It reacts faster if you are fighting for a magic square.
- The AI only checks for barriers if it fires straight up, down, left or right. It doesn't check when firing diagonally, so you can hide behind a barrier.
- The AI tries to dodge when you fire, except for the Phoenix which attacks instead.
- The name of the spell cast by the AI is displayed for a slightly different time for each spell. The wait time isn't set, so it uses whatever was left over from displaying the text. A longer name is displayed for longer.

## Notes

The following acronyms are used in the above tables:
 - UN=Unicorn, WZ=Wizard, AR=Archer, GM=Golem, VK=Valkyrie, DJ=Djinni, PH=Phoenix, KN=Knight, BK=Basilisk, SR=Sorceress, MC=Manticore, TL=Troll, SS=Shapeshifter, DG=Dragon, BS=Banshee, GB=Goblin, AE=Air Elemental, FE=Fire Elemental, EE=Earth Elemental, WE=Water Elemental
