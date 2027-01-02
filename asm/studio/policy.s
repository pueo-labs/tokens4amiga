| The keeper's judgement, and nothing else. These are authored rules in 68000 code. There is
| no trained model here. Anything that honours the same contract can take this file's place.
|
| policy_choose
|   in   a0 = keeper_context (read only)
|   out  d0 = one tool number from the catalog, or T_DONE; d1 = which of its four ways
|   may  use every register but the stack. Must not write memory. Returns within one frame.
|
| The caller checks the answer: an unknown tool, a held voice or a used-up budget is
| refused no matter what is returned here.

| The closed catalog
.equ T_DONE, 0
.equ T_BEAT, 1                  | drums for four bars
.equ T_CALL, 2                  | bass for bars 1 and 2
.equ T_ANSWER, 3                | bass for bars 3 and 4
.equ T_HARMONY, 4               | chords, and with them where each bar comes from
.equ T_TURN, 5                  | the tune mirrored, or backward, inside the key
.equ T_ECHO, 6                  | the tune answered softly
.equ T_THIN, 7                  | keep the strong beats
.equ T_FILL, 8                  | drum fill in the last half bar
.equ T_WALK, 9                  | step the bass toward B's first note
.equ T_SWELL, 10                | rising wind at the end
.equ T_MEND_KEY, 11             | pull stray notes into the key
.equ T_MEND_CLASH, 12           | move tune notes that rub against the bass
.equ T_BACK, 13                 | take back the last step
.equ T_HALF, 14                 | drums at half time
.equ T_CLIMB, 15                | one bar of tune, moved by steps of the key
.equ T_REPLY, 16                | the tune answers the bass line with its own notes
.equ TOOLS, 17

| The context
.equ K_BRIEF, 0                 | 0 answer, 1 break down, 2 lift, 3 turn over
.equ K_TAKE, 1                  | how many takes of this brief came before
.equ K_HELD, 2                  | bit n = voice n may not change
.equ K_STEP, 3                  | plan steps already taken or passed over
.equ K_LAST, 4                  | last tool used
.equ K_STRAY, 5                 | notes outside the key, as last observed
.equ K_CLASH, 6                 | tune notes a semitone from the bass on a beat
.equ K_CALLS, 7                 | tools used so far
.equ K_MENDED, 8                | bit 0 key mended, bit 1 clash mended
.equ K_LIKES, 16                | a signed byte for each tool and way: 0, down to -4 let go
.equ K_SIZE, 96
.equ K_BUDGET, 20               | most tools in one take

policy_choose:
    | 1. Trouble first. Mend once; if that did not help, take the step back.
    moveq #0,d1
    tst.b K_STRAY(a0)
    jeq 2f
    moveq #T_MEND_KEY,d0
    btst #0,K_MENDED(a0)
    jeq 9f
    moveq #T_BACK,d0
    rts
2:  tst.b K_CLASH(a0)
    jeq 3f
    btst #1,K_MENDED(a0)
    jne 3f                      | one rub that will not mend is colour, not error
    moveq #T_MEND_CLASH,d0
9:  rts
    | 2. The next part of the plan for this brief. Every take fills every part.
3:  moveq #0,d2
    move.b K_BRIEF(a0),d2
    andi.w #3,d2
    lsl.w #3,d2
    moveq #0,d3
    move.b K_STEP(a0),d3
    andi.w #7,d3
    add.w d3,d2
    moveq #0,d0
    move.b plans(pc,d2.w),d0
    jeq 9b
    lea parts,a1
    move.w d0,d2
    add.w d2,d2
    adda.w (a1,d2.w),a1
    | 3. Each take starts one further along the list of ideas for this part. Every eight takes
    |    some lists shift against the others, but never the tunes: in strict turns an idea that
    |    was just let go cannot come straight back. Each wish has lists of its own, in its own order,
    |    so the same take of two wishes never starts from the same idea.
    moveq #0,d4
    move.b K_TAKE(a0),d4
    moveq #0,d5
    move.b (a1)+,d5             | how many ideas
    moveq #0,d3
    move.b (a1)+,d3             | how far this list shifts
    move.w d4,d2
    lsr.w #3,d2
    mulu d3,d2
    add.w d2,d4
    divu d5,d4
    swap d4
    | 4. From there, the first of the ideas you have let go least often.
    move.w d5,d6
    subq.w #1,d6
    moveq #-128,d2
4:  moveq #0,d7
    move.b (a1,d4.w),d7
    move.b K_LIKES(a0,d7.w),d1
    cmp.b d2,d1
    jle 5f
    move.b d1,d2
    move.w d7,d0
5:  addq.w #1,d4
    cmp.w d5,d4
    jne 6f
    moveq #0,d4
6:  dbra d6,4b
    move.w d0,d1
    andi.w #3,d1
    lsr.w #2,d0
    rts

| Four wishes, four plans. What makes each one what it is called:
|   ANSWER THE BASS     the bass line is laid down first, and the tune is made from it
|   BREAK IT DOWN       half time and thinned out, the bass in long notes
|   LIFT INTO B         a climbing tune over a leaping bass, then the rise
|   TURN THE TUNE OVER  the tune comes first, upside down or backward, and the rest makes room
plans:
    .byte P_CHORDS_A,P_CALL_A,P_ANSWER_A,P_REPLY,P_BEAT_A,P_END_A,P_WALK_A,0
    .byte P_CHORDS_D,P_HALF_D,P_CALL_D,P_ANSWER_D,P_THIN_D,P_TUNE_D,P_WALK_D,0
    .byte P_BEAT_L,P_CHORDS_L,P_CALL_L,P_ANSWER_L,P_TUNE_L,P_RISE_L,P_WALK_L,0
    .byte P_CHORDS_T,P_TUNE_T,P_BEAT_T,P_CALL_T,P_ANSWER_T,P_END_T,0,0
