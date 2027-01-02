| Undo and redo. Every change to the song or to the draft becomes one step: a head record
| that says where the hand was, then one record for each longword that changed.
| A record is twelve bytes: number of the longword, two spare, what it was, what it became.
.equ RECORDS, 4096              | a power of two
.equ STEP_MARK, 0xffff
.equ HEAD_LONGS, 48             | the part of the song header that a step may change

.equ STEP_CELLS, 0
.equ STEP_SONG, 1
.equ STEP_KEEP, 2

| The head record's two longwords, also kept in step_head while a step is being made
.equ S_KIND, 0
.equ S_DRAFT, 1                 | which draft was on offer
.equ S_PLACE, 2
.equ S_PATTERN, 3
.equ S_ROW, 4
.equ S_VOICE, 5

history_reset:
    clr.w hist_tail
    clr.w hist_now
    clr.w hist_top
    rts

| d0 = kind. Nothing is recorded until something really changes.
step_begin:
    move.l a0,-(sp)
    lea step_head,a0
    move.b d0,(a0)+
    move.b draft_serial,(a0)+
    move.b song_place+1,(a0)+
    move.b play_pattern,(a0)+
    move.b edit_row+1,(a0)+
    move.b edit_voice+1,(a0)+
    st step_pending
    movea.l (sp)+,a0
    rts

| d0 = record number: a1 = its address. Keeps d0.
record_at:
    move.l d0,-(sp)
    mulu #12,d0
    lea history,a1
    adda.l d0,a1
    move.l (sp)+,d0
    rts

| d0 = number of the longword, d1 = what it was, d2 = what it is now. Keeps everything.
push_change:
    cmp.l d1,d2
    beq 9f
    movem.l d0-d3/a0-a1,-(sp)
    cmpi.b #DRAFT,step_head+S_PATTERN
    beq 1f
    st unsaved                  | a draft is not part of the song yet
1:  tst.b step_pending
    beq 2f
    sf step_pending
    movem.l d0-d2,-(sp)
    move.w #STEP_MARK,d0
    movem.l step_head,d1-d2
    bsr 5f
    movem.l (sp)+,d0-d2
2:  bsr 5f
    movem.l (sp)+,d0-d3/a0-a1
9:  rts
5:  move.w d0,d3
    move.w hist_now,d0
    bsr record_at
    move.w d3,(a1)
    movem.l d1-d2,4(a1)
    addq.w #1,d0
    andi.w #RECORDS-1,d0
    move.w d0,hist_now
    move.w d0,hist_top          | a new step ends what could be done again
    cmp.w hist_tail,d0
    bne 9b
6:  addq.w #1,d0                | full: let the oldest whole step go
    andi.w #RECORDS-1,d0
    bsr record_at
    cmpi.w #STEP_MARK,(a1)
    bne 6b
    move.w d0,hist_tail
    rts

| One cell: hold it, change it, then commit it. a0 = the cell.
hold_cell:
    move.l a0,held_at
    move.l (a0),held_was
    rts
commit_cell:
    movem.l d0-d2/a0,-(sp)
    moveq #STEP_CELLS,d0
    bsr step_begin
    movea.l held_at,a0
    move.l held_was,d1
    move.l (a0),d2
    cmp.l d1,d2
    beq 1f
    addq.w #1,notes_written
    suba.l #song_file,a0
    move.l a0,d0
    lsr.l #2,d0
    bsr push_change
1:  movem.l (sp)+,d0-d2/a0
    rts

| Before a larger change: keep a copy to compare with. d0 = kind.
| The disk's song buffer serves as the copy; nothing else uses it between two keys.
snap_pattern:                   | the header and the pattern in view, which may be a draft
    movem.l d0-d1/a0-a1,-(sp)
    bsr step_begin
    moveq #0,d1
    move.b play_pattern,d1
    move.w #1,snap_count
    bra 1f
snap_head:                      | the header; it belongs to the song even while a draft is in view
    movem.l d0-d1/a0-a1,-(sp)
    bsr song_step
    move.w #1,snap_count
    bra 1f
snap_song:                      | the header and every pattern
    movem.l d0-d1/a0-a1,-(sp)
    bsr song_step
    moveq #0,d1
    move.w #SONG_PATTERNS,snap_count
1:  move.w d1,snap_from
    lea song_file,a0
    lea song_store,a1
    moveq #HEAD_LONGS-1,d0
2:  move.l (a0)+,(a1)+
    dbra d0,2b
    move.w d1,d0
    bsr pattern_cells
    lea song_store+1024,a1
    move.w snap_count,d0
    lsl.w #6,d0
    subq.w #1,d0
3:  move.l (a0)+,(a1)+
    move.l (a0)+,(a1)+
    move.l (a0)+,(a1)+
    move.l (a0)+,(a1)+
    dbra d0,3b
    movem.l (sp)+,d0-d1/a0-a1
    rts

song_step:                      | d1 = the pattern at this place
    bsr step_begin
    lea song_order,a0
    move.w song_place,d1
    move.b (a0,d1.w),d1
    ext.w d1
    move.b d1,step_head+S_PATTERN
    rts

