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
.equ TOOLS, 16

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
.equ K_SIZE, 80
.equ K_BUDGET, 20               | most tools in one take

policy_choose:
    | 1. Trouble first. Mend once; if that did not help, take the step back.
    moveq #0,d1
    tst.b K_STRAY(a0)
    beq 2f
    moveq #T_MEND_KEY,d0
    btst #0,K_MENDED(a0)
    beq 9f
    moveq #T_BACK,d0
    rts
2:  tst.b K_CLASH(a0)
    beq 3f
    btst #1,K_MENDED(a0)
    bne 3f                      | one rub that will not mend is colour, not error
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
    beq 9b
    lea parts(pc),a1
    move.w d0,d2
    add.w d2,d2
    adda.w (a1,d2.w),a1
    | 3. Each take starts one further along the list of ideas for this part. The lists have
    |    different lengths, and every eighth take shifts them against each other.
    moveq #0,d4
    move.b K_TAKE(a0),d4
    move.w d4,d2
    lsr.w #3,d2
    mulu d3,d2
    add.w d2,d4
    moveq #0,d5
    move.b (a1)+,d5             | how many ideas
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
    ble 5f
    move.b d1,d2
    move.w d7,d0
5:  addq.w #1,d4
    cmp.w d5,d4
    bne 6f
    moveq #0,d4
6:  dbra d6,4b
    move.w d0,d1
    andi.w #3,d1
    lsr.w #2,d0
    rts

.equ P_BEAT, 1
.equ P_CHORDS, 2
.equ P_CALL, 3
.equ P_ANSWER, 4
.equ P_TUNE, 5
.equ P_END, 6
.equ P_WALK, 7
.equ P_HALF, 8
.equ P_LOW_CALL, 9
.equ P_LOW_ANSWER, 10
.equ P_THIN, 11
.equ P_TUNE_LOW, 12
.equ P_TUNE_LIFT, 13
.equ P_RISE, 14
.equ P_TUNE_OVER, 15
plans:
    .byte P_BEAT,P_CHORDS,P_CALL,P_ANSWER,P_TUNE,P_END,P_WALK,0
    .byte P_CHORDS,P_HALF,P_LOW_CALL,P_LOW_ANSWER,P_THIN,P_TUNE_LOW,P_WALK,0
    .byte P_BEAT,P_CHORDS,P_CALL,P_ANSWER,P_TUNE_LIFT,P_RISE,P_WALK,0
    .byte P_BEAT,P_CHORDS,P_CALL,P_ANSWER,P_TUNE_OVER,P_END,P_WALK,0
| How many ideas, then each as tool times four plus its way. The first is the one to open with.
parts:
    .word 0,part_beat-parts,part_chords-parts,part_call-parts,part_answer-parts,part_tune-parts
    .word part_end-parts,part_walk-parts,part_half-parts,part_low_call-parts
    .word part_low_answer-parts,part_thin-parts,part_low-parts,part_lift-parts,part_rise-parts
    .word part_over-parts
part_beat: .byte 4,T_BEAT*4,T_BEAT*4+2,T_BEAT*4+1,T_BEAT*4+3
part_chords: .byte 4,T_HARMONY*4,T_HARMONY*4+3,T_HARMONY*4+1,T_HARMONY*4+2
part_call: .byte 3,T_CALL*4,T_CALL*4+3,T_CALL*4+2
part_answer: .byte 3,T_ANSWER*4+1,T_ANSWER*4,T_ANSWER*4+3
part_tune: .byte 9,T_ECHO*4,T_CLIMB*4+2,T_TURN*4,T_ECHO*4+2,T_CLIMB*4,T_TURN*4+2
    .byte T_ECHO*4+3,T_CLIMB*4+3,T_ECHO*4+1
part_end: .byte 5,T_FILL*4,T_FILL*4+2,T_SWELL*4+1,T_FILL*4+1,T_FILL*4+3
part_walk: .byte 4,T_WALK*4,T_WALK*4+1,T_WALK*4+3,T_WALK*4+2
part_half: .byte 4,T_HALF*4,T_HALF*4+1,T_HALF*4+2,T_HALF*4+3
part_low_call: .byte 2,T_CALL*4+2,T_CALL*4
part_low_answer: .byte 3,T_ANSWER*4+2,T_ANSWER*4+1,T_ANSWER*4
part_thin: .byte 4,T_THIN*4,T_THIN*4+1,T_THIN*4+2,T_THIN*4+3
part_low: .byte 7,T_ECHO*4,T_CLIMB*4+1,T_TURN*4+1,T_ECHO*4+3,T_TURN*4+3,T_ECHO*4+1,T_CLIMB*4+3
part_lift: .byte 7,T_CLIMB*4,T_TURN*4,T_CLIMB*4+2,T_ECHO*4+2,T_TURN*4+1,T_CLIMB*4+3,T_ECHO*4
part_rise: .byte 4,T_SWELL*4,T_FILL*4,T_SWELL*4+1,T_FILL*4+2
part_over: .byte 4,T_TURN*4,T_TURN*4+2,T_TURN*4+1,T_TURN*4+3
    .balign 2
