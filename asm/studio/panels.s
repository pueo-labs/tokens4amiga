| The five panels to the right of the pattern.

| d0 = row. Is it something a hand can choose? Z set when not. Keeps d0.
panel_row_ok:
    move.w panel,d1
    cmpi.w #PANEL_STEPS,d1
    beq 1f
    add.w d1,d1
    lea panel_rows(pc),a0
    move.w (a0,d1.w),d1
    btst d0,d1
    rts
1:  moveq #0,d1                 | as many rows as there are steps
    tst.w d0
    beq 2f
    cmp.w steps_count,d0
    bhi 2f
    moveq #1,d1
2:  tst.w d1
    rts
panel_rows:                     | bit n = row n
    .word 0b0111111111110000    | keeper: 4..14
    .word 0b1111111111111110    | sounds
    .word 0b1101111111111100    | song: 2..12 14 15
    .word 0b0011110111111100    | disk: 2..8 10..13
    .word 0, 0
    .word 0b0011011011111100    | shape: 2..7 9 10 12 13
| Rows whose value moves left and right.
panel_row_value:                | d0 = row; Z set when it is a plain action
    move.w panel,d1
    add.w d1,d1
    lea panel_values(pc),a0
    move.w (a0,d1.w),d1
    btst d0,d1
    rts
panel_values:
    .word 0b0000000000110000
    .word 0
    .word 0b0000000000111100
    .word 0, 0, 0
    .word 0b0000000011111100

panel_key:
    cmpi.w #PANEL_STEPS,panel
    bne 10f
    cmpi.w #0x45,d7
    beq close_steps
    cmpi.w #0x44,d7
    beq close_steps
    moveq #1,d2
    cmpi.w #0x4d,d7
    beq steps_key
    moveq #-1,d2
    cmpi.w #0x4c,d7
    beq steps_key
10: cmpi.w #PANEL_SHAPE,panel
    bne 11f
    cmpi.w #0x45,d7
    beq close_shape
11: cmpi.w #0x45,d7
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
    bcc type_from_panel
    bra hold_voice
1:  moveq #1,d2                 | down
    bra 6f
2:  moveq #-1,d2
6:  move.w panel_row,d0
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
type_from_panel:                | the piano answers from every panel, but writes only in the pattern
    move.w d7,d0
    bsr key_to_note
    lea m_panel_key,a0
    bmi say
    lea m_too_high,a0
    beq say
    move.b d7,jam_from
    addq.b #1,jam_from
    move.w sound,d1
    move.w edit_voice,d2
    bsr play_note
    lea m_panel_note,a0
    bra say

| ---- Left and right ----
panel_adjust:                   | d0 = -1 or 1
    move.w d0,d6
    move.w panel,d1
    add.w d1,d1
    move.w adjust_table(pc,d1.w),d1
    jmp adjust_table(pc,d1.w)
adjust_table:
    .word adjust_keeper-adjust_table, adjust_sound-adjust_table, adjust_song-adjust_table
    .word adjust_none-adjust_table, adjust_none-adjust_table, adjust_none-adjust_table
    .word adjust_shape-adjust_table
adjust_none:
    lea m_no_sides,a0
    bra say
no_further:
    lea m_no_further,a0
    bra say
adjust_sound:
    move.w panel_row,d0
    move.w d0,sound
    bsr keep_voice
adjust_loud:
    move.w sound,d0
    subq.w #1,d0
    mulu #I_SIZE,d0
    lea instruments+I_VOLUME,a0
    move.b (a0,d0.l),d1
    add.b d6,d6
    add.b d6,d1
    bmi no_further
    cmpi.b #64,d1
    bhi no_further
    moveq #STEP_SONG,d0
    bsr snap_head
    lea song_header+H_VOLUMES-1,a0
    move.w sound,d0
    addq.b #1,d1
    move.b d1,(a0,d0.w)
    bsr close_step
    bra song_volumes
adjust_song:
    st status_dirty
    move.w panel_row,d0
    subq.w #2,d0
    bne 1f
    move.w song_header+H_TEMPO,d1 | tempo
    add.w d6,d1
    cmpi.w #60,d1
    bcs no_further
    cmpi.w #220,d1
    bhi no_further
    moveq #STEP_SONG,d0
    bsr snap_head
    move.w d1,song_header+H_TEMPO
    bsr close_step
    move.w d1,d0
    bra set_tempo
