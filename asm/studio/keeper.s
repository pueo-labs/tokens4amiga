| The keeper: a bounded collaborator. It reads two patterns, asks the policy for one tool
| at a time, checks the choice, applies it to the draft only, looks at the result, and
| remembers what you kept. It never writes to the song. Only your hand does that.
.include "asm/studio/policy.s"

.equ KEEPER_IDLE, 0
.equ KEEPER_WORKING, 1
.equ KEEPER_OFFER, 2

.equ ROLE_DRUM, 1
.equ ROLE_BASS, 2
.equ ROLE_CHORD, 3
.equ ROLE_LEAD, 4

keeper_reset:
    clr.b keeper_state
    move.b #0xff,draft_source
    clr.b keeper_context+K_TAKE
    clr.b keeper_context+K_HELD
    sf can_unkeep
    sf switch_wanted
    rts

| ---- What a hand can ask ----
do_keeper:                      | d5 = panel row
    subq.w #8,d5
    bmi 1f
    add.w d5,d5
    move.w keeper_actions(pc,d5.w),d5
    jmp keeper_actions(pc,d5.w)
1:  addq.w #2,d5
    bne 9f
    move.w edit_voice,d0        | the hold row: a click picks its digit
    bra hold_voice
9:  rts
keeper_actions:
    .word keeper_ask-keeper_actions, key_switch-keeper_actions, key_context-keeper_actions
    .word keeper_keep-keeper_actions, keeper_undo-keeper_actions, keeper_drop-keeper_actions

hold_voice:                     | d0 = voice 0..3
    bchg d0,keeper_context+K_HELD
    st panel_dirty
    rts

adjust_keeper:
    cmpi.b #KEEPER_WORKING,keeper_state
    beq 9f
    move.b keeper_context+K_BRIEF,d0
    add.b d6,d0
    andi.b #3,d0
    move.b d0,keeper_context+K_BRIEF
    clr.b keeper_context+K_TAKE
    st panel_dirty
9:  rts

keeper_ask:
    cmpi.b #KEEPER_WORKING,keeper_state
    beq keeper_cancel
    cmpi.b #KEEPER_OFFER,keeper_state
    bne 1f
    addq.b #1,keeper_context+K_TAKE
    moveq #-1,d1                | asking again says something about the last one
    bsr learn
    bra 2f
1:  cmpi.b #DRAFT,play_pattern
    beq 2f
    move.w song_place,keeper_place
2:  sf can_unkeep
    move.w keeper_place,d0      | places may have gone since the last take
    cmp.w song_length,d0
    bcs 21f
    move.w song_length,d0
    subq.w #1,d0
    move.w d0,keeper_place
21:  move.w keeper_place,d0
    lea song_order,a0
    move.b (a0,d0.w),draft_source
    addq.w #1,d0
    cmp.w song_length,d0
    bcs 3f
    moveq #0,d0
3:  move.b (a0,d0.w),keeper_next
    lea keeper_context,a0
    clr.b K_STEP(a0)
    clr.b K_LAST(a0)
    clr.b K_STRAY(a0)
    clr.b K_CLASH(a0)
    clr.b K_CALLS(a0)
    clr.b K_MENDED(a0)
    clr.w tools_used
    clr.w keeper_cells
    | the draft starts with only what you hold
    moveq #DRAFT,d0
    bsr wipe_pattern
    bsr listen
    bsr copy_held
    move.b #KEEPER_WORKING,keeper_state
    move.w #12,keeper_wait
    st panel_dirty
    bsr log_clear
    bra log_heard

keeper_cancel:
    cmpi.b #KEEPER_WORKING,keeper_state
    bne 9f
    clr.b keeper_state
    lea n_stopped,a0
    bsr say
    bsr back_to_a
    bsr span_for_song
    st panel_dirty
9:  rts

back_to_a:
    sf switch_wanted
    cmpi.b #PLAY_PLACE,playing
    bne 1f
    bsr play_stop
1:  move.b draft_source,play_pattern
    st view_pattern
    rts

keeper_drop:
    cmpi.b #KEEPER_OFFER,keeper_state
    bne no_draft
    clr.b keeper_state
    moveq #-1,d1
    bsr learn
    addq.w #1,memory_let_go
    bsr back_to_a
    bsr span_for_song
    st panel_dirty
    lea n_dropped,a0
    bra say
no_draft:
    lea n_no_draft,a0
    bra say

keeper_keep:
    cmpi.b #KEEPER_OFFER,keeper_state
    bne no_draft
    bsr new_pattern
    tst.w d0
    bmi 9f
    moveq #DRAFT,d1
    bsr copy_pattern
    move.w d0,-(sp)
    move.w keeper_place,d1
    cmp.w song_length,d1
    bcs 1f
    move.w song_length,d1
    subq.w #1,d1
    move.w d1,keeper_place
1:  move.w d1,song_place
    bsr insert_pattern
    move.w (sp)+,d1
    tst.w d0
    beq 8f
    lea song_header+H_KEPT,a0
    move.b #1,(a0,d1.w)
    clr.b keeper_state
    st can_unkeep
    moveq #1,d1
    bsr learn
    addq.w #1,memory_kept
    st panel_dirty
    lea n_kept,a0
    bra say
8:  subq.b #1,song_header+H_PATTERNS+1
9:  rts

keeper_undo:
    tst.b can_unkeep
    bne 1f
    tst.w undo_count
    bne undo_edit
    tst.b large_undo
    bne undo_all
    bra undo_edit               | it says that nothing is left
