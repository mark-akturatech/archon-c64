.filenamespace ai
//---------------------------------------------------------------------------------------------------------------------
// Code and assets used for AI in board and challenge game play.
//---------------------------------------------------------------------------------------------------------------------
// Constants.

// Path tables.
.const NUM_PATH_DISTANCES = 18 // Number of square distances that need a path
.const PATH_TABLE_DIRECTION_SIZE = $60 // Size of the paths for each direction

// Challenge attack directions.
.const ATTACK_RIGHT_DOWN = $40
.const ATTACK_LEFT_UP = $80

// Challenge attack strategy.
.const DIAGONAL_ATTACK_WIDTH = 6 // Maximum difference between the X and Y distances to allow a diagonal attack
.const STRAIGHT_ATTACK_WIDTH = 9 // Maximum distance from the row or column to allow a horizontal or vertical attack
.const SHORT_RANGE_DISTANCE = $10 // Icons with an attack range less than this must be next to the opponent to attack
.const SHORT_RANGE_MAX_SAFE_DISTANCE = $14 // Maximum safe distance used by icons with a short attack range

// Challenge movement.
.const MOVE_DISTANCE = 8 // Number of pixels moved before the AI reconsiders the move
.const ARENA_MIN_Y_POS = $12
.const ARENA_MAX_Y_POS = $AE
.const ARENA_MIN_AI_X_POS = $10 // AI will not move left if less than this position
.const ARENA_MAX_AI_X_POS = $89 // AI will not move right from this position

//---------------------------------------------------------------------------------------------------------------------
.segment Game

// 6D3C
// Determine the piece, action and destination for the current turn.
calculate_move:
    lda #(FLAG_ENABLE/2)
    sta private.flag__selected_move
    //
    // Determine if AI should cast a spell.
    // Y=current player (0 or 1)
    // X=Player piece (wizard or sorceress)
    ldy #$00
    ldx #WIZARD
    lda game.data__ai_player_ctl
    bpl !next+
    iny
    ldx #SORCERESS
!next:
    sty game.data__player_offset
    // Ignore caster if dead or imprisoned.
    lda game.data__piece_strength_list,x
    beq !skip_caster+
    txa
    cmp game.data__imprisoned_icon_list,y
    beq !skip_caster+
    // Configure spell list pointer for current player and opposing player.
    tya
    asl
    tay
    lda magic.ptr__player_used_spell_list,y
    sta VARPNT
    lda magic.ptr__player_used_spell_list+1,y
    sta VARPNT+1 // Current player spell list
    tya
    eor #%0000_0010 // Change #2 to #0 and vice versa (swap player offset)
    tay
    lda magic.ptr__player_used_spell_list,y
    sta OLDLIN
    lda magic.ptr__player_used_spell_list+1,y
    sta OLDLIN+1 // Opposing player spell list
    txa
    jsr private.get_piece_position
    sta private.idx__selected_square_col
    sty private.idx__selected_square_row
    lda private.idx__square_offset
    sta private.idx__selected_piece_square_offset
    //
    ldx #(NUM_SPELLS-1) // 0 offset
    stx private.idx__selected_spell
!spell_loop:
    ldy private.data__spell_check_priority_list,x // Spell check order preference
    lda (VARPNT),y
    cmp #SPELL_USED
    beq !next_spell+
    jsr private.check_cast_spell
    lda private.flag__selected_move
    bpl !next_spell+
    // Spell selected. Store the selected piece and location.
    asl private.flag__selected_move
    lda #WIZARD_OFFSET
    ldy game.data__ai_player_ctl
    bpl !next+
    lda #SORCERESS_OFFSET
!next:
    // Store selected move.
    sta common.param__icon_offset_list
    lda private.idx__selected_square_col
    sta private.data__player_destination_col_list
    ldy private.idx__selected_square_row
    sty private.data__player_destination_row_list
    jmp complete_turn
!next_spell:
    dec private.idx__selected_spell
    ldx private.idx__selected_spell
    bpl !spell_loop-
!skip_caster:
    //
    // 6DC2
    // Calculate player move.
    // This is done as follows:
    // - First we count the number of players each side. If the game is in end game (ie less than 5 pieces) we
    //   increase challenge aggression based on the additional number of players the AI has. We also look at whether
    //   each side occupies 4 of the 5 magic squares and if so, we set a flag to prefer a challenge on a magic square.
    // - We then calculate the defend score. This score is based off the current square color, whether the square is
    //   magic, whether we are defending a spell caster home square and whether the square has strategic value.
    // - Finally we adjust the defend score up by adding an offensive score to it. The offensive score is determined
    //   by testing if attacking an opponent will likely result in a win or a piece move will occupy a square of
    //   greater strategic value.
    // Each piece will have a resulting score for a single movement (from source to destination). The pieces with the
    // highest score (there may be 1 to many) are aggregated and one piece is selected from random from the resulting
    // list. This is the piece we move.
    // Note this is quite complex as each piece can move to multiple squares. Therefore each piece will test movement
    // to each square with only the movement resulting in the highest score for that piece kept. Movement is also
    // complex for each piece as we might not be able to move to specific squares if other pieces are in the way.
    // Therefore, be warned - there is a fair bit code required to determine the best score.
    lda #FLAG_DISABLE
    sta data__challenge_aggression_score
    sta private.data__curr_highest_move_score
    sta private.cnt__active_ai_pieces
    sta private.cnt__light_icons
    sta private.cnt__dark_icons
    sta private.flag__end_of_game_strategy
    // Count number of alive player pieces on each side.
    ldx #(BOARD_SIZE-1) // 0 offset
!loop:
    lda board.data__square_occupancy_list,x
    bmi !next+
    cmp #MANTICORE // First dark icon
    bcs !found_dark_icon+
    inc private.cnt__light_icons
    bpl !next+
!found_dark_icon:
    inc private.cnt__dark_icons
!next:
    dex
    bpl !loop-
    // Set end of game strategy flag. This flag is set if either player has less than 5 pieces.
    .const END_GAME_PIECE_COUNT = 5
    lda private.cnt__dark_icons
    cmp #END_GAME_PIECE_COUNT
    bcc !low_num_pieces+
    lda private.cnt__light_icons
    cmp #END_GAME_PIECE_COUNT
    bcs !check_magic_square_occupancy+
!low_num_pieces:
    stx private.flag__end_of_game_strategy // Sets flag used to adjust strategy for end of game
    // Set challenge aggression score used to adjust the aggression strategy.
    // The aggression is based on the difference between the AI and opposing player piece count. The aggression is
    // higher depending on how many more pieces the AI has. The value becomes negative if the opposing player has
    // more pieces reducing the aggression.
    lda game.data__ai_player_ctl
    bpl !ai_is_light+
    lda private.cnt__dark_icons
    sec
    sbc private.cnt__light_icons
    sta data__challenge_aggression_score
    jmp !check_stalemate_condition+
!ai_is_light:
    lda private.cnt__light_icons
    sec
    sbc private.cnt__dark_icons
    sta data__challenge_aggression_score
    //
    // Set stalemate counter if not already set. The counter is set if both players have less than 3 pieces and will
    // count down after each turn. It will expire if 12 turns complete without a challenge occurring. The counter is
    // reset after a challenge has completed. Note that this is the only place that the counter is set. A game between
    // two human players can't end in a stalemate.
!check_stalemate_condition:
    lda game.cnt__stalemate_moves
    bne !check_magic_square_occupancy+
    lda private.cnt__light_icons
    .const STALEMATE_PIECE_COUNT = 3
    cmp #STALEMATE_PIECE_COUNT
    bcs !check_magic_square_occupancy+
    lda private.cnt__dark_icons
    cmp #STALEMATE_PIECE_COUNT
    bcs !check_magic_square_occupancy+
    // Count down from $FC to $F0. We can AND with $0F to check if expired. We use +$F0 so we can tell the difference
    // between an expired counter and a counter that hasn't been set (ie is set to $00).
    .const STALEMATE_MOVE_COUNT = 12
    lda #($F0 + STALEMATE_MOVE_COUNT)
    sta game.cnt__stalemate_moves
    //
    // Count number of dark and light icons occupying the magic squares. The game is won if all squares are occupied
    // so this will be used by the selection strategy and challenge aggression.
!check_magic_square_occupancy:
    lda #FLAG_DISABLE
    sta private.cnt__light_icons
    sta private.cnt__dark_icons
    sta private.flag__prefer_magic_square_destination
    ldx #(BOARD_NUM_MAGIC_SQUARES-1) // 0 offset
!loop:
    ldy game.data__magic_square_offset_list,x
    lda board.data__square_occupancy_list,y
    bpl !found_icon+
    jmp !next+
!found_icon:
    cmp #MANTICORE // First dark icon
    bcc !found_light_icon+
    inc private.cnt__dark_icons
    bpl !next+
!found_light_icon:
    inc private.cnt__light_icons
!next:
    dex
    bpl !loop-
    // Set game strategy flag to occupy a magic square to win or prevent loss of the game.
    lda private.cnt__dark_icons
    cmp #(BOARD_NUM_MAGIC_SQUARES-1)
    bne !check_light+
    beq !prefer_magic_square+
!check_light:
    lda private.cnt__light_icons
    cmp #(BOARD_NUM_MAGIC_SQUARES-1)
    bne !get_player_score+
!prefer_magic_square:
    lda #FLAG_ENABLE_FF
    sta private.flag__prefer_magic_square_destination
    //
    // Find location of each AI player and calculate defending score of player based on the square color and whether
    // the square is magic.
!get_player_score:
    ldx #(BOARD_SIZE-1) // 0 offset
!square_loop:
    ldy board.data__square_occupancy_list,x
    bmi !next_square+
    // Test if square is occupied by current AI player. Clever little check - the piece icon offset ($0-7 light and
    // $8-F dark) exclusive ORed with AI control ($55 for light and $AA for dark) and ANDed with 8 will result in 0
    // only if the icon offset is for a light piece and the AI player is light or the offset is a dark piece and the AI
    // player is dark.
    lda board.data__piece_icon_offset_list,y
    eor game.data__ai_player_ctl
    and #%0000_1000
    bne !next_square+
    // AI player piece found. Ensure is not imprisoned.
    tya
    ldy game.data__player_offset
    cmp game.data__imprisoned_icon_list,y
    beq !next_square+
    // Store player locations.
    ldy private.cnt__active_ai_pieces
    sta private.data__player_piece_list,y
    txa
    sta private.data__player_square_idx_list,y
    // Set player color score
    jsr private.set_score__square_color
    // Adjust player score if player on defending caster magic square. The score is adjusted based on the number of
    // spells cast as the square is depleted after each spell cast.
    lda #$00
    sta magic.cnt__used_spells
    lda game.flag__is_light_turn
    bmi !check_dark+
    cpx #BOARD_WIZARD_MAGIC_SQUARE_IDX
    bne !next+
    ldy #$00 // Count light player spells
    beq !count_spells+
!check_dark:
    cpx #BOARD_SORCERESS_MAGIC_SQUARE_IDX
    bne !next+
    ldy #$07 // Count dark player spells
!count_spells:
    jsr magic.count_used_spells
    lsr magic.cnt__used_spells // Score is half of number of uncast spells
!next:
    // Adjust score if the player resides on a magic square.
    jsr private.set_score__magic_square
    // Adjust score based on strategic importance of the square.
    ldy private.cnt__active_ai_pieces
    lda private.data__square_occupancy_preference_list,x
    sec
    // This magic number ensures that defending a strategic square has less score than challenging for a
    // strategic square. Setting the value lower will result in an AI that rarely challenges. Setting higher
    // will result in a more aggressive AI.
    .const STRATEGY_SQUARE_DEFEND_REDUCTION = $1E
    sbc #STRATEGY_SQUARE_DEFEND_REDUCTION
    // Adjust for defending caster magic square
    sbc magic.cnt__used_spells
    clc
    adc private.data__derived_score_adj
    // Store the resulting defending score for each player piece.
    sta private.data__player_score_list,y
    inc private.cnt__active_ai_pieces
!next_square:
    dex
    bpl !square_loop-
    //
    // Calculate movement scores. Previous score only contains a score calculated on whether the piece should defend
    // the square they are currently on. Here we determine if the piece should move or challenge to obtain a strategic
    // advantage.
    ldx private.cnt__active_ai_pieces
    dex
    stx private.idx__curr_move // Current active piece index
!piece_loop:
    lda #$00
    sta private.data__derived_player_score
    lda private.data__player_square_idx_list,x
    // Find board row and column of square index for the current piece.
    // This is done by adding subtracting 9 (number of board columns) from the index until the index is less than 0.
    // Each time we subtract we increment the row counter. The column is then determined by adding 9 again to the
    // total. eg if say 15, we subtract 9 (row 0) and then subtract 9 again (row 1 and result is -3). Row is 1 as we
    // add 9 back, so column is 6.
    ldy #$00
!loop:
    sec
    sbc #BOARD_NUM_COLS
    bcc !next+
    iny
    bcs !loop-
!next:
    adc #BOARD_NUM_COLS
    sta private.idx__selected_square_col
    sty private.idx__selected_square_row
    // Configure parameters for the score calculation routine.
    ldy private.data__player_piece_list,x
    lda game.data__piece_strength_list,y
    sta private.temp__strength
    lda board.data__piece_icon_offset_list,y
    tay
    lda game.data__icon_strength_list,y
    sta private.param__piece_initial_strength
    sec
    sbc private.temp__strength
    sta private.param__piece_lost_strength
    // Calculate score. The score is calculate based ona movement square around the piece. The square is treated
    // differently if the piece can fly, hence the call a different subroutine that initially sets up the movement
    // square before calculating the score.
    lda game.data__icon_num_moves_list,y
    bmi !check_for_fly+
    jsr private.get_score_walking_piece
    jmp !next+
!check_for_fly:
    jsr private.get_score_flying_piece
!next:
    // Update player score.
    ldx private.idx__curr_move
    lda private.data__derived_player_score
    sta private.data__player_score_list,x
    // Record the highest calculated score. The highest score is used to determine which move to make.
    cmp private.data__curr_highest_move_score
    bcc !skip+
    sta private.data__curr_highest_move_score
!skip:
    dec private.idx__curr_move
    dex
    bmi !select_move+
    jmp !piece_loop-
    //
    // Here we move all the pieces with the highest matching score to the start of various lists and keep a count of
    // the number of pieces. This action will overwrite the lower scores at the start of the list, but at this point
    // we don't care as we are only interested in the highest scores now.
    // A random move will be selected if more than one move matches the highest score.
!select_move:
    ldy #$FF // Starts at FF so that first move will rollover to 00 giving us a zero offset count
    ldx #$00
!loop:
    lda private.data__player_score_list,x
    cmp private.data__curr_highest_move_score
    bne !next+
    iny
    lda private.data__player_piece_list,x
    sta private.data__player_piece_list,y
    lda private.data__player_square_idx_list,x
    sta private.data__player_square_idx_list,y
    lda private.data__player_destination_col_list,x
    sta private.data__player_destination_col_list,y
    lda private.data__player_destination_row_list,x
    sta private.data__player_destination_row_list,y
