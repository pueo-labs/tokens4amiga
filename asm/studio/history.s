| Undo and redo. Every change to the song or to the draft becomes one step: a head record
| that says where the hand was, then one record for each longword that changed. A take of the
| keeper's that is replaced, let go, kept or called back is such a step too.
| A record is twelve bytes: number of the longword, two spare, what it was, what it became.
.equ RECORDS, 4096              | a power of two
.equ STEP_MARK, 0xffff
.equ HEAD_LONGS, 78             | the part of the song header that a step may change

.equ STEP_CELLS, 0
.equ STEP_SONG, 1
.equ STEP_KEEP, 2
.equ STEP_TAKE, 3               | another draft took the place of this one
.equ STEP_DROP, 4

| The head record's two longwords, also kept in step_head while a step is being made
.equ S_KIND, 0
.equ S_TASTES, 1                | whose memory the keeper had
.equ S_PLACE, 2
.equ S_PATTERN, 3
.equ S_ROW, 4
.equ S_VOICE, 5
.equ S_LOOSE, 6                 | the pattern in view had no place in the song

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
    move.b tastes_of,(a0)+
    move.b song_place+1,(a0)+
    move.b play_pattern,(a0)+
    move.b edit_row+1,(a0)+
    move.b edit_voice+1,(a0)+
    st step_pending
    move.w d0,-(sp)
    jbsr in_place
    sne step_head+S_LOOSE
    move.w (sp)+,d0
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
    jeq 9f
    movem.l d0-d3/a0-a1,-(sp)
    cmpi.b #DRAFT,step_head+S_PATTERN
    jeq 1f
    st unsaved                  | a draft is not part of the song yet
    st panel_dirty              | the disk panel says whether all is saved
1:  tst.b step_pending
    jeq 2f
    sf step_pending
    movem.l d0-d2,-(sp)
    move.w #STEP_MARK,d0
    movem.l step_head,d1-d2
    jbsr 5f
    movem.l (sp)+,d0-d2
2:  jbsr 5f
    movem.l (sp)+,d0-d3/a0-a1
9:  rts
5:  move.w d0,d3
    move.w hist_now,d0
    jbsr record_at
    move.w d3,(a1)
    movem.l d1-d2,4(a1)
    addq.w #1,d0
    andi.w #RECORDS-1,d0
    move.w d0,hist_now
    move.w d0,hist_top          | a new step ends what could be done again
    cmp.w hist_tail,d0
    jne 9b
6:  addq.w #1,d0                | full: let the oldest whole step go
    andi.w #RECORDS-1,d0
    jbsr record_at
    cmpi.w #STEP_MARK,(a1)
    jne 6b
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
    jbsr step_begin
    movea.l held_at,a0
    move.l held_was,d1
    move.l (a0),d2
    cmp.l d1,d2
    jeq 1f
    addq.w #1,notes_written
    suba.l #song_file,a0
    move.l a0,d0
    lsr.l #2,d0
    jbsr push_change
1:  movem.l (sp)+,d0-d2/a0
    rts

| Before a larger change: keep a copy to compare with. d0 = kind.
| The disk's song buffer serves as the copy; nothing else uses it between two keys.
snap_pattern:                   | the header and the pattern in view, which may be a draft
    movem.l d0-d1/a0-a1,-(sp)
    jbsr step_begin
    moveq #0,d1
    move.b play_pattern,d1
    move.w #1,snap_count
    jra 1f
snap_head:                      | the header; it belongs to the song even while a draft is in view
    movem.l d0-d1/a0-a1,-(sp)
    jbsr song_step
    move.w #1,snap_count
    jra 1f
snap_song:                      | the header and every pattern
    movem.l d0-d1/a0-a1,-(sp)
    jbsr song_step
    moveq #0,d1
    move.w #SONG_PATTERNS,snap_count
1:  move.w d1,snap_from
    lea song_file,a0
    lea song_store,a1
    moveq #HEAD_LONGS-1,d0