| After it: record each longword that differs from the copy.
close_step:
    movem.l d0-d3/a0-a3,-(sp)
    lea song_file,a2
    lea song_store,a3
    moveq #0,d0
    moveq #HEAD_LONGS-1,d3
    bsr 1f
    move.w snap_from,d0
    lsl.w #8,d0
    addi.w #256,d0
    lea song_file,a2
    moveq #0,d1
    move.w d0,d1
    lsl.l #2,d1
    adda.l d1,a2
    lea song_store+1024,a3
    move.w snap_count,d3
    lsl.w #8,d3
    subq.w #1,d3
    bsr 1f
    movem.l (sp)+,d0-d3/a0-a3
    rts
1:  cmpm.l (a3)+,(a2)+
    bne 3f
2:  addq.w #1,d0
    dbra d3,1b
    rts
3:  move.l -4(a3),d1
    move.l -4(a2),d2
    bsr push_change
    bra 2b

| CTRL Z
undo_any:
    bsr may_write
    bne 9f
1:  move.w hist_now,d0
    cmp.w hist_tail,d0
    beq 8f
2:  subq.w #1,d0
    andi.w #RECORDS-1,d0
    bsr record_at
    cmpi.w #STEP_MARK,(a1)
    bne 2b
    move.w d0,hist_now
    bsr step_stands             | an edit of a draft that is gone has nothing to change
    beq 1b
    moveq #4,d3
    bsr apply_step
    tst.b step_head+S_KIND
    bne 3f
    subq.w #1,notes_written
3:  lea m_undone,a0
    cmpi.b #STEP_KEEP,step_head+S_KIND
    bne 4f
    bsr unkeep
4:  move.l a0,-(sp)
    bsr step_view
    movea.l (sp)+,a0
    bra say
8:  lea m_no_undo,a0
    bra say
9:  rts

| CTRL Y
redo_any:
    bsr may_write
    bne 9b
1:  move.w hist_now,d0
    cmp.w hist_top,d0
    beq 8f
    bsr record_at
    bsr step_stands
    seq d4
    moveq #0,d3
    tst.b d4
    bne 2f
    moveq #8,d3
2:  bsr apply_step
    move.w d0,hist_now
    tst.b d4
    bne 1b
    tst.b step_head+S_KIND
    bne 3f
    addq.w #1,notes_written
3:  lea m_redone,a0
    cmpi.b #STEP_KEEP,step_head+S_KIND
    bne 4f
    bsr rekeep
4:  move.l a0,-(sp)
    bsr step_view
    movea.l (sp)+,a0
    bra say
8:  lea m_no_redo,a0
    bra say

| a1 = head record. Z set when it changed a draft that is no longer on offer.
step_stands:
    cmpi.b #DRAFT,4+S_PATTERN(a1)
    bne 9f
    cmpi.b #KEEPER_OFFER,keeper_state
    bne 8f
    move.b 4+S_DRAFT(a1),d1
    cmp.b draft_serial,d1
    bne 8f
    moveq #1,d1
9:  rts
8:  moveq #0,d1
    rts

| d0 = head record, d3 = 4 to take the step back, 8 to do it again, 0 to pass over it.
| Returns d0 = the record after the step. step_head holds its head.
apply_step:
    bsr record_at
    move.l 4(a1),step_head
    move.l 8(a1),step_head+4
    sf head_touched
    sf tempo_touched
1:  addq.w #1,d0
    andi.w #RECORDS-1,d0
    cmp.w hist_top,d0
    beq 9f
    bsr record_at
    moveq #0,d1
    move.w (a1),d1
    cmpi.w #STEP_MARK,d1
    beq 9f
    tst.w d3
    beq 1b
    cmpi.w #HEAD_LONGS,d1
    bcc 2f
    st head_touched
    cmpi.w #H_TEMPO/4,d1
    bne 2f
    st tempo_touched
2:  lsl.l #2,d1
    lea song_file,a0
    move.l (a1,d3.w),(a0,d1.l)
    bra 1b
9:  rts

| Show the place where the step was made, and let the player hear what it changed.
step_view:
    cmpi.b #DRAFT,step_head+S_PATTERN
    beq 1f
    st unsaved
1:  sf past_end
    tst.b tempo_touched
    beq 2f
    move.w song_header+H_TEMPO,d0
    bsr set_tempo
    move.b song_header+H_SPEED+1,song_speed
2:  tst.b head_touched
    beq 3f
    bsr song_volumes
    move.w song_length,d0
    cmp.w song_place,d0
    bhi 3f
    subq.w #1,d0
    move.w d0,song_place
3:  tst.b playing
    beq 4f
    tst.b head_touched
    beq 7f
    cmpi.b #PLAY_SONG,playing
    bne 7f
    bra 5f
4:  moveq #0,d0
    move.b step_head+S_ROW,d0
    move.w d0,edit_row
    move.b step_head+S_VOICE,d0
    move.w d0,edit_voice
    bsr use_voice
    move.b step_head+S_PATTERN,d0
    cmpi.b #DRAFT,d0
    beq 6f
    move.b step_head+S_PLACE,d0
    cmp.w song_length,d0
    bcs 41f
    move.w song_length,d0
    subq.w #1,d0
41: move.w d0,song_place
5:  move.w song_place,d0
    lea song_order,a0
    move.b (a0,d0.w),d0
6:  move.b d0,play_pattern
7:  bsr redraw_pattern
    bsr draw_cursor
    st status_dirty
    st panel_dirty
    rts