1:  subq.w #1,d0
    bne 2f
    move.w song_header+H_SPEED,d1 | ticks a row
    add.w d6,d1
    cmpi.w #2,d1
    bcs no_further
    cmpi.w #15,d1
    bhi no_further
    moveq #STEP_SONG,d0
    bsr snap_head
    move.w d1,song_header+H_SPEED
    bsr close_step
    move.b d1,song_speed
    rts
2:  subq.w #1,d0
    bne 3f
    move.w song_place,d0        | move through the song
    add.w d6,d0
    lea m_first_place,a0
    bmi say
    lea m_last_place,a0
    cmp.w song_length,d0
    bcc say
    bra go_to_place
3:  subq.w #1,d0
    bne adjust_none
    bsr may_write
    bne no_write
    move.w song_place,d1        | another pattern here
    lea song_order,a0
    move.b (a0,d1.w),d0
    add.b d6,d0
    bmi 4f
    cmp.b song_header+H_PATTERNS+1,d0
    bcc 4f
    move.w d0,d2
    moveq #STEP_SONG,d0
    bsr snap_head
    move.b d2,(a0,d1.w)
    bsr close_step
    bra go_to_place_now
4:  lea m_one_pattern,a0
    cmpi.w #1,song_header+H_PATTERNS
    beq say
    lea m_no_pattern,a0
    bra say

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
1:  sf past_end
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
    .word do_disk-do_table, adjust_none-do_table, say_step-do_table
    .word do_shape-do_table
do_sound:
    move.w d5,sound
    bsr keep_voice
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
| ---- One sound, shaped for this song ----
open_shape:
    move.w #PANEL_SHAPE,panel
    move.w #2,panel_row
    bsr show_panel
    lea m_shape,a0
    bra say
close_shape:
    move.w #PANEL_SOUNDS,panel
    move.w sound,panel_row
    bra draw_panel
| a0 = the eight bytes of this sound in the song.
shape_bytes:
    move.w sound,d0
    subq.w #1,d0
    lsl.w #3,d0
    lea song_header+H_SHAPES,a0
    adda.w d0,a0
    rts
adjust_shape:
    move.w panel_row,d3
    subq.w #3,d3
    bmi 3f
    cmpi.w #5,d3
    bcc adjust_none
    bsr shape_bytes
    move.b (a0,d3.w),d1
    add.b d6,d1
    cmpi.b #9,d1
    bgt no_further
    moveq #0,d2
    tst.w d3                    | only the tuning goes below its middle
    bne 1f
    cmpi.b #8,d1
    bgt no_further
    moveq #-8,d2
1:  cmp.b d2,d1
    blt no_further
    moveq #STEP_SONG,d0
    bsr snap_head
    move.b d1,(a0,d3.w)
2:  bsr close_step
    bsr song_volumes
    bra hear_sound
3:  bsr adjust_loud
    bra hear_sound
do_shape:
    cmpi.w #9,d5
    beq hear_sound
    cmpi.w #12,d5
    beq undo_any
    cmpi.w #13,d5
    beq redo_any
    lea m_sides,a0
    cmpi.w #10,d5
    bne say
    moveq #STEP_SONG,d0         | as it was built: no shape, and its own loudness
    bsr snap_head
    bsr shape_bytes
    clr.l (a0)+
    clr.l (a0)
    lea song_header+H_VOLUMES-1,a0
    move.w sound,d0
    clr.b (a0,d0.w)
    bra 2b
hear_sound:
    move.w sound,d5
    bra do_sound
row_shape:
    move.w d5,d0
    bne 1f
    lea p_shape,a0
    bsr add_text
    move.w sound,d0
    bsr add_two
    move.b #32,(a2)+
    move.w sound,d0
    bsr sound_name
    moveq #12,d1
    bra add_title
1:  add.w d0,d0
    add.w d0,d0
    lea shape_words-4,a0
    move.l (a0,d0.w),d0
    beq 9f
    movea.l d0,a0
    cmpi.w #2,d5
    bcs 9f
    cmpi.w #8,d5
    bcc add_text
    moveq #17,d1
    bsr add_padded
    cmpi.w #2,d5
    bne 2f
    move.w sound,d0
    subq.w #1,d0
    mulu #I_SIZE,d0
    lea instruments+I_VOLUME,a0
    move.b (a0,d0.l),d0
    bra 3f
