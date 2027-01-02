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
    lea draft_card,a0
    move.w #(CARD_BYTES*(2+TAKES_KEPT))/4-1,d0
1:  clr.l (a0)+                 | no draft, and no earlier takes of another song
    dbra d0,1b
    move.b #0xff,draft_source
    bsr log_clear
    clr.b keeper_context+K_HELD
    clr.b next_take
    sf switch_wanted
    rts

| ---- What a hand can ask ----
do_keeper:                      | d5 = panel row
    subq.w #8,d5
    bmi 1f
    add.w d5,d5
    move.w keeper_actions(pc,d5.w),d5
    jmp keeper_actions(pc,d5.w)
1:  addq.w #1,d5
    beq open_steps
    addq.w #1,d5
    beq 2f
    lea m_sides,a0
    addq.w #1,d5
    beq say
    moveq #-1,d6
    bra recall_take
2:  move.w edit_voice,d0        | the hold row: the voice the cursor is on
hold_voice:                     | d0 = voice 0..3
    lea n_busy,a0
    cmpi.b #KEEPER_WORKING,keeper_state
    beq say
    bchg d0,keeper_context+K_HELD
    st panel_dirty
    lea n_hold,a0
    bra say
keeper_actions:
    .word keeper_ask-keeper_actions, key_switch-keeper_actions, key_context-keeper_actions
    .word keeper_keep-keeper_actions, undo_any-keeper_actions, keeper_drop-keeper_actions
    .word keeper_forget-keeper_actions

adjust_keeper:
    cmpi.w #4,panel_row
    beq recall_take
    cmpi.w #5,panel_row
    bne adjust_none
    lea n_busy,a0
    cmpi.b #KEEPER_WORKING,keeper_state
    beq say
    move.b keeper_context+K_BRIEF,d0
    add.b d6,d0
    andi.b #3,d0
    move.b d0,keeper_context+K_BRIEF
    clr.b next_take
    st panel_dirty
    rts

keeper_ask:
    cmpi.b #KEEPER_WORKING,keeper_state
    beq keeper_cancel
    bsr free_pattern            | a bridge that could not be kept is not worth asking for
    lea n_no_pattern,a0
    tst.w d0
    bmi say
    lea m_long,a0
    cmpi.w #64,song_length
    bcc say
    bsr hold_draft              | the take on offer stays within reach
    moveq #-1,d4
    bsr store_take
    cmpi.b #KEEPER_OFFER,keeper_state
    beq 2f
    cmpi.b #DRAFT,play_pattern
    beq 2f
    move.w song_place,keeper_place
2:  move.b next_take,keeper_context+K_TAKE
    move.b next_take,card_take
    move.b keeper_context+K_BRIEF,card_brief
    move.b keeper_context+K_HELD,card_held
    clr.l card_learned
    clr.w steps_count
    addq.w #1,take_serial
    bne 20f
    addq.w #1,take_serial
20: move.w take_serial,card_serial
    addq.b #1,next_take
    cmpi.b #99,next_take
    bcs 22f
    clr.b next_take
22:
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
    clr.l tools_used
    clr.w keeper_cells
    lea used_shapes,a1
    moveq #TOOLS-1,d0
23: clr.b (a1)+
    dbra d0,23b
    | the draft starts with only what you hold
    moveq #DRAFT,d0
    bsr wipe_pattern
    bsr listen
    bsr copy_held
    bsr form_for_held
    move.b #KEEPER_WORKING,keeper_state
    move.w #12,keeper_wait
    st panel_dirty
    bsr log_clear
    bra log_heard

keeper_cancel:
    cmpi.b #KEEPER_WORKING,keeper_state
    bne 9f
    lea n_stopped,a0
give_up:                        | a0 = words: everything is as it was before the question
    move.l a0,-(sp)
    bsr restore_draft
    bsr draft_follows
    st status_dirty
    st panel_dirty
    movea.l (sp)+,a0
    cmpi.b #KEEPER_OFFER,keeper_state
    bne say
    lea n_stopped_offer,a0
    bra say
9:  rts

| The draft or its card was replaced from the journal or from the takes: the view, the music, the
| bridge in the picture and the two lines of steps follow. Z set when nothing is on offer.
draft_follows:
    cmpi.b #KEEPER_OFFER,keeper_state
    beq 3f
    cmpi.b #PLAY_PLACE,playing
    bne 1f
    bsr play_stop
1:  cmpi.b #DRAFT,play_pattern
    bne 2f
    sf switch_wanted
    bsr pattern_of_place
2:  bsr span_for_song
    bra 5f
3:  tst.b playing
    bne 4f
    move.b #DRAFT,play_pattern
4:  moveq #9,d0
    bsr show_span
5:  st view_pattern
    st status_dirty
    st panel_dirty
    bsr draw_log
    cmpi.b #KEEPER_OFFER,keeper_state
    seq d0
    tst.b d0
    rts
pattern_of_place:               | the pattern at this place of the song comes into view
    move.w song_place,d0
    lea song_order,a0
    move.b (a0,d0.w),play_pattern
    rts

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
    bsr hold_draft
    moveq #-1,d4
    bsr store_take
    clr.b keeper_state
    bsr learn
    moveq #STEP_DROP,d0
    bsr close_draft
    bsr back_to_a
    bsr draft_follows
    lea n_dropped,a0
    bra say
no_draft:
    lea n_no_draft,a0
    bra say

keeper_keep:
    cmpi.b #KEEPER_OFFER,keeper_state
    bne no_draft
    bsr free_pattern
    lea m_full,a0
    tst.w d0
    bmi say
    lea m_long,a0
    cmpi.w #64,song_length
    bcc say
    bsr hold_draft
    moveq #-1,d4
    bsr store_take
    move.w keeper_place,d1
    cmp.w song_length,d1
    bcs 1f
    move.w song_length,d1
    subq.w #1,d1
    move.w d1,keeper_place
1:  move.w d1,song_place
    moveq #STEP_KEEP,d0
    bsr snap_song
    bsr new_pattern
    moveq #DRAFT,d1
    bsr copy_pattern
    lea song_header+H_KEPT,a0
    move.b #1,(a0,d0.w)
    bsr insert_pattern
    bsr close_step
    clr.b keeper_state
    bsr push_draft              | the same step: one CTRL Z brings the offer back too
    addq.w #1,memory_kept
    bsr draft_follows
    lea n_kept,a0
    bra say

unkeep:                         | the bridge goes out again; another disk never counted it
    move.b step_head+S_TASTES,d0
    cmp.b tastes_of,d0
    bne 9f
    tst.w memory_kept
    beq 9f
    subq.w #1,memory_kept
9:  rts

| ---- Earlier takes ----
| The last eight that left the offer, each with its card, as they were when they left.
| a1 = the card of slot d1. Keeps d1.
take_card:
    move.w d1,d0
    mulu #CARD_BYTES,d0
    lea take_cards,a1
    adda.l d0,a1
    rts
.equ SERIAL, card_serial-draft_card

| The take kept aside by hold_draft goes to its own slot if it has one, else to slot d4, or when
| d4 is minus to an empty one or that of the oldest.
store_take:
    cmpi.b #KEEPER_OFFER,card_before
    bne 9f
    movem.l d0-d5/a0-a1,-(sp)
    moveq #-1,d3                | lowest serial so far; an empty slot has 0
    moveq #0,d1