| How many ideas, how far the list shifts, then each idea as tool times four plus its way.
parts:
    .word 0
.macro PART name
.equ P_\name, (.-parts)/2
    .word part_\name-parts
.endm
    PART CHORDS_A
    PART CALL_A
    PART ANSWER_A
    PART REPLY
    PART BEAT_A
    PART END_A
    PART WALK_A
    PART CHORDS_D
    PART HALF_D
    PART CALL_D
    PART ANSWER_D
    PART THIN_D
    PART TUNE_D
    PART WALK_D
    PART BEAT_L
    PART CHORDS_L
    PART CALL_L
    PART ANSWER_L
    PART TUNE_L
    PART RISE_L
    PART WALK_L
    PART CHORDS_T
    PART TUNE_T
    PART BEAT_T
    PART CALL_T
    PART ANSWER_T
    PART END_T
| Chords, call and answer are Latin squares: in any row, four wishes name four different ways.
part_CHORDS_A: .byte 4,1,T_HARMONY*4,T_HARMONY*4+3,T_HARMONY*4+1,T_HARMONY*4+2
part_CHORDS_D: .byte 4,1,T_HARMONY*4+3,T_HARMONY*4,T_HARMONY*4+2,T_HARMONY*4+1
part_CHORDS_L: .byte 4,1,T_HARMONY*4+1,T_HARMONY*4+2,T_HARMONY*4,T_HARMONY*4+3
part_CHORDS_T: .byte 4,1,T_HARMONY*4+2,T_HARMONY*4+1,T_HARMONY*4+3,T_HARMONY*4
part_CALL_A: .byte 3,0,T_CALL*4,T_CALL*4+3,T_CALL*4+1
part_CALL_D: .byte 2,0,T_CALL*4+2,T_CALL*4
part_CALL_L: .byte 3,0,T_CALL*4+3,T_CALL*4+1,T_CALL*4+2
part_CALL_T: .byte 3,0,T_CALL*4+1,T_CALL*4+2,T_CALL*4+3
part_ANSWER_A: .byte 3,0,T_ANSWER*4+3,T_ANSWER*4+1,T_ANSWER*4
part_ANSWER_D: .byte 3,0,T_ANSWER*4+2,T_ANSWER*4+1,T_ANSWER*4
part_ANSWER_L: .byte 3,0,T_ANSWER*4+1,T_ANSWER*4+3,T_ANSWER*4+2
part_ANSWER_T: .byte 3,0,T_ANSWER*4+2,T_ANSWER*4,T_ANSWER*4+1
part_REPLY: .byte 4,0,T_REPLY*4,T_REPLY*4+1,T_REPLY*4+2,T_REPLY*4+3
part_TUNE_D: .byte 7,0,T_ECHO*4,T_CLIMB*4+1,T_ECHO*4+3,T_ECHO*4+2,T_CLIMB*4+3,T_ECHO*4+1,T_CLIMB*4
part_TUNE_L: .byte 7,0,T_CLIMB*4,T_CLIMB*4+2,T_ECHO*4+2,T_CLIMB*4+3,T_ECHO*4,T_CLIMB*4+1,T_ECHO*4+3
part_TUNE_T: .byte 4,0,T_TURN*4,T_TURN*4+2,T_TURN*4+1,T_TURN*4+3
part_BEAT_A: .byte 4,2,T_BEAT*4,T_BEAT*4+2,T_BEAT*4+1,T_BEAT*4+3
part_BEAT_L: .byte 4,2,T_BEAT*4+2,T_BEAT*4+3,T_BEAT*4,T_BEAT*4+1
part_BEAT_T: .byte 5,0,T_HALF*4+3,T_BEAT*4+1,T_HALF*4,T_BEAT*4+2,T_HALF*4+1
part_HALF_D: .byte 4,2,T_HALF*4,T_HALF*4+1,T_HALF*4+2,T_HALF*4+3
part_THIN_D: .byte 4,0,T_THIN*4,T_THIN*4+1,T_THIN*4+2,T_THIN*4+3
part_END_A: .byte 5,0,T_FILL*4+2,T_FILL*4+3,T_SWELL*4+1,T_FILL*4,T_FILL*4+1
part_END_T: .byte 4,0,T_FILL*4+3,T_FILL*4+1,T_FILL*4,T_FILL*4+2
part_RISE_L: .byte 4,0,T_SWELL*4,T_FILL*4,T_SWELL*4+1,T_FILL*4+2
part_WALK_A: .byte 4,3,T_WALK*4+1,T_WALK*4+2,T_WALK*4,T_WALK*4+3
part_WALK_D: .byte 4,3,T_WALK*4+2,T_WALK*4+3,T_WALK*4+1,T_WALK*4
part_WALK_L: .byte 4,3,T_WALK*4,T_WALK*4+1,T_WALK*4+3,T_WALK*4+2
    .balign 2