2:  bsr shape_bytes
    move.b -3(a0,d5.w),d0
    bpl 3f
    move.b #'-',(a2)+
    neg.b d0
3:  andi.w #255,d0
    bra add_number
9:  rts
shape_words:
    .long 0, x_loud, x_tune, x_rise, x_fade, x_wobble, x_from, 0
    .long x_hear, x_built, 0, s_undo, s_redo, 0, x_song

do_song:
    subq.w #6,d5
    bmi 9f
    add.w d5,d5
    move.w song_actions(pc,d5.w),d5
    jmp song_actions(pc,d5.w)
9:  lea m_sides,a0
    bra say
song_actions:
    .word insert_place-song_actions, remove_place-song_actions, clone_pattern-song_actions
    .word clear_pattern-song_actions, start_rename-song_actions, key_song-song_actions
    .word key_here-song_actions, 9b-song_actions, undo_any-song_actions, redo_any-song_actions

insert_place:
    bsr may_write
    bne no_write
    lea m_long,a0
    cmpi.w #64,song_length
    bcc say
    moveq #STEP_SONG,d0
    bsr snap_head
    move.w song_place,d1
    lea song_order,a0
    move.b (a0,d1.w),d0
    move.b play_pattern,d1      | a pattern without a place gets one
    cmpi.b #SONG_PATTERNS,d1
    bcc 1f
    move.b d1,d0
1:  bsr insert_pattern
    bsr close_step
    lea m_inserted,a0
    bra say
| d0 = pattern to put after the current place. The caller has made sure of the room.
insert_pattern:
    lea song_order,a0
    move.w song_length,d1
    move.w song_place,d2
    addq.w #1,d2
2:  cmp.w d2,d1
    bls 3f
    move.b -1(a0,d1.w),(a0,d1.w)
    subq.w #1,d1
    bra 2b
3:  move.b d0,(a0,d2.w)
    addq.w #1,song_length
    move.w d2,d0
    bra go_to_place

remove_place:
    bsr may_write
    bne no_write
    bsr in_place
    bne has_no_place
    lea m_short,a0
    cmpi.w #1,song_length
    bls say
    moveq #STEP_SONG,d0
    bsr snap_head
    lea song_order,a0
    move.w song_place,d0
    subq.w #1,song_length
2:  cmp.w song_length,d0
    bcc 3f
    move.b 1(a0,d0.w),(a0,d0.w)
    addq.w #1,d0
    bra 2b
3:  clr.b (a0,d0.w)
    bsr close_step
    move.w song_place,d0
    cmp.w song_length,d0
    bcs 4f
    subq.w #1,d0
4:  bsr go_to_place
    lea m_removed,a0
    bra say
has_no_place:
    lea m_no_place,a0
    bra say

| Every pattern is taken. Say what frees one: a pattern that has no place only needs clearing.
say_full:
    moveq #0,d1
1:  lea song_order,a0
    move.w song_length,d2
    subq.w #1,d2
2:  cmp.b (a0)+,d1
    beq 3f
    dbra d2,2b
    bsr line_start
    lea m_full_free,a0
    bsr add_text
    move.w d1,d0
    bsr add_two
    lea m_full_free2,a0
    bra say_built
3:  addq.w #1,d1
    cmpi.w #SONG_PATTERNS,d1
    bne 1b
    lea m_full,a0
    bra say

| A free pattern: the next number, or once all are taken one that is blank and has no place.
| d0 = its number, or minus.
free_pattern:
    movem.l d1-d2/a0,-(sp)
    move.w song_header+H_PATTERNS,d0
    cmpi.w #SONG_PATTERNS,d0
    bcs 9f
    moveq #SONG_PATTERNS-1,d0
1:  lea song_order,a0
    move.w song_length,d1
    subq.w #1,d1
2:  cmp.b (a0)+,d0
    beq 4f
    dbra d1,2b
    move.w d0,d2
    bsr pattern_cells
    move.w d2,d0
    move.w #PATTERN_BYTES/4-1,d1
3:  tst.l (a0)+
    bne 4f
    dbra d1,3b
    bra 9f
4:  dbra d0,1b
    moveq #-1,d0
9:  movem.l (sp)+,d1-d2/a0
    rts
