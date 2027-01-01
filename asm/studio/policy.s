| The keeper's judgement, and nothing else. These are authored rules in 68000 code. There is
| no trained model here. Anything that honours the same contract can take this file's place.
|
| policy_choose
|   in   a0 = keeper_context (read only)
|   out  d0 = one tool number from the catalog, or T_DONE
|   may  use d0-d3 and a0-a2. Must not write memory. Returns within one frame.
|
| The caller checks the answer: an unknown tool, a held voice or a used-up budget is
| refused no matter what is returned here.

| The closed catalog
.equ T_DONE, 0
.equ T_BEAT, 1                  | bring A's drums
.equ T_CALL, 2                  | A's bass for bars 1 and 2
.equ T_ANSWER, 3                | B's bass notes on A's rhythm for bars 3 and 4
.equ T_HARMONY, 4               | A's chords, then B's
.equ T_TURN, 5                  | A's tune upside down inside the key
.equ T_ECHO, 6                  | A's tune then B's, each with a quiet echo
.equ T_THIN, 7                  | keep the strong beats
.equ T_FILL, 8                  | drum fill in the last half bar
.equ T_WALK, 9                  | step the bass toward B's first note
.equ T_SWELL, 10                | rising wind in the last bar
.equ T_MEND_KEY, 11             | pull stray notes into the key
.equ T_MEND_CLASH, 12           | move tune notes that rub against the bass
.equ T_BACK, 13                 | take back the last step
.equ T_HALF, 14                 | A's drums at half time
.equ TOOLS, 15

| The context
.equ K_BRIEF, 0                 | 0 answer, 1 break down, 2 lift, 3 turn over
.equ K_TAKE, 1                  | how many times this brief was asked again
.equ K_HELD, 2                  | bit n = voice n may not change
.equ K_STEP, 3                  | plan steps already taken or passed over
.equ K_LAST, 4                  | last tool used
.equ K_STRAY, 5                 | notes outside the key, as last observed
.equ K_CLASH, 6                 | tune notes a semitone from the bass on a beat
.equ K_CALLS, 7                 | tools used so far
.equ K_MENDED, 8                | bit 0 key mended, bit 1 clash mended
.equ K_LIKES, 16                | signed byte a tool: what you kept and let go before
.equ K_BUDGET, 14               | most tools in one take

policy_choose:
    | 1. Trouble first. Mend once; if that did not help, take the step back.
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
    rts
    | 2. The next step of the plan for this brief.
3:  moveq #0,d1
    move.b K_BRIEF(a0),d1
    andi.w #3,d1
    lsl.w #3,d1
    lea plans(pc),a1
    adda.w d1,a1
    move.b K_STEP(a0),d1
    andi.w #7,d1
    moveq #0,d0
    move.b (a1,d1.w),d0
    beq 9f
    | 3. Each new take trades one tune idea for the other.
    btst #0,K_TAKE(a0)
    beq 4f
    cmpi.b #T_TURN,d0
    bne 31f
    moveq #T_ECHO,d0
    bra 4f
31: cmpi.b #T_ECHO,d0
    bne 4f
    moveq #T_TURN,d0
    | 4. Flourishes you keep letting go are left out; of the two tune ideas, offer the
    |    one you liked better.
4:  cmpi.b #T_TURN,d0
    bne 5f
    move.b K_LIKES+T_ECHO(a0),d2
    sub.b K_LIKES+T_TURN(a0),d2
    cmpi.b #3,d2
    blt 9f
    moveq #T_ECHO,d0
    rts
5:  cmpi.b #T_ECHO,d0
    bne 6f
    move.b K_LIKES+T_TURN(a0),d2
    sub.b K_LIKES+T_ECHO(a0),d2
    cmpi.b #3,d2
    blt 9f
    moveq #T_TURN,d0
9:  rts
6:  rts
plans:
    .byte T_BEAT,T_HARMONY,T_CALL,T_ANSWER,T_ECHO,T_FILL,T_WALK,T_DONE
    .byte T_HARMONY,T_HALF,T_CALL,T_THIN,T_ECHO,T_WALK,T_DONE,T_DONE
    .byte T_BEAT,T_HARMONY,T_CALL,T_ANSWER,T_TURN,T_SWELL,T_WALK,T_DONE
    .byte T_BEAT,T_HARMONY,T_CALL,T_ANSWER,T_TURN,T_FILL,T_WALK,T_DONE
    .balign 2
