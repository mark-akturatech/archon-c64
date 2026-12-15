.filenamespace resources
//---------------------------------------------------------------------------------------------------------------------
// Contains text strings used in the intro.
//---------------------------------------------------------------------------------------------------------------------

// A8C3
// A .... Game
txt__intro_a_game:
    .byte $10, $13 // Start on row $10 column $13
    .text "A"
    .byte STRING_CMD_NEWLINE, $18, $11
    .text "GAME"
    .byte STRING_CMD_END

// A87F
// Top half of "Free Fall" logo.
txt__intro_freefall_top:
    .byte $0B
    .byte $64, $65, $68, $69, $6C, $6D, $6C, $6D, $00, $64, $65, $60, $61, $70, $71, $70, $71
    .byte STRING_CMD_END

// A892
// Bottom half of "Free Fall" logo.
txt__intro_freefall_bottom:
    .byte $0B // Start on column $0B. Row is supplied in logic as string is repeated on multiple rows.
    .byte $66, $67, $6A, $6B, $6E, $6F, $6E, $6F, $00, $66, $67, $62, $63, $72, $73, $72, $73
    .byte STRING_CMD_END

// A8CE
// By Anne Westfall and Jon Freeman & Paul Reiche III
txt__intro_authors:
    .byte $08, $0C // Start on row $08 column $0C
    .text @"BY\$00ANNE\$00WESTFALL"
    .byte STRING_CMD_NEWLINE, $0A, $0B // Move to row $0A column $0B
    .text @"AND\$00JON\$00FREEMAN"
    .byte STRING_CMD_NEWLINE, $0C, $0D // Move to row $0C column $0D
    .text @"\$40\$00PAUL\$00REICHE\$00III"
    .byte STRING_CMD_END

// A907
// Copyright (C) 1984 Free Fall Associates
txt__intro_copyright:
    .byte $0F, $01 // Start on row $0F column $01
    .text @"COPYRIGHT\$00\$5aC\$5b\$00\$5c\$5d\$5e\$5f\$00FREE\$00FALL\$00ASSOCIATES"
    .byte STRING_CMD_END

// A931
// Electronic Arts Logo
txt__intro_ea:
    .byte $12, $01 // Start on row $12 column $01
    .byte $16, $17, $17, $18, $19, $1A, $1B, $1C
    .byte STRING_CMD_NEWLINE, $13, $01 // Move to row $13 column $01
    .byte $1E, $1F, $1F, $20, $1F, $1F, $21, $22, $23
    .byte STRING_CMD_NEWLINE, $14, $01 // Move to row $14 column $01
    .byte $24, $25, $25, $26, $27, $28, $29, $2A, $3F, $1D
    .byte STRING_CMD_NEWLINE, $15, $01 // Move to row $15 column $01
    .byte $2B, $2C, $00, $00, $00, $00, $00, $00, $00, $00, $00, $2D, $2E
    .byte STRING_CMD_NEWLINE, $16, $01 // Move to row $16 column $01
    .byte $2F, $30, $31, $32, $33, $34, $35, $36, $37, $38, $39, $3A, $3B, $3C, $3D, $3E
    .byte STRING_CMD_END
