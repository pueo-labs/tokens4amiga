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
    jbsr log_clear
    clr.b keeper_context+K_HELD
    jbsr fresh_ways
    sf wish_chosen              | the song decides what to offer first
    sf switch_wanted
    rts

| ---- What a hand can ask ----
do_keeper:                      | d5 = panel row
    subq.w #8,d5
    jmi 1f
    add.w d5,d5
    move.w keeper_actions(pc,d5.w),d5
    jmp keeper_actions(pc,d5.w)
1:  addq.w #1,d5
    jeq open_steps
    addq.w #1,d5
    jeq 2f
    lea m_sides,a0
    addq.w #1,d5
    jeq say
    moveq #-1,d6
    jra recall_take
2:  move.w edit_voice,d0        | the hold row: the voice the cursor is on
hold_voice:                     | d0 = voice 0..3
    lea n_busy,a0
    cmpi.b #KEEPER_WORKING,keeper_state
    jeq say
    bchg d0,keeper_context+K_HELD
    st panel_dirty
    move.w d0,d2
    jbsr line_start
    lea t_voice,a0
    jbsr add_text
    move.w d2,d0
    addq.w #1,d0
    jbsr add_number
    lea n_is_locked,a0
    btst d2,keeper_context+K_HELD
    jne say_built
    lea n_is_open,a0
    jra say_built
keeper_actions:
    .word keeper_ask-keeper_actions, key_switch-keeper_actions, key_context-keeper_actions
    .word keeper_keep-keeper_actions, undo_any-keeper_actions, keeper_drop-keeper_actions
    .word keeper_forget-keeper_actions

adjust_keeper:
    cmpi.w #4,panel_row
    jeq recall_take
    cmpi.w #5,panel_row
    jne adjust_none
    lea n_busy,a0
    cmpi.b #KEEPER_WORKING,keeper_state
    jeq say
    move.b keeper_context+K_BRIEF,d0
    add.b d6,d0
    jpl 1f
    moveq #WISHES-1,d0
1:  cmpi.b #WISHES,d0
    jcs 2f
    moveq #0,d0
2:  move.b d0,keeper_context+K_BRIEF
    st wish_chosen
    st panel_dirty
    rts

keeper_ask:
    cmpi.b #KEEPER_WORKING,keeper_state
    jeq keeper_cancel
    jbsr free_pattern            | a bridge that could not be kept is not worth asking for
    tst.w d0
    jmi say_full
    lea m_long,a0
    cmpi.w #64,song_length
    jcc say
    jbsr suggest_wish
    jbsr hold_draft              | the take on offer stays within reach
    moveq #-1,d4
    jbsr store_take
    cmpi.b #KEEPER_OFFER,keeper_state
    jeq 2f
    cmpi.b #DRAFT,play_pattern
    jeq 2f
    move.w song_place,keeper_place
2:  move.w keeper_place,d0      | places may have gone since the last take
    cmp.w song_length,d0
    jcs 21f
    move.w song_length,d0
    subq.w #1,d0
    move.w d0,keeper_place
21: jbsr sides_of                | d0 = place
    move.b d1,draft_source
    move.b d2,keeper_next
    lea ways_at,a0              | another wish, or other sides: every idea is fresh again
    move.b keeper_context+K_BRIEF,d0
    cmp.b (a0),d0
    jne 22f
    cmp.b 1(a0),d1
    jne 22f
    cmp.b 2(a0),d2
    jeq 23f
22: jbsr fresh_ways
23: move.b keeper_context+K_BRIEF,ways_at
    move.b draft_source,ways_at+1
    move.b keeper_next,ways_at+2
    move.b next_take,d0
    add.b ideas_skipped,d0
    move.b d0,keeper_context+K_TAKE
    clr.b tried_again
    move.b next_take,card_take
    move.b keeper_context+K_BRIEF,card_brief
    move.b keeper_context+K_HELD,card_held
    move.l #patterns+DRAFT*PATTERN_BYTES,draft_at
    jbsr listen
    jbsr what_is_missing         | said plainly, and before anything is touched
    jeq 24f
    tst.b wish_chosen            | our own suggestion must not end in a refusal
    jne 231f
    cmpi.b #W_BREAK,keeper_context+K_BRIEF
    jeq 231f
    move.b #W_BREAK,keeper_context+K_BRIEF
    st panel_dirty
    jra 22b
231: move.l a0,-(sp)
    jbsr restore_draft
    st panel_dirty
    movea.l (sp)+,a0
    jra say
24: addq.b #1,next_take
    cmpi.b #99,next_take
    jcs 25f
    clr.b next_take
25: addq.w #1,take_serial
    jne 26f
    addq.w #1,take_serial
26: move.w take_serial,card_serial
start_take:
    clr.l card_learned
    clr.w steps_count
    lea keeper_context,a0
    clr.b K_STEP(a0)
    clr.b K_LAST(a0)
    clr.b K_STRAY(a0)
    clr.b K_CLASH(a0)
    clr.b K_CALLS(a0)
    clr.b K_MENDED(a0)
    clr.b mended_out
    clr.b left_alone
    clr.b ideas_heard
    st hear_at
    clr.l tools_used
    clr.w keeper_cells
    lea used_shapes,a1
    moveq #TOOLS-1,d0
27: clr.b (a1)+
    dbra d0,27b
    | the draft starts with only what you hold
    moveq #DRAFT,d0
    jbsr wipe_pattern
    jbsr copy_held
    jbsr form_for_held
    move.b #KEEPER_WORKING,keeper_state
    move.w #12,keeper_wait
    st panel_dirty
    jbsr log_clear
    jra log_heard

| d0 = place. d1 = the pattern there, d2 = the one after it, round at the end. Keeps d0.
sides_of:
    move.l a0,-(sp)
    lea song_order,a0
    moveq #0,d1
    moveq #0,d2
    move.b (a0,d0.w),d1
    move.w d0,-(sp)
    addq.w #1,d0
    cmp.w song_length,d0
    jcs 1f
    moveq #0,d0
1:  move.b (a0,d0.w),d2
    move.w (sp)+,d0
    movea.l (sp)+,a0
    rts

| The ideas already used count against themselves only while the question stays the same.
fresh_ways:
    move.l a0,-(sp)
    clr.b next_take
    clr.b ideas_skipped
    lea take_sums,a0
    moveq #SUMS-1,d0
2:  clr.l (a0)+
    dbra d0,2b
    lea ways_used,a0
    moveq #TOOLS-1,d0
1:  clr.l (a0)+
    dbra d0,1b
    movea.l (sp)+,a0
    rts

| d0 = pattern. d0 = bit n for each role n that has a note in it, as in K_HAVE.
pattern_roles:
    movem.l d1-d3/d6-d7/a0,-(sp)
    move.w d0,d6
    moveq #0,d3
    moveq #3,d7
1:  move.w d6,d0
    jbsr voice_role_in
    bset d0,d3
    dbra d7,1b
    andi.w #HAS_DRUMS+HAS_BASS+HAS_CHORDS+HAS_TUNE,d3
    move.w d3,d0
    movem.l (sp)+,d1-d3/d6-d7/a0
    rts

| Until a hand has picked a wish, the one that suits what is there stands on the panel. It looks
| at the two sides of this place, and only when no draft is on offer.
suggest_wish:
    tst.b wish_chosen
    jne 9f
    tst.b keeper_state
    jne 9f
    movem.l d0-d3,-(sp)
    move.w song_place,d0
    jbsr sides_of
    move.w d1,d0
    jbsr pattern_roles
    move.w d0,d3
    move.w d2,d0
    jbsr pattern_roles
    or.w d0,d3
    moveq #W_BREAK,d2           | only a beat, or a whole song
    move.w d3,d0
    andi.w #HAS_BASS+HAS_CHORDS+HAS_TUNE,d0
    jeq 1f
    moveq #W_BAND,d2            | notes, and no bass under them
    btst #ROLE_BASS,d3
    jeq 2f
    moveq #W_ANSWER,d2          | a bass that nobody has answered yet
    btst #ROLE_LEAD,d3
    jeq 2f
    moveq #W_BAND,d2            | a bass and a tune, and nobody else
    move.w d3,d0
    andi.w #HAS_DRUMS+HAS_CHORDS,d0
    jeq 2f
    moveq #W_BREAK,d2
    jra 2f
1:  tst.w d3
    jne 2f
    moveq #W_BAND,d2            | an empty sheet
2:  cmp.b keeper_context+K_BRIEF,d2
    jeq 3f
    move.b d2,keeper_context+K_BRIEF
    st panel_dirty
