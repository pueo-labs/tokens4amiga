| The five panels to the right of the pattern.

| d0 = row. Is it something a hand can choose? Z set when not. Keeps d0.
panel_row_ok:
    move.w panel,d1
    add.w d1,d1
    lea panel_rows(pc),a0
    move.w (a0,d1.w),d1
    btst d0,d1
    rts
panel_rows:                     | bit n = row n
    .word 0b0011111101100000    | keeper: 5 6 8..13
    .word 0b1111111111111110    | sounds
    .word 0b0000111111111100    | song: 2..11
    .word 0b0011110111111100    | disk: 2..8 10..13
    .word 0
| Rows whose value moves left and right.
panel_row_value:                | d0 = row; Z set when it is a plain action
    move.w panel,d1
    add.w d1,d1
    lea panel_values(pc),a0
    move.w (a0,d1.w),d1
    btst d0,d1
    rts
panel_values:
    .word 0b0000000000100000
    .word 0
    .word 0b0000000000111100
    .word 0
    .word 0

panel_key:
    cmpi.w #0x45,d7
    beq close_panel
    cmpi.w #0x42,d7
    beq close_panel
    cmpi.w #0x44,d7
    beq 5f
    cmpi.w #0x4c,d7
    beq 2f
    cmpi.w #0x4d,d7
    beq 1f
    cmpi.w #0x4e,d7
    beq 3f
    cmpi.w #0x4f,d7
    beq 4f
    | digits hold voices while the keeper's panel is open
    cmpi.w #PANEL_KEEPER,panel
    bne type_from_panel
    move.w d7,d0
    subq.w #1,d0
    cmpi.w #4,d0
    bcc 9f
    bra hold_voice
1:  moveq #1,d2                 | down
    bra 6f
2:  moveq #-1,d2
6:  cmpi.w #PANEL_HELP,panel
    beq 9f
    move.w panel_row,d0
7:  add.w d2,d0
    andi.w #15,d0
    bsr panel_row_ok
    beq 7b
    move.w d0,panel_row
    bra paint_panel
3:  moveq #1,d0
    bra 8f
4:  moveq #-1,d0
8:  bsr panel_adjust
    bra draw_panel
5:  bsr panel_do
    bra draw_panel
9:  rts
type_from_panel:                | the piano still answers from the sounds panel
    cmpi.w #PANEL_SOUNDS,panel
    bne 9b
    move.w d7,d0
    bsr key_to_note
    bmi 9b
    move.w sound,d1
    move.w edit_voice,d2
    bra play_note

| ---- Left and right ----
panel_adjust:                   | d0 = -1 or 1
    move.w d0,d6
    move.w panel,d1
    add.w d1,d1
    move.w adjust_table(pc,d1.w),d1
    jmp adjust_table(pc,d1.w)
adjust_table:
    .word adjust_keeper-adjust_table, adjust_sound-adjust_table, adjust_song-adjust_table
    .word adjust_none-adjust_table, adjust_none-adjust_table
adjust_none:
    rts
adjust_sound:
    move.w panel_row,d0
    move.w d0,sound
    subq.w #1,d0
    mulu #I_SIZE,d0
    lea instruments+I_VOLUME,a0
    adda.l d0,a0
    move.b (a0),d1
    add.b d6,d6
    add.b d6,d1
    bmi 9f
    cmpi.b #64,d1
    bhi 9f
    move.b d1,(a0)
    lea song_header+H_VOLUMES-1,a0
    move.w sound,d0
    addq.b #1,d1
    move.b d1,(a0,d0.w)
    st unsaved
9:  st status_dirty
    rts
adjust_song:
    sf can_unkeep
    st status_dirty
    move.w panel_row,d0
    subq.w #2,d0
    bne 1f
    move.w song_tempo,d0        | tempo
    add.w d6,d0
    cmpi.w #60,d0
    bcs 9b
    cmpi.w #220,d0
    bhi 9b
    st unsaved
    move.w d0,song_header+H_TEMPO
    bra set_tempo
1:  subq.w #1,d0
    bne 2f
    move.b song_speed,d0        | ticks a row
    add.b d6,d0
    cmpi.b #2,d0
    bcs 9b
    cmpi.b #15,d0
    bhi 9b
    st unsaved
    move.b d0,song_speed
    move.b d0,song_header+H_SPEED+1
    rts
