| Blocks, transposing, and rows in and out. The marked block is a box of whole cells.
| mark_kind: 0 none, 1 from the anchor to the cursor, 2 one voice, 3 all four.

| d0 = what to take when nothing is marked: 0 the cell under the cursor, 1 its whole voice.
| Fills scope_top, scope_bottom, scope_left, scope_right.
find_scope:
    movem.l d0-d3,-(sp)
    move.w edit_row,d1
    move.w edit_voice,d2
    move.w d1,scope_top
    move.w d1,scope_bottom
    move.w d2,scope_left
    move.w d2,scope_right
    move.b mark_kind,d3
    jeq 3f
    subq.b #1,d3
    jeq 1f
    move.w mark_voice,scope_left
    move.w mark_voice,scope_right
    subq.b #1,d3
    jeq 4f
    clr.w scope_left
    move.w #3,scope_right
    jra 4f
1:  cmp.w mark_row,d1           | from the anchor to the cursor, whichever comes first
    jcs 11f
    move.w mark_row,scope_top
    jra 12f
11: move.w mark_row,scope_bottom
12: cmp.w mark_voice,d2
    jcs 13f
    move.w mark_voice,scope_left
    jra 9f
13: move.w mark_voice,scope_right
    jra 9f
3:  tst.w d0
    jeq 9f
4:  clr.w scope_top
    move.w #ROWS-1,scope_bottom
9:  movem.l (sp)+,d0-d3
    rts

| Call a4 for each cell of the scope, with a0 = the cell. It may use d0-d2 and a0-a1.
each_cell:
    movem.l d3-d5/a2-a3,-(sp)
    jbsr pattern_address
    move.w scope_top,d3
    move.w d3,d4
    lsl.w #4,d4
    lea (a0,d4.w),a2
1:  move.w scope_left,d5
2:  move.w d5,d4
    lsl.w #2,d4
    lea (a2,d4.w),a0
    jsr (a4)
    addq.w #1,d5
    cmp.w scope_right,d5
    jls 2b
    lea 16(a2),a2
    addq.w #1,d3
    cmp.w scope_bottom,d3
    jls 1b
    movem.l (sp)+,d3-d5/a2-a3
    rts

| ---- Marking ----
mark_block:                     | CTRL B: start here, or stop
    tst.b mark_kind
    jne unmark
    tst.b playing
    jne stop_first
    move.w edit_row,mark_row
    move.w edit_voice,mark_voice
    move.b #1,mark_kind
    jbsr draw_cursor
    lea m_marking,a0
    jra say
unmark:
    sf mark_kind
    jbsr draw_cursor
    lea m_unmarked,a0
    jra say
mark_all:                       | CTRL A: this voice, then all of them
    lea m_mark_voice,a0
    moveq #2,d0
    cmp.b mark_kind,d0
    jne 1f
    addq.b #1,d0
    lea m_mark_all,a0
1:  move.b d0,mark_kind
    move.w edit_voice,mark_voice
    move.l a0,-(sp)
    jbsr draw_cursor
    movea.l (sp)+,a0
    jra say
stop_first:
    lea m_stop_first,a0
    jra say

| The marked rows that are in the window, as solid boxes in the mark plane.
draw_mark:
    movem.l d2-d7/a2,-(sp)
    moveq #0,d0
    jbsr find_scope
    lea ui_mark+WINDOW_Y*80+4,a0
    moveq #48,d0
    moveq #WINDOW_LINES,d1
    jbsr blit_clear
    jbsr blit_wait
    st mark_drawn
    tst.b mark_kind
    jne 1f
    sf mark_drawn
    jra 9f
1:  move.w scope_left,d5
    mulu #12,d5
    addq.w #1,d5                | first byte
    move.w scope_right,d6
    sub.w scope_left,d6
    addq.w #1,d6
    mulu #12,d6
    subq.w #2,d6                | bytes less one
    lea ui_mark+WINDOW_Y*80+4,a2
    adda.w d5,a2
    move.w edit_row,d4
    subq.w #MIDDLE,d4
    moveq #ROWS_SHOWN-1,d7