3:  movem.l (sp)+,d0-d3
9:  rts

| After listen. Z set when this wish has what it needs, else a0 = what is missing.
what_is_missing:
    moveq #0,d0
    move.b sides_have,d0
    lea n_blank,a0
    tst.b d0
    jeq 8f
    moveq #0,d1
    move.b keeper_context+K_BRIEF,d1
    jeq 1f
    subq.w #W_LIFT,d1
    jeq 2f
    subq.w #W_TURN-W_LIFT,d1
    jeq 3f
    subq.w #W_BAND-W_TURN,d1
    jeq 4f
    jra 7f                      | anything can be broken down
1:  lea n_no_bass,a0
    btst #ROLE_BASS,keeper_context+K_HAVE
    jeq 8f
    jra 5f
2:  lea n_no_lift,a0
    moveq #HAS_BASS+HAS_CHORDS+HAS_TUNE,d0
    and.b keeper_context+K_HAVE,d0
    jeq 8f
5:  lea n_no_room,a0
    tst.b voice_for+ROLE_LEAD
    jmi 8f
    jra 7f
3:  lea n_no_tune,a0
    btst #ROLE_LEAD,keeper_context+K_HAVE
    jeq 8f
    jra 7f
4:  lea n_no_notes,a0
    andi.w #HAS_BASS+HAS_CHORDS+HAS_TUNE,d0
    jeq 8f
    lea n_band_here,a0
    move.b keeper_context+K_HAVE,d0
    andi.w #HAS_DRUMS+HAS_BASS+HAS_CHORDS,d0
    cmpi.w #HAS_DRUMS+HAS_BASS+HAS_CHORDS,d0
    jeq 8f
7:  moveq #0,d0
    rts
8:  moveq #1,d0
    rts

keeper_cancel:
    cmpi.b #KEEPER_WORKING,keeper_state
    jne 9f
    lea n_stopped,a0
give_up:                        | a0 = words: everything is as it was before the question
    move.l a0,-(sp)
    jbsr restore_draft
    jbsr draft_follows
    st status_dirty
    st panel_dirty
    movea.l (sp)+,a0
    cmpi.b #KEEPER_OFFER,keeper_state
    jne say
    cmpa.l #n_stopped,a0        | a reason of its own is worth more than that
    jne say
    lea n_stopped_offer,a0
    jra say
9:  rts

| The draft or its card was replaced from the journal or from the takes: the view, the music, the
| bridge in the picture and the two lines of steps follow. Z set when nothing is on offer.
draft_follows:
    cmpi.w #PANEL_STEPS,panel   | the list of steps was about the draft before this
    jne 0f
    move.w #PANEL_KEEPER,panel
    move.w #8,panel_row
0:
    cmpi.b #KEEPER_OFFER,keeper_state
    jeq 3f
    cmpi.b #PLAY_PLACE,playing
    jne 1f
    jbsr play_stop
1:  cmpi.b #DRAFT,play_pattern
    jne 2f
    sf switch_wanted
    jbsr pattern_of_place
2:  jbsr span_for_song
    jra 5f
3:  tst.b playing
    jne 4f
    move.b #DRAFT,play_pattern
4:  moveq #9,d0
    jbsr show_span
5:  st view_pattern
    st status_dirty
    st panel_dirty
    jra draw_log
pattern_of_place:               | the pattern at this place of the song comes into view
    move.w song_place,d0
    lea song_order,a0
    move.b (a0,d0.w),play_pattern
    rts

back_to_a:
    sf switch_wanted
    cmpi.b #PLAY_PLACE,playing
    jne 1f
    jbsr play_stop
1:  move.b draft_source,play_pattern
    move.w keeper_place,song_place
    st view_pattern
    rts

| While A, the draft and B take turns, the place in the song is the one you hear. The draft counts
| as part of A's.
place_of_step:
    move.w d0,-(sp)
    move.w keeper_place,d0
    cmpi.b #2,place_step
    jcs 1f
    addq.w #1,d0
    cmp.w song_length,d0
    jcs 1f
    moveq #0,d0
1:  move.w d0,song_place
    move.w (sp)+,d0
    rts

keeper_drop:
    cmpi.b #KEEPER_OFFER,keeper_state
    jne no_draft
    jbsr hold_draft
    moveq #-1,d4
    jbsr store_take
    clr.b keeper_state
    jbsr learn
    moveq #STEP_DROP,d0
    jbsr close_draft
    jbsr back_to_a
    jbsr draft_follows
    lea n_dropped,a0
    jra say
no_draft:
    lea n_busy,a0
    cmpi.b #KEEPER_WORKING,keeper_state
    jeq say
    lea n_no_draft,a0
    jra say

keeper_keep:
    cmpi.b #KEEPER_OFFER,keeper_state
    jne no_draft
    jbsr free_pattern
    tst.w d0
    jmi say_full
    lea m_long,a0
    cmpi.w #64,song_length
    jcc say
    jbsr hold_draft
    moveq #-1,d4
    jbsr store_take
    move.w keeper_place,d1
    cmp.w song_length,d1
    jcs 1f
    move.w song_length,d1
    subq.w #1,d1
    move.w d1,keeper_place
1:  move.w d1,song_place
    moveq #STEP_KEEP,d0
    jbsr snap_song
    jbsr new_pattern
    moveq #DRAFT,d1
    jbsr copy_pattern
    lea song_header+H_KEPT,a0
    move.b #1,(a0,d0.w)
    jbsr insert_pattern
    jbsr close_step
    clr.b keeper_state
    jbsr push_draft              | the same step: one CTRL Z brings the offer back too
    addq.w #1,memory_kept
    jbsr draft_follows
    jbsr kept_words
    jra say
| a0 = where the bridge at this place of the song has gone.
kept_words:
    lea n_kept,a0
    move.w song_place,d0
    addq.w #1,d0
    cmp.w song_length,d0
    jcs 1f
    lea n_kept_end,a0
1:  rts

unkeep:                         | the bridge goes out again; another disk never counted it
    move.b step_head+S_TASTES,d0
    cmp.b tastes_of,d0
    jne 9f
    tst.w memory_kept
    jeq 9f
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
.equ BRIEF, card_brief-draft_card
.equ WAYS, used_shapes-draft_card

| The take kept aside by hold_draft goes to its own slot if it has one, else to slot d4, or when
| d4 is minus to an empty one or that of the oldest.
store_take:
    cmpi.b #KEEPER_OFFER,card_before
    jne 9f
    movem.l d0-d5/a0-a1,-(sp)
    moveq #-1,d3                | lowest serial so far; an empty slot has 0
    moveq #0,d1
1:  jbsr take_card
    move.w SERIAL(a1),d2
    cmp.w card_before+SERIAL,d2
    jeq 3f
    cmp.w d3,d2
    jcc 2f
    move.w d2,d3
    move.w d1,d5
2:  addq.w #1,d1
    cmpi.w #TAKES_KEPT,d1
    jne 1b
    move.w d4,d1
    jpl 3f
    move.w d5,d1
3:  jbsr take_card
    lea card_before,a0
    jbsr copy_card
    moveq #EARLIER,d0
    add.w d1,d0
    moveq #BEFORE,d1
    jbsr copy_pattern
    movem.l (sp)+,d0-d5/a0-a1
9:  rts

| d0 = how many other takes can be called back, d1 = how many of them came before this one.
count_takes:
    movem.l d2-d4/a1,-(sp)
    moveq #0,d3
    moveq #0,d4
    moveq #TAKES_KEPT-1,d1
1:  jbsr take_card
    move.w SERIAL(a1),d2
    jeq 2f
    cmpi.b #KEEPER_OFFER,keeper_state
    jne 11f
    cmp.w card_serial,d2
    jeq 2f
    jcc 11f
    addq.w #1,d4
11: addq.w #1,d3
2:  dbra d1,1b
    move.w d3,d0
    move.w d4,d1
    movem.l (sp)+,d2-d4/a1
    rts

| d6 = -1 for the take before this one, 1 for the one after it.
recall_take:
    lea n_busy,a0
    cmpi.b #KEEPER_WORKING,keeper_state
    jeq say
    move.w #0xffff,d2           | with nothing on offer, back from the newest
    cmpi.b #KEEPER_OFFER,keeper_state
    jne 1f
    move.w card_serial,d2
1:  moveq #-1,d4                | the slot found
    moveq #0,d1