2:  move.l (a0)+,(a1)+
    dbra d0,2b
    move.w d1,d0
    jbsr pattern_cells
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
    jbsr step_begin
    lea song_order,a0
    move.w song_place,d1
    move.b (a0,d1.w),d1
    ext.w d1
    tst.b step_head+S_LOOSE
    jne 1f
    move.b d1,step_head+S_PATTERN
1:  rts

| After it: record each longword that differs from the copy.
close_step:
    movem.l d0-d3/a0-a3,-(sp)
    lea song_file,a2
    lea song_store,a3
    moveq #0,d0
    moveq #HEAD_LONGS-1,d3
    jbsr 1f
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
    jbsr 1f
    movem.l (sp)+,d0-d3/a0-a3
    rts
1:  cmpm.l (a3)+,(a2)+
    jne 3f
2:  addq.w #1,d0
    dbra d3,1b
    rts
3:  move.l -4(a3),d1
    move.l -4(a2),d2
    jbsr push_change
    jra 2b

| ---- A whole draft ----
| The draft and its card, kept aside before either is replaced. push_draft records what became
| different, so that undo brings back the very draft that was there, typed notes and all.
hold_draft:
    movem.l d0-d1/a0-a1,-(sp)
    moveq #BEFORE,d0
    moveq #DRAFT,d1
    jbsr copy_pattern
    lea draft_card,a0
    lea card_before,a1
    jbsr copy_card
    movem.l (sp)+,d0-d1/a0-a1
    rts
restore_draft:
    movem.l d0-d1/a0-a1,-(sp)
    moveq #DRAFT,d0
    moveq #BEFORE,d1
    jbsr copy_pattern
    lea card_before,a0
    lea draft_card,a1
    jbsr copy_card
    movem.l (sp)+,d0-d1/a0-a1
    rts
copy_card:                      | a0 to a1
    moveq #CARD_BYTES/4-1,d0
1:  move.l (a0)+,(a1)+
    dbra d0,1b
    rts

| d0 = kind: one step for everything that changed since hold_draft.
close_draft:
    jbsr step_begin
    move.b #DRAFT,step_head+S_PATTERN
push_draft:
    movem.l d0-d3/a2-a3,-(sp)
    move.w #(1024+DRAFT*PATTERN_BYTES)/4,d0
    lea patterns+DRAFT*PATTERN_BYTES,a2
    lea patterns+BEFORE*PATTERN_BYTES,a3
    move.w #PATTERN_BYTES/4-1,d3
    jbsr 1f
    move.w #(1024+SLOTS*PATTERN_BYTES)/4,d0
    lea draft_card,a2
    lea card_before,a3
    moveq #CARD_BYTES/4-1,d3
    jbsr 1f
    movem.l (sp)+,d0-d3/a2-a3
    rts
1:  move.l (a3)+,d1
    move.l (a2)+,d2
    jbsr push_change             | nothing happens when they are the same
    addq.w #1,d0
    dbra d3,1b
    rts

| CTRL Z
undo_any:
    jbsr may_write
    jne 9f
    lea m_no_undo,a0
    move.w hist_now,d0
    cmp.w hist_tail,d0
    jeq say
2:  subq.w #1,d0
    andi.w #RECORDS-1,d0
    jbsr record_at
    cmpi.w #STEP_MARK,(a1)
    jne 2b
    move.w d0,hist_now
    move.l card_learned,d5
    moveq #4,d3
    move.b d3,step_way
    jbsr apply_step
    move.b step_head+S_KIND,d4
    jne 3f
    subq.w #1,notes_written
3:  cmpi.b #STEP_KEEP,d4
    jne 4f
    jbsr unkeep
4:  cmpi.b #STEP_DROP,d4
    jne 5f
    jbsr unlearn
5:  lea m_undone,a0
    cmpi.b #STEP_KEEP,d4
    jne 6f
    lea n_unkept,a0
    jra 6f
9:  rts

| CTRL Y
redo_any:
    jbsr may_write
    jne 9b
    lea m_no_redo,a0
    move.w hist_now,d0
    cmp.w hist_top,d0
    jeq say
    moveq #8,d3
    move.b d3,step_way
    jbsr apply_step
    move.w d0,hist_now
    move.b step_head+S_KIND,d4
    jne 3f
    addq.w #1,notes_written