1:
    sf can_unkeep
    move.w keeper_place,d0
    addq.w #1,d0
    move.w d0,song_place
    bsr remove_place
    subq.b #1,song_header+H_PATTERNS+1
    moveq #0,d0
    move.b song_header+H_PATTERNS+1,d0
    lea song_header+H_KEPT,a0
    clr.b (a0,d0.w)
    move.b #KEEPER_OFFER,keeper_state
    move.w keeper_place,d0
    bsr go_to_place
    moveq #-1,d1
    bsr learn
    subq.w #1,memory_kept
    st panel_dirty
    lea n_unkept,a0
    bra say

| A and the draft change places on the next bar line, without a gap.
key_switch:
    cmpi.b #KEEPER_OFFER,keeper_state
    bne no_draft
    moveq #DRAFT,d0
    cmpi.b #DRAFT,play_pattern
    bne 1f
    move.b draft_source,d0
1:  tst.b playing
    beq 3f
    cmpi.b #PLAY_LOOP,playing
    beq 2f
    move.b #PLAY_LOOP,playing
2:  move.b d0,switch_to
    st switch_wanted
    st panel_dirty
    lea k_next_bar,a0
    bra say
3:  move.b d0,play_pattern
    st panel_dirty
    st status_dirty
    lea k_hearing_a,a0
    cmpi.b #DRAFT,d0
    bne say
    lea k_hearing_d,a0
    bra say

key_context:
    cmpi.b #KEEPER_OFFER,keeper_state
    bne no_draft
    move.b draft_source,place_list
    move.b #DRAFT,place_list+1
    move.b keeper_next,place_list+2
    clr.b place_step
    move.b draft_source,play_pattern
    moveq #PLAY_PLACE,d0
    moveq #32,d1                | from half way through A
    bsr play_start
    st panel_dirty
    lea n_context,a0
    bra say

| d1 = 1 or -1: move the liking of every tool in this take, within -4..4.
learn:
    lea memory_likes,a0
    moveq #TOOLS-1,d0
1:  move.w tools_used,d2
    btst d0,d2
    beq 2f
    move.b (a0,d0.w),d2
    add.b d1,d2
    cmpi.b #4,d2
    bgt 2f
    cmpi.b #-4,d2
    blt 2f
    move.b d2,(a0,d0.w)
2:  dbra d0,1b
    rts

| ---- The loop ----
| One step at a time, on the beat when music plays, so you can follow it.
keeper_step:
    cmpi.b #KEEPER_WORKING,keeper_state
    bne 9f
    tst.w keeper_wait
    beq 1f
    subq.w #1,keeper_wait
9:  rts
1:  tst.b playing
    beq 2f
    move.w play_row,d0
    andi.w #3,d0
    bne 9b
2:  move.w #10,keeper_wait
    | the policy sees a copy of what you liked, and nothing it could damage
    lea keeper_context,a0
    lea memory_likes,a1
    lea K_LIKES(a0),a2
    moveq #TOOLS-1,d0
3:  move.b (a1)+,(a2)+
    dbra d0,3b
    movea.l policy_entry,a1
    jsr (a1)
    | check the answer before anything happens
    cmpi.w #TOOLS,d0
    bcc refuse
    tst.w d0
    beq keeper_done
    lea keeper_context,a4
    cmpi.b #K_BUDGET,K_CALLS(a4)
    bcc keeper_done
    addq.b #1,K_CALLS(a4)
    move.w d0,d7                | tool
    cmpi.w #T_MEND_KEY,d7
    beq 4f
    cmpi.w #T_MEND_CLASH,d7
    beq 4f
    cmpi.w #T_BACK,d7
    beq 4f
    addq.b #1,K_STEP(a4)        | mending does not use up the plan
    clr.b K_MENDED(a4)          | and each new step may be mended afresh
4:  move.b d7,K_LAST(a4)
    | a flourish you keep letting go
    lea flourish(pc),a0
    tst.b (a0,d7.w)
    beq 41f
    move.b K_LIKES(a4,d7.w),d0
    cmpi.b #-2,d0
    bgt 41f
    lea n_unliked,a0
    bra log_tool
41: | a held voice
    bsr tool_voice
    bmi 5f
    btst d0,K_HELD(a4)
    beq 5f
    lea n_held,a0
    bra log_tool
5:  clr.w cells_written
    cmpi.w #T_BACK,d7
    beq 6f
    moveq #BACKUP,d0
    moveq #DRAFT,d1
    bsr copy_pattern
6:  move.w d7,d0
    add.w d0,d0
    lea tool_table(pc),a0
    adda.w (a0,d0.w),a0
    move.w d7,-(sp)
    jsr (a0)
    move.w (sp)+,d7
    move.w cells_written,d0
    beq 7f
    move.w tools_used,d1
    bset d7,d1
    move.w d1,tools_used
7:  move.w d7,-(sp)
    bsr observe
    move.w (sp)+,d7
    bsr redraw_pattern
    st panel_dirty
    | the bridge grows with the draft
    moveq #0,d0
    move.b keeper_context+K_STEP,d0
    addq.w #2,d0
    cmpi.w #9,d0
    bls 8f
    moveq #9,d0
8:  bsr show_span
    lea n_needless,a0
    tst.w cells_written
    beq log_tool
    suba.l a0,a0
    bra log_tool
refuse:
    lea n_unknown,a0
    bsr say
    bra keeper_cancel

flourish: .byte 0,0,0,0,0,1,1,0,1,0,1,0,0,0,0,0
tool_roles: .byte 0,1,2,2,3,4,4,0,1,2,4,0,0,0,1,0
    .balign 2

