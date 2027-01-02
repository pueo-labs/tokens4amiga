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
.equ T_UNDER, 17                | a simple bass under what is there
.equ T_KEEP, 18                 | everything A has, as it was written
.equ T_PULSE, 19                | a soft beat where there is none
.equ T_SING, 20                 | the rhythm of the bass on the notes of the chord
.equ T_RISE, 21                 | the tune goes up toward B
.equ T_PAD, 22                  | soft chords over a bass that has none
.equ T_HEAR, 23                 | try every idea for the next part out of sight, and weigh it
.equ TOOLS, 24

.equ WISHES, 5
.equ W_ANSWER, 0
.equ W_BREAK, 1
.equ W_LIFT, 2
.equ W_TURN, 3
.equ W_BAND, 4

| The context
.equ K_BRIEF, 0                 | 0 answer, 1 break down, 2 lift, 3 turn over, 4 a band under it
.equ K_TAKE, 1                  | how many takes of this brief came before
.equ K_HELD, 2                  | bit n = voice n may not change
.equ K_STEP, 3                  | plan steps already taken or passed over
.equ K_LAST, 4                  | last tool used
.equ K_STRAY, 5                 | notes outside the key, as last observed
.equ K_CLASH, 6                 | tune notes a semitone from the bass on a beat
.equ K_CALLS, 7                 | tools used so far
.equ K_MENDED, 8                | bit 0 key mended, bit 1 clash mended
.equ K_HAVE, 9                  | bit 1 drums, 2 bass, 3 harmony, 4 tune: what there is to work with
.equ K_LIKES, 16                | a signed byte for each tool and way: 0 and down, by let go and use
.equ K_WORTH, 112               | a byte for each, 0 to 100, once T_HEAR has weighed it
.equ K_SIZE, 208
.equ K_BUDGET, 20               | most tools in one take
.equ FLOOR, 50                  | an idea that weighs less is never offered

.equ HAS_DRUMS, 2
.equ HAS_BASS, 4
.equ HAS_CHORDS, 8
.equ HAS_TUNE, 16

policy_choose:
    | 1. Trouble first. Mend once; if that did not help, take the step back.
    moveq #0,d1
    cmpi.b #T_BACK,K_LAST(a0)   | once is enough: go on with the plan
    jeq 3f
    tst.b K_STRAY(a0)
    jeq 2f
    moveq #T_MEND_KEY,d0
    btst #0,K_MENDED(a0)
    jeq 9f
    moveq #T_BACK,d0
    rts
2:  tst.b K_CLASH(a0)
    jeq 3f
    cmpi.b #W_BAND,K_BRIEF(a0)  | that tune is yours, every note of it
    jeq 3f
    btst #1,K_MENDED(a0)
    jne 3f                      | one rub that will not mend is colour, not error
    moveq #T_MEND_CLASH,d0
9:  rts
    | 2. The next part of the plan for this brief that has what it needs. A part that could only
    |    be empty is passed over here, not written and then explained.
3:  moveq #0,d2
    move.b K_BRIEF(a0),d2
    cmpi.w #WISHES,d2
    jcs 30f
    moveq #0,d2
30: mulu #10,d2
    lea plans,a2
    adda.w d2,a2
    moveq #0,d3
    move.b K_STEP(a0),d3
    move.b K_HAVE(a0),d6
31: moveq #0,d0
    move.b (a2)+,d0
    jeq 9b
    lea parts,a1
    add.w d0,d0
    adda.w (a1,d0.w),a1
    move.b (a1),d1              | all of these must be there
    move.b d1,d4
    and.b d6,d4
    cmp.b d1,d4
    jne 31b
    move.b 1(a1),d1             | and none of these
    and.b d6,d1
    jne 31b
    dbra d3,31b
    addq.l #2,a1
    moveq #0,d5
    move.b (a1)+,d5             | how many ideas
    moveq #0,d3
    move.b (a1)+,d3             | how far this list shifts
    cmpi.b #WEIGHED,d3
    jeq 7f
    | 3. Each take starts one further along the list of ideas for this part. Every eight takes
    |    some lists shift against the others. Each wish has lists of its own, in its own order,
    |    so the same take of two wishes never starts from the same idea.
    moveq #0,d4
    move.b K_TAKE(a0),d4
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
way_of:
    move.w d0,d1
    andi.w #3,d1
    lsr.w #2,d0
    rts
    | 5. Ideas for a tune, or for a bass of its own, were weighed a moment ago. None below the
    |    floor is offered. Of the rest, the ones used and let go least come first, and among
    |    those the one that weighs most: so the first take is the best, the second the next.