2:  jbsr take_card
    move.w SERIAL(a1),d0
    jeq 5f
    cmp.w d2,d0
    jeq 5f
    tst.w d6
    jpl 3f
    cmp.w d2,d0
    jcc 5f                      | the highest below
    tst.w d4
    jmi 4f
    cmp.w d3,d0
    jcs 5f
    jra 4f
3:  cmp.w d2,d0                 | the lowest above
    jcs 5f
    tst.w d4
    jmi 4f
    cmp.w d3,d0
    jcc 5f
4:  move.w d0,d3
    move.w d1,d4
5:  addq.w #1,d1
    cmpi.w #TAKES_KEPT,d1
    jne 2b
    lea n_first_take,a0
    tst.w d6
    jmi 6f
    lea n_last_take,a0
6:  tst.w d4
    jmi say
    jbsr hold_draft
    move.w d4,d1
    jbsr take_card
    movea.l a1,a0
    lea draft_card,a1
    jbsr copy_card
    moveq #EARLIER,d1
    add.w d4,d1
    moveq #DRAFT,d0
    jbsr copy_pattern
    move.b #KEEPER_OFFER,keeper_state
    clr.l card_learned
    jbsr store_take              | and the other one takes its place
    moveq #STEP_TAKE,d0
    jbsr close_draft
    jbsr draft_follows
    jbsr redraw_pattern
    jra take_words

| Everything that letting go has taught, gone.
keeper_forget:
    lea memory_tastes,a0
    moveq #TOOLS-1,d0
    moveq #0,d1
1:  or.l (a0),d1
    clr.l (a0)+
    dbra d0,1b
    lea n_no_tastes,a0
    or.w memory_let_go,d1
    tst.l d1
    jeq say
    clr.w memory_let_go
    st panel_dirty
    lea n_forgot,a0
    jra say

| A and the draft change places on the next bar line, without a gap.
key_switch:
    cmpi.b #KEEPER_OFFER,keeper_state
    jne no_draft
    move.w keeper_place,song_place | both sides of this switch belong to A's place
    moveq #DRAFT,d0
    cmpi.b #DRAFT,play_pattern
    jne 1f
    move.b draft_source,d0
1:  tst.b playing
    jeq 3f
    cmpi.b #PLAY_LOOP,playing
    jeq 2f
    move.b #PLAY_LOOP,playing
2:  move.b d0,switch_to
    st switch_wanted
    st panel_dirty
    lea k_next_bar,a0
    jbsr say
    st said_switch
    rts
3:  move.b d0,play_pattern
    st panel_dirty
    st status_dirty
    lea n_show_a,a0
    cmpi.b #DRAFT,d0
    jne say
    lea n_show_draft,a0
    jra say

key_context:
    cmpi.b #KEEPER_OFFER,keeper_state
    jne no_draft
    move.b draft_source,place_list
    move.b #DRAFT,place_list+1
    move.b keeper_next,place_list+2
    clr.b place_step
    move.b draft_source,play_pattern
    jbsr place_of_step
    moveq #PLAY_PLACE,d0
    moveq #32,d1                | from half way through A
    jbsr play_start
    st panel_dirty
    lea n_context,a0
    jra say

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
    jeq 2f
    cmpi.b #-4,-1(a0,d1.w)
    jle 2f
    subq.b #1,-1(a0,d1.w)
    bset d2,d3
2:  addq.l #4,a0
    addq.w #1,d2
    cmpi.w #TOOLS,d2
    jne 1b
    move.l d3,card_learned
    addq.w #1,memory_let_go
    movem.l (sp)+,d2-d3
    rts
| The verdict is taken back. d5 = card_learned as it was. What another disk taught, or what was
| forgotten on purpose since then, stays as it is.
unlearn:
    move.b step_head+S_TASTES,d0
    cmp.b tastes_of,d0
    jne 9f
    tst.w memory_let_go
    jeq 9f
    subq.w #1,memory_let_go
    lea memory_tastes,a0
    lea used_shapes,a1
    moveq #0,d2
1:  moveq #0,d1
    move.b (a1)+,d1
    jeq 2f
    btst d2,d5
    jeq 2f
    tst.b -1(a0,d1.w)
    jpl 2f
    addq.b #1,-1(a0,d1.w)
2:  addq.l #4,a0
    addq.w #1,d2
    cmpi.w #TOOLS,d2
    jne 1b
9:  rts

| ---- The loop ----
| One step at a time, on the beat when music plays, so you can follow it.
keeper_step:
    cmpi.b #KEEPER_WORKING,keeper_state
    jne 9f
    tst.b hear_at               | listening to its own ideas, one a frame
    jpl hear_one
    tst.w keeper_wait
    jeq 1f
    subq.w #1,keeper_wait
9:  rts
1:  tst.b playing
    jeq 2f
    move.w play_row,d0
    andi.w #3,d0
    jne 9b
2:  move.w #10,keeper_wait
    | The policy sees a copy of what you let go, and nothing it could damage. What earlier takes of
    | this same question used counts against it too, for as long as the question stays the same.
    lea memory_tastes,a0
    lea ways_used,a1
    lea keeper_context+K_LIKES,a2
    moveq #TOOLS*4-1,d0
3:  move.b (a0)+,d1
    sub.b (a1)+,d1
    move.b d1,(a2)+
    dbra d0,3b
    lea keeper_context,a0
    movea.l policy_entry,a1
    movem.l d2-d7/a3-a6,-(sp)
    jsr (a1)
    movem.l (sp)+,d2-d7/a3-a6
    | check the answer before anything happens
    cmpi.w #TOOLS,d0
    jcc refuse
    tst.w d0
    jeq keeper_done
    lea keeper_context,a4
    cmpi.b #K_BUDGET,K_CALLS(a4)
    jcc keeper_done
    addq.b #1,K_CALLS(a4)
    andi.w #3,d1
    move.w d1,tool_shape
    jbsr tool_fresh
    move.w d0,d7                | tool
    cmpi.w #T_MEND_KEY,d7
    jeq 4f
    cmpi.w #T_MEND_CLASH,d7
    jeq 4f
    cmpi.w #T_BACK,d7
    jeq 4f
    addq.b #1,K_STEP(a4)        | mending does not use up the plan
    move.b mended_out,K_MENDED(a4) | and each new step may be mended afresh
4:  move.b d7,K_LAST(a4)
    cmpi.w #T_HEAR,d7
    jne 41f
    lea n_none_good,a0          | it has heard them, and wants none of them
    tst.b ideas_heard
    jne give_up
    jra hear_start
41: | a held voice
    jbsr tool_voice
    jmi 5f
    btst d0,K_HELD(a4)
    jeq 5f
    moveq #R_HELD,d0
    jra log_tool
5:  cmpi.w #T_BACK,d7
    jeq 6f
    moveq #BACKUP,d0
    moveq #DRAFT,d1
    jbsr copy_pattern
6:  move.w d7,d0
    add.w d0,d0
    lea tool_table(pc),a0
    adda.w (a0,d0.w),a0
    move.w d7,-(sp)
    jsr (a0)
    move.w (sp)+,d7
    move.w cells_written,d0
    jeq 61f
    move.l tools_used,d1
    bset d7,d1
    move.l d1,tools_used
    lea used_shapes,a0
    move.w tool_shape,d1
    addq.w #1,d1
    move.b d1,(a0,d7.w)
    jra 7f
61: cmpi.w #T_MEND_CLASH,d7     | a rub that cannot be mended is not tried again in this draft
    jne 7f
    move.b #2,mended_out
7:  move.w d7,-(sp)
    jbsr observe
    move.w (sp)+,d7
    jbsr redraw_pattern
    st panel_dirty
    | the bridge grows with the draft
    moveq #0,d0
    move.b keeper_context+K_STEP,d0
    addq.w #1,d0
    cmpi.w #9,d0
    jls 8f
    moveq #9,d0
8:  jbsr show_span
    moveq #0,d0
    tst.w cells_written
    jne log_tool
    move.b tool_reason,d0
    jne log_tool
    tst.b left_alone            | that it looked and changed nothing is worth saying once
    jne 9f
    st left_alone
    moveq #R_NEEDLESS,d0
    jra log_tool
9:  rts
refuse:
    lea n_unknown,a0
    jra give_up

tool_roles: .byte 0,1,2,2,3,4,4,0,1,2,4,0,0,0,1,4,4,2,0,1,4,4,3,0
    .balign 2

| d7 = tool. d0 = the voice it writes, or minus when it works on several.
tool_voice:
    lea tool_roles(pc),a0
    moveq #0,d0
    move.b (a0,d7.w),d0
    jeq 1f
    lea voice_for,a0
    move.b (a0,d0.w),d0
    ext.w d0
    rts
