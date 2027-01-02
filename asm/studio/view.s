| The desk's picture: harbour strip, status, scopes, the scrolling pattern and the panel.
.equ ROWS_SHOWN, 13
.equ MIDDLE, 6                  | the needle sits on this row of the window
.equ WINDOW_LINE, 94            | display line where the pattern window starts
.equ WINDOW_LINES, ROWS_SHOWN*8
.equ HEAD_LINE, 68              | channel names, then scopes
.equ HEAD_LINES, 26
.equ SCOPE_Y, 23                | in the desk planes
.equ MIDDLE_Y, 88
.equ PANEL_COL, 53
.equ PANEL_Y, 14
.equ PIANO_Y, 175
.equ HINT_Y, 194
.equ LINE_HP, 0x3b              | calibrated against the character grid
.equ LINE_BYTES, 4*34           | every line of the window uses this much Copper

| Scale colour d3 to level d1 (0..16) through the fade table.
scale_colour:
    movem.l d0/d2/a0,-(sp)
    lsl.w #4,d1
    lea fade_table,a0
    adda.w d1,a0
    move.w d3,d0
    andi.w #15,d0
    move.b (a0,d0.w),d2
    lsr.w #4,d3
    move.w d3,d0
    andi.w #15,d0
    move.b (a0,d0.w),d0
    lsl.b #4,d0
    or.b d0,d2
    lsr.w #4,d3
    andi.w #15,d3
    move.b (a0,d3.w),d0
    andi.w #15,d0
    lsl.w #8,d0
    andi.w #255,d2
    or.w d2,d0
    move.w d0,d3
    movem.l (sp)+,d0/d2/a0
    rts

build_desk:
    jbsr build_shades
    move.w #36,horizon_line
    move.w #18,lantern_range
    move.w #7,mirror_limit
    move.w #16,scene_water
    sf scene_logo
    lea desk_list,a1
    jbsr cop_begin
    moveq #0,d6
    move.w #114,d5
    lea strip_steps,a3
    jbsr cop_scene
    move.w #52,d0
    jbsr cop_gap
    CMOVE COLOR,0x0001
    | a thin copper rail
    moveq #53,d0
    moveq #7,d1
    jbsr cop_wait
    CMOVE COLOR,0x0b73
    move.l #ui_text,d3
    move.w #BPL1PT,d2
    jbsr cop_pointer
    move.l #ui_mark,d3
    jbsr cop_pointer
    CMOVE BPL1MOD,0
    CMOVE BPL2MOD,0
    moveq #54,d0
    moveq #7,d1
    jbsr cop_wait
    CMOVE BPLCON0,0xa200
    CMOVE COLOR,0x0124
    CMOVE COLOR+2,0x0cde
    CMOVE COLOR+4,0x0fb4
    CMOVE COLOR+6,0x0123
    move.w #65,d0
    moveq #7,d1
    jbsr cop_wait
    CMOVE COLOR,0x0001
    | channel names and scopes
    lea panel_slots,a4
    moveq #0,d7
1:  move.w d7,d0
    addi.w #HEAD_LINE,d0
    move.w #0x0012,d4
    jbsr head_line
    addq.w #1,d7
    cmpi.w #HEAD_LINES,d7
    jne 1b
    | pattern window: its pointer is loaded after the line above has been fetched
    move.w #WINDOW_LINE-1,d0
    move.w #0xe1,d1             | past the last fetch, or Agnus puts the old one back
    jbsr cop_wait
    move.l a1,window_pointer
    move.l #pattern_map,d3
    move.w #BPL1PT,d2
    jbsr cop_pointer
    move.l a1,window_lines
    moveq #0,d7