2:  cmp.w scope_top,d4
    jlt 5f
    cmp.w scope_bottom,d4
    jgt 5f
    movea.l a2,a0
    moveq #7,d3
3:  movea.l a0,a1
    move.w d6,d2
4:  st (a1)+
    dbra d2,4b
    lea 80(a0),a0
    dbra d3,3b
5:  lea 640(a2),a2
    addq.w #1,d4
    dbra d7,2b
9:  movem.l (sp)+,d2-d7/a2
    rts
.equ WINDOW_Y, WINDOW_LINE-UI_TOP

| ---- Copy, cut, paste ----
cut_block:
    jbsr may_write
    jne no_write
    jbsr take_block
    lea m_cut,a0
    jra wipe_scope
clear_block:                    | DEL with a block marked
    jbsr may_write
    jne no_write
    moveq #0,d0
    jbsr find_scope
    lea m_wiped,a0
wipe_scope:
    move.l a0,-(sp)
    moveq #STEP_SONG,d0
    jbsr snap_pattern
    lea wipe_cell(pc),a4
    jbsr each_cell
    jbsr close_step
    jbsr redraw_pattern
    sf mark_kind
    jbsr draw_cursor
    movea.l (sp)+,a0
    jra say
wipe_cell:
    clr.l (a0)
    rts

copy_block:
    jbsr take_block
    sf mark_kind
    jbsr draw_cursor
    jbsr line_start
    lea m_copied,a0
    jbsr add_text
    move.w clip_rows,d0
    jbsr add_number
    lea m_copied_rows,a0
    jbsr add_text
    move.w clip_voices,d0
    jbsr add_number
    lea m_copied_end,a0
say_built:                      | a0 = the last words of the line being built
    jbsr add_text
    clr.b (a2)+
    lea line_buffer,a0
    jra say
take_block:
    moveq #1,d0
    jbsr find_scope
    move.w scope_bottom,d0
    sub.w scope_top,d0
    addq.w #1,d0
    move.w d0,clip_rows
    move.w scope_right,d0
    sub.w scope_left,d0
    addq.w #1,d0
    move.w d0,clip_voices
    move.l #clip_cells,clip_at
    lea take_cell(pc),a4
    jra each_cell
take_cell:
    movea.l clip_at,a1
    move.l (a0),(a1)+
    move.l a1,clip_at
    rts

paste_block:
    lea m_no_clip,a0
    tst.w clip_rows
    jeq say
    jbsr may_write
    jne no_write
    moveq #STEP_SONG,d0
    jbsr snap_pattern
    moveq #4,d2                 | wide blocks move left until they fit
    sub.w clip_voices,d2
    cmp.w edit_voice,d2
    jls 1f
    move.w edit_voice,d2
1:  lsl.w #2,d2
    move.w edit_row,d3
    cmpi.w #ROWS,clip_rows
    jne 2f
    moveq #0,d3                 | a whole voice goes back where it was, from row 0
2:  lea clip_cells,a1
    move.w clip_rows,d4
3:  cmpi.w #ROWS,d3
    jcc 5f
    jbsr pattern_address
    move.w d3,d0
    lsl.w #4,d0
    add.w d2,d0
    adda.w d0,a0
    move.w clip_voices,d5
4:  move.l (a1)+,(a0)+
    subq.w #1,d5
    jne 4b
    addq.w #1,d3
    subq.w #1,d4
    jne 3b
5:  move.w d4,-(sp)             | rows that did not fit
    jbsr close_step
    jbsr redraw_pattern
    sf mark_kind
    tst.b playing
    jne 6f
    cmpi.w #ROWS,d3
    jcc 6f
    move.w d3,edit_row          | the next one goes below it
6:  jbsr draw_cursor
    lea m_pasted,a0
    move.w (sp)+,d4
    jeq say
    jbsr line_start
    lea m_pasted_cut,a0
    jbsr add_text
    move.w d4,d0
    jbsr add_number
    lea m_pasted_end,a0
    jra say_built

| ---- Up and down in pitch ----
octave_or_step:                 | d0 = 1 or -1, or an octave with shift
    tst.b key_down+0x60
    jne 1f
    tst.b key_down+0x61
    jeq 2f