!next:
    inx
    cpx private.cnt__active_ai_pieces
    bne !loop-
    // Select a move from the new list of maximum score moves. If only one move was copied we select that one,
    // otherwise we select a single random move from the list.
    // We do this by rounding down the random number to the number of moves. Random numbers are always generated
    // between 0 and FF. To round down we do the following:
    // - If number moves > 8: And #$0F to round the number between 0 and 16.
    // - If number moves < 8 but > 4: And #$07 to round the number between 0 and 7.
    // - If number moves < 4: And #$03 to round the number between 0 and 3.
    // If the rounded number is still too high (eg we could have 12 moves and the random number is 14) then we
    // regenerate another random number and try again until we find a number that works.
    tya
    beq !set_move+
!loop:
    lda RANDOM
    cpy #$08
    bcc !next+
    and #$0F // Random number now between 0 and 16
    bpl !check+
!next:
    cpy #$04
    bcc !next+
    and #$07 // Random number now between 0 and 7
    bpl !check+
!next:
    and #$03 // Random number now between 0 and 3
!check:
    sta private.temp__random_move
    cpy private.temp__random_move
    bcc !loop-
    lda private.temp__random_move // This line is not needed
    // Retrieve the selected move from the list and store it.
!set_move:
    tax // A holds the index to the selected move within the move storage lists
    ldy private.data__player_piece_list,x
    lda board.data__piece_icon_offset_list,y
    sta common.param__icon_offset_list // Selected piece
    lda private.data__player_destination_col_list,x
    sta private.idx__selected_piece_destination_col
    lda private.data__player_destination_row_list,x
    sta private.idx__selected_piece_destination_row
    stx private.idx__curr_move
    lda private.data__player_square_idx_list,x
    stx private.flag__selected_move
    // Derive row and column from the selected move board square index.
    ldy #$00
!loop:
    sec
    sbc #BOARD_NUM_COLS
    bcc !next+
    iny
    bcs !loop-
!next:
    adc #BOARD_NUM_COLS
    sta private.idx__selected_square_col
    sty private.idx__selected_square_row
    //
    // 6FB0
complete_turn:
    // Store selected piece sprite position used for initial location of the ai movement animation.
    ldx #$04 // Special code used by `convert_coord_sprite_pos` used to not set sprite position registers
    jsr board.convert_coord_sprite_pos // A=Sprite X pos, Y=Sprite Y pos
    // The above method sets the position of the sprite within the square. However the AI uses the position to
    // display the selection square and therefore the calculated coordinates need to be slightly adjusted to
    // display the square at the correct location.
    sec
    sbc #$02
    sta private.data__sprite_target_x_pos
    tya
    sec
    sbc #$01
    sta private.data__sprite_target_y_pos
    // Configure the animation path from current location to selected destination.
    ldy common.param__icon_offset_list
    lda game.data__icon_num_moves_list,y
    bmi !return+ // Icon can fly
    sta private.param__piece_number_moves
    jsr private.find_path_to_destination
    lda private.idx__curr_move
    sta private.flag__selected_move // Restore flag as it is modified by above subroutine
!return:
    rts

// 79FD
// Select a spell for the current turn.
// Requires:
// - `idx__selected_spell`: Priority index of the spell (see `data__spell_check_priority_list`).
// - `magic.idx__board_row`, `magic.idx__board_col`: Target board square of the spell.
// Sets:
// - `flag__selected_move`: Is $80 to indicate that a spell was selected.
// - `data__spell_string_id`: String ID of the spell name.
// - `data__spell_target_row`, `data__spell_target_col`: Target board square of the spell.
select_spell:
    asl private.flag__selected_move
    ldx private.idx__selected_spell
    ldy private.data__spell_check_priority_list,x
    lda #SPELL_USED
    sta (VARPNT),y
    lda magic.data__spell_string_id_list,y
    sta private.data__spell_string_id
    lda magic.idx__board_col
    sta private.data__spell_target_col
    ldy magic.idx__board_row
    sty private.data__spell_target_row
    rts

// 7A1D
// Announce and then cast the spell that was selected by the AI.
// The spell is announced by displaying "THE WIZARD (or SORCERESS) CONJURES A SPELL", followed by the name of the spell.
// The spell routines in `magic` are then entered just after the point that would normally prompt the player, with the
// selection square (or icon) set to move by itself to the target of the spell. See `board_cursor_to_icon`.
// Requires:
// - `idx__selected_spell`: Priority index of the selected spell (see `data__spell_check_priority_list`).
// - `data__spell_string_id`: String ID of the spell name.
// - `data__spell_target_row`, `data__spell_target_col`: Target board square of the spell.
cast_magic_spell:
    jsr board.clear_text_area
    lda #STRING_WIZARD
    clc
    adc game.data__player_offset // Wizard or Sorceress
    ldx #$00
    jsr board.write_text
    lda #STRING_SPELL_CONJURED
    jsr board.write_text
    ldx #(1*JIFFIES_PER_SECOND)
    jsr common.wait_for_jiffy
    lda private.data__spell_string_id
    ldx #(NUM_SCREEN_COLUMNS+10)
    jsr board.write_text
    // X is not set before the wait. `write_text` returns with X set to the screen offset of the end of the text, so the
    // length of this pause depends on the length of the spell name.
    jsr common.wait_for_jiffy
    lda private.idx__selected_spell
    asl
    tay
    lda private.ptr__spell_cast_fn_list,y
    sta private.ptr__spell_fn
    lda private.ptr__spell_cast_fn_list+1,y
    sta private.ptr__spell_fn+1
    jmp (private.ptr__spell_fn)

// 7AA1
// Set the selection square to move to the target square of the spell.
// Requires:
// - `data__spell_target_row`, `data__spell_target_col`: Target board square of the spell.
// Sets:
// - `data__sprite_target_x_pos`, `data__sprite_target_y_pos`: Position of the target square. Is adjusted as the
//   selection square is slightly larger than an icon.
set_square_spell_target:
    jsr private.get_spell_target_pos
    sec
    sbc #$02
    sta private.data__sprite_target_x_pos
    tya
    sec
    sbc #$01
    sta private.data__sprite_target_y_pos
    rts

// 685D
// Set the selection square to move to the square that the icon is to be teleported to.
// This logic is inline in the original source. We split it out here so that the logic can be included in the AI
// file.
// Requires:
// - `data__player_destination_row_list+1`, `data__player_destination_col_list+1`: Teleport destination square. The
//   first item of each list holds the location of the spell caster.
set_teleport_destination:
    lda private.data__player_destination_row_list+1
    sta private.data__spell_target_row
    lda private.data__player_destination_col_list+1
    sta private.data__spell_target_col
    jmp set_square_spell_target

// 7D8E
// Configure the AI challenge strategy based on the pieces taking part in the challenge.
// Requires:
// - X: 0
// - N flag: Set if the AI is playing the dark side (see `game.data__ai_player_ctl`).
// - `challenge.cnt__pieces_list`: Number of pieces left on each side.
// Sets:
// - `idx__challenge_player`: Player that is controlled by the AI (0 for light, 1 for dark).
// - `data__attack_range_list`: Distance in which the AI will try to line up an attack.
// - `data__safe_distance_list`: Distance the AI tries to keep from the opponent when it can't attack.
// - `data__dodge_x_distance_list`, `data__dodge_y_distance_list`: Distance either side of the opponent that can be hit
//   by the opponent weapon.
// - `data__attack_delay_list`: Number of updates that the AI waits before it attacks. The AI reacts slower when it has
//   more pieces than the opponent, and reacts faster when fighting for a magic square.
// Notes:
// - Both players are configured if the AI is playing itself (demonstration mode).
configure_challenge:
    bpl !player_loop+
    inx
!player_loop:
    stx idx__challenge_player
    ldy common.param__icon_offset_list,x
    lda private.data__icon_attack_range_list,y
    sta private.data__attack_range_list,x
    txa
    eor #$01 // Opponent
    tay
    lda common.param__icon_offset_list,y
    tay
    lda private.data__icon_safe_distance_list,y
    sta private.data__safe_distance_list,x
    // Stay closer to the opponent if the AI icon can only attack at close range.
    lda private.data__attack_range_list,x
    cmp #SHORT_RANGE_DISTANCE
    bcs !next+
    lda private.data__safe_distance_list,x
    cmp #SHORT_RANGE_MAX_SAFE_DISTANCE
    bcc !next+
    lda #SHORT_RANGE_MAX_SAFE_DISTANCE
    sta private.data__safe_distance_list,x
!next:
    lda private.data__icon_dodge_distance_list,y
    sta private.data__dodge_x_distance_list,x
    clc
    adc #$03
    sta private.data__dodge_y_distance_list,x
    // Set attack delay.
    txa
    eor #$01
    tay
    lda data__challenge_aggression_score
    clc
    adc challenge.cnt__pieces_list,x
    sec
    sbc challenge.cnt__pieces_list,y
    bcc !set_minimum+
    bne !next+
!set_minimum:
    lda #$01
!next:
    sta private.data__attack_delay_list,x
    // Configure the other player if in demonstration mode.
    ldx #$00
    cpx board.cnt__countdown_timer
    beq !return+
    lda game.data__ai_player_ctl
    bmi !next+
    inx
!next:
    cpx idx__challenge_player
    beq !return+
    bne !player_loop-
!return:
    rts

// 82E5
// Set the first position that the selected icon should move to after it has been picked up.
// This logic is inline in the original source. We split it out here so that the logic can be included in the AI
// file.
// Requires:
// - `flag__selected_move`: Index of the selected move.
// - `game.data__icon_moves`: Movement type of the selected icon.
// - `idx__path_square_list`, `cnt__path_squares`: Squares that a walking icon will step through.
// Sets:
// - `idx__selected_square_row`, `idx__selected_square_col`: Destination square.
// - `data__sprite_target_x_pos`, `data__sprite_target_y_pos`: Position of the first square for a walking icon, or the
//   destination square for flying and teleporting icons.
select_piece:
    lda game.data__icon_moves
    bmi !set_destination+ // Icon can fly
    // Move walking icon to the first square in the path.
    ldy private.cnt__path_squares
    lda private.idx__path_square_list,y
    // Find board row and column of the square index. See `calculate_move` for details.
    ldy #$00
!loop:
    sec
    sbc #BOARD_NUM_COLS
    bcc !next+
    iny
    bcs !loop-
!next:
    adc #BOARD_NUM_COLS
    ldx #$04
    jsr board.convert_coord_sprite_pos
    sta private.data__sprite_target_x_pos
    sty private.data__sprite_target_y_pos
    dec private.cnt__path_squares
!set_destination:
    ldx private.flag__selected_move
    lda private.data__player_destination_col_list,x
    sta private.idx__selected_square_col
    ldy private.data__player_destination_row_list,x
    sty private.idx__selected_square_row
    ldx game.data__icon_moves
    bpl !return+
    ldx #$04
    jsr board.convert_coord_sprite_pos
    // Spell casters teleport. In this case, the selection square is moved and not the icon, so we need to adjust for
    // the larger square.
    bit game.data__icon_moves
    bvc !next+
    sec
    sbc #$02
    pha
    tya
    sec
    sbc #$01
    tay
    pla
!next:
    sta private.data__sprite_target_x_pos
    sty private.data__sprite_target_y_pos
!return:
    rts

// 8560
// Move the selection square or selected icon towards the target position.
// This is called on each interrupt instead of reading the joystick. The sprite is moved by one pixel in each direction
// until it reaches the target position. The destination is then selected as if the fire button was pressed. Walking
// icons move through each square in the path before the destination is selected.
// Requires:
// - `data__sprite_target_x_pos`, `data__sprite_target_y_pos`: Position to move to.
// - `idx__selected_square_row`, `idx__selected_square_col`: Board square to select after arriving.
// - `cnt__path_squares`: Number of squares left in the path (0 offset). Is negative if no squares are left.
board_cursor_to_icon:
    // The flag is shifted left once for each direction that has reached the target position. It is therefore $80 when
    // both directions are complete.
    lda #(FLAG_ENABLE/4)
    sta private.flag__is_at_target
    ldx game.flag__is_moving_icon // 01 if moving selection square, 00 if moving icon
    lda board.data__sprite_curr_y_pos_list,x
    cmp private.data__sprite_target_y_pos
    bcc !move_down+
    bne !move_up+
    asl private.flag__is_at_target
    jmp !check_horizontal+
!move_up:
    dec board.data__sprite_curr_y_pos_list,x
    lda #UP_FACING_ICON_FRAME
    sta game.idx__start_icon_frame
    jmp !check_horizontal+
!move_down:
    inc board.data__sprite_curr_y_pos_list,x
    lda #DOWN_FACING_ICON_FRAME
    sta game.idx__start_icon_frame
!check_horizontal:
    lda board.data__sprite_curr_x_pos_list,x
    cmp private.data__sprite_target_x_pos
    bcc !move_right+
    bne !move_left+
    asl private.flag__is_at_target
    jmp !check_target+
!move_left:
    dec board.data__sprite_curr_x_pos_list,x
    lda #LEFT_FACING_ICON_FRAME
    sta game.idx__start_icon_frame
    jmp !check_target+
!move_right:
    inc board.data__sprite_curr_x_pos_list,x
    lda #RIGHT_FACING_ICON_FRAME
    sta game.idx__start_icon_frame
!check_target:
    lda private.flag__is_at_target
    bmi !next+
    inc game.flag__was_sprite_moved
    jmp game.animate_sprite
!next:
    lda game.data__icon_moves
    beq !select_square+
    bmi !select_square+
    // Set position of the next square in the path.
    ldy private.cnt__path_squares
    bpl !next_path_square+
    // No squares left. Move to the destination square if we aren't there already.
    ldy private.idx__selected_square_row
    cpy board.data__curr_board_row
    bne !next+
    lda private.idx__selected_square_col
    cmp board.data__curr_board_col
    beq !select_square+
!next:
    sty board.data__curr_board_row
    lda private.idx__selected_square_col
    sta board.data__curr_board_col
    jmp !set_position+
!next_path_square:
    lda private.idx__path_square_list,y
    ldy #$00
!loop:
    sec
    sbc #BOARD_NUM_COLS
    bcc !next+
    iny
    bcs !loop-
!next:
    adc #BOARD_NUM_COLS
!set_position:
    ldx #$04
    jsr board.convert_coord_sprite_pos
    sta private.data__sprite_target_x_pos
    sty private.data__sprite_target_y_pos
    dec private.cnt__path_squares
    inc game.flag__was_sprite_moved
    ldx game.flag__is_moving_icon
    jmp game.animate_sprite
!select_square:
    lda private.idx__selected_square_row
    sta board.data__curr_board_row
    lda private.idx__selected_square_col
    sta board.data__curr_board_col
    jsr game.select_or_move_icon
    lda #FLAG_ENABLE
    sta common.flag__cancel_interrupt_state
    jmp common.complete_interrupt

