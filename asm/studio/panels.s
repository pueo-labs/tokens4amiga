| The five panels to the right of the pattern.

| d0 = row. Is it something a hand can choose? Z set when not. Keeps d0.
panel_row_ok:
    move.w panel,d1
    cmpi.w #PANEL_STEPS,d1
    jeq 1f
    add.w d1,d1
    lea panel_rows(pc),a0
    move.w (a0,d1.w),d1
    btst d0,d1
    rts
1:  moveq #0,d1                 | as many rows as there are steps
    tst.w d0
    jeq 2f
    cmp.w steps_count,d0
    jhi 2f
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
    jne 10f
    cmpi.w #0x45,d7
    jeq close_steps
    cmpi.w #0x44,d7
    jeq close_steps
    moveq #1,d2
    cmpi.w #0x4d,d7
    jeq steps_key
    moveq #-1,d2
    cmpi.w #0x4c,d7
    jeq steps_key
10: cmpi.w #PANEL_SHAPE,panel
    jne 11f
    cmpi.w #0x45,d7
    jeq close_shape
11: cmpi.w #0x45,d7
    jeq close_panel
    cmpi.w #0x42,d7
    jeq close_panel
    cmpi.w #0x44,d7
    jeq 5f
    cmpi.w #0x4c,d7
    jeq 2f
    cmpi.w #0x4d,d7
    jeq 1f
    cmpi.w #0x4e,d7
    jeq 3f
    cmpi.w #0x4f,d7
    jeq 4f
    cmpi.w #0x46,d7
    jne 12f
    cmpi.w #PANEL_DISK,panel
    jne 12f
    jbsr shelf_of_row
    lea m_which_shelf,a0
    jmi say
    jbsr empty_shelf
    jra draw_panel
12: | digits hold voices while the keeper's panel is open
    cmpi.w #PANEL_KEEPER,panel
    jne type_from_panel
    move.w d7,d0
    subq.w #1,d0
    cmpi.w #4,d0
    jcc type_from_panel
    jra hold_voice
1:  moveq #1,d2                 | down
    jra 6f
2:  moveq #-1,d2
6:  move.w panel_row,d0
7:  add.w d2,d0
    andi.w #15,d0
    jbsr panel_row_ok
    jeq 7b
    move.w d0,panel_row
    jbsr paint_panel
    cmpi.w #PANEL_DISK,panel
    jeq shelf_words
    rts
3:  moveq #1,d0
    jra 8f
4:  moveq #-1,d0
8:  jbsr panel_adjust
    jra draw_panel
5:  jbsr panel_do
    jra draw_panel
9:  rts
type_from_panel:                | the piano answers from every panel, but writes only in the pattern
    move.w d7,d0
    jbsr key_to_note
    lea m_panel_key,a0
    jmi say
    lea m_too_high,a0
    jeq say
    move.b d7,jam_from
    addq.b #1,jam_from
    move.w sound,d1
    move.w edit_voice,d2
    jbsr play_note
    lea m_panel_note,a0
    jra say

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
    jra say
no_further:
    lea m_no_further,a0
    jra say
adjust_sound:
    move.w panel_row,d0
    move.w d0,sound
    jbsr keep_voice
adjust_loud:
    move.w sound,d0
    subq.w #1,d0
    mulu #I_SIZE,d0
    lea instruments+I_VOLUME,a0
    move.b (a0,d0.l),d1
    add.b d6,d6
    add.b d6,d1
    jmi no_further
    cmpi.b #64,d1
    jhi no_further
    moveq #STEP_SONG,d0
    jbsr snap_head
    lea song_header+H_VOLUMES-1,a0
    move.w sound,d0
    addq.b #1,d1
    move.b d1,(a0,d0.w)
    jbsr close_step
    jra song_volumes
adjust_song:
    st status_dirty
    move.w panel_row,d0
    subq.w #2,d0
    jne 1f