2:  subq.w #1,d0
    bne 3f
    move.w song_place,d0        | move through the song
    add.w d6,d0
    bmi 9b
    cmp.w song_length,d0
    bcc 9b
    bra go_to_place
3:  subq.w #1,d0
    bne 9b
    move.w song_place,d1        | another pattern here
    lea song_order,a0
    move.b (a0,d1.w),d0
    add.b d6,d0
    bmi 9b
    cmp.b song_header+H_PATTERNS+1,d0
    bcc 9b
    st unsaved
    move.b d0,(a0,d1.w)
    bra go_to_place_now

| d0 = place. Look at it, and if the song is playing, play it.
go_to_place:
    move.w d0,song_place
go_to_place_now:
    move.w song_place,d0
    lea song_order,a0
    move.b (a0,d0.w),play_pattern
    sf switch_wanted
    cmpi.b #PLAY_PLACE,playing
    bne 1f
    bsr play_stop
1:  bsr forget_edits
    bsr sync_view
    st status_dirty
    st panel_dirty
    bra draw_heads

| ---- Return ----
panel_do:
    move.w panel_row,d5
    move.w panel,d1
    add.w d1,d1
    move.w do_table(pc,d1.w),d1
    jmp do_table(pc,d1.w)
do_table:
    .word do_keeper-do_table, do_sound-do_table, do_song-do_table
    .word do_disk-do_table, adjust_none-do_table
do_sound:
    move.w d5,sound
    st status_dirty
    moveq #13,d0                | a middle C, or the beat's natural pitch
    move.w d5,d1
    bsr role_of
    cmpi.b #1,d1
    bne 1f
    moveq #25,d0
    cmpi.w #1,d5
    bne 1f
    moveq #18,d0
1:  move.w d5,d1
    move.w edit_voice,d2
    bra play_note
do_song:
    sf can_unkeep
    subq.w #6,d5
    bmi 9f
    add.w d5,d5
    move.w song_actions(pc,d5.w),d5
    jmp song_actions(pc,d5.w)
9:  rts
song_actions:
    .word insert_place-song_actions, remove_place-song_actions, clone_pattern-song_actions
    .word clear_pattern-song_actions, start_rename-song_actions, key_song-song_actions

insert_place:
    move.w song_place,d1
    lea song_order,a0
    move.b (a0,d1.w),d0
| d0 = pattern to put after the current place. d0 = 0 on return if there was no room.
insert_pattern:
    move.w song_length,d1
    cmpi.w #64,d1
    bcs 1f
    lea m_long,a0
    bsr say
    moveq #0,d0
    rts
1:  lea song_order,a0
    move.w song_place,d2
    addq.w #1,d2
2:  cmp.w d2,d1
    bls 3f
    move.b -1(a0,d1.w),(a0,d1.w)
    subq.w #1,d1
    bra 2b
3:  move.b d0,(a0,d2.w)
    st unsaved
    addq.w #1,song_length
    move.w d2,d0
    bsr go_to_place
    moveq #1,d0
    rts

remove_place:
    cmpi.w #1,song_length
    bhi 1f
    lea m_short,a0
    bra say
1:  lea song_order,a0
    move.w song_place,d0
    st unsaved
    subq.w #1,song_length
2:  cmp.w song_length,d0
    bcc 3f
    move.b 1(a0,d0.w),(a0,d0.w)
    addq.w #1,d0
    bra 2b
3:  clr.b (a0,d0.w)
    move.w song_place,d0
    cmp.w song_length,d0
    bcs 4f
    subq.w #1,d0
4:  bra go_to_place

| A new pattern number in d0, or minus when all are used.
new_pattern:
    moveq #0,d0
    st unsaved
    move.b song_header+H_PATTERNS+1,d0
    cmpi.w #SONG_PATTERNS,d0
    bcc 1f
    addq.b #1,song_header+H_PATTERNS+1
    lea song_header+H_KEPT,a0
    clr.b (a0,d0.w)
    rts
1:  lea m_full,a0
    bsr say
    moveq #-1,d0
    rts

| Copy pattern d1 over pattern d0.
copy_pattern:
    movem.l d0-d1/a0-a1,-(sp)
    bsr pattern_cells
    movea.l a0,a1
    move.w d1,d0
    bsr pattern_cells
    move.w #PATTERN_BYTES/16-1,d0