1:  bsr take_card
    move.w SERIAL(a1),d2
    cmp.w card_before+SERIAL,d2
    beq 3f
    cmp.w d3,d2
    bcc 2f
    move.w d2,d3
    move.w d1,d5
2:  addq.w #1,d1
    cmpi.w #TAKES_KEPT,d1
    bne 1b
    move.w d4,d1
    bpl 3f
    move.w d5,d1
3:  bsr take_card
    lea card_before,a0
    bsr copy_card
    moveq #EARLIER,d0
    add.w d1,d0
    moveq #BEFORE,d1
    bsr copy_pattern
    movem.l (sp)+,d0-d5/a0-a1
9:  rts

| d0 = how many other takes can be called back.
count_takes:
    movem.l d1-d3/a1,-(sp)
    moveq #0,d3
    moveq #TAKES_KEPT-1,d1
1:  bsr take_card
    move.w SERIAL(a1),d2
    beq 2f
    cmpi.b #KEEPER_OFFER,keeper_state
    bne 11f
    cmp.w card_serial,d2
    beq 2f
11: addq.w #1,d3
2:  dbra d1,1b
    move.w d3,d0
    movem.l (sp)+,d1-d3/a1
    rts

| d6 = -1 for the take before this one, 1 for the one after it.
recall_take:
    lea n_busy,a0
    cmpi.b #KEEPER_WORKING,keeper_state
    beq say
    move.w #0xffff,d2           | with nothing on offer, back from the newest
    cmpi.b #KEEPER_OFFER,keeper_state
    bne 1f
    move.w card_serial,d2
1:  moveq #-1,d4                | the slot found
    moveq #0,d1
2:  bsr take_card
    move.w SERIAL(a1),d0
    beq 5f
    cmp.w d2,d0
    beq 5f
    tst.w d6
    bpl 3f
    bcc 5f                      | the highest below
    tst.w d4
    bmi 4f
    cmp.w d3,d0
    bcs 5f
    bra 4f
3:  cmp.w d2,d0                 | the lowest above
    bcs 5f
    tst.w d4
    bmi 4f
    cmp.w d3,d0
    bcc 5f
4:  move.w d0,d3
    move.w d1,d4
5:  addq.w #1,d1
    cmpi.w #TAKES_KEPT,d1
    bne 2b
    lea n_first_take,a0
    tst.w d6
    bmi 6f
    lea n_last_take,a0
6:  tst.w d4
    bmi say
    bsr hold_draft
    move.w d4,d1
    bsr take_card
    movea.l a1,a0
    lea draft_card,a1
    bsr copy_card
    moveq #EARLIER,d1
    add.w d4,d1
    moveq #DRAFT,d0
    bsr copy_pattern
    move.b #KEEPER_OFFER,keeper_state
    clr.l card_learned
    bsr store_take              | and the other one takes its place
    moveq #STEP_TAKE,d0
    bsr close_draft
    bsr draft_follows
    bsr redraw_pattern
    bra take_words

| Everything that letting go has taught, gone.
keeper_forget:
    lea memory_tastes,a0
    moveq #80/4-1,d0
    moveq #0,d1
1:  or.l (a0),d1
    clr.l (a0)+
    dbra d0,1b
    lea n_no_tastes,a0
    or.w memory_let_go,d1
    tst.l d1
    beq say
    clr.w memory_let_go
    st panel_dirty
    lea n_forgot,a0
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
    lea n_show_a,a0
    cmpi.b #DRAFT,d0
    bne say
    lea n_show_draft,a0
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

| You let this draft go: each way it was made slips back a little, never below -4. The policy
| then tries the other ways first. Asking for another take teaches nothing, and keeping does not
| narrow the choice either.
learn:
    movem.l d2-d3,-(sp)
    lea memory_tastes,a0
    lea used_shapes,a1
    moveq #0,d2
    moveq #0,d3                 | the tools whose taste moved, so that undo can move it back
1:  moveq #0,d1
    move.b (a1)+,d1             | shape plus one, or 0
    beq 2f
    cmpi.b #-4,-1(a0,d1.w)
    ble 2f
    subq.b #1,-1(a0,d1.w)
    bset d2,d3
2:  addq.l #4,a0
    addq.w #1,d2
    cmpi.w #TOOLS,d2
    bne 1b
    move.l d3,card_learned
    addq.w #1,memory_let_go
    movem.l (sp)+,d2-d3
    rts
| The verdict is taken back. d5 = card_learned as it was. What another disk taught, or what was
| forgotten on purpose since then, stays as it is.
unlearn:
    move.b step_head+S_TASTES,d0
    cmp.b tastes_of,d0
    bne 9f
    tst.w memory_let_go
    beq 9f
    subq.w #1,memory_let_go
    lea memory_tastes,a0
    lea used_shapes,a1
    moveq #0,d2
1:  moveq #0,d1
    move.b (a1)+,d1
    beq 2f
    btst d2,d5
    beq 2f
    tst.b -1(a0,d1.w)
    bpl 2f
    addq.b #1,-1(a0,d1.w)
2:  addq.l #4,a0
    addq.w #1,d2
    cmpi.w #TOOLS,d2
    bne 1b
9:  rts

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
    lea memory_tastes,a1
    lea K_LIKES(a0),a2
    moveq #80/4-1,d0
3:  move.l (a1)+,(a2)+
    dbra d0,3b
    movea.l policy_entry,a1
    movem.l d2-d7/a3-a6,-(sp)
    jsr (a1)
    movem.l (sp)+,d2-d7/a3-a6
    | check the answer before anything happens
    cmpi.w #TOOLS,d0
    bcc refuse
    tst.w d0
    beq keeper_done
    lea keeper_context,a4
    cmpi.b #K_BUDGET,K_CALLS(a4)
    bcc keeper_done
    addq.b #1,K_CALLS(a4)
    andi.w #3,d1
    move.w d1,tool_shape
    clr.b tool_reason
    sf borrowed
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
    | a held voice
    bsr tool_voice
    bmi 5f
    btst d0,K_HELD(a4)
    beq 5f
    moveq #R_HELD,d0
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
    move.l tools_used,d1
    bset d7,d1
    move.l d1,tools_used
    lea used_shapes,a0
    move.w tool_shape,d1
    addq.w #1,d1
    move.b d1,(a0,d7.w)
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
    moveq #R_NEEDLESS,d0
    tst.w cells_written
    beq log_tool
    moveq #0,d0
    bra log_tool
refuse:
    lea n_unknown,a0
    bra give_up

tool_roles: .byte 0,1,2,2,3,4,4,0,1,2,4,0,0,0,1,4,4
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
    lea n_empty,a0
    tst.w keeper_cells
    beq give_up
    move.b #KEEPER_OFFER,keeper_state
    moveq #STEP_TAKE,d0
    bsr close_draft
    moveq #9,d0
    bsr show_span
    st panel_dirty
1:  tst.b playing
    bne 2f
    move.b #DRAFT,play_pattern
    st status_dirty
2:  bsr draw_panel              | the panel first, so it never disagrees with the words
    sf panel_dirty
    lea n_ready,a0
    bsr say
    tst.b playing
    beq 3f
    cmpi.b #PLAY_PLACE,playing
    beq 3f
    move.b #PLAY_LOOP,playing
    move.b #DRAFT,switch_to     | you hear it at the next bar line
    st switch_wanted