2:  move.w d7,d0
    addi.w #WINDOW_LINE,d0
    jbsr window_line
    addq.w #1,d7
    cmpi.w #WINDOW_LINES,d7
    jne 2b
    | below: the keeper's words, the piano, the hints
    move.w #WINDOW_LINE+WINDOW_LINES,d0
    moveq #7,d1
    jbsr cop_wait
    CMOVE COLOR,0x0001
    move.l #ui_text+(WINDOW_LINE+WINDOW_LINES-UI_TOP)*80,d3
    move.w #BPL1PT,d2
    jbsr cop_pointer
    addq.w #1,d0
    jbsr cop_wait
    CMOVE COLOR,0x0b73
    addq.w #1,d0
    jbsr cop_wait
    CMOVE COLOR,0x0012
    CMOVE COLOR+2,0x0bcd
    CMOVE COLOR+4,0x0fb4
    move.w #UI_TOP+156,d0
    jbsr cop_wait
    CMOVE COLOR+2,0x0abc
    move.w #UI_TOP+165,d0
    jbsr cop_wait
    CMOVE COLOR+2,0x089a
    | piano: ivory fading down the key
    move.w #UI_TOP+PIANO_Y-1,d0
    jbsr cop_wait
    CMOVE COLOR+2,0x0eed
    CMOVE COLOR+4,0x0f80
    CMOVE COLOR+6,0x0fa3
    move.w #UI_TOP+PIANO_Y+15,d0
    jbsr cop_wait
    CMOVE COLOR+2,0x0ba9
    move.w #UI_TOP+HINT_Y-1,d0
    jbsr cop_wait
    CMOVE COLOR,0x0124
    CMOVE COLOR+2,0x0fc6
    CMOVE COLOR+4,0x08ac
    CMOVE COLOR+6,0x0fff
    jra cop_end

| Colour changes ride on the beam: with two hires planes the Copper loses no time to the
| display, so each move is exactly two characters wide. d0 = display line.
head_line:
    moveq #LINE_HP,d1
    jbsr cop_wait
    CMOVE COLOR,0x0012
    CMOVE COLOR+4,0x0012
    CMOVE COLOR+2,0x089a        | the row step, over the row numbers
    moveq #0,d5
1:  move.w d5,d2
    add.w d2,d2
    lea voice_colours,a0
    move.w (a0,d2.w),d3
    move.w #COLOR+4,(a1)+       | the scope reaches further left than the name
    move.w d3,(a1)+
    move.w #COLOR+2,(a1)+
    move.w d3,(a1)+
    move.l #NULL_MOVE,(a1)+
    move.l #NULL_MOVE,(a1)+
    move.l #NULL_MOVE,(a1)+
    move.l #NULL_MOVE,(a1)+
    addq.w #1,d5
    cmpi.w #4,d5
    jne 1b
panel_part:
    move.w #COLOR,(a1)+
    move.l a1,(a4)+
    move.w #0x0023,(a1)+
    move.w #COLOR+4,(a1)+
    move.w #0x09bd,(a1)+
    move.w #0xe1,d1             | dark border after the right edge
    jbsr cop_wait
    CMOVE COLOR,0x0001
    rts

| One line of the pattern window. d7 = line in the window. The layout of each line is
| identical so the frame code can walk it with a fixed stride:
| +6 number bg, +18 +42 +66 +90 voice bg.
window_line:
    moveq #LINE_HP,d1
    jbsr cop_wait
    | level from the distance to the needle
    move.w d7,d4
    lsr.w #3,d4
    lea row_levels,a0
    moveq #0,d6
    move.b (a0,d4.w),d6
    move.w #COLOR,(a1)+
    clr.w (a1)+
    move.w #COLOR+2,(a1)+
    move.w #0x89a,d3
    move.w d6,d1
    jbsr scale_colour
    move.w d3,(a1)+
    move.w #COLOR+4,(a1)+
    move.w #0x0fb4,(a1)+
    moveq #0,d5
2:  move.w #COLOR,(a1)+
    clr.w (a1)+
    move.w d5,d2
    add.w d2,d2
    lea voice_colours,a0
    cmpi.w #MIDDLE,d4
    jne 21f
    lea voice_bright,a0
21: move.w (a0,d2.w),d3
    move.w d6,d1
    jbsr scale_colour
    move.w #COLOR+2,(a1)+
    move.w d3,(a1)+
    move.l #NULL_MOVE,(a1)+
    move.w #0xaac,d3
    move.w d6,d1
    jbsr scale_colour
    move.w #COLOR+2,(a1)+
    move.w d3,(a1)+
    move.w #0xca6,d3
    move.w d6,d1
    jbsr scale_colour
    move.w #COLOR+2,(a1)+
    move.w d3,(a1)+
    move.w #0xca6,d3            | the mark beside a changed cell
    move.w d6,d1
    jbsr scale_colour
    move.w #COLOR+2,(a1)+
    move.w d3,(a1)+
    addq.w #1,d5
    cmpi.w #4,d5
    jne 2b
    jbsr panel_part
    | pad to the fixed stride