// 9AE3
// Move or attack with the challenge icon that is controlled by the AI.
// This is called on each interrupt instead of reading the joystick. The AI performs the following:
// - If an attack was selected, wait for the attack delay to expire and then attack in the selected direction.
// - If a move is in progress, continue moving. Each move is 8 pixels.
// - If touching an impermeable barrier, move in a random direction.
// - If the weapon is recharging, keep a safe distance and out of the line of fire.
// - If the opponent is within range and in the line of fire, then select an attack in the direction of the opponent.
// - If an opponent attack is underway, dodge it.
// - Otherwise move in to line with, or towards, the opponent.
// The AI continues in the last direction or selects a random direction if it can't perform the selected move. This
// stops it getting stuck behind a barrier.
// Requires:
// - X: Player to be moved (0 for light, 1 for dark).
// Preserves:
// - X
// Notes:
// - Barriers are only checked when the AI attacks horizontally or vertically. Diagonal attacks may hit a barrier.
move_challenge_icon:
    lda #(FLAG_ENABLE/2) // Default to right or below. Is shifted to $80 if the opponent is left or above
    sta private.flag__is_opponent_left
    sta private.flag__is_opponent_up
    lda #FLAG_ENABLE
    sta private.flag__is_action_required
    lda cnt__attack_delay_list,x
    beq !check_move+ // No attack selected
    lda common.param__icon_offset_list,x
    and #$07
    cmp #PHOENIX_OFFSET // Phoenix or Banshee
    bne !next+
    lda #$00 // No attack delay
    sta cnt__attack_delay_list,x
    beq !attack+
!next:
    dec cnt__attack_delay_list,x
    bne !return+
!attack:
    // Attack in the selected direction.
    lda challenge.data__ai_x_move_list,x
    ora challenge.data__ai_y_move_list,x
    beq !check_move+
    lda challenge.data__ai_x_move_list,x
    beq !attack_vertical+
    bmi !attack_left+
    jsr challenge.attack_player_right
    jmp !attack_vertical+
!attack_left:
    jsr challenge.attack_player_left
!attack_vertical:
    lda challenge.data__ai_y_move_list,x
    beq !attack_complete+
    bmi !attack_up+
    jsr challenge.attack_player_down
    jmp !attack_complete+
!attack_up:
    jsr challenge.attack_player_up
!attack_complete:
    lda #$00
    sta challenge.data__ai_x_move_list,x
    sta challenge.data__ai_y_move_list,x
    lda private.data__attack_delay_list,x
    sta cnt__attack_delay_list,x
!return:
    rts
    //
!check_move:
    // Clear the direction flag if there are no pixels left to move.
    lda challenge.data__ai_x_move_list,x
    and #$7F
    bne !next+
    sta challenge.data__ai_x_move_list,x
!next:
    lda challenge.data__ai_y_move_list,x
    and #$7F
    bne !next+
    sta challenge.data__ai_y_move_list,x
!next:
    lda challenge.data__ai_x_move_list,x
    ora challenge.data__ai_y_move_list,x
    beq !next+
    jmp private.execute_move // Complete current move
    //
!next:
    // Calculate arena row and column.
    lda board.data__sprite_curr_x_pos_list,x
    sec
    sbc #$04
    lsr
    lsr
    lsr
    sta private.idx__arena_col
    lda board.data__sprite_curr_y_pos_list,x
    jsr private.set_arena_row
    // Calculate distance and direction of the opponent.
    txa
    eor #$01
    tay
    lda board.data__sprite_curr_x_pos_list,y
    sec
    sbc board.data__sprite_curr_x_pos_list,x
    bcs !next+
    asl private.flag__is_opponent_left
    eor #$FF
    adc #$01
!next:
    sta private.data__opponent_x_distance
    lda board.data__sprite_curr_y_pos_list,y
    sec
    sbc board.data__sprite_curr_y_pos_list,x
    bcs !next+
    asl private.flag__is_opponent_up
    eor #$FF
    adc #$01
!next:
    sta private.data__opponent_y_distance
    //
    lda challenge.data__icon_barrier_phase_collision_list,x
    bpl !next+
    jmp private.move_random // Touching an impermeable barrier
!next:
    lda challenge.cnt__player_cooldown_delay_list,x
    beq !select_attack+
    jmp private.evade_opponent // Weapon is recharging
    //
!select_attack:
    lda private.data__opponent_y_distance
    cmp private.data__attack_range_list,x
    bcc !next+
    jmp select_challenge_move
!next:
    // Attack diagonally if the horizontal and vertical distances are similar.
    sec
    sbc private.data__opponent_x_distance
    bcs !next+
    eor #$FF
    adc #$01
!next:
    cmp #DIAGONAL_ATTACK_WIDTH
    bcs !check_straight+
    lda private.flag__is_opponent_left
    bpl !next+
    lda #ATTACK_LEFT_UP
    sta challenge.data__ai_x_move_list,x
    jmp !select_vertical+
!next:
    lda #ATTACK_RIGHT_DOWN
    sta challenge.data__ai_x_move_list,x
!select_vertical:
    lda private.flag__is_opponent_up
    bpl !next+
    lda #ATTACK_LEFT_UP
    sta challenge.data__ai_y_move_list,x
    bmi !start_delay+
!next:
    lda #ATTACK_RIGHT_DOWN
    sta challenge.data__ai_y_move_list,x
!start_delay:
    lda private.data__attack_delay_list,x
    sta cnt__attack_delay_list,x
    rts
    // Attack horizontally if the opponent is on about the same Y position, or vertically if on about the same X
    // position.
!check_straight:
    lda private.data__opponent_y_distance
    cmp #STRAIGHT_ATTACK_WIDTH
    bcs !check_vertical+
    lda private.data__opponent_x_distance
    cmp private.data__attack_range_list,x
    bcc !next+
    jmp select_challenge_move
!next:
    jsr private.select_horizontal_attack
    lda private.flag__is_action_required
    bpl !start_delay-
    jmp select_challenge_move
!check_vertical:
    lda private.data__opponent_x_distance
    cmp #STRAIGHT_ATTACK_WIDTH
    bcs select_challenge_move
    jsr private.select_vertical_attack
    lda private.flag__is_action_required
    bpl !start_delay-

// 9C1B
// Select the direction to move when the AI can't attack from the current position. See `move_challenge_icon`.
select_challenge_move:
    txa
    eor #$01
    tay
    lda challenge.data__player_weapon_sprite_speed_list,y
    beq !next+
    jmp private.dodge_attack // Opponent attack is underway
!next:
    lda private.data__opponent_y_distance
    cmp private.data__opponent_x_distance
    bcs !align_x+
    lda private.data__opponent_x_distance
    cmp private.data__attack_range_list,x
    bcs !approach_x+
    // The opponent is within range and is closest vertically. Move in to line vertically if the opponent is on a row
    // without barriers. Otherwise move further away (and attack diagonally) 3 out of 4 times.
    lda board.data__sprite_curr_y_pos_list,y
    cmp #$10
    bcc !move_away+
    and #$1F
    cmp #$18
    bcs !move_towards+
    cmp #$08
    bcs !move_away+
!move_towards:
    jsr private.move_towards_y
    jmp !next+
!move_away:
    lda RANDOM
    and #$03
    beq !move_towards-
    jsr private.move_away_y
!next:
    lda private.flag__is_action_required
    bpl !execute_move+
    jmp private.move_last_direction
!align_x:
    cmp private.data__attack_range_list,x
    bcs !approach_y+
    // As above, but the opponent is closest horizontally, so the column is checked for barriers.
    lda board.data__sprite_curr_x_pos_list,y
    cmp #$08
    bcc !move_away+
    and #$0F
    cmp #$0C
    bcs !move_towards+
    cmp #$04
    bcs !move_away+
!move_towards:
    jsr private.move_towards_x
    jmp !next+
!move_away:
    lda RANDOM
    and #$03
    beq !move_towards-
    jsr private.move_away_x
!next:
    lda private.flag__is_action_required
    bpl !execute_move+
    jmp private.move_last_direction
    //
    // The opponent is out of range. Move closer. If the AI has a close range weapon and the opponent doesn't, then
    // avoid the line of fire while approaching.
!approach_x:
    lda private.data__attack_range_list,x
    cmp #SHORT_RANGE_DISTANCE
    bcs !next+
    txa
    eor #$01
    tay
    lda private.data__attack_range_list,y
    cmp #SHORT_RANGE_DISTANCE
    bcc !next+
    lda private.data__opponent_y_distance
    cmp private.data__dodge_y_distance_list,x
    bcs !next+
    jsr private.move_to_safe_y
    jsr private.move_towards_x
    jmp !check_moved+
!next:
    jsr private.move_towards_x
    lda private.data__opponent_y_distance
    cmp private.data__attack_range_list,x
    bcc !check_moved+
    jsr private.move_towards_y
!check_moved:
    lda private.flag__is_action_required
    bpl !execute_move+
    jmp private.move_last_direction
!execute_move:
    jmp private.execute_move
!approach_y:
    lda private.data__attack_range_list,x
    cmp #SHORT_RANGE_DISTANCE
    bcs !skip+
    txa
    eor #$01
    tay
    lda private.data__attack_range_list,y
    cmp #SHORT_RANGE_DISTANCE
    bcc !next-
    lda private.data__opponent_x_distance
    cmp private.data__dodge_x_distance_list,x
    bcs !skip+
    jsr private.move_to_safe_x
    jsr private.move_towards_y
    jmp !check_moved+
!skip:
    jsr private.move_towards_y
    lda private.data__opponent_x_distance
    cmp private.data__attack_range_list,x
    bcc !check_moved+
    jsr private.move_towards_x
!check_moved:
    lda private.flag__is_action_required
    bpl !next+
    jmp private.move_last_direction
!next:
    jmp private.execute_move