1:  move.l (a0)+,(a1)+
    move.l (a0)+,(a1)+
    move.l (a0)+,(a1)+
    move.l (a0)+,(a1)+
    dbra d0,1b
    movem.l (sp)+,d0-d1/a0-a1
    rts
| Clear pattern d0.
wipe_pattern:
    bsr pattern_cells
    move.w #PATTERN_BYTES/4-1,d0
1:  clr.l (a0)+
    dbra d0,1b
    rts

clone_pattern:
    bsr new_pattern
    tst.w d0
    bmi 9f
    moveq #0,d1
    move.b play_pattern,d1
    bsr copy_pattern
    move.w song_place,d1
    lea song_order,a0
    move.b d0,(a0,d1.w)
    bra go_to_place_now
9:  rts
clear_pattern:
    moveq #0,d0
    move.b play_pattern,d0
    bsr remember_all
    bsr wipe_pattern
    bra redraw_pattern

| ---- Drawing ----
draw_panel:
    lea ui_mark+PANEL_Y*80+PANEL_COL-1,a0
    moveq #28,d0
    move.w #128,d1
    bsr blit_clear
    bsr blit_wait
    clr.w d5                    | row
1:  bsr line_start
    move.w panel,d1
    add.w d1,d1
    lea draw_table,a0
    adda.w (a0,d1.w),a0
    jsr (a0)
    clr.b (a2)+
    move.w d5,d1
    lsl.w #3,d1
    addi.w #PANEL_Y,d1
    lea line_buffer,a0
    lea ui_mark,a1
    moveq #PANEL_COL+1,d0
    move.w d5,-(sp)
    bsr print
    move.w (sp)+,d5
    addq.w #1,d5
    cmpi.w #16,d5
    bne 1b

| Colours for the sixteen rows.
paint_panel:
    lea panel_slots,a1
    moveq #0,d5
1:  move.w #0x0023,d3           | paper
    move.w #0x0678,d4           | quiet ink
    tst.w d5
    bne 2f
    move.w #0x0245,d3
    move.w #0x0fb4,d4
    bra 4f
2:  move.w d5,d0
    bsr panel_row_ok
    beq 4f
    move.w #0x09cf,d4
    cmp.w panel_row,d5
    bne 4f
    move.w #0x0134,d3
    tst.b panel_focus
    beq 4f
    move.w #0x0269,d3
    move.w #0x0fff,d4
4:  cmpi.w #PANEL_HELP,panel
    bne 41f
    tst.w d5
    beq 41f
    move.w #0x09bd,d4
41: moveq #7,d2
5:  movea.l (a1)+,a0
    move.w d3,(a0)
    move.w d4,4(a0)
    dbra d2,5b
    addq.w #1,d5
    cmpi.w #16,d5
    bne 1b
    rts
draw_table:
    .word row_keeper-draw_table, row_sounds-draw_table, row_song-draw_table
    .word row_disk-draw_table, row_help-draw_table

row_sounds:
    lea p_sounds,a0
    move.w d5,d0
    beq add_text
    cmpi.w #INSTRUMENTS,d5
    bhi 9f
    bsr add_two
    move.b #32,(a2)+
    move.w d5,d0
    bsr sound_name
    moveq #12,d1
    bsr add_title
    move.b #32,(a2)+
    move.w d5,d0
    subq.w #1,d0
    mulu #I_SIZE,d0
    lea instruments+I_VOLUME,a0
    moveq #0,d1
    move.b (a0,d0.l),d1         | a little meter, eight steps
    lsr.w #3,d1
    beq 9f
1:  move.b #107,(a2)+
    subq.w #1,d1
    bne 1b
9:  rts

row_help:
    lea p_help,a0
    move.w d5,d0
    beq add_text
    subq.w #1,d0
    mulu #HELP_LINE,d0
    lea help_lines,a0
    adda.w d0,a0
    bra add_text