3:  move.l a1,d2
    sub.l window_lines,d2
    divu #LINE_BYTES,d2
    swap d2
    tst.w d2
    jeq 4f
    move.l #NULL_MOVE,(a1)+
    jra 3b
4:  rts

voice_colours: .word 0xfb4,0xf7a,0x6cf,0x8d8
voice_bright: .word 0xfe9,0xfbd,0xbef,0xcfb
row_levels: .byte 5,8,10,12,14,15,16,15,14,12,10,8,5
    .balign 2

| Background shades for every window line: rest row, beat, bar; two columns of tint.
build_shades:
    lea shade_table,a1
    moveq #0,d7
1:  move.w d7,d4
    lsr.w #3,d4
    lea row_levels,a0
    moveq #0,d6
    move.b (a0,d4.w),d6
    lea shade_base(pc),a2
    moveq #5,d5
2:  move.w (a2)+,d3
    move.w d6,d1
    jbsr scale_colour
    move.w d3,(a1)+
    dbra d5,2b
    clr.l (a1)+                 | sixteen bytes a line; the last pair is outside the pattern
    addq.w #1,d7
    cmpi.w #WINDOW_LINES,d7
    jne 1b
    | class of each pattern line, with a margin above and below: 0 rest, 4 beat, 8 bar, 12 out
    lea class_table,a1
    moveq #-48,d7
3:  moveq #12,d0
    cmpi.w #ROWS*8,d7
    jcc 4f
    move.w d7,d1
    lsr.w #3,d1
    moveq #0,d0
    move.w d1,d2
    andi.w #3,d2
    jne 4f
    moveq #4,d0
    andi.w #15,d1
    jne 4f
    moveq #8,d0
4:  move.b d0,(a1)+
    addq.w #1,d7
    cmpi.w #ROWS*8+64,d7
    jne 3b
    lea line_class,a1
    moveq #WINDOW_LINES/4-1,d0
5:  move.l #-1,(a1)+
    dbra d0,5b
    rts
shade_base: .word 0x012,0x013, 0x124,0x125, 0x237,0x238

| ---- Every frame ----
desk_frame:
    jbsr draw_scopes
    jbsr window_shading
    jra ripple_water

| Slide the pattern and its bar lines together.
window_shading:
    tst.b playing
    jeq 1f
    move.w play_row,d0
    lsl.w #3,d0
    moveq #0,d1                 | part of a row already gone by
    move.b tick,d1
    cmp.b song_speed,d1
    jcs 11f
    moveq #0,d1
11: lsl.w #3,d1
    moveq #0,d2
    move.b song_speed,d2
    divu d2,d1
    add.w d1,d0
    jra 2f
1:  move.w edit_row,d0
    lsl.w #3,d0
2:  move.w d0,scroll_line
    move.w d0,d1
    mulu #80,d1
    add.l #pattern_map,d1
    movea.l window_lines,a0
    move.w d1,d2                | the window's first line loads the pointer
    movea.l window_pointer,a1
    move.w d2,6(a1)
    swap d1
    move.w d1,2(a1)
    | Only lines whose shade differs from last frame are touched: a few edges a frame.
    lea class_table+48,a2
    subi.w #MIDDLE*8,d0         | pattern line at the top of the window
    adda.w d0,a2
    lea line_class,a3
    lea shade_table,a6
    move.w #LINE_BYTES,d3
    moveq #0,d2
    moveq #WINDOW_LINES-1,d7
3:  move.b (a2)+,d2
    cmp.b (a3)+,d2
    jne 5f
4:  adda.w d3,a0
    lea 16(a6),a6
    dbra d7,3b
    jra middle_glow
5:  move.b d2,-1(a3)
    move.l (a6,d2.w),d1         | two tints at once
    move.w d1,42(a0)
    move.w d1,90(a0)
    swap d1
    move.w d1,6(a0)
    move.w d1,18(a0)
    move.w d1,66(a0)
    jra 4b
| The needle row: each voice lights its own stretch as loudly as it sounds.
middle_glow:
    movea.l window_lines,a0
    adda.w #MIDDLE*8*LINE_BYTES,a0
    lea channels,a4
    lea glow_table,a2
    moveq #3,d7
    lea glow_now,a3