| d7 = tool. d0 = the voice it writes, or minus when it works on several.
tool_voice:
    lea tool_roles(pc),a0
    moveq #0,d0
    move.b (a0,d7.w),d0
    beq 1f
    lea voice_for,a0
    move.b (a0,d0.w),d0
    ext.w d0
    rts
1:  moveq #-1,d0
    rts

keeper_done:
    move.b #KEEPER_OFFER,keeper_state
    moveq #9,d0
    bsr show_span
    st panel_dirty
    tst.w keeper_cells
    bne 1f
    clr.b keeper_state
    bsr back_to_a
    bsr span_for_song
    lea n_empty,a0
    bra say
1:  lea n_ready,a0
    bsr say
    tst.b playing
    beq 2f
    cmpi.b #PLAY_PLACE,playing
    beq 3f
    move.b #PLAY_LOOP,playing
    move.b #DRAFT,switch_to     | you hear it at the next bar line
    st switch_wanted
    rts
2:  move.b #DRAFT,play_pattern
3:  rts

| Is there a finished bridge in this song?
span_for_song:
    moveq #0,d0
    lea song_header+H_KEPT,a0
    moveq #SONG_PATTERNS-1,d1
1:  tst.b (a0)+
    beq 2f
    moveq #9,d0
2:  dbra d1,1b
    bra show_span

| ---- Listening ----
| Who plays what, and in which key.
listen:
    movem.l d2-d7/a2-a4,-(sp)
    lea voice_for,a2
    move.l #0xff000102,(a2)     | defaults: voices 1 to 4 in role order
    move.b #3,4(a2)
    lea voice_in_b,a3
    move.l #0xffffffff,(a3)
    move.b #0xff,4(a3)
    moveq #3,d7
1:  moveq #0,d0
    move.b keeper_next,d0
    bsr voice_role_in
    move.b d7,(a3,d0.w)
    dbra d7,1b
    lea voice_in_a,a4
    move.l #0xffffffff,(a4)
    move.b #0xff,4(a4)
    moveq #3,d7
2:  moveq #0,d0
    move.b draft_source,d0
    bsr voice_role_in
    move.b d7,(a4,d0.w)
    dbra d7,2b
    moveq #4,d1                 | the draft uses A's layout where A has one
3:  move.b (a4,d1.w),d0
    bmi 4f
    move.b d0,(a2,d1.w)
4:  subq.w #1,d1
    bne 3b
    | weigh the pitch classes of both patterns
    lea pitch_weight,a0
    moveq #11,d0
5:  clr.w (a0)+
    dbra d0,5b
    moveq #0,d0
    move.b draft_source,d0
    bsr weigh_pattern
    moveq #0,d0
    move.b keeper_next,d0
    bsr weigh_pattern
    | the best of twelve sets of seven notes
    moveq #-1,d6                | best score
    moveq #0,d7                 | tonic tried
6:  moveq #0,d2
    moveq #6,d1
    lea major_steps(pc),a0
7:  move.b (a0)+,d0
    ext.w d0
    add.w d7,d0
    bsr weight_at
    add.w d0,d2
    dbra d1,7b
    cmp.w d6,d2
    ble 8f
    move.w d2,d6
    move.w d7,d5
8:  addq.w #1,d7
    cmpi.w #12,d7
    bne 6b
    | major, or the minor that shares its notes: whose home is heavier?
    move.w d5,d0
    bsr weight_at
    move.w d0,d2
    move.w d5,d0
    addi.w #9,d0
    bsr weight_at
    sf key_minor
    move.w d5,d3
    cmp.w d2,d0
    bcs 9f
    st key_minor
    addi.w #9,d3
    cmpi.w #12,d3
    bcs 9f
    subi.w #12,d3
9:  move.b d3,key_tonic
    move.w d5,d0
    bsr build_scale
    movem.l (sp)+,d2-d7/a2-a4
    rts
major_steps: .byte 0,2,4,5,7,9,11
    .balign 2
weight_at:                      | d0 = pitch class 0..23
    cmpi.w #12,d0
    bcs 1f
    subi.w #12,d0
1:  add.w d0,d0
    lea pitch_weight,a1
    move.w (a1,d0.w),d0
    rts

| d0 = pattern
weigh_pattern:
    movem.l d2-d7/a2,-(sp)
    bsr pattern_cells
    lea pitch_weight,a2
    move.w #ROWS*4-1,d7
1:  moveq #0,d0
    moveq #0,d1
    move.b (a0)+,d0
    move.b (a0)+,d1
    addq.l #2,a0
    tst.w d0
    beq 9f
    tst.w d1
    beq 9f
    cmpi.w #NOTE_OFF,d0
    bcc 9f
    subq.w #1,d0
    divu #12,d0
    swap d0                     | pitch class
    move.w d1,d4                | instrument
    bsr role_of
    cmpi.b #ROLE_DRUM,d1
    beq 9f
    moveq #2,d3
    cmpi.b #ROLE_LEAD,d1
    beq 2f
    moveq #3,d3
2:  move.w d0,d2
    add.w d2,d2
    add.w d3,(a2,d2.w)
    cmpi.b #ROLE_CHORD,d1
    bne 9f
    moveq #3,d2                 | chord samples carry a third and a fifth
    cmpi.w #9,d4
    bne 3f
    moveq #4,d2
3:  add.w d0,d2
    bsr 4f
    move.w d0,d2
    addq.w #7,d2
    bsr 4f
9:  dbra d7,1b
    movem.l (sp)+,d2-d7/a2
    rts