row_song:
    move.w d5,d0
    beq 1f
    cmpi.w #1,d0
    beq song_strip
    cmpi.w #11,d0
    bhi 2f
    subq.w #2,d0
    add.w d0,d0
    add.w d0,d0
    lea song_words,a0
    movea.l (a0,d0.w),a0
    move.w d5,d2
    cmpi.w #6,d5
    bcc add_text                | actions have no number beside them
    moveq #17,d1
    bsr add_padded
    move.w song_tempo,d0
    subq.w #2,d2
    beq add_number
    moveq #0,d0
    move.b song_speed,d0
    subq.w #1,d2
    beq add_number
    move.w song_place,d0
    addq.w #1,d0
    subq.w #1,d2
    beq add_number
    move.w song_place,d1
    lea song_order,a0
    moveq #0,d0
    move.b (a0,d1.w),d0
    subq.w #1,d2
    beq add_number
    rts
1:  lea p_song,a0
    bra add_text
2:  cmpi.w #13,d5
    bne 9b
    moveq #0,d0                 | say when a kept bridge is under the needle
    move.b play_pattern,d0
    lea song_header+H_KEPT,a0
    cmpi.w #SONG_PATTERNS,d0
    bcc 9b
    tst.b (a0,d0.w)
    beq 9b
    lea s_bridge,a0
    bra add_text
song_words:
    .long s_tempo, s_speed, s_place, s_pattern, s_insert, s_remove, s_clone, s_clear, s_rename, h_song
h_song: .asciz "PLAY FROM HERE"
    .balign 2
| The places around the needle, seven of them.
song_strip:
    move.w song_place,d3
    subq.w #3,d3
    moveq #6,d4
1:  tst.w d3
    bmi 2f
    cmp.w song_length,d3
    bcc 2f
    moveq #32,d0
    cmp.w song_place,d3
    bne 11f
    moveq #98,d0
11: move.b d0,(a2)+
    moveq #0,d0
    lea song_order,a0
    move.b (a0,d3.w),d0
    bsr add_two
    bra 3f
2:  move.b #32,(a2)+
    move.b #96,(a2)+
    move.b #96,(a2)+
3:  addq.w #1,d3
    dbra d4,1b
    rts

row_disk:
    move.w d5,d0
    beq 1f
    cmpi.w #2,d0
    bcs 9f
    cmpi.w #8,d0
    bhi 5f
    lea d_open,a0
    bsr add_text
    move.w d5,d0
    subq.w #2,d0
    bne 2f
    lea d_load1,a0
    bra add_text
1:  lea p_disk,a0
    bra add_text
2:  subq.w #1,d0
    bne 3f
    lea d_load2,a0
    bra add_text
3:  subq.w #1,d0
    bne 4f
    lea d_blank,a0
    bra add_text
4:  subq.w #1,d0
    bra shelf_name
5:  cmpi.w #10,d0
    bcs 9f
    cmpi.w #13,d0
    bhi 9f
    lea d_save,a0
    bsr add_text
    move.w d5,d0
    subi.w #10,d0
| d0 = shelf 0..3: its number and what is on it.
shelf_name:
    move.w d0,d2
    addq.w #1,d0
    bsr add_number
    move.b #32,(a2)+
    lea memory_shelves,a0
    mulu #20,d2
    adda.w d2,a0
    tst.b (a0)
    bne 1f
    lea d_empty,a0
    bra add_text
1:  moveq #16,d1
    bra add_title
9:  rts

| Nothing is replaced on one press when it would cost work. A second RETURN is the yes.
do_disk:
    bsr will_lose
    beq 2f
    move.b sure_of,d0
    cmp.b d5,d0
    beq 2f
    move.b d5,sure_of
    bra say
2:  sf sure_of
    subq.w #2,d5
    cmpi.w #2,d5
    bcs open_factory
    beq open_blank
    cmpi.w #7,d5
    bcs 1f
    subq.w #8,d5
    bra save_shelf
1:  subq.w #3,d5
    bra open_shelf

| d5 = row. Z clear, and a0 = the question, when going on would throw something away.
will_lose:
    cmpi.w #10,d5
    bcc 1f
    lea m_sure_open,a0
    tst.b unsaved
    rts
1:  move.w d5,d0
    subi.w #10,d0
    mulu #20,d0
    lea memory_shelves,a1
    adda.w d0,a1
    tst.b (a1)
    beq 9f
    lea song_header+H_TITLE,a0
    moveq #19,d0
2:  cmpm.b (a0)+,(a1)+
    bne 3f
    dbra d0,2b
    moveq #0,d0
9:  rts
3:  lea m_sure_save,a0
    moveq #1,d0
    rts