1:  moveq #-1,d0
    rts

keeper_done:
    lea n_empty,a0
    tst.w keeper_cells
    jeq give_up
    | So that the next take goes another way. The plain lists move on by themselves, one against
    | the other; only the tools that were weighed need to know what has had its turn.
    lea used_shapes,a0
    lea ways_used,a1
    move.l #WEIGHED_TOOLS,d2
    moveq #TOOLS-1,d0
0:  moveq #0,d1
    move.b (a0)+,d1
    lsr.l #1,d2
    jcc 6f
    tst.b d1
    jeq 6f
    cmpi.b #100,-1(a1,d1.w)
    jcc 6f
    addq.b #1,-1(a1,d1.w)
6:  addq.l #4,a1
    dbra d0,0b
    jbsr came_before            | the same bridge twice helps nobody: go on with the next ideas
    sne new_take
    jne 7f
    cmpi.b #5,tried_again
    jcc 7f
    addq.b #1,tried_again
    addq.b #1,ideas_skipped
    addq.b #1,keeper_context+K_TAKE
    jbsr listen                 | some tools claim a voice for the rest of a take
    jra start_take
7:  move.b #KEEPER_OFFER,keeper_state
    moveq #STEP_TAKE,d0
    jbsr close_draft
    moveq #9,d0
    jbsr show_span
    st panel_dirty
1:  tst.b playing
    jne 2f
    move.b #DRAFT,play_pattern
    st status_dirty
2:  jbsr draw_panel              | the panel first, so it never disagrees with the words
    sf panel_dirty
    lea n_ready,a0
    tst.b new_take
    jne 21f
    lea n_no_more,a0
21: jbsr say
    tst.b playing
    jeq 3f
    cmpi.b #PLAY_PLACE,playing
    jeq 3f
    move.b #PLAY_LOOP,playing
    move.b #DRAFT,switch_to     | you hear it at the next bar line
    st switch_wanted
3:  rts

| Z set when the draft is the same as one of the last takes of this question. If not, it is the
| newest of them from now on.
.equ SUMS, 8
came_before:
    lea patterns+DRAFT*PATTERN_BYTES,a0
    moveq #1,d1
    move.w #PATTERN_BYTES/4-1,d0
1:  rol.l #1,d1
    add.l (a0)+,d1
    dbra d0,1b
    lea take_sums,a0
    moveq #SUMS-1,d0
2:  cmp.l (a0)+,d1
    dbeq d0,2b
    jeq 9f
    lea take_sums+SUMS*4,a0
    moveq #SUMS-2,d0
3:  move.l -8(a0),-(a0)
    dbra d0,3b
    move.l d1,-(a0)
    moveq #1,d0
9:  rts

| Is there a finished bridge in this song?
span_for_song:
    jbsr bridges_standing
    tst.w d0
    jeq show_span
    moveq #9,d0
    jra show_span
| d0 = how many kept bridges have a place in the song.
bridges_standing:
    movem.l d1-d3/a0-a1,-(sp)
    moveq #0,d0
    moveq #SONG_PATTERNS-1,d1
1:  lea song_header+H_KEPT,a0
    tst.b (a0,d1.w)
    jeq 3f
    lea song_order,a1
    move.w song_length,d2
    subq.w #1,d2
2:  cmp.b (a1)+,d1
    jeq 4f
    dbra d2,2b
3:  dbra d1,1b
    movem.l (sp)+,d1-d3/a0-a1
    rts
4:  addq.w #1,d0
    jra 3b

| ---- Listening ----
| Who plays what, and in which key.
listen:
    movem.l d2-d7/a2-a4,-(sp)
    lea voice_in_b,a3
    move.l #0xffffffff,(a3)
    move.b #0xff,4(a3)
    moveq #3,d7
1:  moveq #0,d0
    move.b keeper_next,d0
    jbsr voice_role_in
    move.b d7,(a3,d0.w)
    dbra d7,1b
    lea voice_in_a,a4
    move.l #0xffffffff,(a4)
    move.b #0xff,4(a4)
    moveq #0,d5                 | bit n: voice n has notes in A
    moveq #3,d7
2:  moveq #0,d0
    move.b draft_source,d0
    jbsr voice_role_in
    tst.w d0
    jeq 21f
    bset d7,d5
21: move.b d7,(a4,d0.w)
    dbra d7,2b
    move.b #0xff,(a3)
    move.b #0xff,(a4)
    | The draft uses A's layout where A has one, else B's where that voice is free, else the usual
    | seat, else any free one. Nobody is ever written over to make room.
    lea voice_for,a2
    move.l #0xffffffff,(a2)
    move.b #0xff,4(a2)
    move.w d5,d6                | voices taken
    moveq #1,d1
3:  move.b (a4,d1.w),(a2,d1.w)
    addq.w #1,d1
    cmpi.w #5,d1
    jne 3b
    cmpi.b #W_BAND,keeper_context+K_BRIEF
    jeq 30f
    cmpi.b #W_BREAK,keeper_context+K_BRIEF
    jeq 30f
    moveq #ROLE_LEAD,d1         | the other wishes live by their tune: it is seated first
    tst.b (a2,d1.w)
    jpl 30f
    move.b (a3,d1.w),d0
    jmi 301f
    bset d0,d6
    jeq 302f
301: jbsr free_seat
302: move.b d0,(a2,d1.w)
30: moveq #1,d1
31: tst.b (a2,d1.w)
    jpl 32f
    move.b (a3,d1.w),d0
    jmi 32f
    bset d0,d6
    jne 32f
    move.b d0,(a2,d1.w)
32: addq.w #1,d1
    cmpi.w #5,d1
    jne 31b
    moveq #1,d1
33: tst.b (a2,d1.w)
    jpl 36f
    jbsr free_seat
    move.b d0,(a2,d1.w)
36: addq.w #1,d1
    cmpi.w #5,d1
    jne 33b
    | a second voice with the same job stays as it was written
    clr.b fixed_voices
    cmpi.b #W_BAND,keeper_context+K_BRIEF
    jeq 38f                     | that wish keeps all of A anyway
    move.w d5,d0
    moveq #1,d1
37: move.b (a4,d1.w),d2
    jmi 371f
    bclr d2,d0
371: addq.w #1,d1
    cmpi.w #5,d1
    jne 37b
    move.b d0,fixed_voices
38: | What there is to work with. What you wrote has to be enough for a band; any other wish
    | may borrow from B. A part that has no voice to go to cannot be worked on.
    moveq #0,d0
    move.b draft_source,d0
    jbsr pattern_roles
    move.w d0,d2
    cmpi.b #W_BAND,keeper_context+K_BRIEF
    jeq 39f
    moveq #0,d0
    move.b keeper_next,d0
    jbsr pattern_roles
    or.w d0,d2
39: move.b d2,sides_have
    moveq #1,d1
391: tst.b (a2,d1.w)
    jpl 393f
    bclr d1,d2
    cmpi.b #W_BAND,keeper_context+K_BRIEF
    jne 393f
    bset d1,d2
393: addq.w #1,d1
    cmpi.w #5,d1
    jne 391b
    move.b d2,keeper_context+K_HAVE
    | weigh the pitch classes of both patterns
    jbsr weigh_nothing
    moveq #0,d0
    move.b draft_source,d0
    jbsr weigh_pattern
    moveq #0,d0
    move.b keeper_next,d0
    jbsr weigh_pattern
    jbsr best_key
    move.b d3,key_tonic
    move.b d4,key_minor
    move.w d5,d0
    jbsr build_scale
    movem.l (sp)+,d2-d7/a2-a4
    rts

| d1 = role, d6 = voices taken: d0 = its usual seat, or any other free one, or minus.
free_seat:
    move.w d1,d0
    subq.w #1,d0
    bset d0,d6
    jeq 2f
    moveq #0,d0
1:  bset d0,d6
    jeq 2f
    addq.w #1,d0
    cmpi.w #4,d0
    jne 1b
    moveq #-1,d0
2:  rts

weigh_nothing:
    lea pitch_weight,a0
    moveq #11,d0
5:  clr.w (a0)+
    dbra d0,5b
    rts
| From pitch_weight: d5 = the best of twelve sets of seven notes, d3 = its home, d4 = minor or not.
| Uses d0 to d7.
best_key:
    moveq #-1,d6                | best score
    moveq #0,d7                 | tonic tried
6:  moveq #0,d2
    moveq #6,d1
    lea major_steps(pc),a0