7:  subq.w #1,d5
    moveq #-128,d2              | liking of the best so far
    moveq #0,d4                 | and its weight
    move.w #T_HEAR*4,d0         | asking to hear them twice says that none will do
71: moveq #0,d7
    move.b (a1)+,d7
    moveq #0,d3
    move.b K_WORTH(a0,d7.w),d3
    cmpi.b #FLOOR,d3
    jcs 73f
    move.b K_LIKES(a0,d7.w),d1
    cmp.b d2,d1
    jlt 73f
    jgt 72f
    cmp.w d4,d3
    jls 73f
72: move.b d1,d2
    move.w d3,d4
    move.w d7,d0
73: dbra d5,71b
    jra way_of

| Five wishes, five plans. What makes each one what it is called:
|   ANSWER THE BASS     the bass line is laid down first, and the tune is made from it
|   BREAK IT DOWN       half time and thinned out, the bass in long notes
|   LIFT INTO B         a tune that goes up over a leaping bass, then the rise
|   TURN THE TUNE OVER  the tune comes first, upside down or backward, and the rest makes room
|   PUT A BAND UNDER IT what you wrote stays, and what is missing under it is added
plans:                          | ten bytes each
    .byte P_CHORDS_A,P_CALL_A,P_ANSWER_A,P_HEAR,P_REPLY,P_BEAT_A,P_END_A,P_WALK_A,0,0
    .byte P_CHORDS_D,P_HALF_D,P_CALL_D,P_ANSWER_D,P_THIN_D,P_HEAR_T,P_TUNE_D,P_WALK_D,0,0
    .byte P_BEAT_L,P_CHORDS_L,P_CALL_L,P_ANSWER_L,P_HEAR,P_TUNE_L,P_RISE_L,P_WALK_L,0,0
    .byte P_CHORDS_T,P_HEAR_T,P_TUNE_T,P_BEAT_T,P_CALL_T,P_ANSWER_T,P_END_T,0,0,0
    .byte P_KEEP,P_PAD,P_HEAR_U,P_UNDER,P_PULSE,0,0,0,0,0
| What a part needs, what must be missing, how many ideas, how far the list shifts or WEIGHED,
| then each idea as tool times four plus its way.
.equ WEIGHED, 0xff
| (a bar would begin a comment here, so the bits are added)
.equ WEIGHED_TOOLS, (1<<T_TURN)+(1<<T_ECHO)+(1<<T_CLIMB)+(1<<T_REPLY)+(1<<T_UNDER)+(1<<T_SING)+(1<<T_RISE)
parts:
    .word 0
.macro PART name
.equ P_\name, (.-parts)/2
    .word part_\name-parts
.endm
    PART CHORDS_A
    PART CALL_A
    PART ANSWER_A
    PART HEAR
    PART REPLY
    PART BEAT_A
    PART END_A
    PART WALK_A
    PART CHORDS_D
    PART HALF_D
    PART CALL_D
    PART ANSWER_D
    PART THIN_D
    PART HEAR_T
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
    PART KEEP
    PART PAD
    PART HEAR_U
    PART UNDER
    PART PULSE
| Chords, call and answer are Latin squares: in any row, four wishes name four different ways.
part_CHORDS_A: .byte HAS_CHORDS,0,4,1,T_HARMONY*4,T_HARMONY*4+3,T_HARMONY*4+1,T_HARMONY*4+2
part_CHORDS_D: .byte HAS_CHORDS,0,4,1,T_HARMONY*4+3,T_HARMONY*4,T_HARMONY*4+2,T_HARMONY*4+1
part_CHORDS_L: .byte HAS_CHORDS,0,4,1,T_HARMONY*4+1,T_HARMONY*4+2,T_HARMONY*4,T_HARMONY*4+3
part_CHORDS_T: .byte HAS_CHORDS,0,4,1,T_HARMONY*4+2,T_HARMONY*4+1,T_HARMONY*4+3,T_HARMONY*4
part_CALL_A: .byte HAS_BASS,0,3,0,T_CALL*4,T_CALL*4+3,T_CALL*4+1
part_CALL_D: .byte HAS_BASS,0,2,0,T_CALL*4+2,T_CALL*4
part_CALL_L: .byte HAS_BASS,0,3,0,T_CALL*4+3,T_CALL*4+1,T_CALL*4
part_CALL_T: .byte HAS_BASS,0,3,0,T_CALL*4+1,T_CALL*4+2,T_CALL*4+3
part_ANSWER_A: .byte HAS_BASS,0,3,0,T_ANSWER*4+3,T_ANSWER*4+1,T_ANSWER*4
part_ANSWER_D: .byte HAS_BASS,0,3,0,T_ANSWER*4+2,T_ANSWER*4+1,T_ANSWER*4
part_ANSWER_L: .byte HAS_BASS,0,3,0,T_ANSWER*4+1,T_ANSWER*4+3,T_ANSWER*4
part_ANSWER_T: .byte HAS_BASS,0,3,0,T_ANSWER*4+2,T_ANSWER*4,T_ANSWER*4+1
part_HEAR: .byte 0,0,1,0,T_HEAR*4
part_HEAR_T: .byte HAS_TUNE,0,1,0,T_HEAR*4
part_REPLY: .byte HAS_BASS,0,8,WEIGHED
    .byte T_SING*4,T_REPLY*4,T_SING*4+2,T_REPLY*4+1,T_SING*4+1,T_REPLY*4+2,T_SING*4+3,T_REPLY*4+3