//---------------------------------------------------------------------------------------------------------------------
// Private routines.
.namespace private {
    // 6FD7
    // Calculate the best move score for a piece that walks.
    // The piece can only move horizontally and vertically, so the number of columns that can be reached reduces as the
    // piece moves further from the source row. The routine starts at the bottom row that can be reached and works up.
    // Requires:
    // - A: Number of squares the piece can move.
    // - `idx__selected_square_row`, `idx__selected_square_col`: Current square of the piece.
    // - `idx__curr_move`: Index of the piece within the piece lists.
    // Sets:
    // - See `get_score_row`.
    get_score_walking_piece:
        sta param__piece_number_moves
        lda idx__selected_square_row
        sec
        sbc param__piece_number_moves
        bcs !next+
        lda #$00
    !next:
        sta idx__min_destination_row
        lda idx__selected_square_row
        clc
        adc param__piece_number_moves
        cmp #BOARD_NUM_ROWS
        bcc !next+
        lda #(BOARD_NUM_ROWS-1)
    !next:
        sta idx__selected_piece_destination_row
    !row_loop:
        // Calculate number of columns that can be reached: number of moves less the number of rows moved.
        lda idx__selected_square_row
        sec
        sbc idx__selected_piece_destination_row
        bcs !next+
        eor #$FF
        adc #$01
    !next:
        sta cnt__column_moves
        lda param__piece_number_moves
        sec
        sbc cnt__column_moves
        sta cnt__column_moves
        lda idx__selected_square_col
        clc
        adc cnt__column_moves
        cmp #BOARD_NUM_COLS
        bcc !next+
        lda #(BOARD_NUM_COLS-1)
    !next:
        sta idx__selected_piece_destination_col
        lda idx__selected_square_col
        sec
        sbc cnt__column_moves
        bpl !next+
        lda #$00
    !next:
        sta idx__min_destination_col
        //
        jsr get_score_row
        dec idx__selected_piece_destination_row
        lda idx__selected_piece_destination_row
        bmi !return+
        cmp idx__min_destination_row
        bcs !row_loop-
    !return:
        rts

    // 7041
    // Calculate the best move score for a piece that can fly (or teleport).
    // The piece can reach any square within the number of moves in both directions.
    // Requires:
    // - A: Number of squares the piece can move (lower nibble).
    // - `idx__selected_square_row`, `idx__selected_square_col`: Current square of the piece.
    // - `idx__curr_move`: Index of the piece within the piece lists.
    // Sets:
    // - See `get_score_row`.
    get_score_flying_piece:
        and #$0F // Remove flags. Leaves number of moves.
        sta cnt__column_moves
        lda idx__selected_square_col
        sec
        sbc cnt__column_moves
        bcs !next+
        lda #$00
    !next:
        sta idx__min_destination_col
        lda idx__selected_square_col
        clc
        adc cnt__column_moves
        cmp #BOARD_NUM_COLS
        bcc !next+
        lda #(BOARD_NUM_COLS-1)
    !next:
        sta idx__max_destination_col
        lda idx__selected_square_row
        sec
        sbc cnt__column_moves
        bcs !next+
        lda #$00
    !next:
        sta idx__min_destination_row
        lda idx__selected_square_row
        clc
        adc cnt__column_moves
        cmp #BOARD_NUM_ROWS
        bcc !next+
        lda #(BOARD_NUM_ROWS-1)
    !next:
        sta idx__selected_piece_destination_row
    !row_loop:
        lda idx__max_destination_col
        sta idx__selected_piece_destination_col
        jsr get_score_row
        dec idx__selected_piece_destination_row
        lda idx__selected_piece_destination_row
        bmi !return+
        cmp idx__min_destination_row
        bcs !row_loop-
    !return:
        rts

    // 7099
    // Calculate the score of each destination square in a row and keep the best move found so far for the current
    // piece. The score of a move is the score of the destination square less the score for staying on the current
    // square.
    // Requires:
    // - `idx__selected_piece_destination_row`: Row to test.
    // - `idx__selected_piece_destination_col`: Last column to test.
    // - `idx__min_destination_col`: First column to test.
    // - `idx__curr_move`: Index of the piece within the piece lists.
    // Sets:
    // - `data__derived_player_score`: Score of the best move found for the piece.
    // - `data__player_destination_row_list`, `data__player_destination_col_list`: Destination of the best move.
    get_score_row:
        jsr get_score_square
        lda flag__is_destination_valid
        bpl !next_column+
        ldx idx__curr_move
        lda data__derived_score_adj
        sec
        sbc data__player_score_list,x
        sta data__derived_score_adj
        cmp data__derived_player_score
        bcc !next_column+
        // If the piece can't fly, then check if there is a clear path to the square. This is slow, so is only performed
        // if the score is not worse than the best score found for all of the pieces so far.
        ldy data__player_piece_list,x
        lda board.data__piece_icon_offset_list,y
        tay
        lda game.data__icon_num_moves_list,y
        bmi !check_score+
        lda data__derived_score_adj
        cmp data__curr_highest_move_score
        bcc !next_column+
        jsr find_path_to_destination
        lda flag__is_destination_valid
        bpl !next_column+
    !check_score:
        // If the score is the same as the best score, then replace the best move 1 out of 3 times.
        lda data__derived_score_adj
        cmp data__derived_player_score
        bne !store_move+
    !loop:
        lda RANDOM
        and #$03
        beq !loop-
        cmp #$02
        bcs !next_column+
        lda data__derived_score_adj
    !store_move:
        sta data__derived_player_score
        ldy idx__curr_move
        lda idx__selected_piece_destination_col
        sta data__player_destination_col_list,y
        lda idx__selected_piece_destination_row
        sta data__player_destination_row_list,y
    !next_column:
        dec idx__selected_piece_destination_col
        lda idx__selected_piece_destination_col
        bmi !return+
        cmp idx__min_destination_col
        bcs get_score_row
    !return:
        rts

    // 7105
    // Calculate the score of a destination square.
    // The score is the sum of the following:
    // - The strategic value of the square (see `data__square_occupancy_preference_list`).
    // - How well the square color suits the AI player (0 to 7).
    // - Half of the number of used spells if the destination is the home square of the opposing spell caster. The same
    //   amount is subtracted for the home square of the AI spell caster.
    // - If the square is occupied by an opponent: the strength that the opponent has lost, less the strength that the
    //   AI piece has lost, less 3. The square color and home square scores are then counted a second time (and the home
    //   square a third time if positive). `data__challenge_aggression_score` is also added.
    // - If in end game and the square is occupied by an opponent: the difference in initial strength of the two pieces.
    // - 6 if the AI wants to occupy a magic square and the destination is a magic square.
    // Requires:
    // - `idx__selected_piece_destination_row`, `idx__selected_piece_destination_col`: Square to test.
    // - `param__piece_lost_strength`, `param__piece_initial_strength`: Strength of the AI piece.
    // Sets:
    // - `data__derived_score_adj`: Score of the square.
    // - `flag__is_destination_valid`: Is $80 if the piece can move to the square or $40 if occupied by an AI piece.
    // Notes:
    // - Falls through to `set_score__magic_square`.
    get_score_square:
        lda #(FLAG_ENABLE/2)
        sta flag__is_destination_valid
        lda #$00
        sta data__opponent_score
        sta data__derived_score_adj
        sta magic.cnt__used_spells
        sta data__opponent_initial_strength
        // Convert row and column to a board square index.
        ldy #BOARD_NUM_COLS
    !loop:
        clc
        adc idx__selected_piece_destination_row
        dey
        bne !loop-
        clc
        adc idx__selected_piece_destination_col
        tax
        jsr set_score__square_color
        // Adjust score if the destination is a spell caster home square.
        ldy #$00 // Count light player spells
        sty flag__is_own_home_square
        cpx #BOARD_WIZARD_MAGIC_SQUARE_IDX
        bne !check_dark+
        lda game.flag__is_light_turn
        bmi !count_spells+
        bpl !own_square+
    !check_dark:
        cpx #BOARD_SORCERESS_MAGIC_SQUARE_IDX
        bne !next+
        ldy #NUM_SPELLS // Count dark player spells
        lda game.flag__is_light_turn
        bpl !count_spells+
    !own_square:
        dec flag__is_own_home_square
    !count_spells:
        jsr magic.count_used_spells
        lsr magic.cnt__used_spells
        lda flag__is_own_home_square
        beq !next+
        lda #$00
        sec
        sbc magic.cnt__used_spells
        sta magic.cnt__used_spells // Is now an adjustment and no longer a count
    !next:
        // Adjust score if the square is occupied by an opponent.
        ldy board.data__square_occupancy_list,x
        bmi !next+
        lda board.data__piece_icon_offset_list,y
        eor game.data__ai_player_ctl
        and #%0000_1000
        beq !return+ // Occupied by AI piece
        lda game.data__piece_strength_list,y
        sta data__opponent_score
        lda board.data__piece_icon_offset_list,y
        tay
        lda game.data__icon_strength_list,y
        sta data__opponent_initial_strength
        sec
        sbc data__opponent_score // Strength lost by opponent
        // The AI needs a reason to challenge. Increase this number to make it less aggressive.
        .const CHALLENGE_SCORE_REDUCTION = $03
        sbc #CHALLENGE_SCORE_REDUCTION
        sbc param__piece_lost_strength
        clc
        adc magic.cnt__used_spells
        adc data__derived_score_adj
        adc data__challenge_aggression_score
        sta data__opponent_score
        lda magic.cnt__used_spells
        bmi !next+
        clc
        adc data__opponent_score
        sta data__opponent_score
    !next:
        lda data__square_occupancy_preference_list,x
        clc
        adc data__derived_score_adj
        adc magic.cnt__used_spells
        adc data__opponent_score
        sta data__derived_score_adj
        asl flag__is_destination_valid
        // Prefer challenging with a strong piece against a weak piece if in end game.
        lda flag__end_of_game_strategy
        beq set_score__magic_square
        lda data__opponent_initial_strength
        beq set_score__magic_square // Square is not occupied
        lda param__piece_initial_strength
        clc
        adc data__derived_score_adj
        sec
        sbc data__opponent_initial_strength
        sta data__derived_score_adj

    // 71C7
    // Adjusts player score if the player destination is a magic square and the magic square preference flag is
    // set.
    // Requires:
    // - X: Board square index of the square to test
    // Sets:
    // - data__derived_score_adj: Adds $06 to the score adjustment if the board square is a magic square.
    set_score__magic_square:
        lda flag__prefer_magic_square_destination
        beq !return+
        ldy #(BOARD_NUM_MAGIC_SQUARES-1) // 0 offset
        txa
    !loop:
        cmp game.data__magic_square_offset_list,y
        beq !found_magic_square+
        dey
        bpl !loop-
    !return:
        rts
    !found_magic_square:
        lda #$06 // Score adjustment
        clc
        adc data__derived_score_adj
        sta data__derived_score_adj
        rts

    // 71E2
    // Calculates player score adjustment for a specific square on the board. The score is derived using the
    // the current square color.
    // Requires:
    // - X: Board square index of the square to test
    // Sets:
    // - data__derived_score_adj: Contains the derived score based on player and square color
    set_score__square_color:
        // Get square score. The score is $00 (dark) to $0E (light). The score is anywhere in between for varying
        // color based upon the current phase. See `game.data__phase_cycle_list`. The score counts up in steps of 2.
        lda board.data__board_square_color_list,x
        beq !next+ // Dark square color
        bmi !vary_square+ // Varying square color
        lda #$0E // Maximum color score
        bpl !next+
    !vary_square:
        lda game.data__phase_cycle_board
        and #$0F
    !next:
        lsr // Halve score to 0 to 7
        sta data__derived_score_adj
        lda game.data__ai_player_ctl
        bpl !return+
        // Invert score if player is dark. Therefore the a dark player on a black square will have score of 7
        // and a dark player on a white square will have a score of 0.
        lda #$07
        sec
        sbc data__derived_score_adj
        sta data__derived_score_adj
    !return:
        rts

    // 7282
    // Find a path that a walking piece can take to reach a destination square without passing through another piece. Up
    // to three different paths may be tested. The squares in each path are stored in a table as offsets from the source
    // square. The table entry is determined by the difference between the source and destination square indexes.
    // Requires:
    // - `idx__curr_move`: Index of the piece within the piece lists.
    // - `idx__selected_piece_destination_row`, `idx__selected_piece_destination_col`: Destination square.
    // - `param__piece_number_moves`: Number of squares the piece can move.
    // Sets:
    // - `flag__is_destination_valid`: Is $80 if a path was found.
    // - `idx__path_square_list`: Squares the piece passes through in reverse order.
    // - `cnt__path_squares`: Number of squares in the path (0 offset).
    // Notes:
    // - `cnt__path_squares` is left as 0 if one of the special paths is used (see `ptr__path_fn_list`). The piece then
    //   moves in a straight line to the last square in the path instead of following the path.
    find_path_to_destination:
        ldy idx__curr_move
        lda data__player_square_idx_list,y
        sta idx__selected_piece_square_offset
        // Convert row and column to a board square index.
        ldy #BOARD_NUM_COLS
        lda #$00
    !loop:
        clc
        adc idx__selected_piece_destination_row
        dey
        bne !loop-
        clc
        adc idx__selected_piece_destination_col
        sta idx__destination_square_offset
        lda #(FLAG_ENABLE/2)
        sta flag__is_destination_valid
        sta flag__path_direction_ctl
        // Calculate difference between the source and destination squares.
        lda idx__destination_square_offset
        sec
        sbc idx__selected_piece_square_offset
        bcs !next+
        eor #$FF
        adc #$01
        asl flag__path_direction_ctl // Moving left or up the board
    !next:
        sta data__square_distance
        ldy #(NUM_PATH_DISTANCES-1) // 0 offset
    !loop:
        cmp data__path_distance_list,y
        beq !found_distance+
        dey
        bpl !loop-
        // The squares are next to each other. No need to find a path.
        lda #$00
        sta cnt__path_squares
        lda idx__destination_square_offset
        sta idx__path_square_list
        asl flag__is_destination_valid
        rts
    !found_distance:
        lda cnt__path_distance_squares_list,y
        sta cnt__path_squares
        lda cnt__path_distance_tries_list,y
        sta cnt__path_tries
        lda idx__path_distance_fn_list,y
        sta idx__path_fn
        lda idx__path_distance_offset_list,y
        bit flag__path_direction_ctl
        bvs !next+
        clc
        adc #PATH_TABLE_DIRECTION_SIZE // Second half of the table contains the paths for moving left or up
    !next:
        sta idx__path_offset
        // Moving 2 squares in a straight line can also be done by walking around the square in the middle if the piece
        // can move 4 squares. Otherwise, or if the destination is on the edge of the board, only the direct path is
        // tested.
        lda data__square_distance
        cmp #$02 // Same row
        bne !check_rows+
        lda param__piece_number_moves
        cmp #$04
        bcc !last_path+
        lda idx__selected_piece_destination_row
        beq !skip_path+
        bne !check_edge+
    !check_rows:
        cmp #(2*BOARD_NUM_COLS) // Same column
        bne !path_loop+
        lda param__piece_number_moves
        cmp #$04
        bcc !last_path+
        lda idx__selected_piece_destination_col
        beq !skip_path+
    !check_edge:
        cmp #(BOARD_NUM_ROWS-1)
        bne !path_loop+
    !skip_path:
        lda idx__path_offset
        clc
        adc #$06 // Skip the first two paths of 3 squares each
        sta idx__path_offset
        jmp !last_path+
    !path_loop:
        jsr check_path
        lda flag__is_destination_valid
        bmi !return+
        dec cnt__path_tries
        bne !path_loop-
    !last_path:
        // Some distances have additional paths that share squares. A routine is used to test these.
        ldy idx__path_fn
        bmi !return+
        lda ptr__path_fn_list,y
        sta ptr__path_fn
        lda ptr__path_fn_list+1,y
        sta ptr__path_fn+1
        jmp (ptr__path_fn)
    !return:
        rts

    // 7348
    // Check if all the squares in a path are empty.
    // Requires:
    // - `cnt__path_squares`: Number of squares to test (0 offset).
    // - `idx__path_offset`: Offset of the path within `data__path_square_offset_list`.
    // - `idx__selected_piece_square_offset`: Source square.
    // Sets:
    // - `idx__path_square_list`: Squares in the path.
    // - `idx__path_offset`: Offset of the next path.
    // - `flag__is_destination_valid`: Is shifted left (to $80) if all of the squares are empty.
    check_path:
        ldx cnt__path_squares
    !loop:
        ldy idx__path_offset
        lda idx__selected_piece_square_offset
        clc
        adc data__path_square_offset_list,y
        sta idx__path_square_list,x
        tay
        lda board.data__square_occupancy_list,y
        bpl skip_path
        inc idx__path_offset
        dex
        bpl !loop-
        asl flag__is_destination_valid
        rts

    // 7368
    // Move the path offset to the start of the next path.
    // Requires:
    // - X: Number of squares left in the path (0 offset).
    // Sets:
    // - `idx__path_offset`: Offset of the next path.
    skip_path:
        inc idx__path_offset
        dex
        bpl skip_path
        rts

    // 747D
    // Check paths that have the same first and last squares, but have a choice of two squares in the middle.
    // Requires:
    // - See `check_path`.
    // Sets:
    // - See `find_path_to_destination`.
    check_path_choose_middle_square:
        lda #$00
        sta cnt__path_squares
        jsr check_path
        lda flag__is_destination_valid
        bpl !return+
        lda idx__path_square_list
        sta idx__path_square_list+2
        lsr flag__is_destination_valid
        jsr check_path
        lda flag__is_destination_valid
        bpl !next+
        inc idx__path_offset // Skip alternative square
        jmp !found_middle_square+
    !next:
        jsr check_path
        lda flag__is_destination_valid
        bpl !return+
    !found_middle_square:
        lda idx__path_square_list
        sta idx__path_square_list+1
        lsr flag__is_destination_valid
        jsr check_path
    !return:
        rts

    // 74B6
    // Check paths that have a choice of two first squares, the same middle square, and a choice of two last squares.
    // Requires:
    // - See `check_path`.
    // Sets:
    // - See `find_path_to_destination`.
    check_path_choose_end_squares:
        lda #$00
        sta cnt__path_squares
        jsr check_path
        lda flag__is_destination_valid
        bpl !next+
        inc idx__path_offset // Skip alternative square
        jmp !found_first_square+
    !next:
        jsr check_path
        lda flag__is_destination_valid
        bpl !return+
    !found_first_square:
        lsr flag__is_destination_valid
        lda idx__path_square_list
        sta idx__path_square_list+2
        jsr check_path
        lda flag__is_destination_valid
        bpl !return+
        lsr flag__is_destination_valid
        lda idx__path_square_list
        sta idx__path_square_list+1
        jsr check_path
        lda flag__is_destination_valid
        bmi !return+
        jsr check_path
    !return:
        rts

    // 74F7
    // Check the path that moves directly through the square in the middle.
    // The paths that walk around the middle square are skipped if they haven't been tested.
    // Requires:
    // - See `check_path`.
    // Sets:
    // - See `find_path_to_destination`.
    check_path_direct:
        lda param__piece_number_moves
        cmp #$04
        bcs !next+
    !loop:
        ldx cnt__path_squares
        jsr skip_path
        dec cnt__path_tries
        bne !loop-
    !next:
        lda #$00
        sta cnt__path_squares
        jsr check_path
        rts

    // 7512
    // Calls the spell check function for the specified spell.
    // Requires:
    // - X: Contains the spell priority index (see `data__spell_check_priority_list`)
    // Sets:
    // - flag__selected_move: Set > $80 if spell selected
    check_cast_spell:
        txa
        asl
        tay
        lda ptr__spell_check_fn_list,y
        sta ptr__check_ai_move
        lda ptr__spell_check_fn_list+1,y
        sta ptr__check_ai_move+1
        jmp (ptr__check_ai_move)

    // 7524
    // Determine if the AI should cast the imprison spell.
    // The spell is considered if the phase is moving towards the AI. It is also considered if the phase is moving
    // towards the opponent, but has a way to go and the AI still has the shift time spell. It is never cast in the
    // phase that would immediately release the piece. The target is selected in the following order:
    // - The opposing spell caster if not standing on a magic square.
    // - A strong piece that has moved in to the AI side of the board (see `find_invading_piece`).
    // - One of the strongest two opposing pieces, 1 out of 4 times (see `find_strong_piece`).
    // The last two are only considered if the phase is moving towards the AI and the opponent can't easily reverse it.
    check_cast_imprison:
        // Check if phase is the strongest phase of the opponent.
        ldx game.data__phase_cycle_board
        lda #$00
        ldy game.data__ai_player_ctl
        bpl !next+
        lda #PHASE_CYCLE_LENGTH
    !next:
        sta temp__phase
        cpx temp__phase
        beq !return+
        // Check phase direction.
        lda #$00
        ldy game.data__ai_player_ctl
        bpl !next+
        lda #FLAG_ENABLE_FF
    !next:
        cmp game.flag__is_phase_towards_dark
        beq !check_caster+
        ldy #SPELL_ID_SHIFT_TIME
        lda (VARPNT),y
        cmp #SPELL_USED
        beq !return+
        lda game.data__ai_player_ctl
        bmi !ai_is_dark+
        cpx #$04
        bcs !check_caster+
    !return:
        rts
    !ai_is_dark:
        cpx #$0C
        bcs !no_cast+
    !check_caster:
        txa
        pha
        jsr check_opposing_caster
        pla
        tax
        lda flag__spell_target_state
        bpl !cast_spell+ // Spell caster is not protected
        // Only use the spell on other pieces if the phase is moving towards the AI.
        lda #$00
        ldy game.data__ai_player_ctl
        bpl !next+
        lda #FLAG_ENABLE_FF
    !next:
        cmp game.flag__is_phase_towards_dark
        bne !no_cast+
        // Don't waste the spell if the opponent can shift time and the AI cannot.
        ldy #SPELL_ID_SHIFT_TIME
        lda (OLDLIN),y // Opponent spells
        cmp #SPELL_USED
        beq !check_phase+
        lda (VARPNT),y // AI spells
        cmp #SPELL_USED
        beq !no_cast+
        lda game.data__curr_player_color
        cmp game.data__ai_player_ctl
        bne !check_phase+
        lda game.data__ai_player_ctl
        bmi !next+
        cpx #$06
        bcs !check_phase+
        rts
    !next:
        cpx #$0A
        bcs !no_cast+
    !check_phase:
        lda game.data__ai_player_ctl
        bmi !next+
        cpx #$0A
        bcc !check_pieces+
        rts
    !next:
        cpx #$06
        bcc !no_cast+
    !check_pieces:
        jsr find_invading_piece
        lda flag__spell_target_state
        bmi !cast_spell+
        jsr find_strong_piece
        lda flag__spell_target_state
        bmi !cast_spell+
    !no_cast:
        rts
    !cast_spell:
        jmp select_spell

    // 75BC
    // Find a strong opposing piece that has moved in to the four columns closest to the AI side of the board.
    // Only the middle 5 rows are checked. Knights and Goblins are ignored. A piece is more likely to be selected if
    // there are many pieces: there is a 1 out of 4 chance with 1 piece, increasing to a certainty with 4 or more
    // pieces.
    // Sets:
    // - `flag__spell_target_state`: Is $80 if a piece was found or $40 if not.
    // - See `get_piece_position` if a piece was found.
    find_invading_piece:
        lda #(FLAG_ENABLE/2)
        sta flag__spell_target_state
        lda #$00
        sta data__highest_strength
        ldx #$FF // Number of pieces found (0 offset)
        lda #$02
        sta idx__invader_row
        lda #$05
        sta cnt__rows
    !row_loop:
        lda #$04
        sta cnt__columns
        lda #$00
        ldy game.data__ai_player_ctl
        bpl !next+
        lda #(BOARD_NUM_COLS-4)
    !next:
        sta idx__invader_col
        ldy idx__invader_row
        lda board.ptr__board_row_occupancy_lo_list,y
        sta FREEZP
        lda board.ptr__board_row_occupancy_hi_list,y
        sta FREEZP+1
    !column_loop:
        ldy idx__invader_col
        lda (FREEZP),y
        bmi !next_column+
        tay
        lda board.data__piece_icon_offset_list,y
        sta temp__icon_offset
        eor game.data__ai_player_ctl
        and #%0000_1000
        beq !next_column+ // AI piece
        // Ignore Knights and Goblins.
        lda game.data__ai_player_ctl
        bpl !ai_is_light+
        lda #KNIGHT_OFFSET
        bpl !next+
    !ai_is_light:
        lda #GOBLIN_OFFSET
    !next:
        cmp temp__icon_offset
        beq !next_column+
        // Add piece to list.
        inx
        tya
        sta data__invader_piece_list,x
        lda board.data__piece_icon_offset_list,y
        tay
        lda game.data__icon_strength_list,y
        sta data__invader_strength_list,x
        cmp data__highest_strength
        bcc !next_column+
        sta data__highest_strength
    !next_column:
        inc idx__invader_col
        dec cnt__columns
        bne !column_loop-
        inc idx__invader_row
        dec cnt__rows
        bne !row_loop-
        // Randomly ignore pieces if only a few found.
        txa
        bmi !return+
        lda RANDOM
        and #$03
        sta temp__random_count
        cpx temp__random_count
        bcc !return+
        // Select the strongest piece.
    !loop:
        lda data__invader_strength_list,x
        cmp data__highest_strength
        beq !found_piece+
        dex
        bpl !loop-
    !return:
        rts
    !found_piece:
        lda data__invader_piece_list,x
        jsr get_piece_position
        asl flag__spell_target_state
        rts

    // 7662
    // Find one of the two strongest opposing pieces that could be targeted by a spell.
    // A piece is only selected 1 out of 4 times.
    // Sets:
    // - `flag__spell_target_state`: Is $80 if a piece was found or $40 if not.
    // - See `get_piece_position` if a piece was found.
    find_strong_piece:
        lda #(FLAG_ENABLE/2)
        sta flag__spell_target_state
        lda RANDOM
        and #$03
        bne !return+
        lda game.data__ai_player_ctl
        bpl !ai_is_light+
        ldy #DJINNI
        jsr check_strong_piece
        ldy #PHOENIX
        jsr check_strong_piece
        rts
    !ai_is_light:
        ldy #DRAGON
        jsr check_strong_piece
        ldy #SHAPESHIFTER
        jsr check_strong_piece
    !return:
        rts

    // 7689
    // Check if a piece is alive, isn't on a magic square and isn't on a square of the opponent color.
    // Requires:
    // - Y: Piece ID.
    // Sets:
    // - `flag__spell_target_state`: Is $80 if the piece can be targeted.
    // - See `get_piece_position` if the piece can be targeted.
    // Notes:
    // - Will exit the calling routine if the piece can be targeted.
    check_strong_piece:
        lda game.data__piece_strength_list,y
        beq !return+
        tya
        jsr get_piece_position
        jsr magic.test_magic_square_selected
        lda game.flag__is_destination_valid
        bmi !return+
        ldx idx__square_offset
        lda board.data__board_square_color_list,x
        bmi !select_piece+ // Varying color
        beq !dark_square+
        lda game.data__ai_player_ctl
        bpl !select_piece+
        rts
    !dark_square:
        lda game.data__ai_player_ctl
        bpl !return+
    !select_piece:
        asl flag__spell_target_state
        pla // Exit calling routine
        pla
    !return:
        rts

    // 76B5
    // Check if the opposing spell caster is protected from spells.
    // Sets:
    // - `flag__spell_target_state`: Is $80 if the spell caster is dead or is on a magic square, or $40 if the spell
    //   caster can be targeted.
    // - See `get_piece_position` if the spell caster is alive.
    check_opposing_caster:
        lda #FLAG_ENABLE
        sta flag__spell_target_state
        ldy #WIZARD
        lda game.data__ai_player_ctl
        bmi !next+
        ldy #SORCERESS
    !next:
        lda game.data__piece_strength_list,y
        beq !return+
        tya
        jsr get_piece_position
        jsr magic.test_magic_square_selected
        lda game.flag__is_destination_valid
        sta flag__spell_target_state
    !return:
        rts

    // 76D6
    // Determine if the AI should cast the shift time spell.
    // If the phase is moving towards the AI, the spell is only cast when the phase is at either end of the cycle: when
    // at the AI strongest phase, or at the weakest phase if the AI has an imprisoned piece. If the phase is moving
    // towards the opponent, the spell is cast once the phase suits the opponent if:
    // - One of the AI pieces is imprisoned and the AI had the first turn, or the opponent has used shift time; or
    // - An opposing piece is imprisoned (which keeps it there for longer); or
    // - Imprison has been used by both players and shift time has been used by the opponent.
    check_cast_shift_time:
        ldy #$00
        lda game.data__ai_player_ctl
        bpl !next+
        ldy #FLAG_ENABLE_FF
    !next:
        cpy game.flag__is_phase_towards_dark
        bne !check_phase+
        lda game.data__phase_cycle_board
        beq !next+
        cmp #PHASE_CYCLE_LENGTH
        bne !return+
    !next:
        sta temp__phase
        ldy #$00
        lda game.data__ai_player_ctl
        bmi !next+
        ldy #PHASE_CYCLE_LENGTH
    !next:
        cpy temp__phase
        beq !cast_spell+
        ldy game.data__player_offset
        lda game.data__imprisoned_icon_list,y
        bpl !cast_spell+
    !return:
        rts
    !check_phase:
        lda game.data__phase_cycle_board
        cmp #(PHASE_CYCLE_LENGTH/2+1)
        php
        ldy game.data__player_offset
        beq !ai_is_light+
        plp
        bcs !next+
    !return:
        rts
    !ai_is_light:
        plp
        bcs !return-
    !next:
        lda game.data__imprisoned_icon_list,y
        bmi !check_opponent+
        lda game.data__curr_player_color
        cmp game.data__ai_player_ctl
        beq !cast_spell+
        ldy #SPELL_ID_SHIFT_TIME
        lda (OLDLIN),y
        cmp #SPELL_USED
        beq !cast_spell+
        rts
    !cast_spell:
        jmp select_spell
    !check_opponent:
        tya
        eor #$01
        tay
        lda game.data__imprisoned_icon_list,y
        bpl !cast_spell-
        ldy #SPELL_ID_IMPRISON
        lda (VARPNT),y
        cmp #SPELL_USED
        bne !return+
        lda (OLDLIN),y
        cmp #SPELL_USED
        bne !return+
        ldy #SPELL_ID_SHIFT_TIME
        lda (OLDLIN),y
        cmp #SPELL_USED
        beq !cast_spell-
    !return:
        rts

    // 7752
    // Determine if the AI should cast the summon elemental spell.
    // The elemental is sent to attack the opposing spell caster if not protected, otherwise a piece that has moved in
    // to the AI side of the board or, 1 out of 4 times, one of the two strongest opposing pieces.
    check_cast_summon_elemental:
        jsr check_opposing_caster
        lda flag__spell_target_state
        bpl !check_imprisoned+
        jsr find_invading_piece
        lda flag__spell_target_state
        bmi !check_imprisoned+
        jsr find_strong_piece
        lda flag__spell_target_state
        bmi !check_color+
        rts
        // An imprisoned piece isn't going anywhere, so wait for the square color to suit the AI.
    !check_imprisoned:
        lda game.data__player_offset
        eor #$01
        tay
        lda data__selected_icon_id
        cmp game.data__imprisoned_icon_list,y
        bne !cast_spell+
    !check_color:
        ldx idx__square_offset
        lda board.data__board_square_color_list,x
        bpl !cast_spell+ // Color doesn't vary
        ldx game.data__phase_cycle_board
        lda game.data__ai_player_ctl
        bpl !ai_is_light+
        cpx #$04
        bcc !cast_spell+
        rts
    !ai_is_light:
        cpx #$0C
        bcs !cast_spell+
        rts
    !cast_spell:
        jmp select_spell

    // 7796
    // Determine if the AI should cast the teleport spell.
    // If the opposing spell caster isn't protected, then a piece from the AI starting column closest to the edge of the
    // board is teleported on top of it. Otherwise, 1 out of 4 times, a piece in a random row of the same column is
    // teleported to the same row (flipped vertically) on the opposite edge of the board if the square color always
    // suits the AI. A Golem or Troll is teleported to the best square in the opposing starting columns instead, but
    // only half of the time.
    check_cast_teleport:
        jsr check_opposing_caster
        lda flag__spell_target_state
        bmi !check_home_piece+
        // Opposing spell caster isn't protected. If imprisoned, wait for the square color to suit the AI.
        lda game.data__player_offset
        eor #$01
        tay
        lda data__selected_icon_id
        cmp game.data__imprisoned_icon_list,y
        bne !find_piece+
        ldy idx__square_offset
        lda board.data__board_square_color_list,y
        bpl !find_piece+
        ldx game.data__phase_cycle_board
        lda game.data__ai_player_ctl
        bmi !ai_is_dark+
        cpx #$0C
        bcs !find_piece+
        rts
    !ai_is_dark:
        cpx #$04
        bcs !return+
        // Find a piece to teleport.
    !find_piece:
        ldy #$05
        ldx #$00
        lda game.data__ai_player_ctl
        bpl !loop+
        ldx #(BOARD_NUM_COLS-1)
    !loop:
        txa
        pha
        lda board.data__square_occupancy_list,x
        bmi !next+
        sta common.param__icon_type_list
        tax
        lda board.data__piece_icon_offset_list,x
        eor game.data__ai_player_ctl
        and #%0000_1000
        bne !next+
        pla
        jmp !attack_caster+
    !next:
        pla
        dey
        bmi !return+
        clc
        adc data__teleport_square_addend_list,y
        tax
        bpl !loop-
    !return:
        rts
        //
    !check_home_piece:
        lda RANDOM
        and #$03
        bne !return-
    !loop:
        lda RANDOM
        and #$0F
        cmp #BOARD_NUM_ROWS
        bcs !loop-
        tay
        lda board.ptr__board_row_occupancy_lo_list,y
        sta FREEZP
        lda board.ptr__board_row_occupancy_hi_list,y
        sta FREEZP+1
        sty magic.idx__board_row
        ldy #$00
        lda game.data__ai_player_ctl
        bpl !next+
        ldy #(BOARD_NUM_COLS-1)
    !next:
        sty magic.idx__board_col
        lda (FREEZP),y
        bmi !return-
        tay
        lda board.data__piece_icon_offset_list,y
        eor game.data__ai_player_ctl
        and #%0000_1000
        bne !return-
        sty common.param__icon_type_list
        lda board.data__piece_icon_offset_list,y
        and #$07
        cmp #GOLEM_OFFSET // Golem or Troll
        beq !find_best_square+
        // Select the same square on the other side of the board.
        lda #(BOARD_NUM_ROWS-1)
        sec
        sbc magic.idx__board_row
        tay
        sta data__player_destination_row_list+1
        lda board.ptr__board_row_occupancy_lo_list,y
        sta FREEZP
        lda board.ptr__board_row_occupancy_hi_list,y
        sta FREEZP+1
        lda board.ptr__color_row_offset_lo_list,y
        sta CURLIN
        lda board.ptr__color_row_offset_hi_list,y
        sta CURLIN+1
        lda magic.idx__board_col
        eor #(BOARD_NUM_COLS-1) // Swap between first and last column
        tay
        sta data__player_destination_col_list+1
        lda (FREEZP),y
        bmi !return+ // Only teleport if the piece can attack
        tay
        lda board.data__piece_icon_offset_list,y
        eor game.data__ai_player_ctl
        // BUG: The original source is missing `and #%0000_1000` here, so this check for an AI piece is never true. The
        // teleport is then rejected, but the source square is still cleared and the teleported piece is lost.
        beq !return+
        ldy data__player_destination_col_list+1
        lda (CURLIN),y
        beq !dark_square+
        bpl !light_square+
        // Varying square color. Only teleport if phase is fully light or fully dark.
        lda game.data__phase_cycle_board
        beq !dark_square+
        cmp #PHASE_CYCLE_LENGTH
        bne !return+
    !light_square:
        lda game.data__ai_player_ctl
        bmi !return+
    !cast_spell:
        jmp select_spell
    !dark_square:
        lda game.data__ai_player_ctl
        bmi !cast_spell-
    !return:
        rts
        // Find the square with the highest score in the opposing starting columns. The same scoring is used as for a
        // normal move.
    !find_best_square:
        lda RANDOM
        lsr
        bcs !return-
        lda #$00
        sta data__curr_highest_move_score
        lda #(BOARD_NUM_ROWS-1)
        sta idx__selected_piece_destination_row
    !row_loop:
        lda #$02
        sta cnt__columns
        lda #(BOARD_NUM_COLS-3)
        ldy game.data__ai_player_ctl
        bpl !next+
        lda #$01
    !next:
        sta idx__selected_piece_destination_col
    !column_loop:
        jsr get_score_square
        lda flag__is_destination_valid
        bpl !next+
        lsr flag__is_destination_valid
        lda data__derived_score_adj
        cmp data__curr_highest_move_score
        bcc !next+
        .const MINIMUM_TELEPORT_SCORE = $30
        cmp #MINIMUM_TELEPORT_SCORE
        bcc !next+
        sta data__curr_highest_move_score
        lda idx__selected_piece_destination_col
        sta data__player_destination_col_list+1
        lda idx__selected_piece_destination_row
        sta data__player_destination_row_list+1
    !next:
        inc idx__selected_piece_destination_col
        dec cnt__columns
        bne !column_loop-
        dec idx__selected_piece_destination_row
        bpl !row_loop-
        lda data__curr_highest_move_score
        beq !return+
        jmp select_spell
    !return:
        rts
        // Teleport piece on to the opposing spell caster.
    !attack_caster:
        lda magic.idx__board_row
        sta data__player_destination_row_list+1
        lda magic.idx__board_col
        sta data__player_destination_col_list+1
        lda common.param__icon_type_list
        jsr get_piece_position
        jmp select_spell

    // 7905
    // Determine if the AI should cast the exchange spell.
    // Hint: never :)
    check_cast_exchange:
        rts

    // 7906
    // Determine if the AI should cast the revive spell.
    // One of the two strongest pieces will be revived if there is an empty, non-magic square next to the spell caster
    // that has a color that suits the AI. See `magic.check_empty_non_magic_surrounding_square`.
    check_cast_revive:
        lda idx__selected_square_row
        sta board.data__curr_icon_row
        lda idx__selected_square_col
        sta board.data__curr_icon_col
        jmp magic.check_empty_non_magic_surrounding_square // Source falls through, but the routine is in another file

    // 799E
    // Determine if the AI should cast the heal spell.
    // Only the spell caster and the two strongest pieces are healed. The Shapeshifter isn't checked as it has no
    // strength of its own (it has the strength of its opponent in a challenge).
    check_cast_heal:
        lda game.data__ai_player_ctl
        bmi !ai_is_dark+
        ldy #WIZARD
        jsr check_piece_needs_heal
        ldy #DJINNI
        jsr check_piece_needs_heal
        ldy #PHOENIX
        jsr check_piece_needs_heal
        rts
    !ai_is_dark:
        ldy #SORCERESS
        jsr check_piece_needs_heal
        ldy #DRAGON
        jsr check_piece_needs_heal
        rts

    // 79BE
    // Select the heal spell if a piece is alive, has a low strength and isn't on a magic square (pieces on magic
    // squares can't be healed by a spell, but will heal by themselves).
    // Requires:
    // - Y: Piece ID.
    // Notes:
    // - Will exit the calling routine if the spell is selected.
    check_piece_needs_heal:
        lda game.data__piece_strength_list,y
        beq !return+
        .const MAXIMUM_HEAL_STRENGTH = $06
        cmp #MAXIMUM_HEAL_STRENGTH
        bcs !return+
        tya
        jsr get_piece_position
        jsr magic.test_magic_square_selected
        lda game.flag__is_destination_valid
        bpl !next+
    !return:
        rts
    !next:
        pla // Exit calling routine
        pla
        jmp select_spell

    // 79D9
    // Find row and column of a specified icon.
    // Requires:
    // - A: icon ID of piece to find the position for
    // Sets:
    // - X, `idx__square_offset`: square index of found icon
    // - Y, `magic.idx__board_row`: board row of found icon
    // - A, `magic.idx__board_col`: board column of found icon
    get_piece_position:
        sta data__selected_icon_id
        // Find the square occupied by the spell caster.
        ldx #(BOARD_SIZE-1) // 0 offset
    !loop:
        cmp board.data__square_occupancy_list,x
        beq !next+
        dex
        bpl !loop-
    !next:
        txa
        sta idx__square_offset
        // Find board row and column. This is done by adding subtracting 9 (number of board columns) from the index
        // until the index is less than 0. Each time we subtract we increment the row counter. The column is then
        // determined by adding 9 again to the total. eg if say 15, we subtract 9 (row 0) and then subtract 9 again (row
        // 1 and  result is -3). Row is 1 as we add 9 back, so column is 6.
        ldy #$00
    !loop:
        sec
        sbc #BOARD_NUM_COLS
        bcc !next+
        iny
        bcs !loop-
    !next:
        adc #BOARD_NUM_COLS
        sta magic.idx__board_col
        sty magic.idx__board_row
        rts

    // 7A62
    cast_imprison:
        jsr set_square_spell_target
        jmp magic.select_imprison_icon

    // 7A68
    cast_shift_time:
        jmp magic.spell_select_shift_time

    // 7A6B
    cast_summon_elemental:
        jsr set_icon_spell_target
        jmp magic.summon_elemental

    // 7A71
    cast_heal:
        jsr set_square_spell_target
        jmp magic.select_heal_icon

    // 7A77
    cast_teleport:
        jsr set_square_spell_target
        jmp magic.select_teleport_icon

    // 7A7D
    cast_exchange:
        rts

    // 7A7E
    // Cast the revive spell.
    // The list of dead icons isn't displayed for the AI. The revived icon is placed on the edge of the board and then
    // moves to the selected square.
    cast_revive:
        jsr set_icon_spell_target
        .const REVIVE_LEFT_X_POS = $02
        .const REVIVE_RIGHT_X_POS = $92
        .const REVIVE_Y_POS = $57
        ldy #REVIVE_LEFT_X_POS
        lda game.data__ai_player_ctl
        bpl !next+
        ldy #REVIVE_RIGHT_X_POS
    !next:
        sty board.data__sprite_curr_x_pos_list
        lda #REVIVE_Y_POS
        sta board.data__sprite_curr_y_pos_list
        ldx data__revive_icon_type
        stx common.param__icon_type_list
        lda board.data__piece_icon_offset_list,x
        sta common.param__icon_offset_list
        jmp magic.select_revive_square

    // 7AB2
    // Set an icon (eg an elemental) to move to the target square of the spell.
    // Requires:
    // - See `get_spell_target_pos`.
    // Sets:
    // - `data__sprite_target_x_pos`, `data__sprite_target_y_pos`: Position of the target square.
    set_icon_spell_target:
        jsr get_spell_target_pos
        sta data__sprite_target_x_pos
        sty data__sprite_target_y_pos
        rts

    // 7ABC
    // Get the sprite position of the target square of the spell.
    // Requires:
    // - `data__spell_target_row`, `data__spell_target_col`: Target board square of the spell.
    // Sets:
    // - `idx__selected_square_row`, `idx__selected_square_col`: Board square to select after the sprite arrives.
    // - A: Sprite X position.
    // - Y: Sprite Y position.
    get_spell_target_pos:
        lda data__spell_target_col
        sta idx__selected_square_col
        ldy data__spell_target_row
        sty idx__selected_square_row
        ldx #$04 // Special code used to not set sprite position registers
        jsr board.convert_coord_sprite_pos
        rts

    // 9D06
    // Select an attack up or down if there is no impermeable barrier between the AI and the opponent.
    // Requires:
    // - X: Player controlled by the AI.
    // - `idx__arena_row`, `idx__arena_col`: Location of the AI icon.
    // Sets:
    // - `challenge.data__ai_y_move_list`: Attack direction.
    // - `flag__is_action_required`: Is $40 if an attack was selected. Is not changed if a barrier is in the way.
    // Preserves:
    // - X
    // Notes:
    // - `check_barrier` will exit this routine if there is an impermeable barrier in the way.
    // - Barriers are only found on even rows and columns, and never in column 0.
    select_vertical_attack:
        txa
        eor #$01
        tay
        lda board.data__sprite_curr_y_pos_list,y
        sec
        sbc #$10
        lsr
        lsr
        lsr
        lsr
        sec
        sbc idx__arena_row
        beq !same_row+
        bcs !check_down+
        eor #$FF
        adc #$01
        sta cnt__arena_squares
    !loop:
        lda idx__arena_row
        sec
        sbc cnt__arena_squares
        tay
        lda idx__arena_col
        beq !attack_up+
        lsr
        bcs !attack_up+
        lda idx__arena_col
        jsr check_barrier
        dec cnt__arena_squares
        bne !loop-
    !attack_up:
        lsr flag__is_action_required
        lda #ATTACK_LEFT_UP
        sta challenge.data__ai_y_move_list,x
        rts
    !same_row:
        lda flag__is_opponent_up
        bmi !attack_up-
        bpl !attack_down+
    !check_down:
        sta cnt__arena_squares
    !loop:
        lda idx__arena_row
        clc
        adc cnt__arena_squares
        tay
        lda idx__arena_col
        beq !attack_down+
        lsr
        bcs !attack_down+
        lda idx__arena_col
        jsr check_barrier
        dec cnt__arena_squares
        bne !loop-
    !attack_down:
        lsr flag__is_action_required
        lda #ATTACK_RIGHT_DOWN
        sta challenge.data__ai_y_move_list,x
        rts

    // 9D75
    // Select an attack left or right if there is no impermeable barrier between the AI and the opponent.
    // Requires:
    // - X: Player controlled by the AI.
    // - `idx__arena_row`, `idx__arena_col`: Location of the AI icon.
    // Sets:
    // - `challenge.data__ai_x_move_list`: Attack direction.
    // - `flag__is_action_required`: Is $40 if an attack was selected. Is not changed if a barrier is in the way.
    // Preserves:
    // - X
    // Notes:
    // - See `select_vertical_attack`.
    select_horizontal_attack:
        txa
        eor #$01
        tay
        lda board.data__sprite_curr_x_pos_list,y
        sec
        sbc #$04
        lsr
        lsr
        lsr
        sec
        sbc idx__arena_col
        beq !same_col+
        bcs !check_right+
        eor #$FF
        adc #$01
        sta cnt__arena_squares
    !loop:
        lda idx__arena_col
        sec
        sbc cnt__arena_squares
        tay
        lda idx__arena_row
        lsr
        bcs !attack_left+
        tya
        ldy idx__arena_row
        jsr check_barrier
        dec cnt__arena_squares
        bne !loop-
    !attack_left:
        lsr flag__is_action_required
        lda #ATTACK_LEFT_UP
        sta challenge.data__ai_x_move_list,x
        rts
    !same_col:
        lda flag__is_opponent_left
        bmi !attack_right+ // BUG: Attacks in the wrong direction. The vertical check does this correctly.
        bpl !attack_left-
    !check_right:
        sta cnt__arena_squares
    !loop:
        lda idx__arena_col
        clc
        adc cnt__arena_squares
        tay
        lda idx__arena_row
        lsr
        bcs !attack_right+
        tya
        ldy idx__arena_row
        jsr check_barrier
        dec cnt__arena_squares
        bne !loop-
    !attack_right:
        lsr flag__is_action_required
        lda #ATTACK_RIGHT_DOWN
        sta challenge.data__ai_x_move_list,x
        rts
    !execute_move:
        jmp execute_move

    // 9DE4
    // Avoid the opponent while the AI weapon is recharging.
    // The AI will act as normal if the opponent isn't attacking and the opponent weapon will take at least as long to
    // recharge, or if the AI is a Banshee that is currently screaming.
    // Requires:
    // - X: Player controlled by the AI.
    // Preserves:
    // - X
    evade_opponent:
        txa
        eor #$01
        tay
        lda challenge.data__player_weapon_sprite_speed_list,y
        bne dodge_attack
        lda common.param__icon_offset_list,x
        cmp #BANSHEE_OFFSET
        bne !next+
        lda challenge.data__player_weapon_sprite_speed_list,x
        beq !next+
        jmp select_challenge_move
    !next:
        lda challenge.cnt__player_cooldown_delay_list,y
        beq dodge_attack
        cmp challenge.cnt__player_cooldown_delay_list,x
        bcc dodge_attack
        jmp select_challenge_move

    // 9E09
    // Move out of the line of fire.
    // If the opponent is on the same row, column or diagonal as the AI, then move away from that line. The AI also
    // moves away from the opponent if closer than the safe distance. The Phoenix doesn't dodge. It attacks
    // instead, as it can't be harmed while it is on fire.
    // Requires:
    // - X: Player controlled by the AI.
    // Preserves:
    // - X
    dodge_attack:
        lda data__opponent_y_distance
        cmp data__dodge_y_distance_list,x
        bcs !check_column+
        lda common.param__icon_offset_list,x
        cmp #PHOENIX_OFFSET
        bne !next+
        lda challenge.cnt__player_cooldown_delay_list,x
        bne !next+
        jmp challenge.attack_player_left // Direction isn't important
    !next:
        jsr move_to_safe_y
        jsr move_to_safe_x
        lda flag__is_action_required
        bpl !execute_move-
        jmp move_last_direction
    !check_column:
        lda data__opponent_x_distance
        cmp data__dodge_x_distance_list,x
        bcs !check_diagonal+
        lda common.param__icon_offset_list,x
        cmp #PHOENIX_OFFSET
        bne !next+
        lda challenge.cnt__player_cooldown_delay_list,x
        bne !next+
        jmp challenge.attack_player_down // Direction isn't important
    !next:
        jsr move_to_safe_x
        jsr move_to_safe_y
        lda flag__is_action_required
        bpl !execute_move+
        jmp move_last_direction
    !check_diagonal:
        lda data__opponent_x_distance
        sec
        sbc data__opponent_y_distance
        bcs !next+
        eor #$FF
        adc #$01
    !next:
        cmp data__dodge_x_distance_list,x
        bcc !next+
        jmp move_last_direction // Not in the line of fire
    !next:
        lda data__opponent_x_distance
        cmp data__opponent_y_distance
        bcs !next+
        jsr move_away_y
        jsr move_towards_x
        lda flag__is_action_required
        bpl !execute_move+
    !next:
        jsr move_away_x
        jsr move_towards_y
        lda flag__is_action_required
        bpl !execute_move+
        jsr move_away_y
        jsr move_towards_x
    !execute_move:
        jmp execute_move

    // 9E8F
    // Select a vertical move towards the opponent. See `move_up` for details.
    move_towards_y:
        lda flag__is_opponent_up
        bmi move_up
        bpl move_down

    // 9E96
    // Select a vertical move away from the opponent if closer than the safe distance. See `move_up` for details.
    move_to_safe_y:
        lda data__opponent_y_distance
        cmp data__safe_distance_list,x
        bcs !return+

    // 9E9E
    // Select a vertical move away from the opponent. See `move_up` for details.
    move_away_y:
        lda flag__is_opponent_up
        bmi move_down

    // 9EA3
    // Select a move up if not at the top of the arena and there is no impermeable barrier in the way.
    // Requires:
    // - X: Player controlled by the AI.
    // - `idx__arena_row`, `idx__arena_col`: Location of the AI icon.
    // Sets:
    // - `challenge.data__ai_y_move_list`: Number of pixels to move. The high bit is set when moving up.
    // - `flag__is_action_required`: The high bit is cleared if a move was selected.
    // - `idx__arena_row`: Row that the AI icon will be on after the move.
    // Preserves:
    // - X
    // Notes:
    // - `check_barrier` will exit this routine if there is an impermeable barrier in the way.
    move_up:
        lda board.data__sprite_curr_y_pos_list,x
        cmp #(ARENA_MIN_Y_POS+MOVE_DISTANCE)
        bcc !return+
        // Barriers can only be in the way if on an even column and moving on to an even row.
        lda idx__arena_col
        lsr
        bcs !next+
        lda idx__arena_row
        lsr
        bcc !next+
        lda idx__arena_col
        ldy idx__arena_row
        dey
        jsr check_barrier
    !next:
        lsr flag__is_action_required
        lda #(FLAG_ENABLE+MOVE_DISTANCE)
        sta challenge.data__ai_y_move_list,x
        lda board.data__sprite_curr_y_pos_list,x
        sec
        sbc #MOVE_DISTANCE
        jmp set_arena_row
    !return:
        rts

    // 9ED2
    // Select a move down if not at the bottom of the arena and there is no impermeable barrier in the way.
    // See `move_up` for details.
    move_down:
        lda board.data__sprite_curr_y_pos_list,x
        cmp #(ARENA_MAX_Y_POS-MOVE_DISTANCE)
        bcs !return-
        lda idx__arena_col
        lsr
        bcs !next+
        lda idx__arena_row
        lsr
        bcc !next+
        lda idx__arena_col
        ldy idx__arena_row
        iny
        jsr check_barrier
    !next:
        lsr flag__is_action_required
        lda #MOVE_DISTANCE
        sta challenge.data__ai_y_move_list,x
        clc
        adc board.data__sprite_curr_y_pos_list,x
        jmp set_arena_row

    // 9EFE
    // Select a horizontal move towards the opponent. See `move_left` for details.
    move_towards_x:
        lda flag__is_opponent_left
        bmi move_left
        bpl move_right

    // 9F05
    // Select a horizontal move away from the opponent if closer than the safe distance. See `move_left` for details.
    move_to_safe_x:
        lda data__opponent_x_distance
        cmp data__safe_distance_list,x
        bcs !return+

    // 9F0D
    // Select a horizontal move away from the opponent. See `move_left` for details.
    move_away_x:
        lda flag__is_opponent_left
        bmi move_right

    // 9F12
    // Select a move left if not on the left side of the arena and there is no impermeable barrier in the way.
    // Requires:
    // - X: Player controlled by the AI.
    // - `idx__arena_row`, `idx__arena_col`: Location of the AI icon.
    // Sets:
    // - `challenge.data__ai_x_move_list`: Number of pixels to move. The high bit is set when moving left.
    // - `flag__is_action_required`: The high bit is cleared if a move was selected.
    // - `idx__arena_col`: Column that the AI icon will be on after the move.
    // Preserves:
    // - X
    // Notes:
    // - `check_barrier` will exit this routine if there is an impermeable barrier in the way.
    move_left:
        lda board.data__sprite_curr_x_pos_list,x
        cmp #ARENA_MIN_AI_X_POS
        bcc !return+
        // Barriers can only be in the way if on an even row and moving on to an even column.
        lda idx__arena_col
        lsr
        bcc !next+
        lda idx__arena_row
        lsr
        bcs !next+
        ldy idx__arena_col
        dey
        tya
        ldy idx__arena_row
        jsr check_barrier
    !next:
        lda #(FLAG_ENABLE+MOVE_DISTANCE)
        sta challenge.data__ai_x_move_list,x
        lsr flag__is_action_required
        dec idx__arena_col
    !return:
        rts

    // 9F3C
    // Select a move right if not on the right side of the arena and there is no impermeable barrier in the way.
    // See `move_left` for details.
    move_right:
        lda board.data__sprite_curr_x_pos_list,x
        cmp #ARENA_MAX_AI_X_POS
        bcs !return-
        lda idx__arena_col
        lsr
        bcc !next+
        lda idx__arena_row
        lsr
        bcs !next+
        ldy idx__arena_col
        iny
        tya
        ldy idx__arena_row
        jsr check_barrier
    !next:
        lda #MOVE_DISTANCE
        sta challenge.data__ai_x_move_list,x
        lsr flag__is_action_required
        inc idx__arena_col
        rts

    // 9F66
    // Move in the same direction as the last move.
    // A random direction is selected if the AI can't move in that direction, or approximately 1 out of 256 times.
    // Requires:
    // - X: Player controlled by the AI.
    // - `challenge.data__player_direction_flag_list`: Last direction moved. Bit 7 is set for a vertical move (bit 0 is
    //   set for up) and bit 6 is set for a horizontal move (bit 1 is set for left).
    // Preserves:
    // - X
    move_last_direction:
        lda RANDOM
        beq move_last_direction
        cmp #$03
        beq move_random
        lda challenge.data__player_direction_flag_list,x
        bpl !check_horizontal+
        lsr
        bcs !move_up+
        jsr move_down
        jmp !check_horizontal+
    !move_up:
        jsr move_up
    !check_horizontal:
        lda challenge.data__player_direction_flag_list,x
        and #%0100_0010
        cmp #%0100_0000
        bcs !next+
        lda flag__is_action_required
        bmi move_random
        jmp execute_move
    !next:
        beq !move_right+
        jsr move_left
        lda flag__is_action_required
        bmi move_random
        jmp execute_move
    !move_right:
        jsr move_right
        lda flag__is_action_required
        bmi move_random
        jmp execute_move

    // 9FA9
    // Move in a random direction.
    // Starts with a random axis and then tries a random direction. The other direction is tried if the first is
    // blocked. The other axis is tried if both directions are blocked. If a move is found, then there is an even chance
    // that a move in the other axis will be added so that the icon moves diagonally.
    // Requires:
    // - X: Player controlled by the AI.
    // Preserves:
    // - X
    move_random:
        lda #(FLAG_ENABLE/2) // Will be shifted to 0 after both axes are tried
        sta flag__random_axis_ctl
        lda RANDOM
        lsr
        bcs !horizontal+
    !vertical:
        asl flag__random_axis_ctl
        lda #$02
        sta cnt__random_tries
        lda RANDOM
        lsr
        bcs !try_up+
        dec cnt__random_tries
        jsr move_down
        lda flag__is_action_required
        bpl !move_selected+
    !try_up:
        dec cnt__random_tries
        jsr move_up
        lda flag__is_action_required
        bpl !move_selected+
        lda cnt__random_tries
        beq !next+ // Already tried down
        jsr move_down
        lda flag__is_action_required
        bpl !move_selected+
    !next:
        lda flag__random_axis_ctl
        bne !horizontal+
    !move_selected:
        lda flag__random_axis_ctl
        beq execute_move
        lda RANDOM
        lsr
        bcs !horizontal+
        jmp execute_move
    !horizontal:
        asl flag__random_axis_ctl
        // The next two instructions are `eor $4E4F`, `bit $43` in the snapshot that was used for this project (memory
        // location $9FFB). These are the characters "MON$C" and have been written over the original code, so the
        // number of tries isn't set. 44 other copies of the game were checked and all have the code shown below.
        lda #$02
        sta cnt__random_tries
        lda RANDOM
        lsr
        bcs !try_left+
        dec cnt__random_tries
        jsr move_right
        lda flag__is_action_required
        bpl !move_selected+
    !try_left:
        dec cnt__random_tries
        jsr move_left
        lda flag__is_action_required
        bpl !move_selected+
        lda cnt__random_tries
        beq !next+ // Already tried right
        jsr move_right
        lda flag__is_action_required
        bpl !move_selected+
    !next:
        lda flag__random_axis_ctl
        beq execute_move
        jmp !vertical-
    !move_selected:
        lda flag__random_axis_ctl
        beq execute_move
        lda RANDOM
        lsr
        bcc execute_move
        jmp !vertical-

    // A03F
    // Move the icon by one pixel in each of the selected directions.
    // Requires:
    // - X: Player controlled by the AI.
    // - `challenge.data__ai_x_move_list`, `challenge.data__ai_y_move_list`: Number of pixels left to move. The high bit
    //   is set if moving left or up.
    // Preserves:
    // - X
    execute_move:
        lda challenge.data__ai_x_move_list,x
        beq !move_vertical+
        bmi !move_left+
        dec challenge.data__ai_x_move_list,x
        jsr challenge.move_player_right
        jmp !move_vertical+
    !move_left:
        dec challenge.data__ai_x_move_list,x
        jsr challenge.move_player_left
    !move_vertical:
        lda challenge.data__ai_y_move_list,x
        beq !return+
        bmi !move_up+
        dec challenge.data__ai_y_move_list,x
        jmp challenge.move_player_down
    !move_up:
        dec challenge.data__ai_y_move_list,x
        jmp challenge.move_player_up
    !return:
        rts

    // A069
    // Convert a sprite Y position to an arena row. Each row is 16 pixels high.
    // Requires:
    // - A: Sprite Y position.
    // Sets:
    // - `idx__arena_row`: Closest row.
    // Preserves:
    // - X, Y
    set_arena_row:
        sta temp__sprite_y_pos
        sec
        sbc #$10
        lsr
        lsr
        lsr
        lsr
        sta idx__arena_row
        lda temp__sprite_y_pos
        and #$0F
        cmp #$08
        bcc !return+
        inc idx__arena_row
    !return:
        rts

    // A083
    // Check if there is an impermeable barrier at an arena location.
    // Requires:
    // - A: Arena column.
    // - Y: Arena row.
    // Preserves:
    // - X
    // Notes:
    // - Will exit the calling routine if an impermeable barrier is found.
    check_barrier:
        pha
        lda challenge.ptr__screen_barrier_row_offset_lo_list,y
        sta FREEZP
        // BUG: The high byte is read from the next row. The wrong screen location is checked if the next row is on a
        // different memory page. This occurs for rows 2, 5, 8 and 10 (which reads past the end of the list).
        iny
        lda challenge.ptr__screen_barrier_row_offset_hi_list,y
        sta FREEZP+1
        pla
        tay
        lda (FREEZP),y
        beq !return+ // No barrier
        // BUG: This looks like it should convert the barrier character to a barrier type (0 to 2), but the first branch
        // is always taken. The state of the first barrier type is therefore used for all barriers.
        ldy #$00
        beq !next+
        bpl !skip+
        iny
    !skip:
        iny
    !next:
        lda challenge.flag__phase_state_list,y
        bpl !return+ // Barrier is permeable
        pla // Exit calling routine
        pla
    !return:
        rts
}