3:  rts

| Is there a finished bridge in this song?
span_for_song:
    bsr bridges_standing
    tst.w d0
    beq show_span
    moveq #9,d0
    bra show_span
| d0 = how many kept bridges have a place in the song.
bridges_standing:
    movem.l d1-d3/a0-a1,-(sp)
    moveq #0,d0
    moveq #SONG_PATTERNS-1,d1
1:  lea song_header+H_KEPT,a0
    tst.b (a0,d1.w)
    beq 3f
    lea song_order,a1
    move.w song_length,d2
    subq.w #1,d2
2:  cmp.b (a1)+,d1
    beq 4f
    dbra d2,2b
3:  dbra d1,1b
    movem.l (sp)+,d1-d3/a0-a1
    rts
4:  addq.w #1,d0
    bra 3b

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
| Each tool knows four ways of doing its work; tool_shape says which. Where a tool takes a bar
| from the song, a byte names it: bit 2 is B, bits 0 and 1 the bar.
.equ FROM_B, 4
.equ BY_FORM, 0x80              | the bar whose chord the draft has here
.equ SOFTLY, 8
.equ MIRROR, 16
.equ BACKWARD, 32
.equ HALVES, 64

tool_table:
    .word tool_none-tool_table, tool_beat-tool_table, tool_call-tool_table, tool_answer-tool_table
    .word tool_harmony-tool_table, tool_turn-tool_table, tool_echo-tool_table, tool_thin-tool_table
    .word tool_fill-tool_table, tool_walk-tool_table, tool_swell-tool_table, tool_mend_key-tool_table
    .word tool_mend_clash-tool_table, tool_back-tool_table, tool_half-tool_table, tool_climb-tool_table
    .word tool_reply-tool_table
tool_none:
    rts

| Four bars of chords for each way, and a fifth for when a held voice decides.
form_maps:
    .byte 0,1,4,5, 2,3,4,5, 0,4,2,6, 0,1,6,7, 0,1,2,3
beat_maps:
    .byte 0,1,2,3, 0,1,6,7, 2,3,0,1, 0,5,2,7
half_maps:
    .byte 0,1, 4,5, 2,3, 0,0
    .balign 2
.equ FORM_HELD, 4

| Chords and bass must come from the same bars. If you hold either, both follow A.
form_for_held:
    clr.b draft_form
    moveq #0,d0
    move.b voice_for+ROLE_CHORD,d0
    btst d0,keeper_context+K_HELD
    bne 1f
    move.b voice_for+ROLE_BASS,d0
    btst d0,keeper_context+K_HELD
    beq 2f
1:  move.b #FORM_HELD,draft_form
2:  rts

| d0 = a bar, d2 = role: a0 = its first cell. A side without such a voice lets the other
| answer. Z set when neither has it.
bar_source:
    movem.l d1/d3/a1,-(sp)
    move.w d0,d3
    bsr 5f
    bne 1f
    bchg #2,d3
    st borrowed
    bsr 5f
    beq 9f
1:  moveq #0,d0
    move.b draft_source,d0
    btst #2,d3
    beq 2f
    move.b keeper_next,d0
2:  bsr pattern_cells
    lsl.w #2,d1
    adda.w d1,a0
    andi.w #3,d3
    lsl.w #8,d3
    adda.w d3,a0
    moveq #1,d0
9:  movem.l (sp)+,d1/d3/a1
    rts
5:  lea voice_in_a,a1
    btst #2,d3
    beq 6f
    lea voice_in_b,a1
6:  moveq #0,d1
    move.b (a1,d2.w),d1
    cmpi.b #0xff,d1
    rts

| a0 = a bar, d2 = role, d4 = first row in the draft: copy sixteen cells.
copy_bar:
    movem.l d2-d5/a1,-(sp)
    movea.l a0,a1
    lea voice_for,a0
    moveq #0,d3
    move.b (a0,d2.w),d3
    moveq #15,d5
1:  move.l (a1),d2
    move.w d4,d0
    move.w d3,d1
    bsr draft_put
    lea 16(a1),a1
    addq.w #1,d4
    dbra d5,1b
    movem.l (sp)+,d2-d5/a1
    rts

| a2 = four bars, d2 = role: lay them in the draft.
lay_bars:
    moveq #0,d4
1:  moveq #0,d0
    move.b (a2)+,d0
    bsr bar_source
    beq 2f
    bsr copy_bar
2:  addi.w #16,d4
    cmpi.w #ROWS,d4
    bne 1b
    rts

tool_beat:
    lea beat_maps(pc),a2
    move.w tool_shape,d0
    lsl.w #2,d0
    adda.w d0,a2
    moveq #ROLE_DRUM,d2
    bra lay_bars

tool_harmony:
    cmpi.b #FORM_HELD,draft_form
    beq 1f
    move.b tool_shape+1,draft_form
    bra 2f
1:  move.b #R_CHORDS,tool_reason
2:  moveq #0,d0
    bsr form_bar
    moveq #ROLE_CHORD,d2
    bra lay_bars
| d0 = bar of the draft: a2 = where the form says its chord comes from.
form_bar:
    movem.l d0-d1,-(sp)
    moveq #0,d1
    move.b draft_form,d1
    lsl.w #2,d1
    add.w d0,d1
    lea form_maps(pc),a2
    adda.w d1,a2
    movem.l (sp)+,d0-d1
    rts

| ---- Bass: bars 1 and 2, then 3 and 4 ----
| 0 as written, 1 in the rhythm of A, 2 held notes, 3 with a leap in the second half of the bar.
tool_call:
    moveq #0,d7
    bra 1f
tool_answer:
    moveq #2,d7
1:  moveq #1,d6
2:  moveq #ROLE_BASS,d2
    move.w d7,d0
    bsr form_bar
    moveq #0,d0
    move.b (a2),d0
    bsr bar_source
    beq 9f
    move.w d7,d4
    lsl.w #4,d4
    move.w tool_shape,d0
    bne 3f
    bsr copy_bar
    bra 4f
3:  bsr bass_bar
4:  addq.w #1,d7
    dbra d6,2b
9:  rts
| a0 = the bar, d4 = first row, d7 = bar of the draft
bass_bar:
    movem.l d2-d7/a2-a4,-(sp)
    movea.l a0,a2               | pitches
    movea.l a0,a3               | rhythm
    cmpi.w #1,tool_shape
    bne 1f
    move.w d7,d0
    bsr bar_source              | the same bar of A
    movea.l a0,a3
1:  moveq #0,d3                 | next pitch to take
    moveq #0,d5                 | row in the bar
2:  move.l (a3),d2
    bsr pitched
    sne d6                      | a note is struck here
    move.w tool_shape,d1
    subq.w #1,d1
    beq 3f
    subq.w #1,d1
    beq 4f
    tst.b d6                    | leaps
    beq 6f
    cmpi.w #8,d5
    bcs 6f
    addi.w #12,d0
    cmpi.w #24,d0
    bls 5f
    subi.w #24,d0
    bgt 5f
    addi.w #12,d0
    bra 5f
3:  tst.b d6                    | the rhythm of A with the notes of the chord's bar
    beq 6f
    moveq #15,d7