part_TUNE_D: .byte HAS_TUNE,0,5,WEIGHED | the climb that goes down; those that go up belong to the lift
    .byte T_ECHO*4,T_CLIMB*4+1,T_ECHO*4+3,T_ECHO*4+2,T_ECHO*4+1
part_TUNE_L: .byte 0,0,7,WEIGHED
    .byte T_CLIMB*4,T_RISE*4,T_RISE*4+1,T_CLIMB*4+2,T_RISE*4+2,T_RISE*4+3,T_CLIMB*4+3
part_TUNE_T: .byte HAS_TUNE,0,4,WEIGHED,T_TURN*4,T_TURN*4+2,T_TURN*4+1,T_TURN*4+3
part_BEAT_A: .byte HAS_DRUMS,0,4,2,T_BEAT*4,T_BEAT*4+2,T_BEAT*4+1,T_BEAT*4+3
part_BEAT_L: .byte HAS_DRUMS,0,4,2,T_BEAT*4+2,T_BEAT*4+3,T_BEAT*4,T_BEAT*4+1
part_BEAT_T: .byte HAS_DRUMS,0,5,0,T_HALF*4+3,T_BEAT*4+1,T_HALF*4,T_BEAT*4+2,T_HALF*4+1
part_HALF_D: .byte HAS_DRUMS,0,4,2,T_HALF*4,T_HALF*4+1,T_HALF*4+2,T_HALF*4+3
part_THIN_D: .byte HAS_DRUMS,0,4,0,T_THIN*4,T_THIN*4+1,T_THIN*4+2,T_THIN*4+3
part_END_A: .byte HAS_DRUMS,0,5,0,T_FILL*4+2,T_FILL*4+3,T_SWELL*4+1,T_FILL*4,T_FILL*4+1
part_END_T: .byte HAS_DRUMS,0,4,0,T_FILL*4+3,T_FILL*4+1,T_FILL*4,T_FILL*4+2
| The wind takes half a bar of the tune at most, or nothing would be left up there to hear.
part_RISE_L: .byte HAS_DRUMS,0,4,0,T_SWELL*4+1,T_FILL*4,T_FILL*4+1,T_FILL*4+2
part_WALK_A: .byte HAS_BASS,0,4,3,T_WALK*4+1,T_WALK*4+2,T_WALK*4,T_WALK*4+3
part_WALK_D: .byte HAS_BASS,0,4,3,T_WALK*4+2,T_WALK*4+3,T_WALK*4+1,T_WALK*4
part_WALK_L: .byte HAS_BASS,0,4,3,T_WALK*4,T_WALK*4+1,T_WALK*4+3,T_WALK*4+2
part_KEEP: .byte 0,0,1,0,T_KEEP*4
part_PAD: .byte HAS_BASS,HAS_CHORDS,2,0,T_PAD*4,T_PAD*4+1
part_HEAR_U: .byte 0,HAS_BASS,1,0,T_HEAR*4
part_UNDER: .byte 0,HAS_BASS,4,WEIGHED,T_UNDER*4,T_UNDER*4+3,T_UNDER*4+2,T_UNDER*4+1
| Five ideas against the two to four of the bass, so that the two keep meeting anew.
part_PULSE: .byte 0,HAS_DRUMS,5,0,T_PULSE*4,T_PULSE*4+1,T_PULSE*4+3,T_PULSE*4+2,T_PULSE*4+1
    .balign 2
