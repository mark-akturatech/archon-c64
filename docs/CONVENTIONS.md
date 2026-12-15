# Archon Conventions

## Labels

### Variable Labels

Variable labels will be prefixed with the following:
- `data__` : Calculated or derived results or data stored for use later.
- `flag__` : Used to specifically for conditional logic.
- `ptr__` : Pointer to a memory address location.
- `idx__` : Index to an item within a block of memory (or array).
- `cnt__` : A value that is incremented within a loop. Typically from 0. Is different to idx__ as an index is used to reference memory where a counter is used to perform operations a specific number of times.
- `temp__` : Value stored specifically so that it can be retrieved later after some interim operations. Temp data will not be used outside of the routine that stored it.
- `txt__`: Pointer to the start memory location of a string of text.
- `snd__`: Pointer to the start memory location containing a sound pattern (string of notes and sound commands).
- `param__`: The memory address is a parameter used to configure a subroutine.

Labels may also contain the following:
- `_list` : The label is followed by two or more related items. For example, a list of colors or positions.
- `_fn` : may be used with the ptr__ prefix to denote a pointer to a routine (function)/code.
- `_ctl` : may be used with a flag__ prefix to denote that the flag could contain multiple values and will be used to control how the code will run (eg flag may contain an enum constant to increment a row, or a column or both).
- `_curr` : typically used with a data__ prefix to denote a variable that holds the current value of a calculation, loop or repeated logic (eg current color when rendering a string)

### Code Labels

Labels used to identify code addresses will be named to appropriately describe the functionality of the proceeding code.

Multi-labels will be used specifically for the following:
- !skip : logic is being skipped as part of a condition check
- !loop : looping logic
- !next : breaking out of a loop
- !return : exiting from a subroutine
Double or more jumps (eg jmp !loop++) will not be used.

For readability, code labels within a subroutine that are not intended to be called externally to the subroutine will be treated as multi-labels (use multilabel identifier).

### Constants

Constant labels will use all caps.

IO and kernel address constants are named using labels defined in `Mapping the Commodore 64` book by Sheldon Leemon.

## Files

Each file will implement a separate namespace.

Code and labels that are not used outside of the file will be wrapped in a private namespace within the file.

## Multiple Use Memory

The source uses some temporary memory addresses for multiple different purposes. For example `$BF24` may store the current color phase, a sprite animation frame or a sprite x position offset.

To simplify code readability, we do not reuse temporary memory addresses for more than one purpose.

## Magic Numbers

Where relevant, all magic numbers will be replaced with a descriptive constant.