31: move.w d3,d0
    lsl.w #4,d0
    move.l (a2,d0.w),d0
    rol.l #8,d0
    andi.w #255,d0
    addq.w #1,d3
    andi.w #15,d3
    tst.w d0
    beq 32f
    cmpi.w #NOTE_OFF,d0
    bne 5f
32: dbra d7,31b
    bra 6f
4:  move.w d5,d1                | held: what stands on the two strong beats, nothing between
    andi.w #7,d1
    bne 41f
    clr.w d2
    tst.b d6
    bne 6f
    tst.w d5
    bne 41f
    bsr first_note              | a bar that starts late still gets its root
    bra 6f
41: moveq #0,d2
    bra 6f
5:  bsr set_note
6:  move.w d4,d0
    add.w d5,d0
    moveq #0,d1
    move.b voice_for+ROLE_BASS,d1
    bsr draft_put
    lea 16(a3),a3
    addq.w #1,d5
    cmpi.w #16,d5
    bne 2b
    movem.l (sp)+,d2-d7/a2-a4
    rts
first_note:                     | a2 = bar: d2 = its first struck note, without its effect
    moveq #0,d1
1:  move.l (a2,d1.w),d2
    move.w d1,-(sp)
    bsr pitched
    movem.w (sp)+,d1
    bne 2f
    addi.w #16,d1
    cmpi.w #256,d1
    bne 1b
    moveq #0,d2
2:  clr.w d2
    rts

| Put note d0 into cell d2.
set_note:
    andi.l #0x00ffffff,d2
    andi.l #63,d0
    ror.l #8,d0
    or.l d0,d2
    rts

| ---- Tune ----
| Four bars, each: where from and how, then steps of the key to move it.
turn_ways:
    .byte MIRROR,0, MIRROR+1,0, FROM_B,0, MIRROR+SOFTLY+FROM_B,0
    .byte BY_FORM+MIRROR,0, BY_FORM+MIRROR+1,0, BY_FORM+MIRROR+2,0, BY_FORM+MIRROR+3,0
    .byte BACKWARD,0, BACKWARD+1,0, FROM_B,0, FROM_B+1,0
    .byte MIRROR+BACKWARD+2,0, MIRROR+BACKWARD+3,0, MIRROR+FROM_B,0, FROM_B+1,0
echo_ways:
    .byte BY_FORM,0, BY_FORM+SOFTLY,0, BY_FORM+2,0, BY_FORM+SOFTLY+2,0
    .byte BY_FORM+1,0, BY_FORM+SOFTLY+1,0, BY_FORM+3,0, BY_FORM+SOFTLY+3,0
    .byte 0,0, SOFTLY,2, FROM_B,0, SOFTLY+FROM_B,2
    .byte BY_FORM+HALVES,0, BY_FORM+HALVES+1,0, BY_FORM+HALVES+2,0, BY_FORM+HALVES+3,0
climb_ways:
    .byte 0,0, 0,1, 0,2, 0,3
    .byte 0,0, 0,-1, 0,-2, 0,-3
    .byte FROM_B,-3, FROM_B,-2, FROM_B,-1, FROM_B,0
    .byte 0,0, 0,2, FROM_B,-2, FROM_B,0
    .balign 2
tool_turn:
    lea turn_ways(pc),a3
    bra 1f
tool_echo:
    lea echo_ways(pc),a3
    bra 1f
tool_climb:
    lea climb_ways(pc),a3
1:  move.w tool_shape,d0
    lsl.w #3,d0
    adda.w d0,a3
    moveq #0,d7
2:  moveq #0,d6
    move.b (a3)+,d6
    move.b (a3)+,d5
    ext.w d5
    move.w d6,d0
    andi.w #7,d0
    btst #7,d6
    beq 3f
    bsr form_bar                | d0 is the bar whose chord this is
    move.b (a2),d0
3:  bsr tune_source
    beq 4f
    bsr tune_bar
4:  addq.w #1,d7
    cmpi.w #4,d7
    bne 2b
    rts

| d0 = a bar. a0 = that bar of the tune, or the nearest that has notes in it, and
| d0 = the bar it really is. Z set when there is no tune anywhere.
tune_source:
    movem.l d1-d4,-(sp)
    move.w d0,d3
    moveq #0,d4
1:  move.b nearby(pc,d4.w),d0
    eor.w d3,d0
    andi.w #7,d0
    moveq #ROLE_LEAD,d2
    move.w d0,d1
    bsr bar_source
    beq 9f
    move.l a0,-(sp)
    moveq #15,d2
2:  move.b (a0),d0
    beq 3f
    cmpi.b #NOTE_OFF,d0
    bne 4f
3:  lea 16(a0),a0
    dbra d2,2b
    addq.l #4,sp
    st borrowed
    addq.w #1,d4
    cmpi.w #8,d4
    bne 1b
    moveq #0,d0
    bra 9f
4:  movea.l (sp)+,a0
    move.w d1,d0
    moveq #1,d1
9:  movem.l (sp)+,d1-d4
    rts
nearby: .byte 0,4,1,5,2,6,3,7
    .balign 2

| a0 = source bar, d0 = which bar that is, d5 = steps, d6 = how, d7 = bar of the draft.
tune_bar:
    movem.l d3-d7/a2-a4,-(sp)
    movea.l a0,a4
    move.w d0,d1
    move.w d7,d0
    bsr form_bar
    moveq #0,d0
    move.b (a2),d0
    cmp.w d0,d1                 | a bar of tune over its own chord needs no care
    bne 1f
    move.w d6,d0
    andi.w #SOFTLY+MIRROR+BACKWARD+HALVES,d0
    bne 1f
    tst.w d5
    bne 1f
    tst.b borrowed
    bne 1f
    bset #8,d6
1:  lsl.w #4,d7                 | first row
    moveq #0,d4                 | pivot of the mirror
    moveq #0,d3                 | row in the bar
2:  move.w d3,d0
    btst #5,d6
    beq 3f
    neg.w d0                    | backward, but the first beat stays first
    andi.w #15,d0
3:  btst #6,d6
    beq 4f
    andi.w #7,d0
4:  lsl.w #4,d0
    move.l (a4,d0.w),d2
    bsr pitched
    bne 5f
    btst #8,d6                  | not a note: slides belong to the old shape
    bne 8f
    move.w d2,d0
    andi.w #0x0f00,d0
    cmpi.w #0x0c00,d0
    beq 8f
    clr.w d2
    bra 8f
5:  btst #8,d6
    bne 8f
    lea note_degree,a0
    move.b (a0,d0.w),d1
    andi.w #127,d1
    btst #4,d6
    beq 7f
    tst.w d4
    bne 6f
    move.w d1,d4
6:  neg.w d1
    add.w d4,d1
    add.w d4,d1
7:  add.w d5,d1
    bsr fit_degree
    bsr set_note
    move.w d2,d0
    andi.w #0x0f00,d0
    cmpi.w #0x0c00,d0
    beq 8f
    clr.w d2
8:  btst #3,d6
    bne 81f
    btst #6,d6
    beq 82f
    cmpi.w #8,d3
    bcs 82f