4:  cmpi.w #12,d2
    bcs 5f
    subi.w #12,d2
5:  add.w d2,d2
    addq.w #2,(a2,d2.w)
    rts

| d0 = tonic of the major set. Fills scale_notes (degree to note) and note_degree.
build_scale:
    movem.l d2-d4/a2-a3,-(sp)
    move.w d0,d4
    lea scale_notes,a2
    lea note_degree,a3
    moveq #0,d3                 | degrees so far
    moveq #1,d2                 | note
1:  move.w d2,d0
    subq.w #1,d0
    sub.w d4,d0
    addi.w #24,d0
    ext.l d0
    divu #12,d0
    swap d0
    lea major_steps(pc),a0
    moveq #6,d1
2:  cmp.b (a0)+,d0
    beq 3f
    dbra d1,2b
    move.b d3,d0                | outside: remember the degree below, marked
    ori.b #0x80,d0
    move.b d0,(a3,d2.w)
    bra 4f
3:  addq.w #1,d3
    move.b d2,(a2,d3.w)
    move.b d3,(a3,d2.w)
4:  addq.w #1,d2
    cmpi.w #37,d2
    bne 1b
    move.b d3,scale_size
    move.b #1,(a2)
    movem.l (sp)+,d2-d4/a2-a3
    rts

| ---- The only door into the draft ----
| d0 = row, d1 = voice, d2 = cell. Refuses held voices and anything out of range.
draft_put:
    movem.l d0-d3/a0,-(sp)
    cmpi.w #ROWS,d0
    bcc 9f
    cmpi.w #4,d1
    bcc 9f
    btst d1,keeper_context+K_HELD
    bne 9f
    move.l d2,d3
    rol.l #8,d3
    cmpi.b #NOTE_OFF,d3
    bhi 9f
    rol.l #8,d3
    cmpi.b #INSTRUMENTS,d3
    bhi 9f
    rol.l #8,d3
    cmpi.b #15,d3
    bhi 9f
    lsl.w #4,d0
    lsl.w #2,d1
    add.w d1,d0
    lea patterns+DRAFT*PATTERN_BYTES,a0
    cmp.l (a0,d0.w),d2
    beq 9f
    move.l d2,(a0,d0.w)
    addq.w #1,cells_written
9:  movem.l (sp)+,d0-d3/a0
    rts

| d0 = pattern, d1 = voice: a0 = its first cell. Z set when the voice is missing (255).
voice_cells:
    cmpi.b #0xff,d1
    beq 1f
    bsr pattern_cells
    move.w d1,d0
    andi.w #3,d0
    lsl.w #2,d0
    adda.w d0,a0
    moveq #1,d0
1:  rts

| a0 = first cell, d1 = voice to write, d3 = source row, d4 = draft row, d5 = count,
| d6 = 0 as it is, 1 at half volume.
copy_rows:
    movem.l d2-d5/a1,-(sp)
    move.w d3,d0
    lsl.w #4,d0
    lea (a0,d0.w),a1
    subq.w #1,d5
1:  move.l (a1),d2
    tst.w d6
    beq 2f
    bsr soften
2:  move.w d4,d0
    bsr draft_put
    lea 16(a1),a1
    addq.w #1,d4
    dbra d5,1b
    movem.l (sp)+,d2-d5/a1
    rts
| d2 = cell: the same note at a third of its loudness.
soften:
    movem.l d0-d1/a0,-(sp)
    move.l d2,d0
    swap d0
    tst.w d0
    beq 1f
    move.w d0,d1
    andi.w #255,d1
    beq 1f
    subq.w #1,d1
    mulu #I_SIZE,d1
    lea instruments+I_VOLUME,a0
    move.b (a0,d1.l),d1
    andi.w #255,d1
    divu #3,d1
    clr.w d2
    ori.w #0x0c00,d2
    or.b d1,d2
1:  movem.l (sp)+,d0-d1/a0
    rts

copy_held:
    movem.l d2-d7/a2,-(sp)
    moveq #3,d7
1:  btst d7,keeper_context+K_HELD
    beq 3f
    moveq #0,d0                 | held voices are laid down directly, before any tool
    move.b draft_source,d0
    move.w d7,d1
    bsr voice_cells
    lea patterns+DRAFT*PATTERN_BYTES,a1
    move.w d7,d0
    lsl.w #2,d0
    adda.w d0,a1
    moveq #ROWS-1,d6
2:  move.l (a0),(a1)
    lea 16(a0),a0
    lea 16(a1),a1
    dbra d6,2b
3:  dbra d7,1b
    movem.l (sp)+,d2-d7/a2
    rts

| ---- The tools ----
tool_table:
    .word tool_none-tool_table, tool_beat-tool_table, tool_call-tool_table, tool_answer-tool_table
    .word tool_harmony-tool_table, tool_turn-tool_table, tool_echo-tool_table, tool_thin-tool_table
    .word tool_fill-tool_table, tool_walk-tool_table, tool_swell-tool_table, tool_mend_key-tool_table
    .word tool_mend_clash-tool_table, tool_back-tool_table, tool_half-tool_table
tool_none:
    rts

| d2 = role. Fetch A's (or B's) voice for it in a0, the draft's voice in d1. Z = missing.
from_a:
    moveq #0,d0
    move.b draft_source,d0
    lea voice_in_a,a1
    bra 1f
from_b:
    moveq #0,d0
    move.b keeper_next,d0
    lea voice_in_b,a1