3:  cmpi.b #STEP_KEEP,d4
    jne 4f
    addq.w #1,memory_kept
4:  cmpi.b #STEP_DROP,d4
    jne 5f
    jbsr learn
5:  lea m_redone,a0
    cmpi.b #STEP_KEEP,d4
    jne 6f
    lea n_kept,a0
6:  move.l a0,-(sp)
    jbsr step_view
    movea.l (sp)+,a0
    cmpi.b #STEP_KEEP,d4
    jcs say
    movem.l d4/a0,-(sp)
    jbsr draft_follows
    movem.l (sp)+,d4/a0
    cmpi.b #STEP_KEEP,d4
    jne take_words
    cmpa.l #n_kept,a0
    jne say
    jbsr kept_words
    jra say
| What to say when a take has come or gone.
take_words:
    cmpi.b #KEEPER_OFFER,keeper_state
    jeq 1f
    lea n_put_away,a0
    cmpi.b #4,step_way
    jeq say
    lea n_dropped,a0
    jra say
1:
    jbsr line_start
    lea k_take,a0
    jbsr add_text
    moveq #0,d0
    move.b card_take,d0
    addq.w #1,d0
    jbsr add_number
    lea n_is_back,a0
    jra say_built

| d0 = head record, d3 = 4 to take the step back, 8 to do it again.
| Returns d0 = the record after the step. step_head holds its head.
apply_step:
    jbsr record_at
    move.l 4(a1),step_head
    move.l 8(a1),step_head+4
    sf head_touched
    sf tempo_touched
1:  addq.w #1,d0
    andi.w #RECORDS-1,d0
    cmp.w hist_top,d0
    jeq 9f
    jbsr record_at
    moveq #0,d1
    move.w (a1),d1
    cmpi.w #STEP_MARK,d1
    jeq 9f
    cmpi.w #HEAD_LONGS,d1
    jcc 2f
    st head_touched
    cmpi.w #H_TEMPO/4,d1
    jne 2f
    st tempo_touched
2:  lsl.l #2,d1
    lea song_file,a0
    move.l (a1,d3.w),(a0,d1.l)
    jra 1b
9:  rts

| Show the place where the step was made, and let the player hear what it changed.
step_view:
    cmpi.b #DRAFT,step_head+S_PATTERN
    jeq 1f
    st unsaved
1:  sf past_end
    tst.b tempo_touched
    jeq 2f
    move.w song_header+H_TEMPO,d0
    jbsr set_tempo
    move.b song_header+H_SPEED+1,song_speed
2:  tst.b head_touched
    jeq 3f
    jbsr song_volumes
    move.w song_length,d0
    cmp.w song_place,d0
    jhi 3f
    subq.w #1,d0
    move.w d0,song_place
3:  tst.b playing
    jeq 4f
    tst.b head_touched
    jeq 7f
    cmpi.b #PLAY_SONG,playing
    jne 7f
    jra 5f
4:  moveq #0,d0
    move.b step_head+S_ROW,d0
    move.w d0,edit_row
    move.b step_head+S_VOICE,d0
    move.w d0,edit_voice
    jbsr use_voice
    move.b step_head+S_PATTERN,d0
    cmpi.b #DRAFT,d0
    jeq 6f
    move.b step_head+S_PLACE,d0
    cmp.w song_length,d0
    jcs 41f
    move.w song_length,d0
    subq.w #1,d0
41: move.w d0,song_place
    tst.b step_head+S_LOOSE     | made in a pattern that had no place: show that one
    jeq 5f
    moveq #0,d0
    move.b step_head+S_PATTERN,d0
    lea song_order,a0
    move.w song_length,d1
    subq.w #1,d1
42: cmp.b (a0)+,d0
    jeq 5f                      | now it has
    dbra d1,42b
    jra 6f
5:  move.w song_place,d0
    lea song_order,a0
    move.b (a0,d0.w),d0
6:  move.b d0,play_pattern
7:  jbsr redraw_pattern
    jbsr draw_cursor
    st status_dirty
    st panel_dirty
    rts