81: bsr soften
82: move.w d7,d0
    add.w d3,d0
    moveq #0,d1
    move.b voice_for+ROLE_LEAD,d1
    bsr draft_put
    addq.w #1,d3
    cmpi.w #16,d3
    bne 2b
    btst #8,d6
    bne 9f
    move.w d7,d0
    bsr settle
    move.w d7,d0
    addq.w #8,d0
    bsr settle
9:  movem.l (sp)+,d3-d7/a2-a4
    rts

| d1 = a step of the key, perhaps off the piano: d0 = its note, d1 = the step used.
fit_degree:
1:  cmp.b scale_size,d1
    ble 2f
    subq.w #7,d1
    bra 1b
2:  cmpi.w #8,d1
    bge 3f
    addq.w #7,d1
    bra 2b
3:  lea scale_notes,a0
    moveq #0,d0
    move.b (a0,d1.w),d0
    rts

| d0 = a strong row. If the tune strikes there between two notes of the chord, step down.
settle:
    movem.l d2-d5/a2,-(sp)
    move.w d0,d4
    lsl.w #4,d0
    lea patterns+DRAFT*PATTERN_BYTES,a2
    adda.w d0,a2
    moveq #0,d3
    move.b voice_for+ROLE_LEAD,d3
    move.w d3,d0
    lsl.w #2,d0
    move.l (a2,d0.w),d2
    bsr pitched
    beq 9f
    lea note_degree,a0
    moveq #0,d5
    move.b (a0,d0.w),d5
    andi.w #127,d5
    move.l d2,-(sp)
    moveq #0,d1                 | the chord that sounds here
    move.b voice_for+ROLE_CHORD,d1
    lsl.w #2,d1
    adda.w d1,a2
    move.w d4,d3
1:  move.l (a2),d2
    move.w d3,-(sp)
    bsr pitched
    movem.w (sp)+,d3
    bne 2f
    lea -16(a2),a2
    dbra d3,1b
    addq.l #4,sp
    bra 9f
2:  move.l (sp)+,d2
    lea note_degree,a0
    move.b (a0,d0.w),d0
    andi.w #127,d0
    move.w d5,d1
    sub.w d0,d1
    addi.w #28,d1
    ext.l d1
    divu #7,d1
    swap d1
    btst #0,d1                  | 0 2 4 6 are root, third, fifth, seventh
    beq 9f
    move.w d5,d1
    subq.w #1,d1
    bsr fit_degree
    bsr set_note
    move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_LEAD,d1
    bsr draft_put
9:  movem.l (sp)+,d2-d5/a2
    rts

| ---- Thinning, fills, the walk, the wind ----
| Which rows stay, for each half, and whether the bass is thinned too.
thin_ways: .byte 3,1,1, 3,3,0, 1,3,1, 1,1,1
    .balign 2
tool_thin:
    move.w tool_shape,d0
    mulu #3,d0
    lea thin_ways(pc),a2
    adda.w d0,a2
    moveq #0,d4
1:  moveq #0,d3
    move.b (a2),d3
    cmpi.w #32,d4
    bcs 2f
    move.b 1(a2),d3
2:  and.w d4,d3
    beq 4f
    moveq #0,d2
    move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_DRUM,d1
    bsr draft_put
    tst.b 2(a2)
    beq 4f
    move.w d4,d0
    move.b voice_for+ROLE_BASS,d1
    bsr draft_put
4:  addq.w #1,d4
    cmpi.w #ROWS,d4
    bne 1b
    rts

| The last half bar: eight rows, each the loudness of a stroke or 0 for a rest.
tool_fill:
    move.w tool_shape,d0
    lsl.w #3,d0
    lea fill_ways(pc),a2
    adda.w d0,a2
    moveq #56,d4
1:  moveq #0,d2
    move.b (a2)+,d2
    beq 3f
    ori.l #0x19020c00,d2        | C-3, snare, set volume
    cmpi.w #1,tool_shape
    bne 3f
    andi.l #0x0000ffff,d2
    ori.l #0x1b010000,d2        | D-3, kick
3:  move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_DRUM,d1
    bsr draft_put
    addq.w #1,d4
    cmpi.w #ROWS,d4
    bne 1b
    rts
fill_ways:
    .byte 16,0,22,0,30,36,44,54
    .byte 24,0,0,34,0,0,44,54
    .byte 40,0,0,30,0,36,0,54
    .byte 54,0,0,0,0,0,0,0
    .balign 2

| Steps of the key that end beside B's first bass note: first row, rows between, how many.
walk_ways: .byte 56,2,4, 56,2,4, 60,2,2, 48,4,4
    .balign 2
tool_walk:
    cmpi.b #0xff,voice_in_b+ROLE_BASS
    beq tool_none
    moveq #ROLE_BASS,d2
    moveq #FROM_B,d0
    bsr bar_source
    beq tool_none
    moveq #ROWS-1,d4
1:  move.l (a0),d2
    bsr pitched
    bne 2f
    lea 16(a0),a0
    dbra d4,1b
    rts
2:  lea note_degree,a1
    moveq #0,d3
    move.b (a1,d0.w),d3
    andi.w #127,d3              | the step we are walking to
    lea walk_tries(pc),a1       | the way asked for, then others, until one agrees with the chords
    move.w tool_shape,d0
    add.w d0,d0
    adda.w d0,a1
3:  moveq #0,d0
    move.b (a1)+,d0
    move.b (a1)+,d6             | 1 from below, -1 from above
    ext.w d6
    beq tool_none               | nothing fits: leave the bass alone
    move.w d0,d7
    mulu #3,d0
    lea walk_ways(pc),a2
    adda.w d0,a2
    moveq #0,d5
    move.b 2(a2),d5
    bsr walk_fits
    bne 3b
    move.w d7,tool_shape        | what was done is what is said
4:  muls d6,d5
    sub.w d5,d3
    clr.w d2                    | B's bass sound, no effect
    moveq #0,d4
    move.b (a2),d4
    moveq #0,d5                 | rows until the next step
5:  moveq #0,d7
    tst.w d5
    bne 6f
    move.b 1(a2),d5
    lea scale_notes,a0
    moveq #0,d0
    move.b (a0,d3.w),d0
    bsr set_note
    move.l d2,d7
    add.w d6,d3
6:  subq.w #1,d5
    move.l d2,-(sp)
    move.l d7,d2
    move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_BASS,d1
    bsr draft_put
    move.l (sp)+,d2
    addq.w #1,d4
    cmpi.w #ROWS,d4
    bne 5b
    rts

walk_tries:                     | shape and direction, from the entry for the shape asked for on
    .byte 0,1, 1,-1, 2,1, 3,1, 3,-1, 0,1, 1,-1, 2,1, 2,-1, 0,0
    .balign 2
| d3 = the step we walk to, d5 = how many steps, d6 = direction, a2 = first row and rows between.
| Z set when the piano has room and no step rubs against the chord that sounds there.
walk_fits:
    movem.l d2-d7/a0-a1,-(sp)
    move.w d5,d7
    muls d6,d5
    move.w d3,d4
    sub.w d5,d4                 | the first step
    cmpi.w #1,d4
    blt 8f
    cmp.b scale_size,d4
    bgt 8f
    moveq #0,d5
    move.b (a2),d5              | row