change_tempo:                   | d6 = -1 or 1
    move.w song_header+H_TEMPO,d1 | tempo
    add.w d6,d1
    cmpi.w #60,d1
    jcs no_further
    cmpi.w #220,d1
    jhi no_further
    moveq #STEP_SONG,d0
    jbsr snap_head
    move.w d1,song_header+H_TEMPO
    jbsr close_step
    move.w d1,d0
    jra set_tempo
1:  subq.w #1,d0
    jne 2f
    move.w song_header+H_SPEED,d1 | ticks a row
    add.w d6,d1
    cmpi.w #2,d1
    jcs no_further
    cmpi.w #15,d1
    jhi no_further
    moveq #STEP_SONG,d0
    jbsr snap_head
    move.w d1,song_header+H_SPEED
    jbsr close_step
    move.b d1,song_speed
    rts
2:  subq.w #1,d0
    jne 3f
    move.w song_place,d0        | move through the song
    add.w d6,d0
    lea m_first_place,a0
    jmi say
    lea m_last_place,a0
    cmp.w song_length,d0
    jcc say
    jra go_to_place
3:  subq.w #1,d0
    jne adjust_none
    jbsr may_write
    jne no_write
    move.w song_place,d1        | another pattern here
    lea song_order,a0
    move.b (a0,d1.w),d0
    add.b d6,d0
    jmi 4f
    cmp.b song_header+H_PATTERNS+1,d0
    jcc 4f
    move.w d0,d2
    moveq #STEP_SONG,d0
    jbsr snap_head
    move.b d2,(a0,d1.w)
    jbsr close_step
    jra go_to_place_now
4:  lea m_one_pattern,a0
    cmpi.w #1,song_header+H_PATTERNS
    jeq say
    lea m_no_pattern,a0
    jra say

| d0 = place. Look at it, and if the song is playing, play it.
go_to_place:
    move.w d0,song_place
go_to_place_now:
    move.w song_place,d0
    lea song_order,a0
    move.b (a0,d0.w),play_pattern
    sf switch_wanted
    cmpi.b #PLAY_PLACE,playing
    jne 1f
    jbsr play_stop
1:  sf past_end
    jbsr sync_view
    st status_dirty
    st panel_dirty
    jra draw_heads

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
    jbsr keep_voice
    moveq #13,d0                | a middle C, or the beat's natural pitch
    move.w d5,d1
    jbsr role_of
    cmpi.b #1,d1
    jne 1f
    moveq #25,d0
    cmpi.w #1,d5
    jne 1f
    moveq #18,d0
1:  move.w d5,d1
    move.w edit_voice,d2
    jra play_note
| ---- One sound, shaped for this song ----
open_shape:
    move.w #PANEL_SHAPE,panel
    move.w #2,panel_row
    jbsr show_panel
    lea m_shape,a0
    jra say
close_shape:
    move.w #PANEL_SOUNDS,panel
    move.w sound,panel_row
    jra draw_panel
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
    jmi 3f
    cmpi.w #5,d3
    jcc adjust_none
    jbsr shape_bytes
    move.b (a0,d3.w),d1
    add.b d6,d1
    cmpi.b #9,d1
    jgt no_further
    moveq #0,d2
    tst.w d3                    | only the tuning goes below its middle
    jne 1f
    cmpi.b #8,d1
    jgt no_further
    moveq #-8,d2
1:  cmp.b d2,d1
    jlt no_further
    moveq #STEP_SONG,d0
    jbsr snap_head
    move.b d1,(a0,d3.w)
2:  jbsr close_step
    jbsr song_volumes
    jbsr hear_sound
| A start slower than the sound is long leaves next to nothing of it. Say so.
start_too_slow:
    move.w sound,d0
    subq.w #1,d0
    mulu #I_SIZE,d0
    lea instruments,a0
    adda.l d0,a0
    cmpi.w #1,I_LOOPWORDS(a0)   | one that is held has all the time it needs
    jhi 9f
    moveq #0,d1
    move.w I_WORDS(a0),d1
    divu #83,d1                 | ticks it lasts where it is played as recorded
    jbsr shape_bytes
    moveq #0,d0
    move.b S_RISE(a0),d0
    jeq 9f
    add.w d0,d0
    lea rise_steps,a0
    move.w (a0,d0.w),d0
    mulu d1,d0
    cmpi.l #FULL,d0             | does it ever open all the way?
    jcc 9f
    lea m_slow_start,a0
    jra say