7:  move.b (a0)+,d0
    ext.w d0
    add.w d7,d0
    jbsr weight_at
    add.w d0,d2
    dbra d1,7b
    cmp.w d6,d2
    jlt 8f
    move.w d7,d0                | and of two that fit as well, the one whose home is heavier
    jbsr home_weight
    cmp.w d6,d2
    jgt 71f
    cmp.w d3,d0
    jle 8f
71: move.w d2,d6
    move.w d0,d3
    move.w d7,d5
8:  addq.w #1,d7
    cmpi.w #12,d7
    jne 6b
    | major, or the minor that shares its notes: whose home is heavier?
    move.w d5,d0
    jbsr weight_at
    move.w d0,d2
    move.w d5,d0
    addi.w #9,d0
    jbsr weight_at
    sf d4
    move.w d5,d3
    cmp.w d2,d0
    jls 9f
    st d4
    addi.w #9,d3
    cmpi.w #12,d3
    jcs 9f
    subi.w #12,d3
9:  rts
major_steps: .byte 0,2,4,5,7,9,11
    .balign 2
home_weight:                    | d0 = a major set: the weight of its home, major or minor
    move.w d1,-(sp)
    move.w d0,d1
    jbsr weight_at
    exg d0,d1
    addi.w #9,d0
    jbsr weight_at
    cmp.w d1,d0
    jcc 1f
    move.w d1,d0
1:  move.w (sp)+,d1
    rts
weight_at:                      | d0 = pitch class 0..23
    cmpi.w #12,d0
    jcs 1f
    subi.w #12,d0
1:  add.w d0,d0
    lea pitch_weight,a1
    move.w (a1,d0.w),d0
    rts

| d0 = pattern
weigh_pattern:
    movem.l d2-d7/a2,-(sp)
    jbsr pattern_cells
    lea pitch_weight,a2
    move.w #ROWS*4-1,d7
1:  moveq #0,d0
    moveq #0,d1
    move.b (a0)+,d0
    move.b (a0)+,d1
    addq.l #2,a0
    tst.w d0
    jeq 9f
    tst.w d1
    jeq 9f
    cmpi.w #NOTE_OFF,d0
    jcc 9f
    subq.w #1,d0
    divu #12,d0
    swap d0                     | pitch class
    move.w d1,d4                | instrument
    jbsr role_of
    cmpi.b #ROLE_DRUM,d1
    jeq 9f
    moveq #2,d3
    cmpi.b #ROLE_LEAD,d1
    jeq 2f
    moveq #3,d3
2:  move.w d0,d2
    add.w d2,d2
    add.w d3,(a2,d2.w)
    cmpi.b #ROLE_CHORD,d1
    jne 9f
    moveq #3,d2                 | chord samples carry a third and a fifth
    cmpi.w #9,d4
    jne 3f
    moveq #4,d2
3:  add.w d0,d2
    jbsr 4f
    move.w d0,d2
    addq.w #7,d2
    jbsr 4f
9:  dbra d7,1b
    movem.l (sp)+,d2-d7/a2
    rts
4:  cmpi.w #12,d2
    jcs 5f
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
    jeq 3f
    dbra d1,2b
    move.b d3,d0                | outside: remember the degree below, marked
    ori.b #0x80,d0
    move.b d0,(a3,d2.w)
    jra 4f
3:  addq.w #1,d3
    move.b d2,(a2,d3.w)
    move.b d3,(a3,d2.w)
4:  addq.w #1,d2
    cmpi.w #37,d2
    jne 1b
    move.b d3,scale_size
    move.b 1(a2),(a2)           | what lies under the lowest step goes up to it
    movem.l (sp)+,d2-d4/a2-a3
    rts

| ---- The only door into the draft ----
| d0 = row, d1 = voice, d2 = cell. Refuses held voices and anything out of range.
draft_put:
    movem.l d0-d3/a0,-(sp)
    cmpi.w #ROWS,d0
    jcc 9f
    cmpi.w #4,d1
    jcc 9f
    btst d1,keeper_context+K_HELD
    jne 9f
    btst d1,fixed_voices
    jne 9f
    move.l d2,d3
    rol.l #8,d3
    cmpi.b #NOTE_OFF,d3
    jhi 9f
    rol.l #8,d3
    cmpi.b #INSTRUMENTS,d3
    jhi 9f
    rol.l #8,d3
    cmpi.b #15,d3
    jhi 9f
    lsl.w #4,d0
    lsl.w #2,d1
    add.w d1,d0
    movea.l draft_at,a0
    cmp.l (a0,d0.w),d2
    jeq 9f
    move.l d2,(a0,d0.w)
    addq.w #1,cells_written
9:  movem.l (sp)+,d0-d3/a0
    rts

| d0 = pattern, d1 = voice: a0 = its first cell. Z set when the voice is missing (255).
voice_cells:
    cmpi.b #0xff,d1
    jeq 1f
    jbsr pattern_cells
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
    jeq 1f
    move.w d0,d1
    andi.w #255,d1
    jeq 1f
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
    jne 11f
    btst d7,fixed_voices
    jeq 3f
11: moveq #0,d0                 | held voices are laid down directly, before any tool
    move.b draft_source,d0
    move.w d7,d1
    jbsr voice_cells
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
    .word tool_reply-tool_table, tool_under-tool_table, tool_keep-tool_table, tool_pulse-tool_table
    .word tool_sing-tool_table, tool_rise-tool_table, tool_pad-tool_table, tool_none-tool_table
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
    moveq #0,d0                 | (a voice that is missing is 255, and that bit is never set)
    move.b voice_for+ROLE_CHORD,d0
    btst d0,keeper_context+K_HELD
    jne 1f
    move.b voice_for+ROLE_BASS,d0
    btst d0,keeper_context+K_HELD
    jne 1f
    tst.b fixed_voices
    jeq 2f
1:  move.b #FORM_HELD,draft_form
2:  rts

| d0 = a bar, d2 = role: a0 = its first cell. A side without such a voice lets the other
| answer. Z set when neither has it.
bar_source:
    movem.l d1/d3/a1,-(sp)
    move.w d0,d3
    jbsr 5f
    jne 1f
    bchg #2,d3
    st borrowed
    jbsr 5f
    jeq 9f
1:  move.b d3,real_bar
    moveq #0,d0
    move.b draft_source,d0
    btst #2,d3
    jeq 2f
    move.b keeper_next,d0
2:  jbsr pattern_cells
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
    jeq 6f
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
    jbsr draft_put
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
    jbsr bar_source
    jeq 2f
    jbsr copy_bar
2:  addi.w #16,d4
    cmpi.w #ROWS,d4
    jne 1b
    rts

tool_beat:
    lea beat_maps(pc),a2
    move.w tool_shape,d0
    lsl.w #2,d0
    adda.w d0,a2
    moveq #ROLE_DRUM,d2
    jra lay_bars

tool_harmony:
    cmpi.b #FORM_HELD,draft_form
    jeq 1f
    move.b tool_shape+1,draft_form
    jra 2f
1:  move.b #R_CHORDS,tool_reason
2:  moveq #0,d0
    jbsr form_bar
    moveq #ROLE_CHORD,d2
    jra lay_bars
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
    jra 1f
tool_answer:
    moveq #2,d7
1:  moveq #1,d6
2:  moveq #ROLE_BASS,d2
    move.w d7,d0
    jbsr form_bar
    moveq #0,d0
    move.b (a2),d0
    move.w d7,d4
    lsl.w #4,d4
    tst.w tool_shape
    jne 3f
    jbsr bar_source             | as written, and a rest is written too
    jeq 9f
    jbsr copy_bar
    jra 4f
3:  jbsr near_source            | the other ways need notes to work with
    jeq 9f
    jbsr bass_bar
4:  addq.w #1,d7
    dbra d6,2b
9:  rts
| a0 = the bar, d4 = first row, d7 = bar of the draft
bass_bar:
    movem.l d2-d7/a2-a4,-(sp)
    movea.l a0,a2               | pitches
    movea.l a0,a3               | rhythm
    cmpi.w #1,tool_shape
    jne 1f
    move.w d7,d0
    jbsr bar_source              | the same bar of A
    movea.l a0,a3
1:  moveq #0,d3                 | next pitch to take
    moveq #0,d5                 | row in the bar
