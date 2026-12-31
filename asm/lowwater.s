| Low Water Amiga (#4). Position-independent 68000 Shell companion.
| Chapter 1 authored village + 3 verbs (Brace/Relay/Anchor) + 2 choices -> 4
| canonical histories + illustrated journal + distinct Paula motif phrases +
| optional bounded 3-step native 68000 integer look-back (never mutates
| canonical state; instant authored fallback on off/cancel/late/save).
|
| A4 frame layout (all word/long offsets even-aligned for 68000 safety):
.equ STAGE, 0               | 0..5 (0 arrival, 1 crossing, 2 gate, 3 aid, 4 return, 5 end)
.equ CHOICE1, 1             | 0..2 (1 ferry, 2 seeds)
.equ CHOICE2, 2             | 0..2 (1 reserve, 2 convoy)
.equ HISTORY_ID, 3          | 0..3
.equ SUPPLY, 4              | 1 or 3
.equ DELAY_CYCLES, 5        | 0 or 2
.equ JOURNAL_MASK, 6        | bit0=gate, bit1=aid, bit2=ending
.equ ENDING_REACHED, 7      | 0 or 1
.equ EVENT1_ID, 8           | 0..3 (1 BRC, 2 RLY, 3 ANC)
.equ EVENT2_ID, 9           | 0..2 (1 RES, 2 CNV)
.equ PROMISE_ID, 10         | 0..2 (1 FERRY, 2 SEEDS)
.equ VISITS, 11             | 1..9
.equ CURSOR, 12             | 0..3 journal cursor
.equ RETRIES, 13            | 0..9 crossing hazard retries
.equ MODEL_ENABLED, 14      | 0 or 1
.equ SEED, 15               | 0..7
.equ LB_STEP, 16            | 0..3
.equ LB_STATUS, 17          | 0 AUTH, 1 STEP, 2 MLOK, 3 LATE, 4 ABST
.equ LB_LINE, 18            | 0..3
.equ STATUS, 19             | 0..11 panel status code
.equ LB_SCORES, 20          | 3 signed words (+20..+25), even-aligned
.equ INPUT_BYTE, 26         | 1 byte Read buffer (+26; +27 pad)
.equ OCS_SHADOW, 28         | 40-byte Chip-RAM OCS/Paula/Journal shadow (+28..+67)
.equ DISPLAY, 68            | 80-byte panel buffer (+68..+147)
.equ FRAME_SIZE, 148        | multiple of 4 bytes (37 longwords)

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

    | Zero working frame (148 bytes = 37 longwords)
    movea.l %a4,%a0
    moveq #FRAME_SIZE/4-1,%d0
zero_frame:
    clr.l (%a0)+
    dbra %d0,zero_frame

    | Initial state: SUPPLY=3, VISITS=1
    move.b #3,SUPPLY(%a4)
    move.b #1,VISITS(%a4)

draw:
    bsr.w update_ocs

    | Copy template panel into DISPLAY(%a4)
    lea DISPLAY(%a4),%a0
    lea panel(%pc),%a1
    moveq #panel_end-panel-1,%d0
copy_panel:
    move.b (%a1)+,(%a0)+
    dbra %d0,copy_panel

    | Fill single-digit ASCII fields
    move.b STAGE(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+st_dig-panel(%a4)

    move.b HISTORY_ID(%a4),%d0
    and.b #3,%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+h_dig-panel(%a4)

    move.b CHOICE1(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+c1_dig-panel(%a4)

    move.b CHOICE2(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+c2_dig-panel(%a4)

    move.b SUPPLY(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+sp_dig-panel(%a4)

    move.b DELAY_CYCLES(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+dl_dig-panel(%a4)

    move.b JOURNAL_MASK(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+j_dig-panel(%a4)

    move.b EVENT1_ID(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+e1_dig-panel(%a4)

    move.b EVENT2_ID(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+e2_dig-panel(%a4)

    move.b PROMISE_ID(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+pr_dig-panel(%a4)

    move.b ENDING_REACHED(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+en_dig-panel(%a4)

    move.b VISITS(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+v_dig-panel(%a4)

    move.b MODEL_ENABLED(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+ml_dig-panel(%a4)

    move.b LB_STEP(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+lbs_dig-panel(%a4)

    move.b LB_STATUS(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+lbt_dig-panel(%a4)

    move.b LB_LINE(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+lbl_dig-panel(%a4)

    move.b CURSOR(%a4),%d0
    and.b #3,%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+cr_dig-panel(%a4)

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
    cmp.b #'B',%d0
    beq.s cmd_brace
    cmp.b #'R',%d0
    beq.s cmd_relay
    cmp.b #'A',%d0
    beq.s cmd_anchor
    cmp.b #'H',%d0
    beq.w cmd_hazard
    cmp.b #'1',%d0
    beq.w cmd_pick1
    cmp.b #'2',%d0
    beq.w cmd_pick2
    cmp.b #'E',%d0
    beq.w cmd_end
    cmp.b #'S',%d0
    beq.w cmd_save_reopen
    cmp.b #'N',%d0
    beq.w cmd_new_run
    cmp.b #'M',%d0
    beq.w cmd_toggle_ml
    cmp.b #'T',%d0
    beq.w cmd_seed
    cmp.b #'J',%d0
    beq.w cmd_cursor
    cmp.b #'L',%d0
    beq.w cmd_lb_step
    cmp.b #'K',%d0
    beq.w cmd_lb_all
    cmp.b #'U',%d0
    beq.w cmd_lb_late
    cmp.b #'X',%d0
    beq.w cmd_cancel
    bra.w draw

cmd_brace:
    moveq #1,%d1
    bra.s apply_verb
cmd_relay:
    moveq #2,%d1
    bra.s apply_verb
cmd_anchor:
    moveq #3,%d1
apply_verb:
    cmp.b #1,STAGE(%a4)
    bhi.s cmd_locked
    move.b %d1,EVENT1_ID(%a4)
    move.b #2,STAGE(%a4)
    move.b #1,STATUS(%a4)
    bra.w draw

cmd_hazard:
    cmp.b #1,STAGE(%a4)
    bhi.s cmd_locked
    move.b #1,STAGE(%a4)
    cmp.b #9,RETRIES(%a4)
    bhs.s haz_done
    addq.b #1,RETRIES(%a4)
haz_done:
    move.b #2,STATUS(%a4)
    bra.w draw

cmd_pick1:
    moveq #1,%d1
    bra.s apply_choice
cmd_pick2:
    moveq #2,%d1
apply_choice:
    cmp.b #2,STAGE(%a4)
    beq.s gate_choice
    cmp.b #3,STAGE(%a4)
    beq.s aid_choice
cmd_locked:
    move.b #4,STATUS(%a4)
    bra.w draw

gate_choice:
    move.b %d1,CHOICE1(%a4)
    move.b %d1,PROMISE_ID(%a4)
    ori.b #1,JOURNAL_MASK(%a4)
    move.b #3,STAGE(%a4)
    move.b #3,STATUS(%a4)
    bra.w draw

aid_choice:
    move.b %d1,CHOICE2(%a4)
    move.b %d1,EVENT2_ID(%a4)
    cmp.b #1,%d1
    bne.s aid_convoy
    move.b #1,SUPPLY(%a4)
    clr.b DELAY_CYCLES(%a4)
    bra.s aid_hist
aid_convoy:
    move.b #3,SUPPLY(%a4)
    move.b #2,DELAY_CYCLES(%a4)
aid_hist:
    move.b CHOICE1(%a4),%d0
    subq.b #1,%d0
    add.b %d0,%d0
    move.b %d1,%d2
    subq.b #1,%d2
    or.b %d2,%d0
    move.b %d0,HISTORY_ID(%a4)
    ori.b #2,JOURNAL_MASK(%a4)
    move.b #4,STAGE(%a4)
    bsr.w clear_lookback
    move.b #3,STATUS(%a4)
    bra.w draw

cmd_end:
    cmp.b #4,STAGE(%a4)
    bne.s cmd_locked
    move.b #5,STAGE(%a4)
    move.b #1,ENDING_REACHED(%a4)
    ori.b #4,JOURNAL_MASK(%a4)
    move.b #5,STATUS(%a4)
    bra.w draw

cmd_save_reopen:
    cmp.b #9,VISITS(%a4)
    bhs.s save_clr
    addq.b #1,VISITS(%a4)
save_clr:
    bsr.w clear_lookback
    move.b #6,STATUS(%a4)
    bra.w draw

cmd_new_run:
    clr.b STAGE(%a4)
    clr.b CHOICE1(%a4)
    clr.b CHOICE2(%a4)
    clr.b HISTORY_ID(%a4)
    move.b #3,SUPPLY(%a4)
    clr.b DELAY_CYCLES(%a4)
    clr.b JOURNAL_MASK(%a4)
    clr.b ENDING_REACHED(%a4)
    clr.b EVENT1_ID(%a4)
    clr.b EVENT2_ID(%a4)
    clr.b PROMISE_ID(%a4)
    clr.b RETRIES(%a4)
    bsr.w clear_lookback
    move.b #7,STATUS(%a4)
    bra.w draw

cmd_toggle_ml:
    eor.b #1,MODEL_ENABLED(%a4)
    bsr.w clear_lookback
    move.b #8,STATUS(%a4)
    bra.w draw

cmd_seed:
    move.b SEED(%a4),%d0
    addq.b #1,%d0
    and.b #7,%d0
    move.b %d0,SEED(%a4)
    bsr.w clear_lookback
    move.b #8,STATUS(%a4)
    bra.w draw

cmd_cursor:
    move.b CURSOR(%a4),%d0
    addq.b #1,%d0
    and.b #3,%d0
    move.b %d0,CURSOR(%a4)
    clr.b STATUS(%a4)
    bra.w draw

cmd_lb_step:
    bsr.w run_one_lb_step
    bra.w draw

cmd_lb_all:
    tst.b MODEL_ENABLED(%a4)
    beq.s cmd_lb_step
    cmp.b #3,LB_STEP(%a4)
    blo.s lb_all_loop
    bsr.w clear_lookback
lb_all_loop:
    bsr.w run_one_lb_step
    cmp.b #3,LB_STEP(%a4)
    blo.s lb_all_loop
    bra.w draw

cmd_lb_late:
    bsr.w clear_lookback
    move.b #3,LB_STATUS(%a4)
    move.b #11,STATUS(%a4)
    bra.w draw

cmd_cancel:
    bsr.w clear_lookback
    move.b #10,STATUS(%a4)
    bra.w draw

| Clear all ephemeral look-back state (never touches canonical fields)
clear_lookback:
    clr.b LB_STEP(%a4)
    clr.b LB_STATUS(%a4)
    clr.b LB_LINE(%a4)
    clr.w LB_SCORES(%a4)
    clr.w LB_SCORES+2(%a4)
    clr.w LB_SCORES+4(%a4)
    rts

| Bounded 3-step native 68000 integer look-back kernel (signed 16-bit muls.w)
run_one_lb_step:
    tst.b MODEL_ENABLED(%a4)
    bne.s lb_ml_on
    bsr.s clear_lookback
    bra.w lb_done
lb_ml_on:
    cmp.b #3,LB_STEP(%a4)
    blo.s lb_step_ready
    bsr.s clear_lookback
lb_step_ready:
    moveq #0,%d0
    move.b LB_STEP(%a4),%d0
    move.w %d0,%d5
    mulu #12,%d0
    lea lb_weights(%pc),%a1
    adda.w %d0,%a1

    move.w 8(%a1),%d3

    moveq #0,%d1
    move.b HISTORY_ID(%a4),%d1
    and.b #3,%d1
    add.w %d1,%d1
    subq.w #3,%d1
    muls.w 0(%a1),%d1
    add.w %d1,%d3

    moveq #0,%d1
    move.b EVENT1_ID(%a4),%d1
    subq.w #2,%d1
    muls.w 2(%a1),%d1
    add.w %d1,%d3

    moveq #0,%d1
    move.b EVENT2_ID(%a4),%d1
    add.w %d1,%d1
    subq.w #3,%d1
    muls.w 4(%a1),%d1
    add.w %d1,%d3

    moveq #0,%d1
    move.b PROMISE_ID(%a4),%d1
    add.w %d1,%d1
    subq.w #3,%d1
    muls.w 6(%a1),%d1
    add.w %d1,%d3

    moveq #0,%d1
    move.b SEED(%a4),%d1
    and.b #7,%d1
    muls.w 10(%a1),%d1
    add.w %d1,%d3

    move.w %d5,%d1
    add.w %d1,%d1
    lea LB_SCORES(%a4),%a0
    move.w %d3,(%a0,%d1.w)

    addq.b #1,LB_STEP(%a4)
    cmp.b #3,LB_STEP(%a4)
    bhs.s lb_finalize
    move.b #1,LB_STATUS(%a4)
    clr.b LB_LINE(%a4)
    bra.s lb_done

lb_finalize:
    cmp.b #4,STAGE(%a4)
    blo.s lb_abstain
    tst.b EVENT1_ID(%a4)
    beq.s lb_abstain
    tst.b EVENT2_ID(%a4)
    beq.s lb_abstain
    tst.b PROMISE_ID(%a4)
    beq.s lb_abstain

    lea LB_SCORES(%a4),%a0
    moveq #0,%d0
    move.w 0(%a0),%d1
    move.w 2(%a0),%d2
    cmp.w %d1,%d2
    ble.s lb_chk2
    move.w %d2,%d1
    moveq #1,%d0
lb_chk2:
    move.w 4(%a0),%d2
    cmp.w %d1,%d2
    ble.s lb_chk_thresh
    move.w %d2,%d1
    moveq #2,%d0
lb_chk_thresh:
    cmp.w #4,%d1
    blt.s lb_abstain
    addq.b #1,%d0
    move.b %d0,LB_LINE(%a4)
    move.b #2,LB_STATUS(%a4)
    bra.s lb_done

lb_abstain:
    move.b #4,LB_STATUS(%a4)
    clr.b LB_LINE(%a4)
lb_done:
    move.b #9,STATUS(%a4)
    rts

| Populate 40-byte Chip-RAM OCS/Paula/Journal shadow at OCS_SHADOW(%a4)
update_ocs:
    lea OCS_SHADOW(%a4),%a0
    moveq #9,%d0
clr_ocs:
    clr.l (%a0)+
    dbra %d0,clr_ocs

    lea OCS_SHADOW(%a4),%a0
    move.b STAGE(%a4),0(%a0)
    move.b CHOICE1(%a4),1(%a0)
    move.b CHOICE2(%a4),2(%a0)
    move.b HISTORY_ID(%a4),%d0
    and.b #3,%d0
    move.b %d0,3(%a0)
    move.b SUPPLY(%a4),4(%a0)
    move.b DELAY_CYCLES(%a4),5(%a0)
    move.b JOURNAL_MASK(%a4),6(%a0)
    move.b ENDING_REACHED(%a4),7(%a0)
    move.b EVENT1_ID(%a4),8(%a0)
    move.b EVENT2_ID(%a4),9(%a0)
    move.b PROMISE_ID(%a4),10(%a0)
    move.b VISITS(%a4),11(%a0)

    move.b MODEL_ENABLED(%a4),12(%a0)
    move.b LB_STEP(%a4),13(%a0)
    move.b LB_STATUS(%a4),14(%a0)
    move.b LB_LINE(%a4),15(%a0)

    | Canonical 16-bit state digest over ocs[0..12] ONLY
    move.w #0x5a3c,%d0
    moveq #11,%d1
    movea.l %a0,%a1
hash_loop:
    rol.w #3,%d0
    moveq #0,%d2
    move.b (%a1)+,%d2
    eor.w %d2,%d0
    add.w #0x0101,%d0
    dbra %d1,hash_loop
    move.w %d0,16(%a0)

    | Copper 4-word palette (+18..+25) and 3 Paula voices (+26..+37)
    cmp.b #4,STAGE(%a4)
    bhs.s ocs_history
    lea arrival_pal(%pc),%a1
    lea arrival_paula(%pc),%a2
    bra.s ocs_copy_media
ocs_history:
    moveq #0,%d1
    move.b HISTORY_ID(%a4),%d1
    and.b #3,%d1
    move.w %d1,%d2
    lsl.w #3,%d2                | history * 8 bytes (4 words)
    lea history_pals(%pc),%a1
    adda.w %d2,%a1
    mulu #12,%d1                | history * 12 bytes (3 voices x 4 bytes)
    lea history_paula(%pc),%a2
    adda.w %d1,%a2

ocs_copy_media:
    move.w (%a1)+,18(%a0)
    move.w (%a1)+,20(%a0)
    move.w (%a1)+,22(%a0)
    move.w (%a1)+,24(%a0)

    move.l (%a2)+,26(%a0)
    move.l (%a2)+,30(%a0)
    move.l (%a2)+,34(%a0)

    move.b CURSOR(%a4),%d0
    and.b #3,%d0
    move.b %d0,38(%a0)
    move.b RETRIES(%a4),39(%a0)
    rts

write:
    move.l %d7,%d1
    move.l %d3,%d4
    jsr DOS_WRITE(%a6)
    cmp.l %d4,%d0
    rts

done:
    moveq #0,%d5
    bra.s close_dos
io_error:
    moveq #20,%d5
close_dos:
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

dos_name:
    .asciz "dos.library"
help:
    .ascii "LowWater: B/R/A verbs H retry 1/2 choice E end S save N new M ml L/K/U/X lb J cur Q quit\n"
help_end:
panel:
    .ascii "LW ST "
st_dig:
    .ascii "0 H "
h_dig:
    .ascii "0 C "
c1_dig:
    .ascii "0/"
c2_dig:
    .ascii "0 SP "
sp_dig:
    .ascii "3 DL "
dl_dig:
    .ascii "0 J "
j_dig:
    .ascii "0 EV "
e1_dig:
    .ascii "0/"
e2_dig:
    .ascii "0 PR "
pr_dig:
    .ascii "0 EN "
en_dig:
    .ascii "0 V "
v_dig:
    .ascii "1 ML "
ml_dig:
    .ascii "0 LB "
lbs_dig:
    .ascii "0:"
lbt_dig:
    .ascii "0:"
lbl_dig:
    .ascii "0 CR "
cr_dig:
    .ascii "0 "
stat_off:
    .ascii "OK  \n"
panel_end:
    .if panel_end-panel > FRAME_SIZE-DISPLAY
    .error "panel exceeds display buffer"
    .endif
status_tags:
    .ascii "OK  "
    .ascii "VERB"
    .ascii "RTRY"
    .ascii "CHOC"
    .ascii "LOCK"
    .ascii "END "
    .ascii "SAVE"
    .ascii "NEW "
    .ascii "ML  "
    .ascii "LB  "
    .ascii "CANC"
    .ascii "LATE"
.align 2
lb_weights:
    .word -3, -4, -2, -3, 6, 0
    .word 3, 4, -1, 3, 6, 0
    .word 0, 1, 6, 0, 7, 1
arrival_pal:
    .word 0x0124, 0x0346, 0x0568, 0x09ac
history_pals:
    .word 0x0134, 0x0468, 0x089a, 0x0ec6
    .word 0x0124, 0x0356, 0x0678, 0x0cb5
    .word 0x0132, 0x0364, 0x0685, 0x0bd6
    .word 0x0232, 0x0454, 0x0786, 0x0ca7
arrival_paula:
    .word 0x01c0
    .byte 32, 0
    .word 0x0140
    .byte 24, 0
    .word 0x0180
    .byte 20, 0
history_paula:
    | H0
    .word 0x01a0
    .byte 36, 1
    .word 0x0118
    .byte 28, 1
    .word 0x0160
    .byte 22, 1
    | H1
    .word 0x01b0
    .byte 34, 2
    .word 0x0128
    .byte 26, 2
    .word 0x0170
    .byte 24, 2
    | H2
    .word 0x0190
    .byte 36, 3
    .word 0x0108
    .byte 30, 3
    .word 0x0150
    .byte 20, 3
    | H3
    .word 0x01c8
    .byte 32, 4
    .word 0x0138
    .byte 24, 4
    .word 0x0188
    .byte 22, 4
.balign 4, 0