9:  rts
3:  jbsr adjust_loud
    jra hear_sound
do_shape:
    cmpi.w #9,d5
    jeq hear_sound
    cmpi.w #12,d5
    jeq undo_any
    cmpi.w #13,d5
    jeq redo_any
    lea m_sides,a0
    cmpi.w #10,d5
    jne say
    moveq #STEP_SONG,d0         | as it was built: no shape, and its own loudness
    jbsr snap_head
    jbsr shape_bytes
    clr.l (a0)+
    clr.l (a0)
    lea song_header+H_VOLUMES-1,a0
    move.w sound,d0
    clr.b (a0,d0.w)
    jra 2b
hear_sound:
    move.w sound,d5
    jra do_sound
row_shape:
    move.w d5,d0
    jne 1f
    lea p_shape,a0
    jbsr add_text
    move.w sound,d0
    jbsr add_two
    move.b #32,(a2)+
    move.w sound,d0
    jbsr sound_name
    moveq #12,d1
    jra add_title
1:  add.w d0,d0
    add.w d0,d0
    lea shape_words-4,a0
    move.l (a0,d0.w),d0
    jeq 9f
    movea.l d0,a0
    cmpi.w #2,d5
    jcs 9f
    cmpi.w #8,d5
    jcc add_text
    moveq #17,d1
    jbsr add_padded
    cmpi.w #2,d5
    jne 2f
    move.w sound,d0
    subq.w #1,d0
    mulu #I_SIZE,d0
    lea instruments+I_VOLUME,a0
    move.b (a0,d0.l),d0
    jra 3f
2:  jbsr shape_bytes
    move.b -3(a0,d5.w),d0
    jpl 3f
    move.b #'-',(a2)+
    neg.b d0
3:  andi.w #255,d0
    jra add_number
9:  rts
shape_words:
    .long 0, x_loud, x_tune, x_rise, x_fade, x_wobble, x_from, 0
    .long x_hear, x_built, 0, s_undo, s_redo, 0, x_song

do_song:
    subq.w #6,d5
    jmi 9f
    add.w d5,d5
    move.w song_actions(pc,d5.w),d5
    jmp song_actions(pc,d5.w)
9:  lea m_sides,a0
    jra say
song_actions:
    .word insert_place-song_actions, remove_place-song_actions, clone_pattern-song_actions
    .word clear_pattern-song_actions, start_rename-song_actions, key_song-song_actions
    .word key_here-song_actions, 9b-song_actions, undo_any-song_actions, redo_any-song_actions

insert_place:
    jbsr may_write
    jne no_write
    lea m_long,a0
    cmpi.w #64,song_length
    jcc say
    moveq #STEP_SONG,d0
    jbsr snap_head
    move.w song_place,d1
    lea song_order,a0
    move.b (a0,d1.w),d0
    move.b play_pattern,d1      | a pattern without a place gets one
    cmpi.b #SONG_PATTERNS,d1
    jcc 1f
    move.b d1,d0
1:  jbsr insert_pattern
    jbsr close_step
    lea m_inserted,a0
    jra say
| d0 = pattern to put after the current place. The caller has made sure of the room.
insert_pattern:
    lea song_order,a0
    move.w song_length,d1
    move.w song_place,d2
    addq.w #1,d2
2:  cmp.w d2,d1
    jls 3f
    move.b -1(a0,d1.w),(a0,d1.w)
    subq.w #1,d1
    jra 2b
3:  move.b d0,(a0,d2.w)
    addq.w #1,song_length
    move.w d2,d0
    jra go_to_place