1:  move.w C_LEVEL(a4),d0
    lsr.w #2,d0
    cmpi.w #7,d0
    jls 2f
    moveq #7,d0
2:  add.w d0,d0
    move.w (a2,d0.w),(a3)+
    lea 16(a2),a2
    lea C_SIZE(a4),a4
    dbra d7,1b
    move.w #0x347,d5
    move.w #LINE_BYTES,d3
    movem.w glow_now,d0-d2
    move.w glow_now+6,d6
    moveq #7,d7
3:  move.w d5,6(a0)
    move.w d0,18(a0)
    move.w d1,42(a0)
    move.w d2,66(a0)
    move.w d6,90(a0)
    adda.w d3,a0
    dbra d7,3b
    rts
glow_table:
    .word 0x236,0x336,0x436,0x536,0x646,0x746,0x856,0x965
    .word 0x237,0x337,0x437,0x537,0x638,0x738,0x839,0x94a
    .word 0x236,0x246,0x247,0x258,0x259,0x26a,0x27b,0x38c
    .word 0x237,0x247,0x247,0x257,0x267,0x277,0x287,0x397

| Four oscilloscopes read the very bytes Paula is playing.
| Two voices a frame, by turns, so the work stays ahead of the beam.
draw_scopes:
    lea channels,a4
    lea ui_mark+SCOPE_Y*80+5,a6
    btst #0,frame_count+1
    jeq 0f
    lea C_SIZE*2(a4),a4
    lea 24(a6),a6
0:  lea -1(a6),a0
    moveq #24,d0
    moveq #16,d1
    jbsr blit_clear
    moveq #1,d7
    jbsr blit_wait
1:  move.w C_OUTPER(a4),d0
    jeq 5f
    move.l #103000,d1           | sample bytes a point, 8.8, times the period
    divu d0,d1
    move.w d1,d4
    move.l C_SCOPE(a4),d2
    jbsr scope_limit             | a1 = end, d0 = words in the loop
    moveq #0,d5
    move.w C_OUTVOL(a4),d5
    tst.b C_LIVE(a4)
    jne 11f
    moveq #0,d5
11: tst.b C_MUTE(a4)
    jeq 12f
    moveq #0,d5
12: movea.l a6,a2
    moveq #9,d6                 | ten bytes, four points each
    andi.l #0xffff,d4
2:  moveq #0,d3
    jbsr scope_point
    move.b #0xc0,d3
    or.b d3,(a3)
    jbsr scope_point
    move.b #0x30,d3
    or.b d3,(a3)
    jbsr scope_point
    move.b #0x0c,d3
    or.b d3,(a3)
    jbsr scope_point
    move.b #0x03,d3
    or.b d3,(a3)
    addq.l #1,a2
    dbra d6,2b
5:  lea 12(a6),a6
    lea C_SIZE(a4),a4
    dbra d7,1b
    rts
| a3 = address of this point's line. d2 = position 24.8, d4 = step, d5 = volume.
scope_point:
    move.l d2,d1
    lsr.l #8,d1
    movea.l d1,a3
    cmpa.l a1,a3
    jcs 2f
    cmpi.w #1,C_LOOPLEN(a4)     | wrap as Paula does
    jhi 1f
    moveq #0,d1
    jra 3f
1:  move.l C_LOOP(a4),d2
    movea.l d2,a3
    lsl.l #8,d2
2:  move.b (a3),d1
    ext.w d1
    muls d5,d1
    asr.w #8,d1
    asr.w #2,d1
3:  addq.w #8,d1
    add.l d4,d2
    lsl.w #4,d1
    move.w d1,d3
    add.w d1,d1
    add.w d1,d1
    add.w d3,d1
    lea (a2,d1.w),a3
    rts

