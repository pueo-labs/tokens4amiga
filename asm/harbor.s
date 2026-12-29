| Baked-Camera Harbor Survey (#6). Position-independent 68000 Shell companion.
| Turns around a foggy harbor beacon (8 angles: N, NE, E, SE, S, SW, W, NW).
| Only angle 3 (SE slip) reveals the missing mooring clue; angle 6 (W) reveals
| the breakwater chain clue. Idempotent journal survives leave/reopen (E).
| Writes a 32-byte OCS/Blitter/Paula hardware shadow block in Chip RAM.
|
| A4 frame layout (all word/long offsets even-aligned for 68000 safety):
.equ MODE, 0                | 0 BAKED, 1 WIRE, 2 FIXED
.equ ANGLE, 1               | 0..7 compass angle
.equ JOURNAL_MASK, 2        | bit0=SLIP, bit1=BREAKWATER
.equ JOURNAL_CNT, 3         | 0..2 unique recorded clues
.equ REPORT_FILED, 4        | 0 or 1
.equ VISITS, 5              | 1..9
.equ STATUS, 6              | 0 OK, 1 ADD, 2 DUP, 3 NONE, 4 FILE, 5 LOCK, 6 OPEN
.equ OCS_SHADOW, 8          | 32-byte Chip-RAM OCS/Blitter/Paula shadow (+8..+39)
.equ INPUT_BYTE, 40         | 1 byte Read buffer
.equ DISPLAY, 42            | 52-byte panel buffer
.equ FRAME_SIZE, 100        | multiple of 4 bytes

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
    beq failed
    movea.l %d0,%a6
    jsr DOS_INPUT(%a6)
    move.l %d0,%d6
    beq io_error
    jsr DOS_OUTPUT(%a6)
    move.l %d0,%d7
    beq io_error

    lea help(%pc),%a0
    move.l %a0,%d2
    move.l #help_end-help,%d3
    bsr.w write
    bne.w io_error

    | Zero working frame (100 bytes = 25 longwords)
    movea.l %a4,%a0
    moveq #FRAME_SIZE/4-1,%d0
zero_frame:
    clr.l (%a0)+
    dbra %d0,zero_frame

    | Initial state: MODE=0 (BAKED), ANGLE=0 (N), VISITS=1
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

    | Mode tag (5 bytes)
    moveq #0,%d0
    move.b MODE(%a4),%d0
    mulu #5,%d0
    lea mode_tags(%pc),%a1
    adda.w %d0,%a1
    lea DISPLAY+md_off-panel(%a4),%a0
    moveq #4,%d1
copy_mode:
    move.b (%a1)+,(%a0)+
    dbra %d1,copy_mode

    | Angle digit + 2-byte compass heading
    moveq #0,%d0
    move.b ANGLE(%a4),%d0
    and.b #7,%d0
    move.b %d0,%d1
    add.b #'0',%d1
    move.b %d1,DISPLAY+ang_off-panel(%a4)
    add.w %d0,%d0
    lea compass_tags(%pc),%a1
    adda.w %d0,%a1
    move.b (%a1)+,DISPLAY+dir_off-panel(%a4)
    move.b (%a1),DISPLAY+dir_off-panel+1(%a4)

    | Visible clue tag (4 bytes)
    bsr.w visible_clue
    lea vis_fog(%pc),%a1
    cmp.b #1,%d0
    bne.s not_vis_slip
    lea vis_slip(%pc),%a1
    bra.s copy_vis
not_vis_slip:
    cmp.b #2,%d0
    bne.s copy_vis
    lea vis_chin(%pc),%a1
copy_vis:
    lea DISPLAY+vis_off-panel(%a4),%a0
    bsr.w copy4

    | Journal count, mask, filed flag, visits digits
    move.b JOURNAL_CNT(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+j_off-panel(%a4)
    move.b JOURNAL_MASK(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+m_off-panel(%a4)
    move.b REPORT_FILED(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+f_off-panel(%a4)
    move.b VISITS(%a4),%d0
    add.b #'0',%d0
    move.b %d0,DISPLAY+v_off-panel(%a4)

    | Status tag (4 bytes)
    moveq #0,%d0
    move.b STATUS(%a4),%d0
    lsl.w #2,%d0
    lea status_tags(%pc),%a1
    adda.w %d0,%a1
    lea DISPLAY+st_off-panel(%a4),%a0
    bsr.w copy4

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
    beq.s turn_left
    cmp.b #'L',%d0
    beq.s turn_left
    cmp.b #'D',%d0
    beq.s turn_right
    cmp.b #'R',%d0
    beq.s turn_right
    cmp.b #'V',%d0
    beq.s next_mode
    cmp.b #'I',%d0
    beq.s inspect_view
    cmp.b #' ',%d0
    beq.s inspect_view
    cmp.b #'G',%d0
    beq.w file_report
    cmp.b #'E',%d0
    beq.w leave_reopen
    bra.w draw

turn_left:
    cmp.b #2,MODE(%a4)
    beq.s turn_done
    move.b ANGLE(%a4),%d0
    addq.b #7,%d0
    and.b #7,%d0
    move.b %d0,ANGLE(%a4)
turn_done:
    clr.b STATUS(%a4)
    bra.w draw

turn_right:
    cmp.b #2,MODE(%a4)
    beq.s turn_done
    move.b ANGLE(%a4),%d0
    addq.b #1,%d0
    and.b #7,%d0
    move.b %d0,ANGLE(%a4)
    clr.b STATUS(%a4)
    bra.w draw

next_mode:
    move.b MODE(%a4),%d0
    addq.b #1,%d0
    cmp.b #3,%d0
    blo.s mode_ok
    moveq #0,%d0
mode_ok:
    move.b %d0,MODE(%a4)
    cmp.b #2,%d0
    bne.s mode_done
    clr.b ANGLE(%a4)
mode_done:
    clr.b STATUS(%a4)
    bra.w draw

inspect_view:
    bsr.w visible_clue
    tst.b %d0
    bne.s clue_found
    move.b #3,STATUS(%a4)
    bra.w draw
clue_found:
    move.b JOURNAL_MASK(%a4),%d1
    and.b %d0,%d1
    beq.s clue_new
    move.b #2,STATUS(%a4)
    bra.w draw
clue_new:
    or.b %d0,JOURNAL_MASK(%a4)
    addq.b #1,JOURNAL_CNT(%a4)
    move.b #1,STATUS(%a4)
    bra.w draw

file_report:
    move.b JOURNAL_MASK(%a4),%d0
    and.b #1,%d0
    beq.s need_slip
    move.b #1,REPORT_FILED(%a4)
    move.b #4,STATUS(%a4)
    bra.w draw
need_slip:
    move.b #5,STATUS(%a4)
    bra.w draw

leave_reopen:
    clr.b ANGLE(%a4)
    move.b VISITS(%a4),%d0
    addq.b #1,%d0
    cmp.b #9,%d0
    bls.s visit_ok
    moveq #9,%d0
visit_ok:
    move.b %d0,VISITS(%a4)
    move.b #6,STATUS(%a4)
    bra.w draw

| Return visible clue bit in D0.b (0=none, 1=SLIP at angle 3, 2=BREAKWATER at angle 6).
| FIXED mode (2) locks camera to N so occluded clues are hidden.
visible_clue:
    cmp.b #2,MODE(%a4)
    beq.s vc_none
    move.b ANGLE(%a4),%d0
    and.b #7,%d0
    cmp.b #3,%d0
    beq.s vc_slip
    cmp.b #6,%d0
    beq.s vc_chain
vc_none:
    moveq #0,%d0
    rts
vc_slip:
    moveq #1,%d0
    rts
vc_chain:
    moveq #2,%d0
    rts

| Populate 32-byte Chip-RAM OCS/Blitter/Paula shadow at OCS_SHADOW(%a4)
update_ocs:
    lea OCS_SHADOW(%a4),%a0
    moveq #7,%d0
clr_ocs:
    clr.l (%a0)+
    dbra %d0,clr_ocs

    lea OCS_SHADOW(%a4),%a0
    move.b MODE(%a4),0(%a0)
    moveq #0,%d1
    move.b ANGLE(%a4),%d1
    and.b #7,%d1
    move.b %d1,1(%a0)
    lea view_sigs(%pc),%a1
    move.b (%a1,%d1.w),2(%a0)
    bsr.s visible_clue
    move.b %d0,3(%a0)
    move.b JOURNAL_MASK(%a4),4(%a0)
    move.b JOURNAL_CNT(%a4),5(%a0)
    move.b REPORT_FILED(%a4),6(%a0)
    move.b VISITS(%a4),7(%a0)

    | Blitter copy count at +8 (u16 BE)
    moveq #48,%d2
    cmp.b #1,MODE(%a4)
    bne.s not_wire_blit
    moveq #24,%d2
    bra.s store_blit
not_wire_blit:
    cmp.b #2,MODE(%a4)
    bne.s store_blit
    moveq #0,%d2
store_blit:
    move.w %d2,8(%a0)

    | 4-color Copper fog/beacon palette at +10..+18
    move.w #0x0123,10(%a0)
    move.w #0x0235,12(%a0)
    move.w #0x0567,14(%a0)
    move.w %d1,%d2
    add.w %d2,%d2
    lea lamp_colors(%pc),%a1
    move.w (%a1,%d2.w),16(%a0)

    | 2 Paula channels at +18..+26
    move.w %d1,%d2
    lsl.w #3,%d2
    add.w #0x01a0,%d2
    move.w %d2,18(%a0)
    move.b #36,20(%a0)
    move.b #1,21(%a0)

    move.w #0x0140,%d2
    tst.b 3(%a0)
    beq.s store_bell
    move.w #0x0110,%d2
store_bell:
    move.w %d2,22(%a0)
    move.b #28,24(%a0)
    move.b #1,25(%a0)
    rts

copy4:
    move.b (%a1)+,(%a0)+
    move.b (%a1)+,(%a0)+
    move.b (%a1)+,(%a0)+
    move.b (%a1)+,(%a0)+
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
    .ascii "HarborSurvey: A/D turn I clue G file E reopen V mode Q quit\n"
help_end:
panel:
    .ascii "H "
md_off:
    .ascii "BAKED ANG "
ang_off:
    .ascii "0 "
dir_off:
    .ascii "N  VIS "
vis_off:
    .ascii "FOG  J "
j_off:
    .ascii "0 M "
m_off:
    .ascii "0 F "
f_off:
    .ascii "0 V "
v_off:
    .ascii "1 "
st_off:
    .ascii "OK  \n"
panel_end:
mode_tags:
    .ascii "BAKED"
    .ascii "WIRE "
    .ascii "FIXED"
compass_tags:
    .ascii "N NEE SES SWW NW"
vis_fog:
    .ascii "FOG "
vis_slip:
    .ascii "SLIP"
vis_chin:
    .ascii "CHIN"
status_tags:
    .ascii "OK  "
    .ascii "ADD "
    .ascii "DUP "
    .ascii "NONE"
    .ascii "FILE"
    .ascii "LOCK"
    .ascii "OPEN"
view_sigs:
    .byte 0x19, 0x2c, 0x3f, 0x4a, 0x5d, 0x6e, 0x71, 0x84
.align 2
lamp_colors:
    .word 0x0dc6, 0x0ec7, 0x0fd8, 0x0fe9, 0x0dc6, 0x0ba5, 0x0984, 0x0ba5