2:  move.l (a3),d2
    jbsr pitched
    sne d6                      | a note is struck here
    move.w tool_shape,d1
    subq.w #1,d1
    jeq 3f
    subq.w #1,d1
    jeq 4f
    tst.b d6                    | leaps
    jeq 6f
    cmpi.w #8,d5
    jcs 6f
    addi.w #12,d0
    cmpi.w #24,d0
    jls 5f
    subi.w #24,d0
    jgt 5f
    addi.w #12,d0
    jra 5f
3:  tst.b d6                    | the rhythm of A with the notes of the chord's bar
    jeq 6f
    moveq #15,d7
31: move.w d3,d0
    lsl.w #4,d0
    move.l (a2,d0.w),d0
    rol.l #8,d0
    andi.w #255,d0
    addq.w #1,d3
    andi.w #15,d3
    tst.w d0
    jeq 32f
    cmpi.w #NOTE_OFF,d0
    jne 5f
32: dbra d7,31b
    jra 6f
4:  move.w d5,d1                | held: what stands on the two strong beats, nothing between
    andi.w #7,d1
    jne 41f
    clr.w d2
    tst.b d6
    jne 6f
    tst.w d5
    jne 41f
    jbsr first_note              | a bar that starts late still gets its root
    jra 6f
41: moveq #0,d2
    jra 6f
5:  jbsr set_note
6:  move.w d4,d0
    add.w d5,d0
    moveq #0,d1
    move.b voice_for+ROLE_BASS,d1
    jbsr draft_put
    lea 16(a3),a3
    addq.w #1,d5
    cmpi.w #16,d5
    jne 2b
    movem.l (sp)+,d2-d7/a2-a4
    rts
first_note:                     | a2 = bar: d2 = its first struck note, without its effect
    moveq #0,d1
1:  move.l (a2,d1.w),d2
    move.w d1,-(sp)
    jbsr pitched
    movem.w (sp)+,d1
    jne 2f
    addi.w #16,d1
    cmpi.w #256,d1
    jne 1b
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
    jcs 2f
    move.b 1(a2),d3
2:  and.w d4,d3
    jeq 4f
    moveq #0,d2
    move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_DRUM,d1
    jbsr draft_put
    tst.b 2(a2)
    jeq 4f
    move.w d4,d0
    move.b voice_for+ROLE_BASS,d1
    jbsr draft_put
4:  addq.w #1,d4
    cmpi.w #ROWS,d4
    jne 1b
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
    jeq 3f
    ori.l #0x19020c00,d2        | C-3, snare, set volume
    cmpi.w #1,tool_shape
    jne 3f
    andi.l #0x0000ffff,d2
    ori.l #0x1b010000,d2        | D-3, kick
3:  move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_DRUM,d1
    jbsr draft_put
    addq.w #1,d4
    cmpi.w #ROWS,d4
    jne 1b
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
    move.b #R_NO_WALK,tool_reason
    cmpi.b #0xff,voice_in_b+ROLE_BASS
    jeq tool_none
    moveq #ROLE_BASS,d2
    moveq #FROM_B,d0
    jbsr bar_source
    jeq tool_none
    moveq #ROWS-1,d4
1:  move.l (a0),d2
    jbsr pitched
    jne 2f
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
    jeq tool_none               | nothing fits: leave the bass alone
    move.w d0,d7
    mulu #3,d0
    lea walk_ways(pc),a2
    adda.w d0,a2
    moveq #0,d5
    move.b 2(a2),d5
    jbsr walk_fits
    jne 3b
    clr.b tool_reason
    move.w d7,tool_shape        | what was done is what is said
4:  muls d6,d5
    sub.w d5,d3
    clr.w d2                    | B's bass sound, no effect
    moveq #0,d4
    move.b (a2),d4
    moveq #0,d5                 | rows until the next step
5:  moveq #0,d7
    tst.w d5
    jne 6f
    move.b 1(a2),d5
    lea scale_notes,a0
    moveq #0,d0
    move.b (a0,d3.w),d0
    jbsr set_note
    move.l d2,d7
    add.w d6,d3
6:  subq.w #1,d5
    move.l d2,-(sp)
    move.l d7,d2
    move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_BASS,d1
    jbsr draft_put
    move.l (sp)+,d2
    addq.w #1,d4
    cmpi.w #ROWS,d4
    jne 5b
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
    jlt 8f
    cmp.b scale_size,d4
    jgt 8f
    moveq #0,d5
    move.b (a2),d5              | row
1:  lea scale_notes,a0
    moveq #0,d0
    move.b (a0,d4.w),d0
    jbsr chord_rub
    jne 8f
    add.w d6,d4
    moveq #0,d0
    move.b 1(a2),d0
    add.w d0,d5
    subq.w #1,d7
    jne 1b
    moveq #0,d0
    jra 9f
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
    cmpi.b #0xff,d1
    jeq 7f
    lsl.w #2,d1
    adda.w d1,a2
    lsr.w #4,d5
1:  move.l (a2),d2
    jbsr pitched
    jne 2f
    lea -16(a2),a2
    dbra d5,1b
    jra 7f                      | no chord yet
2:  sub.w d0,d4
    addi.w #48,d4
    ext.l d4
    divu #12,d4
    swap d4                     | half steps above the root
    swap d2
    lea rub_minor(pc),a0
    cmpi.b #9,d2                | the one major chord sound
    jne 3f
    lea rub_major(pc),a0
3:  tst.b (a0,d4.w)
    jra 9f
7:  moveq #0,d0
9:  movem.l (sp)+,d1-d6/a0-a2
    rts
rub_minor: .byte 0,1,1,0,1,0,1,0,1,0,0,1
rub_major: .byte 0,1,0,1,0,1,1,0,1,0,0,1
    .balign 2

| The wind takes the tune's place: for the last bar, or its second half.
tool_swell:
    moveq #48,d4
    btst #0,tool_shape+1
    jeq 1f
    moveq #56,d4
1:  move.l #0x090f0000,d2       | G#1, sea swell
2:  move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_LEAD,d1
    jbsr draft_put
    moveq #0,d2
    addq.w #1,d4
    cmpi.w #ROWS,d4
    jne 2b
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
    jbsr bar_source
    jeq 3f
    moveq #15,d5
2:  move.l (a0),d2
    move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_DRUM,d1
    jbsr draft_put
    addq.w #1,d4
    moveq #0,d2
    move.w d4,d0
    jbsr draft_put
    addq.w #1,d4
    lea 16(a0),a0
    dbra d5,2b
    jra 4f
3:  addi.w #32,d4
4:  cmpi.w #ROWS,d4
    jne 1b
    rts

tool_back:
    lea patterns+DRAFT*PATTERN_BYTES,a0
    lea patterns+BACKUP*PATTERN_BYTES,a1
    move.w #ROWS*4-1,d0
1:  move.l (a1)+,d1
    cmp.l (a0),d1
    jeq 2f
    move.l d1,(a0)
    addq.w #1,cells_written
2:  addq.l #4,a0
    dbra d0,1b
    rts

| Stray notes drop to the nearest step of the key below them, or rise to the lowest there is.
tool_mend_key:
    bset #0,keeper_context+K_MENDED
    lea patterns+DRAFT*PATTERN_BYTES,a2
    moveq #0,d4
1:  moveq #0,d3
2:  move.l (a2)+,d2
    jbsr pitched
    jeq 3f
    lea note_degree,a0
    move.b (a0,d0.w),d1
    jpl 3f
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
    jbsr draft_put
3:  addq.w #1,d3
    cmpi.w #4,d3
    jne 2b
    addq.w #1,d4
    cmpi.w #ROWS,d4
    jne 1b
    rts

| d2 = cell. d0 = its note, Z set unless a pitched sound is struck. Keeps d2.
pitched:
    move.l d2,d0
    swap d0
    move.w d0,d1
    andi.w #255,d1
    jeq 9f
    lsr.w #8,d0
    jeq 9f
    cmpi.w #NOTE_OFF,d0
    jeq 8f
    jbsr role_of
    cmpi.b #ROLE_DRUM,d1
    jeq 8f
    tst.w d0
9:  rts
8:  cmp.w d0,d0
    rts

| Walk the draft counting trouble. With clash_fix set, move the tune off each rub.
observe:
    sf clash_fix
    jbsr scan_draft
    lea keeper_context,a0
    move.b d6,K_STRAY(a0)
    move.b d7,K_CLASH(a0)
    | cells that differ from A
    moveq #0,d0
    move.b draft_source,d0
    jbsr pattern_cells
    lea patterns+DRAFT*PATTERN_BYTES,a1
    move.w #ROWS*4-1,d1
    moveq #0,d0