1:  muls #12,d0
2:  move.w d0,move_by
    jbsr may_write
    jne no_write
    tst.b mark_kind
    jne 3f
    tst.b playing
    jne stop_first
3:  moveq #0,d0
    jbsr find_scope
    clr.w moved
    sf move_fault
    lea try_move(pc),a4         | all of them, or none
    jbsr each_cell
    lea m_too_far,a0
    tst.b move_fault
    jne say
    lea m_no_notes,a0
    tst.w moved
    jeq say
    moveq #STEP_SONG,d0
    jbsr snap_pattern
    lea do_move(pc),a4
    jbsr each_cell
    jbsr close_step
    jbsr redraw_pattern
    cmpi.w #1,moved
    jne 4f
    tst.b playing
    jne 4f
    jbsr cursor_cell             | let one note be heard
    moveq #0,d0
    move.b (a0),d0
    jeq 4f
    moveq #0,d1
    move.b 1(a0),d1
    jeq 4f
    move.w edit_voice,d2
    jbsr play_note
4:  jbsr line_start
    lea m_moved,a0
    jbsr add_text
    move.w moved,d0
    jbsr add_number
    lea m_moved_up,a0
    tst.w move_by
    jpl say_built
    lea m_moved_down,a0
    jra say_built
| a0 = cell. Z set when its note stays: none, off, or a drum among other voices.
can_move:
    moveq #0,d0
    move.b (a0),d0
    jeq 9f
    cmpi.b #NOTE_OFF,d0
    jeq 9f
    move.w scope_left,d1
    cmp.w scope_right,d1
    jeq 1f
    moveq #0,d1
    move.b 1(a0),d1
    jeq 1f
    jbsr role_of
    cmpi.b #ROLE_DRUM,d1
    jeq 9f
1:  moveq #1,d1
9:  rts
try_move:
    jbsr can_move
    jeq 9f
    addq.w #1,moved
    add.w move_by,d0
    jle 8f
    cmpi.w #NOTE_OFF,d0
    jcs 9f
8:  st move_fault
9:  rts
do_move:
    jbsr can_move
    jeq 9f
    add.w move_by,d0
    move.b d0,(a0)
9:  rts

| ---- Rows ----
| SHIFT works on this voice, CTRL on all four.
row_in:
    jbsr row_scope
    jne no_write
    lea m_row_in,a1
    lea slide_down(pc),a4
    jra move_rows
row_out:
    jbsr row_scope
    jne no_write
    lea m_row_out,a1
    lea slide_up(pc),a4
move_rows:
    move.l a1,-(sp)
    moveq #STEP_SONG,d0
    jbsr snap_pattern
    move.w scope_left,d2
1:  jbsr pattern_address
    move.w d2,d0
    lsl.w #2,d0
    adda.w d0,a0
    jsr (a4)
    addq.w #1,d2
    cmp.w scope_right,d2
    jls 1b
    jbsr close_step
    jbsr redraw_pattern
    movea.l (sp)+,a0
    jra say
row_scope:                      | Z set when it may go on
    jbsr may_write
    jne 9f
    tst.b playing
    jeq 1f
    jbsr stop_first
    moveq #1,d0
    rts
1:  clr.w scope_left
    move.w #3,scope_right
    tst.b key_down+0x63
    jne 2f
    move.w edit_voice,scope_left
    move.w edit_voice,scope_right
2:  sf past_end
    moveq #0,d0
9:  rts
slide_down:                     | a0 = top cell of a voice
    lea (ROWS-1)*16(a0),a0
    moveq #ROWS-1,d0
1:  cmp.w edit_row,d0
    jeq 2f
    move.l -16(a0),(a0)
    lea -16(a0),a0
    subq.w #1,d0
    jra 1b
2:  clr.l (a0)
    rts
slide_up:
    move.w edit_row,d0
    move.w d0,d1
    lsl.w #4,d1
    adda.w d1,a0
1:  cmpi.w #ROWS-1,d0
    jcc 2f
    move.l 16(a0),(a0)
    lea 16(a0),a0
    addq.w #1,d0
    jra 1b
2:  clr.l (a0)
    rts