1:  moveq #0,d1
    move.b (a1,d2.w),d1
    bsr voice_cells
    beq 2f
    lea voice_for,a1
    moveq #0,d1
    move.b (a1,d2.w),d1
    moveq #0,d3
    moveq #0,d4
    moveq #0,d6
    moveq #1,d0
2:  rts

tool_beat:
    moveq #ROLE_DRUM,d2
    bsr from_a
    beq tool_none
    move.w #ROWS,d5
    bra copy_rows
tool_call:
    moveq #ROLE_BASS,d2
    bsr from_a
    beq tool_none
    moveq #32,d5
    bra copy_rows
tool_harmony:
    moveq #ROLE_CHORD,d2
    bsr from_a
    beq 1f
    moveq #32,d5
    bsr copy_rows
1:  moveq #ROLE_CHORD,d2
    bsr from_b
    beq tool_none
    moveq #32,d5
    moveq #32,d4
    bra copy_rows

| Where A's bass strikes in bars 3 and 4, B's bass notes arrive in their own order.
tool_answer:
    moveq #ROLE_BASS,d2
    bsr from_b
    beq tool_none
    movea.l a0,a2
    moveq #ROLE_BASS,d2
    bsr from_a
    beq tool_none
    lea 32*16(a0),a0
    moveq #0,d3                 | B's row
    btst #1,keeper_context+K_TAKE
    beq 1f
    moveq #32,d3                | later takes answer with B's other half
1:  moveq #32,d4
2:  move.l (a0),d2
    move.l d2,d0
    rol.l #8,d0
    tst.b d0
    beq 5f
    cmpi.b #NOTE_OFF,d0
    beq 5f
    moveq #ROWS-1,d5            | next struck note in B, going round at most once
3:  move.w d3,d0
    lsl.w #4,d0
    move.b (a2,d0.w),d6
    addq.w #1,d3
    andi.w #ROWS-1,d3
    tst.b d6
    beq 4f
    cmpi.b #NOTE_OFF,d6
    bne 41f
4:  dbra d5,3b
    rts
41: andi.l #0x00ffffff,d2
    moveq #0,d0
    move.b d6,d0
    swap d0
    lsl.l #8,d0
    or.l d0,d2
5:  move.w d4,d0
    bsr draft_put
    lea 16(a0),a0
    addq.w #1,d4
    cmpi.w #ROWS,d4
    bne 2b
    rts

| The first half of A's tune, mirrored round its first note in steps of the key; then its
| first bar the right way up, and a bar of air.
tool_turn:
    moveq #ROLE_LEAD,d2
    bsr from_a
    beq tool_none
    move.w d1,d3                | draft voice
    movea.l a0,a2
    moveq #0,d7                 | pivot degree
    moveq #0,d4
1:  move.l (a2),d2
    move.l d2,d0
    rol.l #8,d0
    andi.w #255,d0
    beq 5f
    cmpi.w #NOTE_OFF,d0
    beq 5f
    lea note_degree,a1
    move.b (a1,d0.w),d0
    andi.w #127,d0
    bne 2f
    moveq #1,d0
2:  tst.w d7
    bne 3f
    move.w d0,d7
3:  move.w d7,d1
    add.w d1,d1
    sub.w d0,d1                 | mirrored degree
31: cmp.b scale_size,d1
    ble 32f
    subq.w #7,d1
    bra 31b
32: cmpi.w #8,d1
    bge 33f
    addq.w #7,d1
    bra 32b
33: lea scale_notes,a1
    moveq #0,d0
    move.b (a1,d1.w),d0
    swap d0
    lsl.l #8,d0
    andi.l #0x00ffffff,d2
    or.l d0,d2
    move.l d2,d0                | slides and arpeggios belong to the old shape
    andi.w #0x0f00,d0
    cmpi.w #0x0c00,d0
    beq 5f
    clr.w d2
5:  move.w d4,d0
    move.w d3,d1
    bsr draft_put
    lea 16(a2),a2
    addq.w #1,d4
    cmpi.w #32,d4
    bne 1b
    moveq #ROLE_LEAD,d2
    bsr from_a
    moveq #32,d4
    moveq #16,d5
    bra copy_rows

| Call and echo: a bar of A, its echo, a bar of B, its echo.
tool_echo:
    moveq #ROLE_LEAD,d2
    bsr from_a
    beq 1f
    moveq #16,d5
    bsr copy_rows
    moveq #16,d4
    moveq #1,d6
    bsr copy_rows
1:  moveq #ROLE_LEAD,d2
    bsr from_b
    beq tool_none
    moveq #16,d5
    moveq #32,d4
    bsr copy_rows
    moveq #48,d4
    moveq #1,d6
    bra copy_rows

| Keep strong steps: every beat in the first half, every second row after it.
tool_thin:
    moveq #0,d4
1:  moveq #3,d3
    cmpi.w #32,d4
    bcs 2f
    moveq #1,d3
2:  and.w d4,d3
    beq 4f
    moveq #0,d2
    move.w d4,d0
    move.b voice_for+ROLE_DRUM,d1
    ext.w d1
    bsr draft_put
    move.w d4,d0
    move.b voice_for+ROLE_BASS,d1
    ext.w d1
    bsr draft_put
4:  addq.w #1,d4
    cmpi.w #ROWS,d4
    bne 1b
    rts

| Six strokes that grow. Later takes use the low drum.
tool_fill:
    lea fill_rows(pc),a2
    moveq #0,d3
    move.b voice_for+ROLE_DRUM,d3
    moveq #7,d5