| ---- Pattern rows ----
| Draw row d7 of the pattern in view into the scrolling map.
draw_row:
    movem.l d4-d7/a4,-(sp)
    move.w d7,d0
    addq.w #MIDDLE,d0
    mulu #640,d0
    lea pattern_map,a1
    adda.l d0,a1
    movea.l a1,a4
    addq.l #1,a1
    move.w d7,d0
    andi.l #0xffff,d0
    divu #10,d0
    move.w d0,d2
    addi.w #48,d2
    jbsr glyph
    addq.l #1,a1
    swap d0
    move.w d0,d2
    addi.w #48,d2
    jbsr glyph
    moveq #0,d0
    move.b view_pattern,d0
    jbsr pattern_cells
    move.w d7,d0
    lsl.w #4,d0
    adda.w d0,a0
    movea.l a0,a2               | cells
    moveq #0,d0                 | and the same row of the source, for the marks
    move.b draft_source,d0
    jbsr pattern_cells
    move.w d7,d1
    lsl.w #4,d1
    lea (a0,d1.w),a0
    move.l a0,-(sp)
    addq.l #4,a4                | first voice column
    moveq #0,d6
1:  movea.l a4,a1
    move.l (a2)+,d5
    | changed since the source?
    moveq #0,d4
    cmpi.b #DRAFT,view_pattern
    jne 2f
    movea.l (sp),a0
    move.w d6,d0
    lsl.w #2,d0
    cmp.l (a0,d0.w),d5
    jeq 2f
    moveq #97,d4
2:  tst.l d5
    jne 3f
    jbsr empty_cell
    tst.b d4
    jeq 4f
    lea 1(a4),a1
    move.w d4,d2
    jbsr glyph
    jra 4f
3:  jbsr full_cell
4:  lea 12(a4),a4
    addq.w #1,d6
    cmpi.w #4,d6
    jne 1b
    addq.l #4,sp
    movem.l (sp)+,d4-d7/a4
    rts

empty_cell:                     | eight lines of twelve bytes; dots on the fourth
    moveq #0,d0
    move.l a1,a0
    moveq #7,d1
1:  move.l d0,(a0)
    move.l d0,4(a0)
    move.l d0,8(a0)
    lea 80(a0),a0
    dbra d1,1b
    move.b #0x18,d0
    move.b d0,242(a1)
    move.b d0,243(a1)
    move.b d0,244(a1)
    move.b d0,246(a1)
    move.b d0,248(a1)
    move.b d0,249(a1)
    move.b d0,250(a1)
    rts

full_cell:                      | d5 = cell, d4 = mark or 0
    move.l a2,-(sp)
    jbsr empty_cell
    tst.b d4
    jeq 1f
    addq.l #1,a1
    move.w d4,d2
    jbsr glyph
    subq.l #1,a1
1:  rol.l #8,d5
    move.b d5,d0
    jeq 2f
    lea cell_text,a2
    jbsr add_note
    addq.l #2,a1
    lea cell_text,a2
    moveq #0,d2
    move.b (a2)+,d2
    jbsr glyph
    addq.l #1,a1
    moveq #0,d2
    move.b (a2)+,d2
    jbsr glyph
    addq.l #1,a1
    moveq #0,d2
    move.b (a2)+,d2
    jbsr glyph
    subq.l #4,a1
2:  rol.l #8,d5
    move.b d5,d0
    jeq 3f
    jbsr hex_digit
    move.w d0,d2
    addq.l #6,a1
    jbsr glyph
    subq.l #6,a1
3:  move.w d5,d0
    swap d5
    tst.w d5
    jeq 4f
    move.w d5,d0
    lsr.w #8,d0
    jbsr hex_digit
    move.w d0,d2
    addq.l #8,a1
    jbsr glyph
    addq.l #1,a1
    move.w d5,d0
    lsr.w #4,d0
    jbsr hex_digit
    move.w d0,d2
    jbsr glyph
    addq.l #1,a1
    move.w d5,d0
    jbsr hex_digit
    move.w d0,d2
    jbsr glyph
4:  movea.l (sp)+,a2
    rts

| Ask for every row to be drawn again, nearest the needle first.
redraw_pattern:
    st heads_dirty
    lea row_dirty,a0
    moveq #ROWS/4-1,d0
1:  move.l #0x01010101,(a0)+
    dbra d0,1b
    rts

| Draw up to d6 waiting rows, closest to the needle first.
draw_waiting:
    tst.b playing
    jeq 1f
    move.w play_row,d5
    jra 2f
1:  move.w edit_row,d5
2:  lea row_dirty,a4
    moveq #0,d4                 | distance