//---------------------------------------------------------------------------------------------------------------------
// Assets
//---------------------------------------------------------------------------------------------------------------------
.segment Assets

//---------------------------------------------------------------------------------------------------------------------
// Private assets.
.namespace private {
    // 6D27
    // Spell check priority list (reverse order).
    data__spell_check_priority_list:
        .byte SPELL_ID_HEAL, SPELL_ID_REVIVE, SPELL_ID_EXCHANGE, SPELL_ID_TELEPORT
        .byte SPELL_ID_SUMMON_ELEMENTAL, SPELL_ID_SHIFT_TIME, SPELL_ID_IMPRISON

    // 6D2E
    // Spell check subroutine index.
    ptr__spell_check_fn_list:
        .word check_cast_heal, check_cast_revive, check_cast_exchange, check_cast_teleport
        .word check_cast_summon_elemental, check_cast_shift_time, check_cast_imprison

    // 721F
    // List of occupancy score preferences for each square on the board. The higher the number, the more desirable the
    // location.
    data__square_occupancy_preference_list:
        .const PREF = $28
        .byte PREF+0, PREF+0, PREF+0, PREF+1, PREF+5, PREF+1, PREF+0, PREF+0, PREF+0
        .byte PREF-1, PREF+0, PREF+0, PREF+1, PREF+2, PREF+1, PREF+0, PREF+0, PREF-1
        .byte PREF+0, PREF+0, PREF+0, PREF+1, PREF+2, PREF+1, PREF+0, PREF+0, PREF+0
        .byte PREF+0, PREF+0, PREF+1, PREF+1, PREF+2, PREF+1, PREF+1, PREF+0, PREF+0
        .byte PREF+6, PREF+0, PREF+0, PREF+1, PREF+5, PREF+1, PREF+0, PREF+0, PREF+6
        .byte PREF+0, PREF+0, PREF+1, PREF+1, PREF+2, PREF+1, PREF+1, PREF+0, PREF+0
        .byte PREF+0, PREF+0, PREF+0, PREF+1, PREF+2, PREF+1, PREF+0, PREF+0, PREF+0
        .byte PREF-1, PREF+0, PREF+0, PREF+1, PREF+2, PREF+1, PREF+0, PREF+0, PREF-1
        .byte PREF+0, PREF+0, PREF+0, PREF+1, PREF+5, PREF+1, PREF+0, PREF+0, PREF+0

    // 7270
    // Difference between the source and destination square indexes for each move that needs a path.
    // A piece can walk up to 4 squares, so any difference that is not in the list is a square next to the source
    // square.
    data__path_distance_list:
        .byte 02, 03, 04, 06, 07, 08, 10, 11, 12, 16, 17, 18, 19, 20, 26, 27, 28, 36

    // 736F
    // Offsets from the source square of each square that a piece passes through to reach the destination square.
    // The squares are stored in order, starting with the square next to the source square. The destination square is
    // not included. See `find_path_to_destination`.
    data__path_square_offset_list:
        // Moving right or down.
        .byte  -1,  -2,  -3,   9,   8,   7,  -1,  -2,   8,   7       // Distance 6
        .byte   1,   2,   3,   9,  10,  11,   1,   2,  10,  11       // Distance 3, 4, 12
        .byte   9,  18,  27,  -1,   8,  17,   9,   8,  18,  17       // Distance 26
        .byte   9,  18,  27,   1,  10,  19,   9,  10,  18,  19       // Distance 27, 28, 36
        .byte   9,  18,  17,  -1,  -2,   7,  -1,   9,   8,   7,  17  // Distance 16
        .byte   9,  18,  19,   1,   2,  11,   9,   1,  10,  11,  19  // Distance 20
        .byte  -9,  -8,  -7,   9,  10,  11,   1                      // Distance 2
        .byte   1,  10,  19,  -1,   8,  17,   9                      // Distance 18
        .byte  -1,  -2,   9,   8                                     // Distance 7
        .byte   1,   2,   9,  10                                     // Distance 11
        .byte   9,  18,  -1,   8                                     // Distance 17
        .byte   9,  18,   1,  10                                     // Distance 19
        .byte  -1,   9                                               // Distance 8
        .byte   1,   9                                               // Distance 10
        // Moving left or up.
        .byte   1,   2,   3,  -9,  -8,  -7,   1,   2,  -8,  -7       // Distance 6
        .byte  -1,  -2,  -3,  -9, -10, -11,  -1,  -2, -10, -11       // Distance 3, 4, 12
        .byte  -9, -18, -27,   1,  -8, -17,  -9,  -8, -18, -17       // Distance 26
        .byte  -9, -18, -27,  -1, -10, -19,  -9, -10, -18, -19       // Distance 27, 28, 36
        // BUG: The last offset should be -17. The AI checks (and walks over) the wrong square if this path is used.
        .byte  -9, -18, -17,   1,   2,  -7,  -9,   1,  -8,  -7,  17  // Distance 16
        .byte  -1,  -2, -11,  -9, -18, -19,  -9,  -1, -10, -11, -19  // Distance 20
        .byte  -9, -10, -11,   9,   8,   7,  -1                      // Distance 2
        .byte   1,  -8, -17,  -1, -10, -19,  -9                      // Distance 18
        .byte  -9,  -8,   1,   2                                     // Distance 7
        .byte  -9, -10,  -1,  -2                                     // Distance 11
        .byte  -9,  -8,   1,  -8                                     // Distance 17
        .byte  -9, -18,  -1, -10                                     // Distance 19
        .byte  -9,   1                                               // Distance 8
        .byte  -9,  -1                                               // Distance 10

    // 742F
    // Offset of the first path in `data__path_square_offset_list` for each distance.
    idx__path_distance_offset_list:
        .byte $3E, $0A, $0A, $00, $4C, $5C, $5E, $50, $0A, $28, $54, $45, $58, $33, $14, $1E, $1E, $1E

    // 7441
    // Number of squares in each path (0 offset) for each distance.
    cnt__path_distance_squares_list:
        .byte 02, 01, 02, 02, 01, 00, 00, 01, 02, 02, 01, 02, 01, 02, 02, 01, 02, 02

    // 7453
    // Number of different paths to test for each distance.
    cnt__path_distance_tries_list:
        .byte 02, 01, 01, 02, 02, 02, 02, 02, 02, 02, 02, 02, 02, 02, 02, 01, 02, 01

    // 7465
    // Offset of the routine in `ptr__path_fn_list` used to test more paths after the above paths have been tested.
    // $FF if there are no more paths.
    idx__path_distance_fn_list:
        .byte 04, $FF, $FF, 00, $FF, $FF, $FF, $FF, 00, 02, $FF, 04, $FF, 02, 00, $FF, 00, $FF

    // 7477
    // Routines used to test additional paths.
    ptr__path_fn_list:
        .word check_path_choose_middle_square, check_path_choose_end_squares, check_path_direct

    // 77F5
    // Used to find a piece in the AI starting column that can be teleported.
    // Each value (read in reverse order) is added to the board square index, so that the rows are tested from the edges
    // of the board towards the middle: 0, 2, 6, 4, 1, -1
    data__teleport_square_addend_list: .byte -18, -27, 18, 36, 18

    // 7A54
    // Spell cast routines. The order matches `data__spell_check_priority_list`.
    ptr__spell_cast_fn_list:
        .word cast_heal, cast_revive, cast_exchange, cast_teleport
        .word cast_summon_elemental, cast_shift_time, cast_imprison

    // 7F27
    // Attack range of each icon. The AI will try to line up an attack if closer than this distance.
    data__icon_attack_range_list:
        //    UC   WZ   AR   GM   VK   DJ   PH   KN
        .byte $8A, $74, $54, $4E, $42, $74, $0F, $0C
        //    BK   SR   MC   TL   SS   DG   BS   GB
        .byte $8F, $7E, $46, $4E, $00, $5C, $0F, $0C
        //    AE   FE   EE   WE
        .byte $5F, $6F, $4E, $47

    // 7F3B
    // Distance that the AI tries to keep from each type of opponent when the AI can't attack.
    data__icon_safe_distance_list:
        //    UC   WZ   AR   GM   VK   DJ   PH   KN
        .byte $4E, $42, $2C, $30, $24, $42, $14, $0F
        //    BK   SR   MC   TL   SS   DG   BS   GB
        .byte $49, $42, $28, $30, $00, $34, $14, $0F
        //    AE   FE   EE   WE
        .byte $2C, $37, $30, $21

    // 7F4F
    // Distance either side of the opponent in which the AI could be hit by the opponent weapon.
    data__icon_dodge_distance_list:
        //    UC   WZ   AR   GM   VK   DJ   PH   KN
        .byte $06, $08, $06, $09, $06, $08, $15, $06
        //    BK   SR   MC   TL   SS   DG   BS   GB
        .byte $07, $06, $08, $09, $00, $07, $15, $06
        //    AE   FE   EE   WE
        .byte $08, $08, $09, $08
}