1:  cmpm.l (a0)+,(a1)+
    jeq 2f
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
    jbsr pitched
    jeq 5f
    | written by hand in A or B, a stray note is a choice; only judge open voices
    btst d3,keeper_context+K_HELD
    jne 3f
    btst d3,fixed_voices
    jne 3f
    lea note_degree,a0
    tst.b (a0,d0.w)
    jpl 3f
    addq.w #1,d6
3:  cmp.b voice_for+ROLE_BASS,d3
    jne 4f
    move.w d0,bass_now
4:  cmp.b voice_for+ROLE_LEAD,d3
    jne 5f
    move.w d0,lead_now
5:  addq.w #1,d3
    cmpi.w #4,d3
    jne 2b
    moveq #3,d0                 | judge on the beat, where it is heard
    and.w d4,d0
    jne 7f
    move.w bass_now,d0
    jeq 7f
    move.w lead_now,d1
    jeq 7f
    sub.w d0,d1
    addi.w #48,d1
    ext.l d1
    divu #12,d1
    swap d1
    cmpi.w #1,d1
    jeq 6f
    cmpi.w #11,d1
    jne 7f
6:  addq.w #1,d7
    tst.b clash_fix
    jeq 7f
    move.b voice_for+ROLE_LEAD,d1
    ext.w d1
    move.w d1,d0
    lsl.w #2,d0
    move.l -16(a2,d0.w),d2
    jbsr pitched
    jeq 7f                      | the rub is an old note still ringing: leave it
    lea note_degree,a0
    move.b (a0,d0.w),d0
    andi.w #127,d0
    jbsr step_aside
    jeq 7f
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
    jbsr draft_put
7:  addq.w #1,d4
    cmpi.w #ROWS,d4
    jne 1b
    rts

| A tune note rubs against the bass. d0 = its step of the key, d4 = row: d0 = the step beside it that
| it goes to. Down, unless only the one above is in the chord and leaves the bass alone. Z set when
| there is none.
step_aside:
    movem.l d1-d3/a0,-(sp)
    move.w d0,d2
    move.w d4,d0
    jbsr chord_at
    move.w d0,d3
    cmpi.w #ROLE_CHORD,d1
    jne 8f
    move.w d2,d1
    subq.w #1,d1
    jle 1f
    jbsr chord_tone
    jeq 8f
1:  move.w d2,d1
    addq.w #1,d1
    cmp.b scale_size,d1
    jhi 8f
    jbsr chord_tone
    jne 8f
    lea scale_notes,a0
    moveq #48,d0
    add.b (a0,d1.w),d0
    sub.w bass_now,d0
    ext.l d0
    divu #12,d0
    swap d0
    cmpi.w #1,d0
    jeq 8f
    cmpi.w #11,d0
    jeq 8f
    move.w d1,d0
    jra 9f
8:  move.w d2,d0
    subq.w #1,d0
9:  movem.l (sp)+,d1-d3/a0      | leaves the flags alone
    tst.w d0
    rts

| ---- What it says ----
log_clear:
    moveq #1,d4
1:  lea t_space,a0
    jbsr log_line
    dbra d4,1b
    rts
log_heard:
    jbsr line_start
    lea n_heard,a0
    jbsr add_text
    jbsr add_key
    lea n_brief,a0
    jbsr add_text
    moveq #0,d0
    move.b keeper_context+K_BRIEF,d0
    jbsr brief_name
    jbsr add_text
    clr.b (a2)+
    lea line_buffer,a0
    jra say
add_key:
    move.b key_minor,d4
    moveq #0,d3
    move.b key_tonic,d3
name_key:                       | d3 = home, d4 = minor
    move.w d3,d0
    jbsr add_class
    lea k_major,a0
    tst.b d4
    jeq add_text
    lea k_minor,a0
    jra add_text
add_class:                      | d0 = pitch class: its letter, without an octave
    mulu #3,d0
    lea note_names,a0
    adda.w d0,a0
    move.b (a0)+,(a2)+
    cmpi.b #'#',(a0)
    jne 1f
    move.b (a0),(a2)+
1:  rts

| A chord sound carries notes that nobody sees on the screen. d6 = note, sound = one of the three
| chord sounds, about to be written. Z clear, and a0 = words, when every note of this pattern fits
| a key and the chord brings one that fits none of the keys they share.
chord_strays:
    movem.l d1-d7/a2,-(sp)
    move.w sound,d1
    jbsr role_of
    cmpi.b #ROLE_CHORD,d1
    jne 8f
    jbsr weigh_nothing
    moveq #0,d0
    move.b play_pattern,d0
    jbsr weigh_pattern
    lea pitch_weight,a2
    moveq #0,d5                 | the notes that are there, a bit each
    moveq #0,d0
1:  tst.w (a2)+
    jeq 2f
    bset d0,d5
2:  addq.w #1,d0
    cmpi.w #12,d0
    jne 1b
    move.w #0x489,d7            | minor: root, third, fifth, seventh; the pad has a ninth on top
    cmpi.w #9,sound
    jne 3f
    move.w #0x895,d7
3:  move.w d6,d0
    subq.w #1,d0
    ext.l d0
    divu #12,d0
    swap d0
    move.w d7,d4
    jbsr turn_bits
    move.w d4,d7                | the notes of the chord
    moveq #0,d3                 | 1: some key holds what is there
    moveq #0,d2
4:  move.w #0xab5,d4            | the major set
    move.w d2,d0
    jbsr turn_bits
    not.w d4
    move.w d4,d0
    and.w d5,d0
    jne 5f
    moveq #1,d3
    and.w d7,d4
    jeq 8f                      | and the chord too
5:  addq.w #1,d2
    cmpi.w #12,d2
    jne 4b
    tst.w d3
    jeq 8f                      | there is no one key here anyway
    move.w d7,-(sp)
    jbsr best_key
    move.w (sp)+,d7
    move.w d4,d6                | minor
    move.w d5,d0
    move.w #0xab5,d4
    jbsr turn_bits
    not.w d4
    and.w d7,d4
    moveq #0,d2                 | the first note that is outside
6:  btst d2,d4
    jne 7f
    addq.w #1,d2
    cmpi.w #12,d2
    jne 6b
    jra 8f
7:  jbsr line_start
    lea m_chord_has,a0
    jbsr add_text
    move.w d2,d0
    jbsr add_class
    lea m_chord_in,a0
    jbsr add_text
    move.w d6,d4
    jbsr name_key
    lea m_chord_end,a0
    jbsr add_text
    clr.b (a2)+
    lea line_buffer,a0
    moveq #1,d0
    jra 9f
8:  moveq #0,d0
9:  movem.l (sp)+,d1-d7/a2
    rts
turn_bits:                      | d4 = twelve bits, moved up by d0, round the octave
    andi.l #0xfff,d4
    lsl.l d0,d4
    move.l d4,d0
    moveq #12,d1
    lsr.l d1,d0
    or.w d0,d4
    andi.w #0xfff,d4
    rts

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
.equ R_NO_WALK, 5
.equ R_PAST, 15                 | the bits for these; the two above say that a tune moved an octave
.equ SETTLED_AT, 12             | and the top four bits of the cells how many notes went to the chord
log_tool:
    tst.w d0
    jne 1f
    move.b tool_reason,d0
    jeq 0f
    cmpi.b #R_CHORDS,d0         | A's chords, or what there was instead of them
    jne 1f
0:  tst.b borrowed
    jeq 1f
    moveq #R_BORROWED,d0
1:  move.w steps_count,d1
    cmpi.w #K_BUDGET,d1
    jcc 9f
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
    move.w cells_written,d3
    jeq 11f
    or.b octave_moved,d0
11: move.b d0,(a0)+
    moveq #0,d2
    move.b settled,d2
    lsl.w #8,d2
    lsl.w #SETTLED_AT-8,d2
    or.w d2,d3
    move.w d3,(a0)
    cmpi.b #R_HELD,d0
    jne 2f
    clr.w (a0)
2:  move.w d1,d0
    jbsr step_line
    jra log_line
9:  rts

.equ LINE_FITS, 77              | a message begins at column 3 of 80
| d0 = number of a step on the card, from 0. a0 = it in words: name, what it did, and why.
step_line:
    movem.l d2-d4/a1,-(sp)
    jbsr step_start
    move.l (a1),d3              | tool and way, reason, cells
    move.w d3,d4
    swap d3
    moveq #R_PAST,d2
    and.b d3,d2
    lsl.w #2,d2
    lea step_reasons(pc),a1
    move.l (a1,d2.w),d2