| Take it. d0 as above.
new_pattern:
    bsr free_pattern
    tst.w d0
    bmi 9f
    cmp.w song_header+H_PATTERNS,d0
    bcs 1f
    addq.w #1,song_header+H_PATTERNS
1:  lea song_header+H_KEPT,a0
    clr.b (a0,d0.w)
9:  rts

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
    bsr may_write
    bne no_write
    bsr in_place
    bne has_no_place
    bsr free_pattern
    tst.w d0
    bmi say_full
    move.l d0,-(sp)
    moveq #STEP_SONG,d0
    bsr snap_song
    move.l (sp)+,d0
    bsr new_pattern
    move.w song_place,d2
    lea song_order,a0
    moveq #0,d1
    move.b (a0,d2.w),d1
    bsr copy_pattern
    lea song_header+H_KEPT,a1   | a copy of a kept bridge is one too
    move.b (a1,d1.w),(a1,d0.w)
    move.b d0,(a0,d2.w)
    bsr close_step
    bsr go_to_place_now
    lea m_cloned,a0
    bra say
clear_pattern:
    bsr may_write
    bne no_write
    moveq #STEP_SONG,d0
    bsr snap_pattern
    moveq #0,d0
    move.b play_pattern,d0
    cmpi.w #SONG_PATTERNS,d0
    bcc 1f
    lea song_header+H_KEPT,a0   | an empty pattern is nobody's bridge
    clr.b (a0,d0.w)
1:  bsr wipe_pattern
    bsr close_step
    bsr redraw_pattern
    lea m_cleared,a0
    bra say

| ---- Drawing ----
draw_panel:                     | line over line, never blank in between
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
    moveq #80,d3
    move.w d5,-(sp)
    bsr print_pad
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
    .word row_disk-draw_table, row_help-draw_table, row_steps-draw_table
    .word row_shape-draw_table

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
    tst.b help_page
    beq 1f
    lea p_help2,a0
1:  move.w d5,d0
    beq add_text
    subq.w #1,d0
    mulu #HELP_LINE,d0
    lea help_lines,a0
    tst.b help_page
    beq 2f
    lea help_lines2,a0
2:  adda.w d0,a0
    bra add_text

row_song:
    move.w d5,d0
    beq 1f
    cmpi.w #1,d0
    beq song_strip
    cmpi.w #13,d0
    beq 2f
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
    move.w song_header+H_TEMPO,d0
    subq.w #2,d2
    beq add_number
    moveq #0,d0
    move.b song_header+H_SPEED+1,d0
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
2:  moveq #0,d0                 | say when a kept bridge is under the needle
    move.b play_pattern,d0
    lea song_header+H_KEPT,a0
    cmpi.w #SONG_PATTERNS,d0
    bcc 9b
    tst.b (a0,d0.w)
    beq 9b
    lea s_bridge,a0
    bra add_text
song_words:
    .long s_tempo, s_speed, s_place, s_pattern, s_insert, s_remove, s_clone, s_clear, s_rename
    .long s_top, s_here, s_bridge, s_undo, s_redo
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
    bcs 6f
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
6:  lea d_unsaved,a0            | the line under the heading
    tst.b unsaved
    bne add_text
    lea d_no_draft,a0
    cmpi.b #KEEPER_OFFER,keeper_state
    beq add_text
    lea d_all_saved,a0
    tst.b home_last
    bne add_text
    rts
7:  lea d_quick,a0
    bra add_text
5:  cmpi.w #10,d0
    bcs 9f
    cmpi.w #15,d0
    beq 7b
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
    lea m_sure_draft,a0
    tst.b unsaved
    beq 2f
    lea m_sure_both,a0
    tst.b keeper_state
    bne 9f
    lea m_sure_open,a0
    bra 8f
2:  tst.b keeper_state          | also one that is being written, which may replace another
    bne 8f
7:  moveq #0,d0
9:  rts
1:  move.w d5,d0
    subi.w #10,d0
    move.w d0,d1
    mulu #20,d0
    lea memory_shelves,a1
    tst.b (a1,d0.w)
    beq 9b
    btst d1,home_shelves        | what lies there grew into the song on the desk
    bne 7b
    lea m_sure_save,a0
    lsl.w #2,d1
    lea memory_ids,a1
    move.l (a1,d1.w),d0
    beq 8f
    cmp.l song_header+H_ID,d0
    bne 8f
    lea m_sure_version,a0
8:  moveq #1,d0
    rts