//---------------------------------------------------------------------------------------------------------------------
// Variables
//---------------------------------------------------------------------------------------------------------------------
.segment Variables

// BF16
// AI aggression adjustment used to adjust the challenge move strategy.
data__challenge_aggression_score: .byte $00

// BD26
// Player that is controlled by the AI in a challenge (0 for light, 1 for dark). Alternates between both players if the
// AI is playing itself.
idx__challenge_player: .byte $00

// BD52
// Type of icon to be revived by the AI.
data__revive_icon_type: .byte $00

// BD6C
// Number of updates left before each challenge player attacks. Is 0 if no attack is selected.
cnt__attack_delay_list: .byte $00, $00

//---------------------------------------------------------------------------------------------------------------------
// Private variables.
.namespace private {
    // BCFE
    // Is $80 until the AI has selected a move or an attack.
    flag__is_action_required: .byte $00

    // BCFE
    // Is $80 when the sprite has reached the target position.
    flag__is_at_target: .byte $00

    // BD12
    // Adjustment of the move score if the destination square is occupied by an opponent.
    data__opponent_score: .byte $00

    // BD15
    // Y position that the selection square or icon is moving towards.
    data__sprite_target_y_pos: .byte $00

    // BD17
    // X position that the selection square or icon is moving towards.
    data__sprite_target_x_pos: .byte $00

    // BD28
    // Board column of the square to be selected by the AI.
    // Contains the current square of the piece while the AI is deciding what to do, and the destination square after
    // the piece has been picked up.
    idx__selected_square_col: .byte $00

    // BD29
    // Board row of the square to be selected by the AI.
    // Contains the current square of the piece while the AI is deciding what to do, and the destination square after
    // the piece has been picked up.
    idx__selected_square_row: .byte $00

    // BD2A
    // First column tested when calculating the score of each move.
    idx__min_destination_col: .byte $00

    // BD2B
    // Maximum number of moves for current piece.
    param__piece_number_moves: .byte $00

    // BD2B
    // Last column tested when calculating the score of each move. Only used for flying pieces.
    idx__max_destination_col: .byte $00

    // BD2C
    // First row tested when calculating the score of each move.
    idx__min_destination_row: .byte $00

    // BD2D
    // Number of active AI player pieces found (excludes dead and imprisoned pieces).
    cnt__active_ai_pieces: .byte $00

    // BD2E
    // Index of the current piece within the move data lists.
    // Contains the index of the selected move once all of the moves have been scored. See `data__player_piece_list`.
    idx__curr_move: .byte $00

    // BD2F
    // Derived player score. The score is the current defensive score adjusted up for offensive actions such as
    // moving towards a strategic square or challenging an opponent piece.
    data__derived_player_score: .byte $00

    // BD30
    // Pointer to the routine for testing the current move for selection by the AI.
    ptr__check_ai_move: .word $0000

    // BD30
    // Pointer to the routine used to test additional paths.
    ptr__path_fn: .word $0000

    // BD30
    // Pointer to the routine used to cast the selected spell.
    ptr__spell_fn: .word $0000

    // BD32
    // Squares that a walking piece passes through to reach the destination. The list is in reverse order.
    idx__path_square_list: .byte $00, $00, $00

    // BD36
    // Board square index of the destination square.
    idx__destination_square_offset: .byte $00

    // BD37
    // Board square offset of piece selected by AI.
    idx__selected_piece_square_offset: .byte $00

    // BD38
    // Number of squares left in the path (0 offset).
    cnt__path_squares: .byte $00

    // BD38
    // Number of rows left to check.
    cnt__rows: .byte $00

    // BD38
    // Random number of pieces required for a piece to be selected.
    temp__random_count: .byte $00

    // BD39
    // Difference between the source and destination square indexes.
    data__square_distance: .byte $00

    // BD3A
    // Index of selected spell within data__spell_check_priority_list to check for casting.
    idx__selected_spell: .byte $00

    // BD3A
    // Offset of the current path within `data__path_square_offset_list`.
    idx__path_offset: .byte $00

    // BD3B
    // Number of paths left to test.
    cnt__path_tries: .byte $00

    // BD3B
    // Number of columns left to check.
    cnt__columns: .byte $00

    // BD3C
    // Offset of the routine in `ptr__path_fn_list` to test additional paths.
    idx__path_fn: .byte $00

    // BD4F
    // String ID of the name of the selected spell.
    data__spell_string_id: .byte $00

    // BD50
    // Board column targeted by the selected spell.
    data__spell_target_col: .byte $00

    // BD51
    // Board row targeted by the selected spell.
    data__spell_target_row: .byte $00

    // BD56
    // Number of pixels between the challenge icons in the X direction.
    data__opponent_x_distance: .byte $00

    // BD57
    // Number of pixels between the challenge icons in the Y direction.
    data__opponent_y_distance: .byte $00

    // BD58
    // Is $80 if the challenge opponent is to the left of the AI, otherwise $40.
    flag__is_opponent_left: .byte $00

    // BD59
    // Is $80 if the challenge opponent is above the AI, otherwise $40.
    flag__is_opponent_up: .byte $00

    // BD5A
    // Attack range of each player. See `data__icon_attack_range_list`.
    data__attack_range_list: .byte $00, $00

    // BD5C
    // Distance that each player tries to keep from the other. See `data__icon_safe_distance_list`.
    data__safe_distance_list: .byte $00, $00

    // BD5E
    // Vertical distance from the line of fire that is safe for each player. See `data__icon_dodge_distance_list`.
    data__dodge_y_distance_list: .byte $00, $00

    // BD60
    // Horizontal distance from the line of fire that is safe for each player. See `data__icon_dodge_distance_list`.
    data__dodge_x_distance_list: .byte $00, $00

    // BD64
    // Flag is set TRUE if the AI prefers to move to a magic square. This will be the case if either player occupies
    // all bar the last magic square.
    flag__prefer_magic_square_destination: .byte $00

    // BD65
    // Is TRUE if the game if the end of game strategy should be used. This strategy is activated when one or both of
    //  the players has less than 5 pieces.
    flag__end_of_game_strategy: .byte $00

    // BD6E
    // Number of updates that each player waits before attacking.
    data__attack_delay_list: .byte $00, $00

    // BD72
    // Lost strength of current piece used when calculating movement score.
    param__piece_lost_strength: .byte $00

    // BD73
    // Initial strength of current piece used when calculating movement score.
    param__piece_initial_strength: .byte $00

    // BE25
    // List of AI player pieces found while scanning the player board.
    data__player_piece_list: .fill BOARD_NUM_PLAYER_PIECES, $00

    // BE25
    // List of opposing pieces found on the AI side of the board.
    data__invader_piece_list: .fill BOARD_NUM_PLAYER_PIECES, $00

    // BE37
    // Board square index of each AI player piece. The array is ordered in the same order as `data__player_piece_list`.
    data__player_square_idx_list: .fill  BOARD_NUM_PLAYER_PIECES, $00

    // BE49
    // AI player derived score for each piece. The array is ordered in the same order as `data__player_piece_list`.
    data__player_score_list: .fill  BOARD_NUM_PLAYER_PIECES, $00

    // BE49
    // Initial strength of each piece in `data__invader_piece_list`.
    data__invader_strength_list: .fill BOARD_NUM_PLAYER_PIECES, $00

    // BE5B
    // Derived destination column for each AI player piece. The array is ordered in the same order as
    // `data__player_piece_list`.
    data__player_destination_col_list: .fill  BOARD_NUM_PLAYER_PIECES, $00

    // BE6D
    // Derived destination row for each AI player piece. The array is ordered in the same order as
    // `data__player_piece_list`.
    data__player_destination_row_list: .fill  BOARD_NUM_PLAYER_PIECES, $00

    // BE87
    // ID of icon currently being processed by the AI algorithms.
    data__selected_icon_id: .byte $00

    // BF1A
    // Square offset of current icon.
    idx__square_offset: .byte $00

    // BF1A
    // Phase to compare with the current phase.
    temp__phase: .byte $00

    // BF1A
    // Number of squares between the challenge icons.
    cnt__arena_squares: .byte $00

    // BF1A
    // Sprite Y position being converted to an arena row.
    temp__sprite_y_pos: .byte $00

    // BF22
    // This is a special double meaning flag. If >=$80 then the selected move as a spell. If <$80 then the selected
    // move was a piece movement and the flag contains the index of the movement used to access the movement
    // parameters from the move lists (see `data__player_piece_list`).
    flag__selected_move: .byte $00

    // BF22
    // Is $80 if a piece can move to the destination square.
    flag__is_destination_valid: .byte $00

    // BF22
    // Number of directions left to try when moving in a random direction.
    cnt__random_tries: .byte $00

    // BF23
    // Temporary storage.
    temp__strength: .byte $00

    // BF23
    // Icon type of the piece being checked.
    temp__icon_offset: .byte $00

    // BF24
    // Initial strength of the opponent on the destination square. Is 0 if the square is not occupied.
    data__opponent_initial_strength: .byte $00

    // BF2F
    // Derived player score adjustment. Is used to determine the score of a derived movement based on variables
    // such as whether the destination square has a color score adjustment or whether the square is a magic square.
    data__derived_score_adj: .byte $00

    // BF2F
    // Temporary storage.
    temp__random_move: .byte $00

    // BF2F
    // Number of columns the piece can move.
    cnt__column_moves: .byte $00

    // BF30
    // Arena row of the AI icon. Each row is 16 pixels high.
    idx__arena_row: .byte $00

    // BF31
    // Arena column of the AI icon. Each column is 8 pixels wide.
    idx__arena_col: .byte $00

    // BF32
    // Dark remaining icon count.
    cnt__dark_icons: .byte $00

    // BF36
    // Light remaining icon count.
    cnt__light_icons: .byte $00

    // BF3A
    // Destination board column for piece selected by AI.
    idx__selected_piece_destination_col: .byte $00

    // BF3A
    // Board column being checked for opposing pieces.
    idx__invader_col: .byte $00

    // BF3B
    // Destination board row for piece selected by AI.
    idx__selected_piece_destination_row: .byte $00

    // BF3B
    // Board row being checked for opposing pieces.
    idx__invader_row: .byte $00

    // BF3C
    // Is $FF if the destination is the home square of the AI spell caster.
    flag__is_own_home_square: .byte $00

    // BF3C
    // Is $40 if moving right or down the board, or $80 if moving left or up.
    flag__path_direction_ctl: .byte $00

    // BF3C
    // Target state used by the spell check routines. The meaning of $40 and $80 depends on the routine that sets it.
    flag__spell_target_state: .byte $00

    // BF3C
    // Keeps track of which axes have been tried when moving in a random direction.
    flag__random_axis_ctl: .byte $00

    // BF42
    // Current maximum calculated movement score. Used to determine if the calculated move has a higher score than the
    // current selected move.
    data__curr_highest_move_score: .byte $00

    // BF42
    // Strength of the strongest opposing piece found on the AI side of the board.
    data__highest_strength: .byte $00
}
