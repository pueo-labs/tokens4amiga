| After Hours Mixdown (#3). Position-independent 68000 Shell companion.
| Autonomous 4-channel Paula club set across two preloaded original tracker
| stem kits (Track A Warehouse Dub 120 BPM + Track B Harbor Acid 126 BPM),
| Copper color cue sheet, versioned candidate staging, atomic Bar 4 handoff,
| bounded 3-step signed 16-bit integer producer, deliberate late-deadline hold,
| stale rejection, revert, CH0 voice pin, and zero-stuck-note Stop/Done.
|
| A4 frame layout (all word/long offsets even-aligned for 68000 safety):
.equ BAR, 0                 | 0..8 (8 = DONE)
.equ PLAYING, 1             | 0 or 1
.equ AUTO, 2                | 0 or 1
.equ MODE, 3                | 0 AUTH, 1 RULE, 2 AGENT
.equ INTENT, 4              | 0 RHYTHM, 1 DROP, 2 HOLD
.equ SEED, 5                | 0..3
.equ PIN_CH0, 6             | 0 or 1 (locks Track A kick on CH0)
.equ ACTIVE_PLAN, 7         | 0 NONE/A_HOLD, 1 SIG, 2 DROP, 3 HOLD
.equ ACTUAL_HANDOFF_BAR, 8  | 0 or 4
.equ LATE_INJECT, 9         | 0 or 1
.equ LATE_COUNT, 10         | 0..9
.equ UNDERRUNS, 11          | always 0
.equ SESSION_ID, 12         | 0..255 wrapping
.equ REV_ID, 13             | 0..255 wrapping
.equ CAND_VALID, 14         | 0 or 1
.equ CAND_PLAN, 15          | 0..3
.equ CAND_SESS, 16          | 0..255
.equ CAND_REV, 17           | 0..255
.equ PROD_STEP, 18          | 0..3
.equ USER_KEPT, 19          | 0 or 1
.equ UNDO_VALID, 20         | 0 or 1
.equ UNDO_PLAN, 21          | 0..3
.equ UNDO_HANDOFF, 22       | 0 or 4
.equ STATUS, 23             | 0..12 panel status tag
.equ PROD_SCORES, 24        | 3 signed words (+24..+29), even-aligned
.equ INPUT_BYTE, 30         | 1-byte DOS Read buffer (+30; +31 pad)
.equ OCS_SHADOW, 32         | 48-byte Chip-RAM OCS/Copper/Paula shadow (+32..+79)
.equ DISPLAY, 80            | 80-byte panel buffer (+80..+159)
.equ FRAME_SIZE, 160        | 40 longwords

.equ OPEN_LIBRARY, -552
.equ CLOSE_LIBRARY, -414
.equ DOS_INPUT, -54
.equ DOS_OUTPUT, -60
.equ DOS_READ, -42
.equ DOS_WRITE, -48

.text
.globl _start
_start:
    movem.l %d2-%d7/%a2-%a6,-(%sp)
    lea -FRAME_SIZE(%sp),%sp
    movea.l %sp,%a4
    movea.l 4.w,%a6
    lea dos_name(%pc),%a1
    moveq #0,%d0
    jsr OPEN_LIBRARY(%a6)
    tst.l %d0
    beq.w failed
    movea.l %d0,%a6
    jsr DOS_INPUT(%a6)
    move.l %d0,%d6
    beq.w io_error
    jsr DOS_OUTPUT(%a6)
    move.l %d0,%d7
    beq.w io_error

    lea help(%pc),%a0
    move.l %a0,%d2
    move.l #help_end-help,%d3
    bsr.w write
    bne.w io_error

    | Zero working frame (160 bytes = 40 longwords)
    movea.l %a4,%a0
    moveq #FRAME_SIZE/4-1,%d0
zero_frame:
    clr.l (%a0)+
    dbra %d0,zero_frame

draw:
    bsr.w update_ocs

    | Copy template panel into DISPLAY(%a4)
    lea DISPLAY(%a4),%a0
    lea panel(%pc),%a1
    moveq #panel_end-panel-1,%d0
copy_panel:
    move.b (%a1)+,(%a0)+
    dbra %d0,copy_panel

    | Fill single-digit decimal ASCII fields
    move.b BAR(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+b_dig-panel(%a4)

    move.b PLAYING(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+p_dig-panel(%a4)

    move.b AUTO(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+a_dig-panel(%a4)

    move.b MODE(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+m_dig-panel(%a4)

    move.b INTENT(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+i_dig-panel(%a4)

    move.b SEED(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+d_dig-panel(%a4)

    move.b PIN_CH0(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+n_dig-panel(%a4)

    move.b ACTIVE_PLAN(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+pl_dig-panel(%a4)

    move.b ACTUAL_HANDOFF_BAR(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+ah_dig-panel(%a4)

    move.b CAND_VALID(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+cv_dig-panel(%a4)

    move.b CAND_PLAN(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+cp_dig-panel(%a4)

    | Hex nibbles for SESSION_ID and REV_ID
    lea hex_digits(%pc),%a1
    moveq #0,%d0
    move.b SESSION_ID(%a4),%d0
    and.w #15,%d0
    move.b 0(%a1,%d0.w),DISPLAY+s_dig-panel(%a4)

    moveq #0,%d0
    move.b REV_ID(%a4),%d0
    and.w #15,%d0
    move.b 0(%a1,%d0.w),DISPLAY+r_dig-panel(%a4)

    | Low-water mark ("2048" or "1536")
    lea lw_2048(%pc),%a1
    tst.b LATE_COUNT(%a4)
    beq.s copy_lw
    lea lw_1536(%pc),%a1
copy_lw:
    lea DISPLAY+lw_off-panel(%a4),%a0
    move.b (%a1)+,(%a0)+
    move.b (%a1)+,(%a0)+
    move.b (%a1)+,(%a0)+
    move.b (%a1)+,(%a0)+

    | Active voices, sig_non_masking_ok, late_count, underruns
    move.b OCS_SHADOW+44(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+v_dig-panel(%a4)

    move.b OCS_SHADOW+45(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+nm_dig-panel(%a4)

    move.b LATE_COUNT(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+l_dig-panel(%a4)

    move.b UNDERRUNS(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+u_dig-panel(%a4)

    | Status tag (4 bytes)
    moveq #0,%d0
    move.b STATUS(%a4),%d0
    lsl.w #2,%d0
    lea status_tags(%pc),%a1
    adda.w %d0,%a1
    lea DISPLAY+stat_off-panel(%a4),%a0
    move.b (%a1)+,(%a0)+
    move.b (%a1)+,(%a0)+
    move.b (%a1)+,(%a0)+
    move.b (%a1)+,(%a0)+

    lea DISPLAY(%a4),%a0
    move.l %a0,%d2
    move.l #panel_end-panel,%d3
    bsr.w write
    bne.w io_error

read_key:
    move.l %d6,%d1
    lea INPUT_BYTE(%a4),%a0
    move.l %a0,%d2
    moveq #1,%d3
    jsr DOS_READ(%a6)
    tst.l %d0
    beq.w done
    bmi.w io_error
    move.b INPUT_BYTE(%a4),%d0
    cmp.b #10,%d0
    beq.s read_key
    cmp.b #13,%d0
    beq.s read_key
    cmp.b #'a',%d0
    blo.s dispatch
    cmp.b #'z',%d0
    bhi.s dispatch
    sub.b #32,%d0

dispatch:
    cmp.b #'Q',%d0
    beq.w done
    cmp.b #'A',%d0
    beq.w cmd_auto
    cmp.b #'T',%d0
    beq.w cmd_tick
    cmp.b #'M',%d0
    beq.w cmd_mode
    cmp.b #'I',%d0
    beq.w cmd_intent
    cmp.b #'D',%d0
    beq.w cmd_seed
    cmp.b #'P',%d0
    beq.w cmd_pin
    cmp.b #'W',%d0
    beq.w cmd_step_prod
    cmp.b #'K',%d0
    beq.w cmd_keep
    cmp.b #'U',%d0
    beq.w cmd_revert
    cmp.b #'S',%d0
    beq.w cmd_skip
    cmp.b #'L',%d0
    beq.w cmd_late
    cmp.b #'Z',%d0
    beq.w cmd_stale
    cmp.b #'X',%d0
    beq.w cmd_stop
    move.b #12,STATUS(%a4)
    bra.w draw

| --- Command: A (Start Auto Set) ---
cmd_auto:
    clr.b BAR(%a4)
    move.b #1,PLAYING(%a4)
    move.b #1,AUTO(%a4)
    clr.b ACTIVE_PLAN(%a4)
    clr.b ACTUAL_HANDOFF_BAR(%a4)
    clr.b LATE_INJECT(%a4)
    clr.b LATE_COUNT(%a4)
    clr.b UNDERRUNS(%a4)
    addq.b #1,SESSION_ID(%a4)
    move.b #1,REV_ID(%a4)
    clr.b UNDO_VALID(%a4)
    clr.b UNDO_PLAN(%a4)
    clr.b UNDO_HANDOFF(%a4)
    bsr.w clear_candidate
    move.b #1,STATUS(%a4)
    bra.w draw

| --- Command: T (Advance 1 Musical Bar; sequencer never waits for inference) ---
cmd_tick:
    tst.b PLAYING(%a4)
    beq.w cmd_noop
    move.b BAR(%a4),%d0
    tst.b %d0
    bne.s tick_not_0
    move.b #1,BAR(%a4)
    move.b #2,STATUS(%a4)
    bra.w draw

tick_not_0:
    cmp.b #1,%d0
    beq.s tick_bar12
    cmp.b #2,%d0
    bne.s tick_not_12

tick_bar12:
    tst.b AUTO(%a4)
    beq.s tick_bar12_adv
    tst.b LATE_INJECT(%a4)
    bne.s tick_bar12_adv
    tst.b CAND_VALID(%a4)
    bne.s tick_bar12_adv
    bsr.w run_one_producer_step
tick_bar12_adv:
    addq.b #1,BAR(%a4)
    move.b #2,STATUS(%a4)
    tst.b CAND_VALID(%a4)
    beq.w draw
    move.b #3,STATUS(%a4)
    bra.w draw

tick_not_12:
    cmp.b #3,%d0
    bne.w tick_after_3

| Bar 3 -> Bar 4: atomic musical handoff boundary
tick_bar3:
    tst.b LATE_INJECT(%a4)
    beq.s tick_bar3_ontime
    clr.b LATE_INJECT(%a4)
    cmp.b #9,LATE_COUNT(%a4)
    bhs.s late_cap
    addq.b #1,LATE_COUNT(%a4)
late_cap:
    bsr.w clear_candidate
    clr.b ACTIVE_PLAN(%a4)
    clr.b ACTUAL_HANDOFF_BAR(%a4)
    move.b #4,BAR(%a4)
    move.b #5,STATUS(%a4)
    bra.w draw

tick_bar3_ontime:
    tst.b AUTO(%a4)
    beq.s tick_bar3_validate
    tst.b CAND_VALID(%a4)
    bne.s tick_bar3_validate
    bsr.w run_one_producer_step

tick_bar3_validate:
    tst.b CAND_VALID(%a4)
    beq.s tick_bar3_no_cand
    move.b CAND_SESS(%a4),%d1
    cmp.b SESSION_ID(%a4),%d1
    bne.s tick_bar3_no_cand
    move.b CAND_REV(%a4),%d1
    cmp.b REV_ID(%a4),%d1
    bne.s tick_bar3_no_cand
    move.b CAND_PLAN(%a4),%d1
    cmp.b #1,%d1
    blo.s tick_bar3_no_cand
    cmp.b #3,%d1
    bhi.s tick_bar3_no_cand

    | Save undo and commit atomically at Bar 4 boundary
    move.b #1,UNDO_VALID(%a4)
    move.b ACTIVE_PLAN(%a4),UNDO_PLAN(%a4)
    move.b ACTUAL_HANDOFF_BAR(%a4),UNDO_HANDOFF(%a4)
    move.b %d1,ACTIVE_PLAN(%a4)
    move.b #4,ACTUAL_HANDOFF_BAR(%a4)
    addq.b #1,REV_ID(%a4)
    bsr.w clear_candidate
    move.b #4,BAR(%a4)
    move.b #4,STATUS(%a4)
    bra.w draw

tick_bar3_no_cand:
    bsr.w clear_candidate
    move.b #4,BAR(%a4)
    move.b #2,STATUS(%a4)
    bra.w draw

tick_after_3:
    cmp.b #7,%d0
    bhs.s tick_finish
    addq.b #1,BAR(%a4)
    move.b #2,STATUS(%a4)
    bra.w draw

tick_finish:
    move.b #8,BAR(%a4)
    clr.b PLAYING(%a4)
    clr.b AUTO(%a4)
    clr.b LATE_INJECT(%a4)
    bsr.w clear_candidate
    move.b #11,STATUS(%a4)
    bra.w draw

| --- Command: M (Cycle Mode: 0 AUTH, 1 RULE, 2 AGENT) ---
cmd_mode:
    move.b MODE(%a4),%d0
    addq.b #1,%d0
    cmp.b #3,%d0
    blo.s store_mode
    moveq #0,%d0
store_mode:
    move.b %d0,MODE(%a4)
    addq.b #1,REV_ID(%a4)
    bsr.w clear_candidate
    move.b #2,STATUS(%a4)
    bra.w draw

| --- Command: I (Cycle Musical Intent: 0 RHYTHM, 1 DROP, 2 HOLD) ---
cmd_intent:
    move.b INTENT(%a4),%d0
    addq.b #1,%d0
    cmp.b #3,%d0
    blo.s store_intent
    moveq #0,%d0
store_intent:
    move.b %d0,INTENT(%a4)
    addq.b #1,REV_ID(%a4)
    bsr.w clear_candidate
    move.b #2,STATUS(%a4)
    bra.w draw

| --- Command: D (Cycle Seed: 0..3) ---
cmd_seed:
    move.b SEED(%a4),%d0
    addq.b #1,%d0
    and.b #3,%d0
    move.b %d0,SEED(%a4)
    addq.b #1,REV_ID(%a4)
    bsr.w clear_candidate
    move.b #2,STATUS(%a4)
    bra.w draw

| --- Command: P (Toggle CH0 Voice Pin) ---
cmd_pin:
    eor.b #1,PIN_CH0(%a4)
    addq.b #1,REV_ID(%a4)
    bsr.w clear_candidate
    move.b #2,STATUS(%a4)
    bra.w draw

| --- Command: W (Manual Bounded Producer Step) ---
cmd_step_prod:
    tst.b PLAYING(%a4)
    beq.w cmd_noop
    cmp.b #4,BAR(%a4)
    bhs.w cmd_noop
    tst.b CAND_VALID(%a4)
    bne.w cmd_noop
    bsr.w run_one_producer_step
    move.b #2,STATUS(%a4)
    tst.b CAND_VALID(%a4)
    beq.w draw
    move.b #3,STATUS(%a4)
    bra.w draw

| --- Command: K (Optional User Keep of Fresh Staged Candidate) ---
cmd_keep:
    tst.b PLAYING(%a4)
    beq.w cmd_noop
    tst.b CAND_VALID(%a4)
    beq.w cmd_noop
    move.b CAND_SESS(%a4),%d0
    cmp.b SESSION_ID(%a4),%d0
    bne.w cmd_noop
    move.b CAND_REV(%a4),%d0
    cmp.b REV_ID(%a4),%d0
    bne.w cmd_noop
    move.b #1,USER_KEPT(%a4)
    move.b #7,STATUS(%a4)
    bra.w draw

| --- Command: U (Revert Accepted Transition Section) ---
cmd_revert:
    tst.b UNDO_VALID(%a4)
    beq.w cmd_noop
    move.b UNDO_PLAN(%a4),ACTIVE_PLAN(%a4)
    move.b UNDO_HANDOFF(%a4),ACTUAL_HANDOFF_BAR(%a4)
    clr.b UNDO_VALID(%a4)
    addq.b #1,REV_ID(%a4)
    bsr.w clear_candidate
    move.b #8,STATUS(%a4)
    bra.w draw

| --- Command: S (Skip Section; invalidates pending candidate) ---
cmd_skip:
    tst.b PLAYING(%a4)
    beq.w cmd_noop
    cmp.b #7,BAR(%a4)
    bhs.w cmd_noop
    addq.b #1,BAR(%a4)
    addq.b #1,SESSION_ID(%a4)
    bsr.w clear_candidate
    move.b #9,STATUS(%a4)
    bra.w draw

| --- Command: L (Arm Synthetic Missed Edit Deadline for Handoff) ---
cmd_late:
    tst.b PLAYING(%a4)
    beq.w cmd_noop
    cmp.b #4,BAR(%a4)
    bhs.w cmd_noop
    move.b #1,LATE_INJECT(%a4)
    bsr.w clear_candidate
    move.b #5,STATUS(%a4)
    bra.w draw

| --- Command: Z (Planted Stale Candidate Injection; must be rejected) ---
cmd_stale:
    move.b SESSION_ID(%a4),%d0
    subq.b #1,%d0
    tst.b PLAYING(%a4)
    beq.s stale_reject
    cmp.b SESSION_ID(%a4),%d0
    bne.s stale_reject
    move.b #2,ACTIVE_PLAN(%a4)
stale_reject:
    move.b #6,STATUS(%a4)
    bra.w draw

| --- Command: X (Stop Immediately; silences all 4 Paula channels) ---
cmd_stop:
    clr.b PLAYING(%a4)
    clr.b AUTO(%a4)
    clr.b LATE_INJECT(%a4)
    addq.b #1,SESSION_ID(%a4)
    bsr.w clear_candidate
    move.b #10,STATUS(%a4)
    bra.w draw

cmd_noop:
    move.b #12,STATUS(%a4)
    bra.w draw

| --- Helper: clear_candidate ---
clear_candidate:
    clr.b CAND_VALID(%a4)
    clr.b CAND_PLAN(%a4)
    clr.b CAND_SESS(%a4)
    clr.b CAND_REV(%a4)
    clr.b PROD_STEP(%a4)
    clr.b USER_KEPT(%a4)
    clr.w PROD_SCORES(%a4)
    clr.w PROD_SCORES+2(%a4)
    clr.w PROD_SCORES+4(%a4)
    rts

| --- Helper: stage_candidate (plan in %d0.b) ---
stage_candidate:
    move.b #1,CAND_VALID(%a4)
    move.b %d0,CAND_PLAN(%a4)
    move.b SESSION_ID(%a4),CAND_SESS(%a4)
    move.b REV_ID(%a4),CAND_REV(%a4)
    rts

| --- Helper: run_one_producer_step ---
run_one_producer_step:
    tst.b CAND_VALID(%a4)
    bne.w rps_done
    move.b MODE(%a4),%d0
    tst.b %d0
    bne.s rps_not_auth

    | MODE_AUTH (0): authored smart on-beat cut / signature bridge
    move.b #3,PROD_STEP(%a4)
    moveq #1,%d0
    cmp.b #1,INTENT(%a4)
    bne.s rps_stage
    tst.b PIN_CH0(%a4)
    bne.s rps_stage
    moveq #2,%d0
    bra.s rps_stage

rps_not_auth:
    cmp.b #1,%d0
    bne.s rps_agent

    | MODE_RULE (1): seeded musically informed rules-only producer
    move.b #3,PROD_STEP(%a4)
    moveq #1,%d0
    tst.b PIN_CH0(%a4)
    bne.s rps_stage
    move.b INTENT(%a4),%d1
    tst.b %d1
    beq.s rps_stage
    cmp.b #1,%d1
    bne.s rps_rule_hold
    btst #0,SEED(%a4)
    bne.s rps_stage
    moveq #2,%d0
    bra.s rps_stage

rps_rule_hold:
    btst #0,SEED(%a4)
    bne.s rps_rule_drop
    moveq #3,%d0
    bra.s rps_stage
rps_rule_drop:
    moveq #2,%d0
rps_stage:
    bra.w stage_candidate

    | MODE_AGENT (2): 3-step signed 16-bit integer producer kernel (muls.w)
rps_agent:
    moveq #0,%d1
    move.b PROD_STEP(%a4),%d1
    cmp.w #3,%d1
    bhs.w rps_done

    | Compute weight pointer: prod_weights + step * 10
    move.w %d1,%d2
    add.w %d2,%d2           | 2*step
    move.w %d2,%d3
    lsl.w #2,%d2            | 8*step
    add.w %d3,%d2           | 10*step
    lea prod_weights(%pc),%a1
    adda.w %d2,%a1

    | x0 = INTENT - 1
    moveq #0,%d0
    move.b INTENT(%a4),%d0
    subq.w #1,%d0
    muls.w (%a1)+,%d0       | w0 * x0

    | x1 = 1 (tempo delta 120 -> 126 BPM)
    moveq #1,%d2
    muls.w (%a1)+,%d2       | w1 * x1
    add.w %d2,%d0

    | x2 = PIN_CH0 & 1
    moveq #0,%d2
    move.b PIN_CH0(%a4),%d2
    and.w #1,%d2
    muls.w (%a1)+,%d2       | w2 * x2
    add.w %d2,%d0

    | x3 = SEED & 3
    moveq #0,%d2
    move.b SEED(%a4),%d2
    and.w #3,%d2
    muls.w (%a1)+,%d2       | w3 * x3
    add.w %d2,%d0

    | + bias
    add.w (%a1)+,%d0

    | Store score into PROD_SCORES(%a4, step*2)
    move.w %d1,%d2
    add.w %d2,%d2
    lea PROD_SCORES(%a4),%a0
    move.w %d0,0(%a0,%d2.w)

    addq.b #1,PROD_STEP(%a4)
    cmp.b #3,PROD_STEP(%a4)
    bne.s rps_done

    | Select argmax over 3 signed words (ties favor lower class)
    moveq #0,%d0            | best_idx = 0
    move.w PROD_SCORES(%a4),%d2
    move.w PROD_SCORES+2(%a4),%d3
    cmp.w %d2,%d3
    ble.s chk_c2
    move.w %d3,%d2
    moveq #1,%d0
chk_c2:
    move.w PROD_SCORES+4(%a4),%d3
    cmp.w %d2,%d3
    ble.s got_best
    moveq #2,%d0
got_best:
    addq.b #1,%d0           | Plan 1..3
    bra.w stage_candidate

rps_done:
    rts

| --- Helper: update_ocs (builds exact 48-byte OCS/Copper/Paula shadow) ---
update_ocs:
    lea OCS_SHADOW(%a4),%a0
    move.b BAR(%a4),0(%a0)
    move.b PLAYING(%a4),1(%a0)
    move.b AUTO(%a4),2(%a0)
    move.b MODE(%a4),3(%a0)
    move.b INTENT(%a4),4(%a0)
    move.b SEED(%a4),5(%a0)
    move.b PIN_CH0(%a4),6(%a0)
    move.b ACTIVE_PLAN(%a4),7(%a0)
    move.b #4,8(%a0)        | INTENDED_HANDOFF_BAR
    move.b ACTUAL_HANDOFF_BAR(%a4),9(%a0)
    move.b LATE_COUNT(%a4),10(%a0)
    move.b UNDERRUNS(%a4),11(%a0)
    move.b SESSION_ID(%a4),12(%a0)
    move.b REV_ID(%a4),13(%a0)

    | Buffer low-water mark (2048 normal, 1536 if late_count > 0)
    move.w #2048,%d0
    tst.b LATE_COUNT(%a4)
    beq.s store_lw
    move.w #1536,%d0
store_lw:
    move.w %d0,14(%a0)

    | Choose Copper palette index (0..6) and Paula voicing row (0..13)
    moveq #0,%d1            | pal_idx = 0 (IDLE)
    moveq #0,%d2            | paula_row = 0 (SILENT)
    tst.b PLAYING(%a4)
    beq.w load_tables
    moveq #0,%d0
    move.b BAR(%a4),%d0
    cmp.b #8,%d0
    bhs.w load_tables

    | Bar 0..1 -> Track A
    cmp.b #0,%d0
    bne.s uo_b1
    moveq #1,%d1
    moveq #1,%d2
    bra.w load_tables
uo_b1:
    cmp.b #1,%d0
    bne.s uo_b2
    moveq #1,%d1
    moveq #2,%d2
    bra.w load_tables
uo_b2:
    cmp.b #2,%d0
    bne.s uo_b3
    moveq #2,%d1
    moveq #3,%d2
    bra.s load_tables
uo_b3:
    cmp.b #3,%d0
    bne.s uo_b4
    moveq #2,%d1
    moveq #4,%d2
    bra.s load_tables
uo_b4:
    cmp.b #4,%d0
    bne.s uo_b5
    move.b ACTIVE_PLAN(%a4),%d3
    tst.b %d3
    bne.s uo_b4_commit
    moveq #3,%d1            | PALETTE_HANDOFF_HOLD
    moveq #5,%d2            | Track A groove hold
    bra.s load_tables
uo_b4_commit:
    moveq #4,%d1            | PALETTE_HANDOFF_COMMIT
    moveq #5,%d2
    add.b %d3,%d2           | 1->6(SIG), 2->7(DROP), 3->8(HOLD)
    bra.s load_tables
uo_b5:
    cmp.b #5,%d0
    bne.s uo_b6
    moveq #5,%d1            | PALETTE_TRACK_B
    moveq #5,%d2
    tst.b ACTIVE_PLAN(%a4)
    beq.s load_tables
    moveq #9,%d2            | Bar 5 B1
    bra.s load_tables
uo_b6:
    cmp.b #6,%d0
    bne.s uo_b7
    moveq #5,%d1
    move.b ACTIVE_PLAN(%a4),%d3
    tst.b %d3
    beq.s uo_b6_hold
    cmp.b #1,%d3
    beq.s uo_b6_sig
    moveq #11,%d2           | Bar 6 B2 NORM
    bra.s load_tables
uo_b6_sig:
    moveq #10,%d2           | Bar 6 B2 SIG
    bra.s load_tables
uo_b6_hold:
    moveq #5,%d2
    bra.s load_tables
uo_b7:
    moveq #6,%d1            | PALETTE_OUTRO
    moveq #12,%d2           | Outro Track A hold
    tst.b ACTIVE_PLAN(%a4)
    beq.s load_tables
    moveq #13,%d2           | Outro Track B

load_tables:
    | Copy 4-word Copper palette into OCS_SHADOW+20..+27
    lsl.w #3,%d1
    lea copper_palettes(%pc),%a1
    adda.w %d1,%a1
    move.l (%a1)+,20(%a0)
    move.l (%a1)+,24(%a0)

    | Copy 16-byte Paula 4-channel state into OCS_SHADOW+28..+43
    lsl.w #4,%d2
    lea paula_rows(%pc),%a1
    adda.w %d2,%a1
    move.l (%a1)+,28(%a0)
    move.l (%a1)+,32(%a0)
    move.l (%a1)+,36(%a0)
    move.l (%a1)+,40(%a0)

    | Enforce hardware PIN_CH0 voice lock (preserves Track A kick stem)
    tst.b PIN_CH0(%a4)
    beq.s pin_done
    cmp.b #5,OCS_SHADOW+31(%a4)
    bne.s pin_done
    move.w #0x01ac,OCS_SHADOW+28(%a4)
    move.b #46,OCS_SHADOW+30(%a4)
    move.b #1,OCS_SHADOW+31(%a4)
pin_done:

    | Compute active_voices (0..4) and DMACON_AUDIO ($8000|bits or $0000)
    moveq #0,%d0            | voice count
    moveq #0,%d1            | dmacon mask
    moveq #0,%d2            | ch index 0..3
    lea 28(%a0),%a1
ch_loop:
    tst.b 3(%a1)            | stem_id
    beq.s ch_next
    tst.b 2(%a1)            | volume
    beq.s ch_next
    addq.b #1,%d0
    bset %d2,%d1
ch_next:
    addq.l #4,%a1
    addq.w #1,%d2
    cmp.w #4,%d2
    blo.s ch_loop

    move.b %d0,44(%a0)      | ACTIVE_VOICES
    tst.w %d1
    beq.s store_dmacon
    or.w #0x8000,%d1
store_dmacon:
    move.w %d1,18(%a0)      | DMACON_AUDIO

    | Compute sig_non_masking_ok (byte 45)
    clr.b 45(%a0)
    tst.b PLAYING(%a4)
    beq.s sig_done
    cmp.b #4,BAR(%a4)
    bne.s sig_done
    cmp.b #1,ACTIVE_PLAN(%a4)
    bne.s sig_done
    cmp.b #1,31(%a0)        | CH0 stem == STEM_A_KICK
    bne.s sig_done
    cmp.b #6,35(%a0)        | CH1 stem == STEM_B_LEAD
    bne.s sig_done
    move.b 34(%a0),%d0      | CH1 vol
    cmp.b 30(%a0),%d0       | CH1 vol > CH0 vol
    bls.s sig_done
    move.b #1,45(%a0)
sig_done:

    move.b CAND_VALID(%a4),46(%a0)
    move.b CAND_PLAN(%a4),47(%a0)

    | Compute 16-bit arrangement digest over 14 canonical/audio bytes:
    | [BAR, PLAYING, ACTIVE_PLAN, PIN_CH0, ACTUAL_HANDOFF_BAR, ACTIVE_VOICES,
    |  ch0.stem, ch0.vol, ch1.stem, ch1.vol, ch2.stem, ch2.vol, ch3.stem, ch3.vol]
    move.w #0x5a3c,%d0
    moveq #0,%d1
    move.b 0(%a0),%d1       | BAR
    bsr.s hash_step
    move.b 1(%a0),%d1       | PLAYING
    bsr.s hash_step
    move.b 7(%a0),%d1       | ACTIVE_PLAN
    bsr.s hash_step
    move.b 6(%a0),%d1       | PIN_CH0
    bsr.s hash_step
    move.b 9(%a0),%d1       | ACTUAL_HANDOFF_BAR
    bsr.s hash_step
    move.b 44(%a0),%d1      | ACTIVE_VOICES
    bsr.s hash_step
    move.b 31(%a0),%d1      | CH0 stem
    bsr.s hash_step
    move.b 30(%a0),%d1      | CH0 vol
    bsr.s hash_step
    move.b 35(%a0),%d1      | CH1 stem
    bsr.s hash_step
    move.b 34(%a0),%d1      | CH1 vol
    bsr.s hash_step
    move.b 39(%a0),%d1      | CH2 stem
    bsr.s hash_step
    move.b 38(%a0),%d1      | CH2 vol
    bsr.s hash_step
    move.b 43(%a0),%d1      | CH3 stem
    bsr.s hash_step
    move.b 42(%a0),%d1      | CH3 vol
    bsr.s hash_step
    move.w %d0,16(%a0)      | ARRANGEMENT_DIGEST
    rts

hash_step:
    rol.w #3,%d0
    eor.w %d1,%d0
    add.w #0x35,%d0
    rts

| --- DOS Write wrapper (returns Z set on success) ---
write:
    move.l %d7,%d1
    move.l %d3,%d4
    jsr DOS_WRITE(%a6)
    cmp.l %d4,%d0
    rts

done:
    moveq #0,%d5
    bra.s cleanup
io_error:
    moveq #20,%d5
cleanup:
    movea.l %a6,%a1
    movea.l 4.w,%a6
    jsr CLOSE_LIBRARY(%a6)
    move.l %d5,%d0
    bra.s exit
failed:
    moveq #20,%d0
exit:
    lea FRAME_SIZE(%sp),%sp
    movem.l (%sp)+,%d2-%d7/%a2-%a6
    rts

| --- Read-only PC-relative tables ---
    .even
prod_weights:
    .word -8, 2, 10, 0, 6   | Class 0 -> Plan 1 (SIG)
    .word 0, 2, -6, 1, 10   | Class 1 -> Plan 2 (DROP)
    .word 8, 2, 2, -1, 7    | Class 2 -> Plan 3 (HOLD)

copper_palettes:
    .word 0x0112, 0x0224, 0x0446, 0x0668  | 0 IDLE
    .word 0x0124, 0x0247, 0x047a, 0x08be  | 1 TRACK_A
    .word 0x0214, 0x0527, 0x094a, 0x0d7c  | 2 STAGING
    .word 0x0221, 0x0542, 0x0863, 0x0ca4  | 3 HANDOFF_HOLD
    .word 0x0134, 0x0368, 0x05ab, 0x09ef  | 4 HANDOFF_COMMIT
    .word 0x0132, 0x0264, 0x04a6, 0x08e9  | 5 TRACK_B
    .word 0x0122, 0x0244, 0x0466, 0x0799  | 6 OUTRO

| Each row = 16 bytes: 4 channels x (period.w, vol.b, stem_id.b)
paula_rows:
    | Row 0: SILENT
    .word 0x0000, 0x0000, 0x0000, 0x0000, 0x0000, 0x0000, 0x0000, 0x0000
    | Row 1: Bar 0 (A0)
    .word 0x01ac
    .byte 54, 1
    .word 0x0210
    .byte 46, 2
    .word 0x0000
    .byte 0, 0
    .word 0x0118
    .byte 34, 4
    | Row 2: Bar 1 (A1)
    .word 0x01ac
    .byte 54, 1
    .word 0x0210
    .byte 46, 2
    .word 0x0168
    .byte 38, 3
    .word 0x0118
    .byte 34, 4
    | Row 3: Bar 2 (ST)
    .word 0x01ac
    .byte 52, 1
    .word 0x0210
    .byte 44, 2
    .word 0x0000
    .byte 0, 0
    .word 0x0118
    .byte 34, 4
    | Row 4: Bar 3 (BR)
    .word 0x01ac
    .byte 50, 1
    .word 0x0210
    .byte 40, 2
    .word 0x0000
    .byte 0, 0
    .word 0x0104
    .byte 32, 8
    | Row 5: Bar 4..6 NONE_HOLD (Track A groove hold)
    .word 0x01ac
    .byte 52, 1
    .word 0x0210
    .byte 44, 2
    .word 0x0168
    .byte 36, 3
    .word 0x0118
    .byte 32, 4
    | Row 6: Bar 4 SIG (Signature bridge: A_KICK + B_LEAD unmasked + B_BASS + A_HAT)
    .word 0x01ac
    .byte 42, 1
    .word 0x0124
    .byte 60, 6
    .word 0x01e0
    .byte 46, 7
    .word 0x0118
    .byte 28, 4
    | Row 7: Bar 4 DROP (Thinned 3-voice Track B drop)
    .word 0x0198
    .byte 52, 5
    .word 0x0124
    .byte 62, 6
    .word 0x01e0
    .byte 50, 7
    .word 0x0000
    .byte 0, 0
    | Row 8: Bar 4 HOLD (Extended A/B groove trade)
    .word 0x01ac
    .byte 46, 1
    .word 0x0124
    .byte 58, 6
    .word 0x0210
    .byte 44, 2
    .word 0x0104
    .byte 34, 8
    | Row 9: Bar 5 B1
    .word 0x0198
    .byte 56, 5
    .word 0x0124
    .byte 60, 6
    .word 0x01e0
    .byte 48, 7
    .word 0x0104
    .byte 36, 8
    | Row 10: Bar 6 B2 SIG (reprises A_HAT on CH3)
    .word 0x0198
    .byte 58, 5
    .word 0x0124
    .byte 62, 6
    .word 0x01e0
    .byte 50, 7
    .word 0x0118
    .byte 30, 4
    | Row 11: Bar 6 B2 NORM
    .word 0x0198
    .byte 58, 5
    .word 0x0124
    .byte 62, 6
    .word 0x01e0
    .byte 50, 7
    .word 0x0104
    .byte 38, 8
    | Row 12: Bar 7 OU NONE_HOLD
    .word 0x01ac
    .byte 48, 1
    .word 0x0210
    .byte 44, 2
    .word 0x0000
    .byte 0, 0
    .word 0x0000
    .byte 0, 0
    | Row 13: Bar 7 OU B
    .word 0x0198
    .byte 48, 5
    .word 0x0124
    .byte 52, 6
    .word 0x0000
    .byte 0, 0
    .word 0x0000
    .byte 0, 0

dos_name:
    .asciz "dos.library"
help:
    .ascii "AfterHours: A auto T tick M mode I intent D seed P pin W step K keep U rev S skip L late Z stale X stop Q quit\n"
help_end:
hex_digits:
    .ascii "0123456789ABCDEF"
lw_2048:
    .ascii "2048"
lw_1536:
    .ascii "1536"
status_tags:
    .ascii "IDLEAUTOSTEPSTAGHANDLATESTALKEPTREVTSKIPSTOPDONENOOP"

panel:
    .ascii "B"
b_dig:
    .ascii "0/8 P"
p_dig:
    .ascii "0 A"
a_dig:
    .ascii "0 M"
m_dig:
    .ascii "0 I"
i_dig:
    .ascii "0 D"
d_dig:
    .ascii "0 N"
n_dig:
    .ascii "0 PL"
pl_dig:
    .ascii "0 AH"
ah_dig:
    .ascii "0 C"
cv_dig:
    .ascii "0:"
cp_dig:
    .ascii "0 S"
s_dig:
    .ascii "0 R"
r_dig:
    .ascii "0 LW"
lw_off:
    .ascii "2048 V"
v_dig:
    .ascii "0 NM"
nm_dig:
    .ascii "0 L"
l_dig:
    .ascii "0 U"
u_dig:
    .ascii "0 "
stat_off:
    .ascii "IDLE\n"
panel_end:
    .even