3:  move.w d5,d7
    add.w d4,d7
    cmpi.w #ROWS,d7
    jcc 4f
    tst.b (a4,d7.w)
    jeq 4f
    jbsr 6f
    jeq 9f
4:  move.w d5,d7
    sub.w d4,d7
    jmi 5f
    tst.b (a4,d7.w)
    jeq 5f
    jbsr 6f
    jeq 9f
5:  addq.w #1,d4
    cmpi.w #ROWS,d4
    jne 3b
9:  rts
6:  clr.b (a4,d7.w)
    jbsr draw_row
    subq.w #1,d6
    rts

| ---- Piano ----
| Three octaves, twenty-one ivory keys of three bytes, five black keys an octave.
draw_piano:
    lea ui_text+PIANO_Y*80+4,a0
    moveq #17,d7
1:  movea.l a0,a1
    moveq #20,d6
2:  move.b #0x7f,(a1)+
    st (a1)+
    move.b #0xfe,(a1)+
    dbra d6,2b
    lea 80(a0),a0
    dbra d7,1b
    lea ui_text+PIANO_Y*80+4,a0
    moveq #2,d6
3:  lea black_keys,a2
    moveq #4,d5
4:  moveq #0,d0
    move.b (a2)+,d0
    lea (a0,d0.w),a1
    moveq #10,d7
5:  clr.b (a1)
    clr.b 1(a1)
    lea 80(a1),a1
    dbra d7,5b
    dbra d5,4b
    lea 21(a0),a0
    dbra d6,3b
    rts
black_keys: .byte 2,5,11,14,17
white_of: .byte 0,0x80,3,0x81,6,9,0x82,12,0x83,15,0x84,18
    .balign 2

| Light the keys that sound. Kept to changes so it costs almost nothing.
light_piano:
    lea channels,a4
    lea piano_lit,a2
    moveq #3,d7
1:  moveq #0,d0
    tst.b C_LIVE(a4)
    jeq 2f
    move.w C_LEVEL(a4),d1
    cmpi.w #2,d1
    jcs 2f
    moveq #0,d1
    move.b C_INS(a4),d1
    jeq 2f
    jbsr role_of
    cmpi.b #1,d1
    jeq 2f                      | drums have no key
    move.b C_NOTE(a4),d0
2:  cmp.b (a2),d0
    jeq 3f
    move.w d0,-(sp)
    moveq #0,d0
    move.b (a2),d0
    moveq #0,d1
    jbsr paint_key
    move.w (sp)+,d0
    move.b d0,(a2)
3:  addq.l #1,a2
    lea C_SIZE(a4),a4
    dbra d7,1b
    lea piano_lit,a2            | paint last, so shared keys stay lit
    moveq #3,d7
4:  moveq #0,d0
    move.b (a2)+,d0
    moveq #-1,d1
    jbsr paint_key
    dbra d7,4b
    rts

| d1 = instrument, returns d1 = role.
role_of:
    movem.l a0,-(sp)
    subq.w #1,d1
    mulu #I_SIZE,d1
    lea instruments,a0
    move.b I_ROLE(a0,d1.l),d1
    movem.l (sp)+,a0
    rts

paint_key:                      | d0 = note or 0, d1 = fill
    subq.w #1,d0
    jmi 9f
    cmpi.w #36,d0
    jcc 9f
    andi.l #0xffff,d0
    divu #12,d0
    move.w d0,d2
    mulu #21,d2
    swap d0
    lea white_of(pc),a0
    move.b (a0,d0.w),d0
    jmi 2f
    lea ui_mark+(PIANO_Y+12)*80+4,a0
    adda.w d2,a0
    andi.w #31,d0
    adda.w d0,a0
    moveq #4,d2
1:  move.b d1,(a0)
    move.b d1,1(a0)
    move.b d1,2(a0)
    lea 80(a0),a0
    dbra d2,1b
    rts
2:  andi.w #7,d0
    lea ui_mark+(PIANO_Y+1)*80+4,a0
    adda.w d2,a0
    lea black_keys(pc),a1
    move.b (a1,d0.w),d0
    adda.w d0,a0
    moveq #8,d2
    move.b d1,d0
    andi.b #0x7f,d0
    andi.b #0xfe,d1
3:  move.b d0,(a0)
    move.b d1,1(a0)
    lea 80(a0),a0
    dbra d2,3b
9:  rts
