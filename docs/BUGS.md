# Archon Bugs

Bugs found in the original game. All addresses are for the original game and not for the source code in this project (the source code is relocatable, so the addresses are different).

The bugs are still in the source code unless noted. Most are marked with a `// BUG:` comment.

## Bugs you can see

### Both players are hit if they fire at the same time

If both players fire in exactly the same frame, both can take damage, no matter how far apart they are or which way they are facing. It only happens with icons that have long projectiles, like the Unicorn and Dragon.

A projectile starts right beside the icon that fired it, and a long one touches its own icon for the first frame. The VIC-II collision register (`$D01E`) tells us which sprites have hit something, but not what they hit. The code at `$9A27` registers a hit if your projectile and the opposing icon have both hit something. If both players fire at once, each projectile is touching its own icon, so both checks pass.

Tested with a Unicorn and Dragon at opposite ends of the arena, each with a strength of 18. Firing in the same frame left them with 7 and 11. Firing one frame apart did nothing.

### Blinking cursor in the light player strength bar

This is the BASIC cursor. The game calls the standard KERNAL interrupt at `$EA31`, which also blinks the cursor if it is turned on (`$CC` is `00`). The game never turns it off.

The battle arena uses screen memory at `$4400`, so the cursor character is written to the old screen at `$0400` and can't be seen. Color memory can't be moved though, so the cursor color still shows up. The cursor is in the first column, which is where the light strength bar is drawn.

It only happens sometimes as it depends on how the game was started. The cursor is off if the game is started using `RUN`. It was on in the snapshot that we used for the disassembly.

Enter `> cc 01` in the VICE monitor to get rid of it.

### The AI can lose a piece when it casts teleport

The AI sometimes teleports a piece from its back column to the same square on the other side of the board (flipped vertically). If one of its own pieces is already on that square, the piece being teleported disappears.

The AI is meant to check for this, but an `AND #$08` is missing at `$7871`, so the check never works. The move is then rejected, but the code at `$685D` still clears the square that the piece came from.

The lost piece keeps its strength, so the game thinks it is still alive. You can't win by killing all of the AI pieces after this happens. You can still win by occupying the magic squares.

This should be rare as the AI needs to have a piece in your back column. It was tested by moving an AI piece there using the monitor.

### The AI misjudges barriers

The AI checks for barriers before it moves or fires. There are two bugs in the check at `$A083`:

- There are three types of barriers and each one fades in and out at a different time. The AI uses the state of the first type for all of them.
- The high byte of the screen address is read from the wrong row. The AI looks at the wrong part of the screen for 4 of the 11 rows.

The AI will sometimes fire at or walk in to a solid barrier, or not fire when nothing is in the way.

## Bugs you probably won't notice

### The AI Unicorn can take a strange path

The AI uses a table of paths to walk around other pieces. One entry at `$7401` is `+17` instead of `-17`. The piece walks to a square below where it started and then back up to its destination. It still ends up in the right place.

It only affects the light AI, and only when a Unicorn moves 2 squares up and 2 squares right and most of the other paths are blocked. The Unicorn is the only walking piece that can move 4 squares.

### The AI can fire in the wrong direction

If the AI is almost on top of you and fires left or right, it fires away from you. The branches at `$9DB7` are the wrong way around. The icons need to be within about 8 pixels of each other, so it is hard to spot.

### Memory is overwritten when pieces walk on to the board

If an odd number of pieces walk on, the code writes one byte past the sprite positions, to `$BE3D`. This doesn't cause any issues in the original game. It is fixed in our source code as the code is relocatable and it could overwrite something important.

### One extra byte is cleared

The code at `$91E7` clears the memory used by two sprites, but clears one byte too many. It doesn't cause any issues.