1:  lea scale_notes,a0
    moveq #0,d0
    move.b (a0,d4.w),d0
    bsr chord_rub
    bne 8f
    add.w d6,d4
    moveq #0,d0
    move.b 1(a2),d0
    add.w d0,d5
    subq.w #1,d7
    bne 1b
    moveq #0,d0
    bra 9f
8:  moveq #1,d0
9:  movem.l (sp)+,d2-d7/a0-a1
    rts
| d0 = note, d5 = row of the draft. Z clear when it is a half step from the root, third or fifth
| of the chord that sounds there and is none of them itself.
chord_rub:
    movem.l d1-d6/a0-a2,-(sp)
    move.w d0,d4
    lea patterns+DRAFT*PATTERN_BYTES,a2
    lsl.w #4,d5
    adda.w d5,a2
    moveq #0,d1
    move.b voice_for+ROLE_CHORD,d1
    lsl.w #2,d1
    adda.w d1,a2
    lsr.w #4,d5
1:  move.l (a2),d2
    bsr pitched
    bne 2f
    lea -16(a2),a2
    dbra d5,1b
    bra 7f                      | no chord yet
2:  sub.w d0,d4
    addi.w #48,d4
    ext.l d4
    divu #12,d4
    swap d4                     | half steps above the root
    swap d2
    lea rub_minor(pc),a0
    cmpi.b #9,d2                | the one major chord sound
    bne 3f
    lea rub_major(pc),a0
3:  tst.b (a0,d4.w)
    bra 9f
7:  moveq #0,d0
9:  movem.l (sp)+,d1-d6/a0-a2
    rts
rub_minor: .byte 0,1,1,0,1,0,1,0,1,0,0,1
rub_major: .byte 0,1,0,1,0,1,1,0,1,0,0,1
    .balign 2

| ---- The tune answers the bass ----
| What it says comes from the bass line of this draft: the bar before, the half bar before, or
| one beat before. Where the bass has the word the tune is still.
tool_reply:
    moveq #0,d0                 | the sound the tune has
    bsr tune_source
    beq 9f
1:  move.l (a0),d2
    bsr pitched
    bne 2f
    lea 16(a0),a0
    bra 1b                      | there is a note: tune_source looked
2:  andi.l #0x00ff0000,d2
    move.l d2,d6
    sf borrowed
    moveq #0,d4                 | row
    moveq #0,d3                 | pivot of the mirror
    lea reply_ways(pc),a2
    move.w tool_shape,d0
    add.w d0,d0
    adda.w d0,a2
3:  move.b (a2),d0              | does the tune speak on this row
    and.b d4,d0
    bne 4f
    cmpi.w #3,tool_shape
    beq 4f
    moveq #0,d2                 | no: stop what was sounding, then rest
    moveq #15,d0
    cmpi.w #1,tool_shape
    bne 31f
    moveq #7,d0
31: and.w d4,d0
    bne 7f
    move.l #NOTE_OFF<<24,d2
    moveq #0,d3
    bra 7f
4:  moveq #0,d2
    moveq #0,d0
    move.b 1(a2),d0             | rows back to the bass it answers
    move.w d4,d1
    sub.w d0,d1
    bmi 7f
    lsl.w #4,d1
    lea patterns+DRAFT*PATTERN_BYTES,a0
    adda.w d1,a0
    moveq #0,d1
    move.b voice_for+ROLE_BASS,d1
    lsl.w #2,d1
    move.l (a0,d1.w),d2
    bsr pitched
    bne 5f
    moveq #0,d2
    bra 7f
5:  cmpi.w #2,tool_shape
    bne 6f
    lea note_degree,a0          | upside down, around its first note
    move.b (a0,d0.w),d1
    andi.w #127,d1
    tst.w d3
    bne 51f
    move.w d1,d3
51: neg.w d1
    add.w d3,d1
    add.w d3,d1
    bsr fit_degree
6:  cmpi.w #13,d0               | up into the tune's own octaves
    bcc 61f
    addi.w #12,d0
    bra 6b
61: move.l d6,d2
    bsr set_note
7:  move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_LEAD,d1
    bsr draft_put
    addq.w #1,d4
    cmpi.w #ROWS,d4
    bne 3b
    moveq #0,d4
8:  move.w d4,d0
    bsr settle
    addq.w #8,d4
    cmpi.w #ROWS,d4
    bne 8b
9:  rts
reply_ways: .byte 16,16, 8,8, 16,16, 0,4
    .balign 2

| The wind takes the tune's place: for the last bar, or its second half.
tool_swell:
    moveq #48,d4
    btst #0,tool_shape+1
    beq 1f
    moveq #56,d4
1:  move.l #0x090f0000,d2       | G#1, sea swell
2:  move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_LEAD,d1
    bsr draft_put
    moveq #0,d2
    addq.w #1,d4
    cmpi.w #ROWS,d4
    bne 2b
    rts

| Half time: two bars of drums spread over four.
tool_half:
    lea half_maps(pc),a2
    move.w tool_shape,d0
    add.w d0,d0
    adda.w d0,a2
    moveq #0,d4
1:  moveq #0,d0
    move.b (a2)+,d0
    moveq #ROLE_DRUM,d2
    bsr bar_source
    beq 3f
    moveq #15,d5
2:  move.l (a0),d2
    move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_DRUM,d1
    bsr draft_put
    addq.w #1,d4
    moveq #0,d2
    move.w d4,d0
    bsr draft_put
    addq.w #1,d4
    lea 16(a0),a0
    dbra d5,2b
    bra 4f
3:  addi.w #32,d4
4:  cmpi.w #ROWS,d4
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

| d7 = tool, d0 = why it was passed over, or 0. Every step goes on the card, and on the screen.
.equ R_NEEDLESS, 1
.equ R_HELD, 2
.equ R_BORROWED, 3
.equ R_CHORDS, 4
log_tool:
    tst.w d0
    bne 1f
    move.b tool_reason,d0
    bne 1f
    tst.b borrowed
    beq 1f
    moveq #R_BORROWED,d0
1:  move.w steps_count,d1
    cmpi.w #K_BUDGET,d1
    bcc 9f
    addq.w #1,steps_count
    move.w d7,d2                | four ways to each tool
    add.w d2,d2
    add.w d2,d2
    add.w tool_shape,d2
    lea card_steps,a0
    move.w d1,d3
    lsl.w #2,d3
    adda.w d3,a0
    move.b d2,(a0)+
    move.b d0,(a0)+
    move.w cells_written,(a0)
    cmpi.b #R_HELD,d0
    bne 2f
    clr.w (a0)
2:  move.w d1,d0
    bsr step_line
    bra log_line
9:  rts

| d0 = number of a step on the card, from 0. a0 = it in words: name, what it did, and why.
step_line:
    movem.l d2-d3/a1,-(sp)
    bsr step_start
    move.l (a1),d3              | tool and way, reason, cells
    swap d3
    moveq #0,d2
    move.b d3,d2
    lsl.w #2,d2
    lea step_reasons(pc),a1
    move.l (a1,d2.w),d2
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
    cmpi.b #R_BORROWED,d3       | passed over: no cells to count
    bcs 5f
    bra 41f
4:  subq.l #1,a2
41: lea n_cells,a0
    bsr add_text
    swap d3
    move.w d3,d0
    bsr add_number
5:  clr.b (a2)+
    lea line_buffer,a0
    movem.l (sp)+,d2-d3/a1
    rts