remove_place:
    jbsr may_write
    jne no_write
    jbsr in_place
    jne has_no_place
    lea m_short,a0
    cmpi.w #1,song_length
    jls say
    moveq #STEP_SONG,d0
    jbsr snap_head
    lea song_order,a0
    move.w song_place,d0
    subq.w #1,song_length
2:  cmp.w song_length,d0
    jcc 3f
    move.b 1(a0,d0.w),(a0,d0.w)
    addq.w #1,d0
    jra 2b
3:  clr.b (a0,d0.w)
    jbsr close_step
    move.w song_place,d0
    cmp.w song_length,d0
    jcs 4f
    subq.w #1,d0
4:  jbsr go_to_place
    lea m_removed,a0
    jra say
has_no_place:
    lea m_no_place,a0
    jra say

| Every pattern is taken. Say what frees one: a pattern that has no place only needs clearing.
say_full:
    moveq #0,d1
1:  lea song_order,a0
    move.w song_length,d2
    subq.w #1,d2
2:  cmp.b (a0)+,d1
    jeq 3f
    dbra d2,2b
    jbsr line_start
    lea m_full_free,a0
    jbsr add_text
    move.w d1,d0
    jbsr add_two
    lea m_full_free2,a0
    jra say_built
3:  addq.w #1,d1
    cmpi.w #SONG_PATTERNS,d1
    jne 1b
    lea m_full,a0
    jra say

| A free pattern: the next number, or once all are taken one that is blank and has no place.
| d0 = its number, or minus.
free_pattern:
    movem.l d1-d2/a0,-(sp)
    move.w song_header+H_PATTERNS,d0
    cmpi.w #SONG_PATTERNS,d0
    jcs 9f
    moveq #SONG_PATTERNS-1,d0
1:  lea song_order,a0
    move.w song_length,d1
    subq.w #1,d1
2:  cmp.b (a0)+,d0
    jeq 4f
    dbra d1,2b
    move.w d0,d2
    jbsr pattern_cells
    move.w d2,d0
    move.w #PATTERN_BYTES/4-1,d1
3:  tst.l (a0)+
    jne 4f
    dbra d1,3b
    jra 9f
4:  dbra d0,1b
    moveq #-1,d0
9:  movem.l (sp)+,d1-d2/a0
    rts
| Take it. d0 as above.
new_pattern:
    jbsr free_pattern
    tst.w d0
    jmi 9f
    cmp.w song_header+H_PATTERNS,d0
    jcs 1f
    addq.w #1,song_header+H_PATTERNS
1:  lea song_header+H_KEPT,a0
    clr.b (a0,d0.w)
9:  rts

| Copy pattern d1 over pattern d0.
copy_pattern:
    movem.l d0-d1/a0-a1,-(sp)
    jbsr pattern_cells
    movea.l a0,a1
    move.w d1,d0
    jbsr pattern_cells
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
    jbsr pattern_cells
    move.w #PATTERN_BYTES/4-1,d0
1:  clr.l (a0)+
    dbra d0,1b
    rts

clone_pattern:
    jbsr may_write
    jne no_write
    jbsr in_place
    jne has_no_place
    jbsr free_pattern
    tst.w d0
    jmi say_full
    move.l d0,-(sp)
    moveq #STEP_SONG,d0
    jbsr snap_song
    move.l (sp)+,d0
    jbsr new_pattern
    move.w song_place,d2
    lea song_order,a0
    moveq #0,d1
    move.b (a0,d2.w),d1
    jbsr copy_pattern
    lea song_header+H_KEPT,a1   | a copy of a kept bridge is one too
    move.b (a1,d1.w),(a1,d0.w)
    move.b d0,(a0,d2.w)
    jbsr close_step
    jbsr go_to_place_now
    lea m_cloned,a0
    jra say
clear_pattern:
    jbsr may_write
    jne no_write
    moveq #STEP_SONG,d0
    jbsr snap_pattern
    moveq #0,d0
    move.b play_pattern,d0
    cmpi.w #SONG_PATTERNS,d0
    jcc 1f
    lea song_header+H_KEPT,a0   | an empty pattern is nobody's bridge
    clr.b (a0,d0.w)