1:  moveq #0,d0
    move.b (a2)+,d0
    moveq #0,d4
    move.b (a2)+,d4
    beq 2f
    ori.l #0x19020c00,d4        | C-3, snare, set volume
    btst #1,keeper_context+K_TAKE
    beq 2f
    andi.l #0xffff,d4
    ori.l #0x1b010000,d4        | D-3, kick
2:  move.l d4,d2
    move.w d3,d1
    bsr draft_put
    dbra d5,1b
    rts
fill_rows: .byte 56,16, 57,0, 58,22, 59,0, 60,30, 61,36, 62,44, 63,54

| Four steps of the key that end beside B's first bass note.
tool_walk:
    moveq #ROLE_BASS,d2
    bsr from_b
    beq tool_none
    moveq #ROWS-1,d0
1:  move.l (a0),d2
    move.l d2,d3
    rol.l #8,d3
    andi.w #255,d3
    beq 2f
    cmpi.w #NOTE_OFF,d3
    bne 3f
2:  lea 16(a0),a0
    dbra d0,1b
    rts
3:  lea note_degree,a1
    move.b (a1,d3.w),d3
    andi.w #127,d3              | the degree we are walking to
    moveq #1,d5                 | from below if there is room
    subq.w #4,d3
    bgt 4f
    addq.w #8,d3
    moveq #-1,d5
4:  swap d2
    andi.w #255,d2              | B's bass sound
    move.w d2,d6
    move.w d1,d7
    lea scale_notes,a2
    moveq #56,d4
5:  moveq #0,d2
    move.b (a2,d3.w),d2
    lsl.w #8,d2
    or.w d6,d2
    swap d2
    clr.w d2
    move.w d4,d0
    move.w d7,d1
    bsr draft_put
    addq.w #1,d4
    moveq #0,d2
    move.w d4,d0
    bsr draft_put
    addq.w #1,d4
    add.w d5,d3
    cmpi.w #ROWS,d4
    bne 5b
    rts

| Clear the tune's last bar and let the wind rise through it.
tool_swell:
    moveq #0,d1
    move.b voice_for+ROLE_LEAD,d1
    moveq #48,d4
    move.l #0x090f0000,d2       | G#1, sea swell
1:  move.w d4,d0
    bsr draft_put
    moveq #0,d2
    addq.w #1,d4
    cmpi.w #ROWS,d4
    bne 1b
    rts

| Half time: A's first two bars of drums over four.
tool_half:
    moveq #ROLE_DRUM,d2
    bsr from_a
    beq tool_none
    moveq #0,d4
1:  move.l (a0),d2
    move.w d4,d0
    bsr draft_put
    addq.w #1,d4
    moveq #0,d2
    move.w d4,d0
    bsr draft_put
    addq.w #1,d4
    lea 16(a0),a0
    cmpi.w #ROWS,d4
    bne 1b
    rts

tool_back:
    moveq #DRAFT,d0
    moveq #BACKUP,d1
    bsr copy_pattern
    addq.w #1,cells_written
    rts

| Stray notes drop to the nearest step of the key below them.
tool_mend_key:
    bset #0,keeper_context+K_MENDED
    lea patterns+DRAFT*PATTERN_BYTES,a2
    moveq #0,d4
1:  moveq #0,d3
2:  move.l (a2)+,d2
    bsr pitched
    beq 3f
    lea note_degree,a0
    move.b (a0,d0.w),d1
    bpl 3f
    andi.w #127,d1
    lea scale_notes,a0
    moveq #0,d0
    move.b (a0,d1.w),d0
    swap d0
    lsl.l #8,d0
    andi.l #0x00ffffff,d2
    or.l d0,d2
    move.w d4,d0
    move.w d3,d1
    bsr draft_put
3:  addq.w #1,d3
    cmpi.w #4,d3
    bne 2b
    addq.w #1,d4
    cmpi.w #ROWS,d4
    bne 1b
    rts

| d2 = cell. d0 = its note, Z set unless a pitched sound is struck. Keeps d2.
pitched:
    move.l d2,d0
    swap d0
    move.w d0,d1
    andi.w #255,d1
    beq 9f
    lsr.w #8,d0
    beq 9f
    cmpi.w #NOTE_OFF,d0
    beq 8f
    bsr role_of
    cmpi.b #ROLE_DRUM,d1
    beq 8f
    tst.w d0
9:  rts
8:  cmp.w d0,d0
    rts

| Walk the draft counting trouble. With clash_fix set, move the tune off each rub.
observe:
    sf clash_fix
    bsr scan_draft
    lea keeper_context,a0
    move.b d6,K_STRAY(a0)
    move.b d7,K_CLASH(a0)
    | cells that differ from A
    moveq #0,d0
    move.b draft_source,d0
    bsr pattern_cells
    lea patterns+DRAFT*PATTERN_BYTES,a1
    move.w #ROWS*4-1,d1
    moveq #0,d0
1:  cmpm.l (a0)+,(a1)+
    beq 2f
    addq.w #1,d0
2:  dbra d1,1b
    move.w d0,keeper_cells
    rts
tool_mend_clash:
    bset #1,keeper_context+K_MENDED
    st clash_fix
| d6 = notes outside the key, d7 = rubs.
scan_draft:
    lea patterns+DRAFT*PATTERN_BYTES,a2
    moveq #0,d6
    moveq #0,d7
    clr.w bass_now
    clr.w lead_now
    moveq #0,d4
1:  moveq #0,d3
2:  move.l (a2)+,d2
    bsr pitched
    beq 5f
    | written by hand in A or B, a stray note is a choice; only judge open voices
    btst d3,keeper_context+K_HELD
    bne 3f
    lea note_degree,a0
    tst.b (a0,d0.w)
    bpl 3f
    addq.w #1,d6