step_reasons: .long 0, n_needless, n_held, n_borrowed, tw_held
| Begin a line with the number of step d0. a0 = the words for its tool, a1 = its four bytes.
step_start:
    lea card_steps,a1
    add.w d0,d0
    add.w d0,d0
    adda.w d0,a1
    lsr.w #2,d0
    addq.w #1,d0
    bsr line_start
    bsr add_two
    move.b #32,(a2)+
    move.b #32,(a2)+
    moveq #0,d0
    move.b (a1),d0
    lsl.w #2,d0
    lea tool_words,a0
    movea.l (a0,d0.w),a0
    rts

| The last two steps of the draft on offer, or nothing.
draw_log:
    bsr log_clear
    cmpi.b #KEEPER_OFFER,keeper_state
    bne 9f
    move.w steps_count,d0
    subq.w #2,d0
    bmi 9f
    move.w d0,-(sp)
    bsr step_line
    bsr log_line
    move.w (sp)+,d0
    addq.w #1,d0
    bsr step_line
    bra log_line
9:  rts

| The whole list, one step a row, for as long as the draft is there.
open_steps:
    lea n_busy,a0
    cmpi.b #KEEPER_WORKING,keeper_state
    beq say
    cmpi.b #KEEPER_OFFER,keeper_state
    bne no_draft
    move.w #PANEL_STEPS,panel
    move.w #1,panel_row
    sf steps_top
    bsr draw_panel
say_step:                       | the chosen row in full
    move.w panel_row,d0
    subq.w #1,d0
    add.b steps_top,d0
    bsr step_line
    bra say
steps_key:                      | d2 = 1 down, -1 up; round at the ends
    moveq #0,d0
    move.b steps_top,d0
    add.w panel_row,d0
    subq.w #1,d0
    add.w d2,d0
    bpl 1f
    move.w steps_count,d0
    subq.w #1,d0
1:  cmp.w steps_count,d0
    bcs 2f
    moveq #0,d0
2:  moveq #0,d1                 | fifteen rows; the list moves up when there are more
    cmpi.w #15,d0
    bcs 3f
    move.w d0,d1
    subi.w #14,d1
3:  move.b d1,steps_top
    sub.w d1,d0
    addq.w #1,d0
    move.w d0,panel_row
    bsr draw_panel
    bra say_step
close_steps:
    move.w #PANEL_KEEPER,panel
    move.w #7,panel_row
    lea t_space,a0
    bsr say
    bra draw_panel
row_steps:
    lea p_steps,a0
    move.w d5,d0
    bne 1f
    bsr add_text
    moveq #0,d0
    move.b card_take,d0
    addq.w #1,d0
    bra add_number
1:  subq.w #1,d0
    add.b steps_top,d0
    cmp.w steps_count,d0
    bcc 9f
    bsr step_start
    subq.l #1,a2
    moveq #17,d1
2:  move.b (a0)+,d0
    cmpi.b #9,d0
    beq 3f
    move.b d0,(a2)+
    subq.w #1,d1
    bne 2b
3:  move.b #32,(a2)+
    subq.w #1,d1
    bpl 3b
    move.w 2(a1),d0
    bne add_number
    move.b #'-',(a2)+
9:  rts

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
    .word kr_title-keeper_rows, kr_hearing-keeper_rows, kr_from-keeper_rows, kr_to-keeper_rows
    .word kr_takes-keeper_rows, kr_brief-keeper_rows, kr_hold-keeper_rows, kr_steps-keeper_rows
    .word kr_ask-keeper_rows, kr_switch-keeper_rows, kr_context-keeper_rows, kr_keep-keeper_rows
    .word kr_undo-keeper_rows, kr_drop-keeper_rows, kr_forget-keeper_rows, kr_memory-keeper_rows
kr_none:
    rts
kr_takes:
    move.b #102,(a2)+
    move.b #32,(a2)+
    lea k_takes,a0
    bsr add_text
    bsr count_takes
    bsr add_number
    move.b #32,(a2)+
    move.b #103,(a2)+
    rts
kr_steps:
    lea k_steps,a0
    bra add_text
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
kr_forget:
    lea k_forget,a0
    bra add_text
| Which take is on offer, and which side is in your ears or, with the music off, in view.
kr_hearing:
    cmpi.b #KEEPER_OFFER,keeper_state
    bne kr_none
    lea k_take,a0
    bsr add_text
    moveq #0,d0
    move.b card_take,d0
    addq.w #1,d0
    bsr add_number
    lea k_hearing,a0
    tst.b playing
    bne 1f
    lea k_showing,a0
1:  bsr add_text
    move.b play_pattern,d0
    lea k_the_draft,a0
    cmpi.b #DRAFT,d0
    beq add_text
    lea k_the_a,a0
    cmp.b draft_source,d0
    beq add_text
    lea k_the_b,a0
    cmp.b keeper_next,d0
    beq add_text
    lea k_the_song,a0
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
tool_words:                     | four ways to each tool
    .long tw0,tw0,tw0,tw0, tw1a,tw1b,tw1c,tw1d, tw2a,tw2b,tw2c,tw2d, tw3a,tw3b,tw3c,tw3d
    .long tw4a,tw4b,tw4c,tw4d, tw5a,tw5b,tw5c,tw5d, tw6a,tw6b,tw6c,tw6d, tw7a,tw7b,tw7c,tw7d
    .long tw8a,tw8b,tw8c,tw8d, tw9a,tw9b,tw9c,tw9d, twaa,twab,twaa,twab, twb,twb,twb,twb
    .long twc,twc,twc,twc, twd,twd,twd,twd, twea,tweb,twec,twed, twfa,twfb,twfc,twfd
    .long twga,twgb,twgc,twgd