1:  jbsr wipe_pattern
    jbsr close_step
    jbsr redraw_pattern
    lea m_cleared,a0
    jra say

| ---- Drawing ----
draw_panel:                     | line over line, never blank in between
    clr.w d5                    | row
1:  jbsr line_start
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
    jbsr print_pad
    move.w (sp)+,d5
    addq.w #1,d5
    cmpi.w #16,d5
    jne 1b

| Colours for the sixteen rows.
paint_panel:
    lea panel_slots,a1
    moveq #0,d5
1:  move.w #0x0023,d3           | paper
    move.w #0x0678,d4           | quiet ink
    tst.w d5
    jne 2f
    move.w #0x0245,d3
    move.w #0x0fb4,d4
    jra 4f
2:  move.w d5,d0
    jbsr panel_row_ok
    jeq 4f
    move.w #0x09cf,d4
    cmp.w panel_row,d5
    jne 4f
    move.w #0x0134,d3
    tst.b panel_focus
    jeq 4f
    move.w #0x0269,d3
    move.w #0x0fff,d4
4:  cmpi.w #PANEL_HELP,panel
    jne 41f
    tst.w d5
    jeq 41f
    move.w #0x09bd,d4
41: moveq #7,d2
5:  movea.l (a1)+,a0
    move.w d3,(a0)
    move.w d4,4(a0)
    dbra d2,5b
    addq.w #1,d5
    cmpi.w #16,d5
    jne 1b
    rts
draw_table:
    .word row_keeper-draw_table, row_sounds-draw_table, row_song-draw_table
    .word row_disk-draw_table, row_help-draw_table, row_steps-draw_table
    .word row_shape-draw_table

row_sounds:
    lea p_sounds,a0
    move.w d5,d0
    jeq add_text
    cmpi.w #INSTRUMENTS,d5
    jhi 9f
    jbsr add_two
    move.b #32,(a2)+
    move.w d5,d0
    jbsr sound_name
    moveq #12,d1
    jbsr add_title
    move.b #32,(a2)+
    move.w d5,d0
    subq.w #1,d0
    mulu #I_SIZE,d0
    lea instruments+I_VOLUME,a0
    moveq #0,d1
    move.b (a0,d0.l),d1         | a little meter, eight steps
    lsr.w #3,d1
    jeq 9f
1:  move.b #107,(a2)+
    subq.w #1,d1
    jne 1b
9:  rts

row_help:
    moveq #0,d1
    move.b help_page,d1
    lea p_help,a0
    jeq 1f
    lea p_help2,a0
    cmpi.w #1,d1
    jeq 1f
    lea p_help3,a0
1:  move.w d5,d0
    jeq add_text
    subq.w #1,d0
    mulu #15,d1
    add.w d1,d0
    mulu #HELP_LINE,d0
    lea help_lines,a0
    adda.w d0,a0
    jra add_text

row_song:
    move.w d5,d0
    jeq 1f
    cmpi.w #1,d0
    jeq song_strip
    cmpi.w #13,d0
    jeq 2f
    subq.w #2,d0
    add.w d0,d0
    add.w d0,d0
    lea song_words,a0
    movea.l (a0,d0.w),a0
    move.w d5,d2
    cmpi.w #6,d5
    jcc add_text                | actions have no number beside them
    moveq #17,d1
    jbsr add_padded
    move.w song_header+H_TEMPO,d0
    subq.w #2,d2
    jeq add_number
    moveq #0,d0
    move.b song_header+H_SPEED+1,d0
    subq.w #1,d2
    jeq add_number
    move.w song_place,d0
    addq.w #1,d0
    subq.w #1,d2
    jeq add_number
    move.w song_place,d1
    lea song_order,a0
    moveq #0,d0
    move.b (a0,d1.w),d0
    subq.w #1,d2
    jeq add_number
    rts
1:  lea p_song,a0
    jra add_text