3:  cmp.b voice_for+ROLE_BASS,d3
    bne 4f
    move.w d0,bass_now
4:  cmp.b voice_for+ROLE_LEAD,d3
    bne 5f
    move.w d0,lead_now
5:  addq.w #1,d3
    cmpi.w #4,d3
    bne 2b
    moveq #3,d0                 | judge on the beat, where it is heard
    and.w d4,d0
    bne 7f
    move.w bass_now,d0
    beq 7f
    move.w lead_now,d1
    beq 7f
    sub.w d0,d1
    addi.w #48,d1
    ext.l d1
    divu #12,d1
    swap d1
    cmpi.w #1,d1
    beq 6f
    cmpi.w #11,d1
    bne 7f
6:  addq.w #1,d7
    tst.b clash_fix
    beq 7f
    move.b voice_for+ROLE_LEAD,d1
    ext.w d1
    move.w d1,d0
    lsl.w #2,d0
    move.l -16(a2,d0.w),d2
    bsr pitched
    beq 7f                      | the rub is an old note still ringing: leave it
    lea note_degree,a0
    move.b (a0,d0.w),d0
    andi.w #127,d0
    subq.w #1,d0
    ble 7f
    lea scale_notes,a0
    move.b (a0,d0.w),d0
    andi.l #255,d0
    move.w d0,lead_now
    swap d0
    lsl.l #8,d0
    andi.l #0x00ffffff,d2
    or.l d0,d2
    move.w d4,d0
    move.b voice_for+ROLE_LEAD,d1
    ext.w d1
    bsr draft_put
7:  addq.w #1,d4
    cmpi.w #ROWS,d4
    bne 1b
    rts

| ---- What it says ----
log_clear:
    moveq #1,d4
1:  lea t_space,a0
    bsr log_line
    dbra d4,1b
    rts
log_heard:
    bsr line_start
    lea n_heard,a0
    bsr add_text
    bsr add_key
    lea n_brief,a0
    bsr add_text
    moveq #0,d0
    move.b keeper_context+K_BRIEF,d0
    bsr brief_name
    bsr add_text
    clr.b (a2)+
    lea line_buffer,a0
    bra say
add_key:
    moveq #0,d0
    move.b key_tonic,d0
    mulu #3,d0
    lea note_names,a0
    adda.w d0,a0
    move.b (a0)+,(a2)+
    cmpi.b #'#',(a0)
    bne 1f
    move.b (a0),(a2)+
1:  lea k_major,a0
    tst.b key_minor
    beq add_text
    lea k_minor,a0
    bra add_text
brief_name:                     | d0 = brief
    mulu #20,d0
    lea briefs,a0
    adda.w d0,a0
    rts

| d7 = tool, a0 = reason it was passed over, or 0 to describe what it did.
log_tool:
    move.l a0,-(sp)
    bsr line_start
    moveq #0,d0
    move.b keeper_context+K_CALLS,d0
    bsr add_two
    move.b #32,(a2)+
    move.b #32,(a2)+
    move.w d7,d0
    add.w d0,d0
    add.w d0,d0
    lea tool_words,a0
    movea.l (a0,d0.w),a0
    move.l (sp)+,d2
    move.l d2,-(sp)
1:  move.b (a0)+,(a2)+          | name, then a tab, then the musical reason
    beq 4f
    cmpi.b #9,-1(a2)
    bne 1b
    move.b #32,-1(a2)
    move.b #32,(a2)+
    tst.l d2
    beq 1b
    movea.l d2,a0
    bsr add_text
    bra 5f
4:  subq.l #1,a2
    lea n_cells,a0
    bsr add_text
    move.w cells_written,d0
    bsr add_number
5:  clr.b (a2)+
    addq.l #4,sp
    lea line_buffer,a0
| a0 = words: scroll the two log lines and add them below.
log_line:
    move.l a0,-(sp)
    lea ui_text+165*80,a0
    lea ui_text+156*80,a1
    move.w #160-1,d0
1:  move.l (a0)+,(a1)+
    dbra d0,1b
    movea.l (sp)+,a0
    lea ui_text,a1
    move.w #165,d1
    bra say_line

| ---- Panel ----
row_keeper:
    move.w d5,d0
    add.w d0,d0
    move.w keeper_rows(pc,d0.w),d0
    jmp keeper_rows(pc,d0.w)
keeper_rows:
    .word kr_title-keeper_rows, kr_none-keeper_rows, kr_from-keeper_rows, kr_to-keeper_rows
    .word kr_none-keeper_rows, kr_brief-keeper_rows, kr_hold-keeper_rows, kr_none-keeper_rows
    .word kr_ask-keeper_rows, kr_switch-keeper_rows, kr_context-keeper_rows, kr_keep-keeper_rows
    .word kr_undo-keeper_rows, kr_drop-keeper_rows, kr_count-keeper_rows, kr_memory-keeper_rows
kr_none:
    rts
kr_title:
    lea p_keeper,a0
    bra add_text
kr_from:
    lea k_from,a0
    bsr add_text
    move.w song_place,d0
    cmpi.b #KEEPER_IDLE,keeper_state
    beq 1f
    move.w keeper_place,d0
1:  move.w d0,d2
    bra kr_place
kr_to:
    lea k_to,a0
    bsr add_text
    move.w song_place,d0
    cmpi.b #KEEPER_IDLE,keeper_state
    beq 1f
    move.w keeper_place,d0