1:  move.b (a0)+,(a2)+          | name, then a tab, then the musical reason
    jeq 4f
    cmpi.b #9,-1(a2)
    jne 1b
    move.b #32,-1(a2)
    move.b #32,(a2)+
    tst.l d2
    jeq 1b
    movea.l d2,a0
    jbsr add_text
    jra 41f
4:  subq.l #1,a2
41: tst.w d4                    | passed over: no cells to count
    jeq 5f
    lea n_lower,a0
    btst #6,d3
    jne 42f
    lea n_higher,a0
    tst.b d3
    jpl 43f
42: jbsr add_text
43: moveq #1,d2                 | both counts. What does not fit whole is left out, cells first
    move.l a2,-(sp)
44: movea.l (sp),a2
    tst.w d2
    jmi 48f
    jeq 46f
    move.w d4,d0
    andi.w #0x0fff,d0
    lea n_cells,a0
    move.w d3,d1                | it says for itself what it counts
    lsr.w #8,d1
    cmpi.w #T_HEAR*4,d1
    jeq 45f
    jbsr add_text
45: jbsr add_number
46: move.w d4,d0
    moveq #SETTLED_AT,d1
    lsr.w d1,d0
    jeq 47f
    move.w d0,-(sp)
    lea n_settled,a0
    jbsr add_text
    move.w (sp)+,d0
    jbsr add_number
47: subq.w #1,d2
    cmpa.l #line_buffer+LINE_FITS,a2
    jhi 44b
48: addq.l #4,sp
5:  clr.b (a2)+
    lea line_buffer,a0
    movem.l (sp)+,d2-d4/a1
    rts
step_reasons: .long 0, n_needless, n_held, n_borrowed, tw_held, n_no_walk
| Begin a line with the number of step d0. a0 = the words for its tool, a1 = its four bytes.
step_start:
    lea card_steps,a1
    add.w d0,d0
    add.w d0,d0
    adda.w d0,a1
    lsr.w #2,d0
    addq.w #1,d0
    jbsr line_start
    jbsr add_two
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
    jbsr log_clear
    cmpi.b #KEEPER_OFFER,keeper_state
    jne 9f
    move.w steps_count,d0
    subq.w #2,d0
    jmi 9f
    move.w d0,-(sp)
    jbsr step_line
    jbsr log_line
    move.w (sp)+,d0
    addq.w #1,d0
    jbsr step_line
    jra log_line
9:  rts

| The whole list, one step a row, for as long as the draft is there.
open_steps:
    lea n_busy,a0
    cmpi.b #KEEPER_WORKING,keeper_state
    jeq say
    cmpi.b #KEEPER_OFFER,keeper_state
    jne no_draft
    move.w #PANEL_STEPS,panel
    move.w #1,panel_row
    sf steps_top
    jbsr draw_panel
say_step:                       | the chosen row in full
    move.w panel_row,d0
    subq.w #1,d0
    add.b steps_top,d0
    jbsr step_line
    jra say
steps_key:                      | d2 = 1 down, -1 up; round at the ends
    moveq #0,d0
    move.b steps_top,d0
    add.w panel_row,d0
    subq.w #1,d0
    add.w d2,d0
    jpl 1f
    move.w steps_count,d0
    subq.w #1,d0
1:  cmp.w steps_count,d0
    jcs 2f
    moveq #0,d0
2:  moveq #0,d1                 | fifteen rows; the list moves up when there are more
    cmpi.w #15,d0
    jcs 3f
    move.w d0,d1
    subi.w #14,d1
3:  move.b d1,steps_top
    sub.w d1,d0
    addq.w #1,d0
    move.w d0,panel_row
    jbsr draw_panel
    jra say_step
close_steps:
    move.w #PANEL_KEEPER,panel
    move.w #7,panel_row
    lea t_space,a0
    jbsr say
    jra draw_panel
row_steps:
    lea p_steps,a0
    move.w d5,d0
    jne 1f
    jbsr add_text
    moveq #0,d0
    move.b card_take,d0
    addq.w #1,d0
    jra add_number
1:  subq.w #1,d0
    add.b steps_top,d0
    cmp.w steps_count,d0
    jcc 9f
    jbsr step_start
    subq.l #1,a2
    moveq #17,d1
2:  move.b (a0)+,d0
    cmpi.b #9,d0
    jeq 3f
    move.b d0,(a2)+
    subq.w #1,d1
    jne 2b
3:  move.b #32,(a2)+
    subq.w #1,d1
    jpl 3b
    move.w 2(a1),d0
    andi.w #0x0fff,d0
    jne add_number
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
    jra say_line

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
    cmpi.b #KEEPER_OFFER,keeper_state
    jne 1f
    lea k_take,a0
    jbsr add_text
    moveq #0,d0
    move.b card_take,d0
    addq.w #1,d0
    jbsr add_number
    lea k_shown,a0
    jbsr add_text
    jbsr count_takes
    move.w d1,d0
    addq.w #1,d0
    jbsr add_number
    lea k_shown_of,a0
    jbsr add_text
    jbsr count_takes
    addq.w #1,d0
    jbsr add_number
    jra 2f
1:  lea k_takes,a0
    jbsr add_text
    jbsr count_takes
    jbsr add_number
2:
    move.b #32,(a2)+
    move.b #103,(a2)+
    rts
kr_steps:
    lea k_steps,a0
    jra add_text
kr_title:
    lea p_keeper,a0
    jra add_text
kr_from:
    lea k_from,a0
    jbsr add_text
    move.w song_place,d0
    cmpi.b #KEEPER_IDLE,keeper_state
    jeq 1f
    move.w keeper_place,d0
1:  move.w d0,d2
    jra kr_place
kr_to:
    lea k_to,a0
    jbsr add_text
    move.w song_place,d0
    cmpi.b #KEEPER_IDLE,keeper_state
    jeq 1f
    move.w keeper_place,d0
1:  addq.w #1,d0
    cmp.w song_length,d0
    jcs 2f
    moveq #0,d0
2:  move.w d0,d2
kr_place:
    addq.w #1,d0
    jbsr add_two
    lea t_pattern,a0
    jbsr add_text
    lea song_order,a0
    moveq #0,d0
    move.b (a0,d2.w),d0
    jra add_two
kr_brief:
    move.b #102,(a2)+
    move.b #32,(a2)+
    moveq #0,d0
    move.b keeper_context+K_BRIEF,d0
    jbsr brief_name
    moveq #20,d1
    jbsr add_padded
    move.b #103,(a2)+
    rts
kr_hold:
    lea k_hold,a0
    jbsr add_text
    moveq #0,d2
1:  moveq #32,d0
    btst d2,keeper_context+K_HELD
    jeq 2f
    moveq #104,d0
2:  move.b d0,(a2)+
    move.b d2,d0
    addi.b #49,d0
    move.b d0,(a2)+
    move.b #32,(a2)+
    addq.w #1,d2
    cmpi.w #4,d2
    jne 1b
    rts
kr_ask:
    lea k_ask,a0
    move.b keeper_state,d0
    jeq add_text
    lea k_working,a0
    subq.b #1,d0
    jeq add_text
    lea k_another,a0
    jra add_text
kr_switch:
    lea k_switch,a0
    jra add_text
kr_context:
    lea k_context,a0
    jra add_text
kr_keep:
    lea k_keep,a0
    jra add_text
kr_undo:
    lea k_undo,a0
    jra add_text
kr_drop:
    lea k_drop,a0
    jra add_text
kr_forget:
    lea k_forget,a0
    jra add_text
| Which take is on offer, and which side is in your ears or, with the music off, in view.
kr_hearing:
    cmpi.b #KEEPER_OFFER,keeper_state
    jne kr_none
    lea k_take,a0
    jbsr add_text
    moveq #0,d0
    move.b card_take,d0
    addq.w #1,d0
    jbsr add_number
    lea k_hearing,a0
    tst.b playing
    jne 1f
    lea k_showing,a0
1:  jbsr add_text
    move.b play_pattern,d0
    lea k_the_draft,a0
    cmpi.b #DRAFT,d0
    jeq add_text
    lea k_the_a,a0
    cmp.b draft_source,d0
    jeq add_text
    lea k_the_b,a0
    cmp.b keeper_next,d0
    jeq add_text
    lea k_the_song,a0
    jra add_text
kr_memory:
    lea k_kept,a0
    jbsr add_text
    move.w memory_kept,d0
    jbsr add_number
    lea k_left,a0
    jbsr add_text
    move.w memory_let_go,d0
    jra add_number

    .balign 4
policy_entry: .long policy_choose