2:  moveq #0,d0                 | say when a kept bridge is under the needle
    move.b play_pattern,d0
    lea song_header+H_KEPT,a0
    cmpi.w #SONG_PATTERNS,d0
    jcc 9b
    tst.b (a0,d0.w)
    jeq 9b
    lea s_bridge,a0
    jra add_text
song_words:
    .long s_tempo, s_speed, s_place, s_pattern, s_insert, s_remove, s_clone, s_clear, s_rename
    .long s_top, s_here, s_bridge, s_undo, s_redo
| The places around the needle, seven of them.
song_strip:
    move.w song_place,d3
    subq.w #3,d3
    moveq #6,d4
1:  tst.w d3
    jmi 2f
    cmp.w song_length,d3
    jcc 2f
    moveq #32,d0
    cmp.w song_place,d3
    jne 11f
    moveq #98,d0
11: move.b d0,(a2)+
    moveq #0,d0
    lea song_order,a0
    move.b (a0,d3.w),d0
    jbsr add_two
    jra 3f
2:  move.b #32,(a2)+
    move.b #96,(a2)+
    move.b #96,(a2)+
3:  addq.w #1,d3
    dbra d4,1b
    rts

row_disk:
    move.w d5,d0
    jeq 1f
    cmpi.w #2,d0
    jcs 6f
    cmpi.w #8,d0
    jhi 5f
    lea d_open,a0
    jbsr add_text
    move.w d5,d0
    subq.w #2,d0
    jne 2f
    lea d_load1,a0
    jra add_text
1:  lea p_disk,a0
    jra add_text
2:  subq.w #1,d0
    jne 3f
    lea d_load2,a0
    jra add_text
3:  subq.w #1,d0
    jne 4f
    lea d_blank,a0
    jra add_text
4:  subq.w #1,d0
    jra shelf_name
6:  lea d_unsaved,a0            | the line under the heading
    tst.b unsaved
    jne add_text
    lea d_no_draft,a0
    cmpi.b #KEEPER_OFFER,keeper_state
    jeq add_text
    lea d_all_saved,a0
    tst.b home_last
    jne add_text
    rts
7:  lea d_quick,a0
    jra add_text
5:  cmpi.w #10,d0
    jcs 9f
    cmpi.w #15,d0
    jeq 7b
    lea d_del,a0
    cmpi.w #13,d0
    jhi add_text
    lea d_save,a0
    jbsr add_text
    move.w d5,d0
    subi.w #10,d0
| d0 = shelf 0..3: its number and what is on it.
shelf_name:
    movem.l d5/a3,-(sp)
    move.w d0,d5
    addq.w #1,d0
    jbsr add_number
    move.b #32,(a2)+
    jbsr shelf_used
    jne 2f
    lea d_empty,a0
    lea memory_copy,a1
    tst.b (a1,d5.w)
    jpl 1f
    lea d_emptied,a0
1:  jbsr add_text
    jra 8f
2:  move.w d5,d0
    mulu #20,d0
    lea memory_shelves,a3
    adda.w d0,a3
    jbsr same_name
    jne 3f
    movea.l a3,a0
    moveq #16,d1
    jbsr add_title
    jra 8f
3:  movea.l a3,a0               | two that look alike carry their save numbers
    moveq #10,d1
    jbsr add_title
    move.b #32,(a2)+
    move.b #'#',(a2)+
    jbsr save_number
    jbsr add_number
8:  movem.l (sp)+,d5/a3
9:  rts
| d5 = shelf: d0 = which save of this disk wrote it, 0 when it is not known.
save_number:
    move.w d5,d0
    lsl.w #3,d0
    lea memory_facts,a0
    move.l 4(a0,d0.w),d0
    rts
| d5 = shelf, a3 = its name: Z clear when another one looks the same in the panel.
same_name:
    movem.l d1-d5/a0-a1,-(sp)
    move.w d5,d4
    moveq #3,d5
1:  cmp.w d4,d5
    jeq 3f
    jbsr shelf_used
    jeq 3f
    move.w d5,d1
    mulu #20,d1
    lea memory_shelves,a0
    adda.w d1,a0
    movea.l a3,a1
    moveq #3,d2