1:  addq.w #1,d0
    cmp.w song_length,d0
    bcs 2f
    moveq #0,d0
2:  move.w d0,d2
kr_place:
    addq.w #1,d0
    bsr add_two
    lea t_pattern,a0
    bsr add_text
    lea song_order,a0
    moveq #0,d0
    move.b (a0,d2.w),d0
    bra add_two
kr_brief:
    move.b #102,(a2)+
    move.b #32,(a2)+
    moveq #0,d0
    move.b keeper_context+K_BRIEF,d0
    bsr brief_name
    moveq #20,d1
    bsr add_padded
    move.b #103,(a2)+
    rts
kr_hold:
    lea k_hold,a0
    bsr add_text
    moveq #0,d2
1:  moveq #32,d0
    btst d2,keeper_context+K_HELD
    beq 2f
    moveq #104,d0
2:  move.b d0,(a2)+
    move.b d2,d0
    addi.b #49,d0
    move.b d0,(a2)+
    move.b #32,(a2)+
    addq.w #1,d2
    cmpi.w #4,d2
    bne 1b
    rts
kr_ask:
    lea k_ask,a0
    move.b keeper_state,d0
    beq add_text
    lea k_working,a0
    subq.b #1,d0
    beq add_text
    lea k_another,a0
    bra add_text
kr_switch:
    lea k_switch,a0
    bra add_text
kr_context:
    lea k_context,a0
    bra add_text
kr_keep:
    lea k_keep,a0
    bra add_text
kr_undo:
    lea k_undo,a0
    bra add_text
kr_drop:
    lea k_drop,a0
    bra add_text
kr_count:
    cmpi.b #KEEPER_OFFER,keeper_state
    bne kr_none
    lea k_hearing_a,a0
    cmpi.b #DRAFT,play_pattern
    bne add_text
    lea k_hearing_d,a0
    bra add_text
kr_memory:
    lea k_kept,a0
    bsr add_text
    move.w memory_kept,d0
    bsr add_number
    lea k_left,a0
    bsr add_text
    move.w memory_let_go,d0
    bra add_number

briefs:                         | twenty bytes each
    .asciz "ANSWER THE BASS    "
    .asciz "BREAK IT DOWN      "
    .asciz "LIFT INTO B        "
    .asciz "TURN THE TUNE OVER "
    .balign 2
tool_words:
    .long tw0,tw1,tw2,tw3,tw4,tw5,tw6,tw7,tw8,tw9,tw10,tw11,tw12,tw13,tw14
tw0: .asciz "DONE\t"
tw1: .asciz "KEEP THE BEAT\tA'S DRUMS CARRY ACROSS"
tw2: .asciz "CALL\tA'S BASS, BARS 1 AND 2"
tw3: .asciz "ANSWER\tB'S BASS NOTES IN A'S RHYTHM, BARS 3 AND 4"
tw4: .asciz "HARMONY\tA'S CHORDS FIRST, THEN B'S UNDER THE ANSWER"
tw5: .asciz "TURN OVER\tA'S TUNE MIRRORED INSIDE THE KEY"
tw6: .asciz "ECHO\tONE BAR OF A'S TUNE, ONE OF B'S, EACH ANSWERED SOFTLY"
tw7: .asciz "THIN\tKEEP THE STRONG STEPS, OPEN THE REST"
tw8: .asciz "FILL\tSIX GROWING STROKES INTO B"
tw9: .asciz "WALK\tFOUR STEPS OF THE KEY TO B'S FIRST BASS NOTE"
tw10: .asciz "SWELL\tWIND RISES THROUGH THE LAST BAR"
tw11: .asciz "MEND\tSTRAY NOTES PULLED INTO THE KEY"
tw12: .asciz "MEND\tTUNE STEPPED OFF THE BASS WHERE THEY RUBBED"
tw13: .asciz "STEP BACK\tTHAT DID NOT HELP, SO IT IS GONE"
tw14: .asciz "HALF TIME\tA'S FIRST TWO BARS OF DRUMS OVER FOUR"
n_cells: .asciz "  CELLS: "
n_busy: .asciz "THE KEEPER HAS THE PEN. ESC STOPS IT."
n_needless: .asciz "LOOKED, AND NOTHING NEEDED CHANGING."
n_held: .asciz "YOU HOLD THAT VOICE. LEFT ALONE."
n_unliked: .asciz "YOU LET THAT GO BEFORE. LEFT OUT."
n_unknown: .asciz "THE KEEPER LOST ITS PLACE. NOTHING CHANGED."
n_heard: .asciz "KEEPER: I HEAR "
n_brief: .asciz ". YOU ASKED: "
n_ready: .asciz "HERE IS A DRAFT. F7 SWITCHES A AND DRAFT ON THE BAR, F8 PLAYS IT IN PLACE."
n_empty: .asciz "KEEPER: I HAD NOTHING TO WORK WITH THERE. NOTHING CHANGED."
n_stopped: .asciz "STOPPED. THE SONG IS AS YOU LEFT IT."
n_dropped: .asciz "LET GO. I WILL REMEMBER THAT."
n_kept: .asciz "KEPT. IT SITS BETWEEN A AND B NOW. CTRL Z TAKES IT OUT AGAIN."
n_unkept: .asciz "TAKEN OUT AGAIN. THE DRAFT IS STILL HERE."
n_no_draft: .asciz "ASK FOR A BRIDGE FIRST: F3, THEN RETURN."
n_context: .asciz "HALF OF A, THE DRAFT, THEN B."
    .balign 4
policy_entry: .long policy_choose