tw0: .asciz "DONE\t"
tw1a: .asciz "KEEP THE BEAT\tA'S DRUMS CARRY ACROSS"
tw1b: .asciz "CHANGE THE BEAT\tA'S DRUMS, THEN B'S LAST TWO BARS"
tw1c: .asciz "TURN THE BEAT\tA'S DRUMS, SECOND HALF FIRST"
tw1d: .asciz "TRADE THE BEAT\tA AND B TAKE TURNS, BAR BY BAR"
tw2a: .asciz "CALL\tTHE BASS AS WRITTEN UNDER BARS 1 AND 2"
tw2b: .asciz "CALL\tTHE RHYTHM OF A'S BASS, BARS 1 AND 2"
tw2c: .asciz "CALL\tBASS IN LONG HELD NOTES, BARS 1 AND 2"
tw2d: .asciz "CALL\tTHE BASS LEAPS LATE IN BARS 1 AND 2"
tw3a: .asciz "ANSWER\tTHE BASS AS WRITTEN UNDER BARS 3 AND 4"
tw3b: .asciz "ANSWER\tTHE CHORD'S BASS NOTES IN A'S RHYTHM"
tw3c: .asciz "ANSWER\tBASS IN LONG HELD NOTES, BARS 3 AND 4"
tw3d: .asciz "ANSWER\tTHE BASS LEAPS LATE IN BARS 3 AND 4"
tw4a: .asciz "HARMONY\tA'S FIRST TWO BARS, THEN B'S"
tw4b: .asciz "HARMONY\tA'S LAST TWO BARS, THEN B'S FIRST"
tw4c: .asciz "HARMONY\tA AND B TAKE TURNS, BAR BY BAR"
tw4d: .asciz "HARMONY\tA'S FIRST TWO BARS, THEN B'S LAST"
tw_held: .asciz "A'S CHORDS, TO AGREE WITH THE VOICE YOU HOLD"
tw5a: .asciz "TURN OVER\tA'S TUNE MIRRORED, THEN B'S AND A SOFT MIRROR"
tw5b: .asciz "TURN OVER\tEVERY BAR OF THE TUNE MIRRORED"
tw5c: .asciz "TURN ROUND\tA'S TUNE BACKWARD, THEN B'S FORWARD"
tw5d: .asciz "TURN BOTH\tA'S TUNE BACKWARD AND MIRRORED, THEN B'S"
tw6a: .asciz "ECHO\tONE BAR OF TUNE, THEN THE SAME BAR SOFTLY, TWICE"
tw6b: .asciz "ECHO\tTHE SECOND BARS OF THE TUNE, EACH THEN SOFTLY"
tw6c: .asciz "ECHO\tA THEN B, EACH ANSWERED SOFTLY, A THIRD HIGHER"
tw6d: .asciz "ECHO\tHALF BARS OF TUNE, EACH ANSWERED SOFTLY AT ONCE"
tw7a: .asciz "THIN\tTHE BEATS ALONE, THEN EVERY SECOND STEP"
tw7b: .asciz "THIN\tDRUMS ON THE BEATS ALONE"
tw7c: .asciz "THIN\tEVERY SECOND STEP, THEN THE BEATS ALONE"
tw7d: .asciz "THIN\tEVERY SECOND STEP STAYS"
tw8a: .asciz "FILL\tSIX GROWING SNARES INTO B"
tw8b: .asciz "FILL\tFOUR GROWING LOW DRUMS INTO B"
tw8c: .asciz "FILL\tFOUR SNARES ACROSS THE BEAT INTO B"
tw8d: .asciz "STOP\tONE SNARE, THEN A HOLE BEFORE B"
tw9a: .asciz "WALK\tFOUR STEPS OF THE KEY TO B'S FIRST BASS NOTE"
tw9b: .asciz "WALK\tFOUR STEPS FROM ABOVE TO B'S FIRST BASS NOTE"
tw9c: .asciz "WALK\tTWO LATE STEPS TO B'S FIRST BASS NOTE"
tw9d: .asciz "WALK\tFOUR SLOW STEPS THROUGH THE LAST BAR"
twaa: .asciz "SWELL\tWIND RISES THROUGH THE LAST BAR"
twab: .asciz "SWELL\tWIND RISES IN THE LAST HALF BAR"
twb: .asciz "MEND\tSTRAY NOTES PULLED INTO THE KEY"
twc: .asciz "MEND\tTUNE STEPPED OFF THE BASS WHERE THEY RUBBED"
twd: .asciz "STEP BACK\tTHAT DID NOT HELP, SO IT IS GONE"
twea: .asciz "HALF TIME\tA'S FIRST TWO BARS OF DRUMS OVER FOUR"
tweb: .asciz "HALF TIME\tB'S FIRST TWO BARS OF DRUMS OVER FOUR"
twec: .asciz "HALF TIME\tA'S LAST TWO BARS OF DRUMS OVER FOUR"
twed: .asciz "HALF TIME\tA'S FIRST BAR OF DRUMS, TWICE"
twfa: .asciz "CLIMB\tA'S FIRST BAR, A STEP HIGHER EVERY TIME"
twfb: .asciz "CLIMB DOWN\tA'S FIRST BAR, A STEP LOWER EVERY TIME"
twfc: .asciz "CLIMB\tB'S TUNE COMES CLOSER STEP BY STEP"
twfd: .asciz "LEAP\tA'S TUNE, A THIRD UP, THEN B'S COMING HOME"
twga: .asciz "REPLY\tBARS 2 AND 4 SAY THE BASS LINE BACK, HIGH UP"
twgb: .asciz "REPLY\tHALF A BAR OF BASS, THEN THE TUNE SAYS IT BACK"
twgc: .asciz "REPLY\tBARS 2 AND 4 SAY THE BASS LINE UPSIDE DOWN"
twgd: .asciz "FOLLOW\tTHE TUNE PLAYS THE BASS LINE ONE BEAT LATER"
n_cells: .asciz "  CELLS: "
n_busy: .asciz "THE KEEPER HAS THE PEN. ESC STOPS IT."
n_needless: .asciz "LOOKED, AND LEFT IT AS IT WAS."
n_held: .asciz "YOU HOLD THAT VOICE. LEFT ALONE."
n_borrowed: .asciz "PARTLY BORROWED, AS THERE WAS A REST THERE"
n_hold: .asciz "A LOCKED VOICE STAYS EXACTLY AS IT IS IN A. 1 TO 4 LOCK AND UNLOCK."
n_no_pattern: .asciz "ALL 26 PATTERNS ARE IN USE: NO ROOM TO KEEP A BRIDGE. F5: CLEAR, REMOVE ONE."
n_show_a: .asciz "THIS IS A. SPACE PLAYS IT. F7 GOES BACK TO THE DRAFT."
n_show_draft: .asciz "THIS IS THE DRAFT. SPACE PLAYS IT. F7 GOES BACK TO A."
n_forgot: .asciz "FORGOTTEN, ALL OF IT. THE NEXT SAVE WRITES THAT TO THE DISK TOO."
n_no_tastes: .asciz "NOTHING TO FORGET. ONLY LET IT GO TEACHES ME ANYTHING."
n_unknown: .asciz "THE KEEPER LOST ITS PLACE. NOTHING CHANGED."
n_heard: .asciz "KEEPER: I HEAR "
n_brief: .asciz ". YOU ASKED: "
n_ready: .asciz "HERE IS A DRAFT. F7 SWITCHES A AND DRAFT ON THE BAR, F8 PLAYS IT IN PLACE."
n_empty: .asciz "KEEPER: I HAD NOTHING TO WORK WITH THERE. NOTHING CHANGED."
n_stopped: .asciz "STOPPED. THE SONG IS AS YOU LEFT IT."
n_dropped: .asciz "LET GO. CTRL Z BRINGS IT BACK. NEXT TIME I TRY OTHER WAYS FIRST."
n_kept: .asciz "KEPT. IT SITS BETWEEN A AND B NOW. CTRL Z TAKES IT OUT AGAIN."
n_unkept: .asciz "TAKEN OUT AGAIN. THE DRAFT IS STILL HERE."
n_is_back: .asciz " IS ON OFFER, JUST AS YOU LEFT IT."
n_put_away: .asciz "NO DRAFT IS ON OFFER NOW. CTRL Z AND Y STILL REACH IT."
n_first_take: .asciz "THERE IS NO EARLIER TAKE."
n_last_take: .asciz "THERE IS NO LATER TAKE. ASK FOR ANOTHER ONE BELOW."
n_stopped_offer: .asciz "STOPPED. THE DRAFT YOU HAD IS STILL HERE."
n_no_draft: .asciz "ASK FOR A BRIDGE FIRST: F3, THEN RETURN."
n_context: .asciz "HALF OF A, THE DRAFT, THEN B."
    .balign 4
policy_entry: .long policy_choose