2:  cmpm.l (a0)+,(a1)+
    jne 3f
    dbra d2,2b
    moveq #1,d1
    jra 4f
3:  dbra d5,1b
    moveq #0,d1
4:  movem.l (sp)+,d1-d5/a0-a1
    rts
| d5 = the shelf of the chosen row, minus when it is none. The flags say so too.
shelf_of_row:
    move.w panel_row,d5
    subq.w #5,d5
    jmi 1f
    cmpi.w #4,d5
    jcs 1f
    subq.w #5,d5
    cmpi.w #4,d5
    jcs 1f
    moveq #-1,d5
1:  tst.w d5
    rts
| What tells the chosen shelf from the others, on the line under the pattern.
shelf_words:
    jbsr shelf_of_row
    jmi 9f
    jbsr shelf_used
    jeq 5f
    jbsr line_start
    move.w d5,d0
    addq.w #1,d0
    jbsr add_number
    lea t_shelf,a0
    jbsr add_text
    move.w d5,d0
    mulu #20,d0
    lea memory_shelves,a0
    adda.w d0,a0
    move.l a2,-(sp)
    moveq #20,d1
    jbsr add_title
    movea.l (sp)+,a0
1:  cmpa.l a0,a2                | no spaces after the name
    jeq 2f
    cmpi.b #32,-1(a2)
    jne 2f
    subq.l #1,a2
    jra 1b
2:  move.w d5,d0
    lsl.w #3,d0
    lea memory_facts,a1
    adda.w d0,a1
    moveq #0,d0
    move.b (a1),d0
    jeq 4f                      | saved before this was written down
    move.b #',',(a2)+
    move.b #32,(a2)+
    move.l a1,-(sp)
    move.w d0,-(sp)
    jbsr add_number
    lea t_places,a0
    cmpi.w #1,(sp)+
    jne 3f
    lea t_one_place,a0
3:  jbsr add_text
    movea.l (sp)+,a1
    moveq #0,d0
    move.b 1(a1),d0
    jbsr add_number
    lea t_save_no,a0
    jbsr add_text
    jbsr save_number
    jbsr add_number
4:  lea m_del_empties,a0
    jra say_built
5:  lea memory_copy,a1
    lea m_is_emptied,a0
    tst.b (a1,d5.w)
    jmi say
9:  rts

| Nothing is replaced on one press when it would cost work. A second RETURN is the yes.
do_disk:
    jbsr will_lose
    jeq 2f
    move.b sure_of,d0
    cmp.b d5,d0
    jeq 2f
    move.b d5,sure_of
    jra say
2:  sf sure_of
    subq.w #2,d5
    cmpi.w #2,d5
    jcs open_factory
    jeq open_blank
    cmpi.w #7,d5
    jcs 1f
    subq.w #8,d5
    jra save_shelf
1:  subq.w #3,d5
    jra open_shelf

| d5 = row. Z clear, and a0 = the question, when going on would throw something away.
will_lose:
    cmpi.w #10,d5
    jcc 1f
    lea m_sure_draft,a0
    tst.b unsaved
    jeq 2f
    lea m_sure_both,a0
    tst.b keeper_state
    jne 9f
    lea m_sure_open,a0
    jra 8f
2:  tst.b keeper_state          | also one that is being written, which may replace another
    jne 8f
7:  moveq #0,d0
9:  rts
1:  move.w d5,d1
    subi.w #10,d1
    move.w d5,-(sp)
    move.w d1,d5
    jbsr shelf_used
    movem.w (sp)+,d5
    jeq 9b
    btst d1,home_shelves        | what lies there grew into the song on the desk
    jne 7b
    lea m_sure_save,a0
    lsl.w #2,d1
    lea memory_ids,a1
    move.l (a1,d1.w),d0
    jeq 8f
    cmp.l song_header+H_ID,d0
    jne 8f
    lea m_sure_version,a0
8:  moveq #1,d0
    rts
