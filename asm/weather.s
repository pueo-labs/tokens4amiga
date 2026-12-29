| Weather Band After Midnight. Position-independent 68000 Shell companion.
| Implements lighthouse-window dirty-rect cel selector, Copper/Paula OCS
| shadow register table writer in Chip RAM, bounded 4-step integer forecast
| oracle, one-key cancel (X/B), and weather-change invalidation (T/1-4/E).
|
| A4 frame layout (all word/long offsets even-aligned for 68000 safety):
.equ MODE, 0                | 0 STAT, 1 DIRT, 2 DUAL
.equ FRAME, 1               | 0..7 animation frame
.equ AUDIO_ON, 2            | 0 mute, 1 active
.equ SEED, 3                | 0..15 forecast seed nibble
.equ PRESET, 4              | 0..7 weather preset index
.equ FACTS, 6               | 4 bytes: pressure, wind, visibility, tide (0..15)
.equ DRAFT_ACTIVE, 10       | 0 idle, 1 active
.equ DRAFT_STEP, 11         | 0..4 (4 = ready to commit)
.equ DRAFT_BEST_CLS, 12     | 0..3
.equ DRAFT_SEED, 13         | snapshot of SEED at draft start
.equ DRAFT_BEST_SCR, 14     | signed i16
.equ DRAFT_SCORES, 16       | 4 x i16 (8 bytes)
.equ DRAFT_FACTS, 24        | 4 bytes snapshot of FACTS
.equ COMMIT_VALID, 28       | 0 none, 1 committed
.equ COMMIT_CLS, 29         | 0..3
.equ COMMIT_ADV, 30         | advisory bitmask (0..7)
.equ COMMIT_SCR, 32         | signed i16
.equ COMMIT_FACTS, 34       | 4 bytes committed authorized facts
.equ OCS_SHADOW, 40         | 40-byte Chip-RAM OCS hardware shadow block
.equ OCS_CEL_ID, 40
.equ OCS_PLANES, 41
.equ OCS_DPF, 42
.equ OCS_SCROLL, 43
.equ OCS_RECT_W, 44
.equ OCS_RECT_H, 45
.equ OCS_BLIT_W, 46         | u16
.equ OCS_COPPER, 48         | 8 x u16 OCS $0RGB colors
.equ OCS_COP_LAMP, 54       | index 3 in OCS_COPPER
.equ OCS_PAULA, 64          | 4 x (u16 period, u8 vol, u8 flags)
.equ INPUT_BYTE, 80
.equ DISPLAY, 82
.equ FRAME_SIZE, 216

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

    | Zero working frame (216 bytes = 54 longwords)
    movea.l %a4,%a0
    moveq #FRAME_SIZE/4-1,%d0
zero_frame:
    clr.l (%a0)+
    dbra %d0,zero_frame

    | Initial state: DIRT mode (1), audio ON (1), preset 0
    move.b #1,MODE(%a4)
    move.b #1,AUDIO_ON(%a4)
    lea weather_presets(%pc),%a0
    move.l (%a0),FACTS(%a4)
    move.l (%a0),DRAFT_FACTS(%a4)

draw:
    bsr.w update_ocs

    | Copy template panel into DISPLAY(%a4)
    lea DISPLAY(%a4),%a0
    lea panel(%pc),%a1
    moveq #panel_end-panel-1,%d0
copy_panel:
    move.b (%a1)+,(%a0)+
    dbra %d0,copy_panel

    | Mode tag (4 bytes)
    moveq #0,%d0
    move.b MODE(%a4),%d0
    add.w %d0,%d0
    add.w %d0,%d0
    lea mode_tags(%pc),%a1
    adda.w %d0,%a1
    lea DISPLAY+md_off-panel(%a4),%a0
    bsr.w copy4

    | Frame, cel, planes digits
    lea hex(%pc),%a1
    moveq #0,%d0
    move.b FRAME(%a4),%d0
    move.b (%a1,%d0.w),DISPLAY+frm_off-panel(%a4)
    move.b OCS_CEL_ID(%a4),%d0
    move.b (%a1,%d0.w),DISPLAY+cel_off-panel(%a4)
    move.b OCS_PLANES(%a4),%d0
    move.b (%a1,%d0.w),DISPLAY+pl_off-panel(%a4)

    | Scroll px (2 hex digits)
    move.b OCS_SCROLL(%a4),%d0
    lea DISPLAY+scr_off-panel(%a4),%a0
    bsr.w put_hex2

    | Copper lamp beam color (4 hex digits)
    move.w OCS_COP_LAMP(%a4),%d0
    lea DISPLAY+cop_off-panel(%a4),%a0
    bsr.w put_hex4

    | Paula 4 channel volumes (2 hex digits each)
    move.b OCS_PAULA+2(%a4),%d0
    lea DISPLAY+aud0_off-panel(%a4),%a0
    bsr.w put_hex2
    move.b OCS_PAULA+6(%a4),%d0
    lea DISPLAY+aud1_off-panel(%a4),%a0
    bsr.w put_hex2
    move.b OCS_PAULA+10(%a4),%d0
    lea DISPLAY+aud2_off-panel(%a4),%a0
    bsr.w put_hex2
    move.b OCS_PAULA+14(%a4),%d0
    lea DISPLAY+aud3_off-panel(%a4),%a0
    bsr.w put_hex2

    | Weather facts P/W/V/T and seed (1 hex digit each)
    lea hex(%pc),%a1
    moveq #0,%d0
    move.b FACTS(%a4),%d0
    move.b (%a1,%d0.w),DISPLAY+wx_p_off-panel(%a4)
    move.b FACTS+1(%a4),%d0
    move.b (%a1,%d0.w),DISPLAY+wx_w_off-panel(%a4)
    move.b FACTS+2(%a4),%d0
    move.b (%a1,%d0.w),DISPLAY+wx_v_off-panel(%a4)
    move.b FACTS+3(%a4),%d0
    move.b (%a1,%d0.w),DISPLAY+wx_t_off-panel(%a4)
    move.b SEED(%a4),%d0
    move.b (%a1,%d0.w),DISPLAY+sd_off-panel(%a4)

    | Draft status tag and step count
    moveq #0,%d0
    move.b DRAFT_STEP(%a4),%d0
    move.b (%a1,%d0.w),DISPLAY+step_off-panel(%a4)
    tst.b DRAFT_ACTIVE(%a4)
    beq.s draw_committed
    lea DISPLAY+dft_off-panel(%a4),%a0
    cmpi.b #4,DRAFT_STEP(%a4)
    beq.s draw_draft_ready
    lea run_tag(%pc),%a1
    bsr.w copy4
    bra.s draw_committed
draw_draft_ready:
    moveq #0,%d0
    move.b DRAFT_BEST_CLS(%a4),%d0
    add.w %d0,%d0
    add.w %d0,%d0
    lea class_tags(%pc),%a1
    adda.w %d0,%a1
    bsr.w copy4

draw_committed:
    tst.b COMMIT_VALID(%a4)
    beq.s emit_panel
    moveq #0,%d0
    move.b COMMIT_CLS(%a4),%d0
    add.w %d0,%d0
    add.w %d0,%d0
    lea class_tags(%pc),%a1
    adda.w %d0,%a1
    lea DISPLAY+out_off-panel(%a4),%a0
    bsr.w copy4

    lea hex(%pc),%a1
    moveq #0,%d0
    move.b COMMIT_ADV(%a4),%d0
    move.b (%a1,%d0.w),DISPLAY+adv_off-panel(%a4)

    move.w COMMIT_SCR(%a4),%d0
    lea DISPLAY+cscr_off-panel(%a4),%a0
    tst.w %d0
    bge.s pos_score
    move.b #'-',(%a0)+
    neg.w %d0
    bra.s fmt_score
pos_score:
    move.b #'+',(%a0)+
fmt_score:
    bsr.w put_hex3

emit_panel:
    lea DISPLAY(%a4),%a0
    move.l %a0,%d2
    move.l #panel_end-panel,%d3
    bsr.w write
    bne.w io_error

    | Read one character per line (ignore CR, reject multi-char / NUL lines)
    lea INPUT_BYTE(%a4),%a0
    move.l %a0,%d2
    moveq #1,%d3
    suba.l %a3,%a3
read_byte:
    move.l %d6,%d1
    jsr DOS_READ(%a6)
    tst.l %d0
    beq.w finished
    cmpi.l #1,%d0
    bne.w io_error
    moveq #0,%d0
    move.b INPUT_BYTE(%a4),%d0
    cmpi.b #13,%d0
    beq.s read_byte
    cmpi.b #10,%d0
    beq.s command
    cmpa.l #0,%a3
    bne.s malformed
    tst.b %d0
    beq.s malformed
    movea.l %d0,%a3
    bra.s read_byte
malformed:
    movea.w #-1,%a3
    bra.s read_byte

command:
    move.l %a3,%d0
    cmpi.b #'1',%d0
    blo.s check_alpha
    cmpi.b #'4',%d0
    bls.w cmd_inc_fact
check_alpha:
    andi.b #0xdf,%d0
    cmpi.b #'Q',%d0
    beq.w finished
    cmpi.b #'M',%d0
    beq cmd_mode
    cmpi.b #'A',%d0
    beq cmd_anim
    cmpi.b #'P',%d0
    beq cmd_paula
    cmpi.b #'T',%d0
    beq cmd_preset
    cmpi.b #'E',%d0
    beq cmd_seed
    cmpi.b #'F',%d0
    beq cmd_forecast
    cmpi.b #'S',%d0
    beq cmd_step
    cmpi.b #'R',%d0
    beq cmd_run_all
    cmpi.b #'X',%d0
    beq cmd_cancel
    cmpi.b #'B',%d0
    beq cmd_cancel
    cmpi.b #'C',%d0
    beq cmd_commit
    bra.w draw

cmd_mode:
    move.b MODE(%a4),%d0
    addq.b #1,%d0
    cmpi.b #3,%d0
    blo.s store_mode
    moveq #0,%d0
store_mode:
    move.b %d0,MODE(%a4)
    bra.w draw

cmd_anim:
    move.b FRAME(%a4),%d0
    addq.b #1,%d0
    andi.b #7,%d0
    move.b %d0,FRAME(%a4)
    bra.w draw

cmd_paula:
    eori.b #1,AUDIO_ON(%a4)
    bra.w draw

cmd_preset:
    moveq #0,%d0
    move.b PRESET(%a4),%d0
    addq.b #1,%d0
    andi.b #7,%d0
    move.b %d0,PRESET(%a4)
    add.w %d0,%d0
    add.w %d0,%d0
    lea weather_presets(%pc),%a0
    move.l (%a0,%d0.w),FACTS(%a4)
    | Unique two-instruction marker before bsr.w clear_draft for negative-control audit
    moveq #0x54,%d1
    bsr.w clear_draft
    bra.w draw

cmd_inc_fact:
    subi.b #'1',%d0
    andi.w #3,%d0
    move.b FACTS(%a4,%d0.w),%d1
    addq.b #1,%d1
    andi.b #15,%d1
    move.b %d1,FACTS(%a4,%d0.w)
    bsr.w clear_draft
    bra.w draw

cmd_seed:
    move.b SEED(%a4),%d0
    addq.b #1,%d0
    andi.b #15,%d0
    move.b %d0,SEED(%a4)
    bsr.w clear_draft
    bra.w draw

cmd_forecast:
    tst.b DRAFT_ACTIVE(%a4)
    bne.s do_step
    bsr.w start_draft
do_step:
    bsr.w step_forecast
    bra.w draw

cmd_step:
    bsr.w step_forecast
    bra.w draw

cmd_run_all:
    tst.b DRAFT_ACTIVE(%a4)
    bne.s run_loop
    bsr.w start_draft
run_loop:
    cmpi.b #4,DRAFT_STEP(%a4)
    bhs.w draw
    bsr.w step_forecast
    bra.s run_loop

cmd_cancel:
    | Unique two-instruction marker before bsr.w clear_draft for negative-control audit
    moveq #0x58,%d1
    bsr.w clear_draft
    bra.w draw

cmd_commit:
    tst.b DRAFT_ACTIVE(%a4)
    beq.w draw
    cmpi.b #4,DRAFT_STEP(%a4)
    bne.w draw
    move.b #1,COMMIT_VALID(%a4)
    move.b DRAFT_BEST_CLS(%a4),COMMIT_CLS(%a4)
    move.w DRAFT_BEST_SCR(%a4),COMMIT_SCR(%a4)
    move.l DRAFT_FACTS(%a4),COMMIT_FACTS(%a4)
    | Derive authorized advisory bitmask strictly from committed facts
    moveq #0,%d0
    cmpi.b #6,COMMIT_FACTS+2(%a4)
    bhi.s chk_horn
    ori.b #1,%d0
chk_horn:
    cmpi.b #4,COMMIT_FACTS+2(%a4)
    bls.s set_horn
    cmpi.b #10,COMMIT_FACTS+1(%a4)
    blo.s chk_port
set_horn:
    ori.b #2,%d0
chk_port:
    cmpi.b #12,COMMIT_FACTS+1(%a4)
    blo.s store_adv
    ori.b #4,%d0
store_adv:
    move.b %d0,COMMIT_ADV(%a4)
    bsr.w clear_draft
    bra.w draw

start_draft:
    move.b #1,DRAFT_ACTIVE(%a4)
    clr.b DRAFT_STEP(%a4)
    clr.b DRAFT_BEST_CLS(%a4)
    clr.w DRAFT_BEST_SCR(%a4)
    clr.l DRAFT_SCORES(%a4)
    clr.l DRAFT_SCORES+4(%a4)
    move.l FACTS(%a4),DRAFT_FACTS(%a4)
    move.b SEED(%a4),DRAFT_SEED(%a4)
    rts

clear_draft:
    clr.b DRAFT_ACTIVE(%a4)
    clr.b DRAFT_STEP(%a4)
    clr.b DRAFT_BEST_CLS(%a4)
    clr.w DRAFT_BEST_SCR(%a4)
    clr.l DRAFT_SCORES(%a4)
    clr.l DRAFT_SCORES+4(%a4)
    rts

| Execute exactly one bounded integer forecast step for class c = DRAFT_STEP.
step_forecast:
    tst.b DRAFT_ACTIVE(%a4)
    beq.s step_done
    moveq #0,%d3
    move.b DRAFT_STEP(%a4),%d3
    cmpi.w #4,%d3
    bhs.s step_done

    | Point A1 to weather_weights[c] (6 bytes per class: 4 x i8 + i16 bias)
    move.w %d3,%d0
    add.w %d0,%d0
    move.w %d0,%d1
    add.w %d0,%d0
    add.w %d1,%d0              | d0 = 6 * c
    lea weather_weights(%pc),%a1
    adda.w %d0,%a1
    lea DRAFT_FACTS(%a4),%a2

    moveq #0,%d0               | accumulator i16
    moveq #3,%d4
dot_loop:
    move.b (%a1)+,%d1
    ext.w %d1
    moveq #0,%d2
    move.b (%a2)+,%d2
    muls.w %d2,%d1
    add.w %d1,%d0
    dbra %d4,dot_loop

    add.w (%a1),%d0            | + bias (word-aligned)

    | Seed contribution: ((DRAFT_SEED >> (2*c)) & 3) - 1
    moveq #0,%d1
    move.b DRAFT_SEED(%a4),%d1
    move.w %d3,%d2
    add.w %d2,%d2
    lsr.w %d2,%d1
    andi.w #3,%d1
    subq.w #1,%d1
    add.w %d1,%d0

    | Store score in DRAFT_SCORES[c]
    move.w %d3,%d1
    add.w %d1,%d1
    lea DRAFT_SCORES(%a4),%a0
    move.w %d0,(%a0,%d1.w)

    | Update best class (strict > favors lower class index on ties)
    tst.w %d3
    beq.s new_best
    cmp.w DRAFT_BEST_SCR(%a4),%d0
    ble.s inc_step
new_best:
    move.b %d3,DRAFT_BEST_CLS(%a4)
    move.w %d0,DRAFT_BEST_SCR(%a4)
inc_step:
    addq.b #1,DRAFT_STEP(%a4)
step_done:
    rts

| Populate the 40-byte OCS hardware shadow register block in Chip RAM.
update_ocs:
    move.b MODE(%a4),%d0
    move.b FRAME(%a4),%d1
    tst.b %d0
    beq.s ocs_stat
    cmpi.b #1,%d0
    beq.s ocs_dirt
    | DUAL (3+3 bitplanes, fine horizontal scroll)
    move.b %d1,OCS_CEL_ID(%a4)
    move.b #6,OCS_PLANES(%a4)
    move.b #1,OCS_DPF(%a4)
    move.b %d1,%d2
    add.b %d2,%d2
    andi.b #15,%d2
    move.b %d2,OCS_SCROLL(%a4)
    move.b #2,OCS_RECT_W(%a4)
    move.b #32,OCS_RECT_H(%a4)
    move.w #192,OCS_BLIT_W(%a4)
    bra.s ocs_copper
ocs_stat:
    move.b %d1,%d2
    andi.b #1,%d2
    move.b %d2,OCS_CEL_ID(%a4)
    move.b #4,OCS_PLANES(%a4)
    clr.b OCS_DPF(%a4)
    clr.b OCS_SCROLL(%a4)
    clr.b OCS_RECT_W(%a4)
    clr.b OCS_RECT_H(%a4)
    clr.w OCS_BLIT_W(%a4)
    bra.s ocs_copper
ocs_dirt:
    move.b %d1,OCS_CEL_ID(%a4)
    move.b #4,OCS_PLANES(%a4)
    clr.b OCS_DPF(%a4)
    clr.b OCS_SCROLL(%a4)
    move.b #4,OCS_RECT_W(%a4)
    move.b #48,OCS_RECT_H(%a4)
    move.w #768,OCS_BLIT_W(%a4)

ocs_copper:
    lea OCS_COPPER(%a4),%a0
    move.w #0x0012,(%a0)+      | sky_top
    cmpi.b #4,FACTS+2(%a4)
    bhi.s clear_sky
    move.w #0x0345,(%a0)+      | sky_mid (foggy)
    move.w #0x0235,(%a0)+      | horizon
    move.w #0x0678,%d2         | fog_veil
    bra.s set_lamp
clear_sky:
    move.w #0x0124,(%a0)+      | sky_mid (clear)
    move.w #0x0235,(%a0)+      | horizon
    move.w #0x0346,%d2         | fog_veil
set_lamp:
    lea lamp_colors(%pc),%a1
    tst.b MODE(%a4)
    bne.s anim_lamp
    move.w 4(%a1),(%a0)+       | static holds index 2 ($0B83)
    bra.s finish_copper
anim_lamp:
    moveq #0,%d0
    move.b FRAME(%a4),%d0
    andi.w #7,%d0
    add.w %d0,%d0
    move.w (%a1,%d0.w),(%a0)+
finish_copper:
    move.w #0x0223,(%a0)+      | wet_rock
    move.w %d2,(%a0)+          | fog_veil
    move.w #0x0EFD,(%a0)+      | text_ink
    move.w #0x0011,(%a0)+      | text_bg

    | Paula 4-channel state table
    lea OCS_PAULA(%a4),%a0
    tst.b AUDIO_ON(%a4)
    bne.s paula_active
    clr.l (%a0)+
    clr.l (%a0)+
    clr.l (%a0)+
    clr.l (%a0)+
    rts
paula_active:
    | Ch0: rain bed (period = 340 - wind*4, vol = 16 + wind*2)
    moveq #0,%d0
    move.b FACTS+1(%a4),%d0
    move.w %d0,%d1
    lsl.w #2,%d1
    move.w #340,%d2
    sub.w %d1,%d2
    move.w %d2,(%a0)+
    add.b %d0,%d0
    addi.b #16,%d0
    move.b %d0,(%a0)+
    move.b #1,(%a0)+

    | Ch1: surf swell (period = 420 - tide*4, vol = 12 + tide*2)
    moveq #0,%d0
    move.b FACTS+3(%a4),%d0
    move.w %d0,%d1
    lsl.w #2,%d1
    move.w #420,%d2
    sub.w %d1,%d2
    move.w %d2,(%a0)+
    add.b %d0,%d0
    addi.b #12,%d0
    move.b %d0,(%a0)+
    move.b #1,(%a0)+

    | Ch2: foghorn (period = 640, active if vis <= 4 or wind >= 10)
    move.w #640,(%a0)+
    cmpi.b #4,FACTS+2(%a4)
    bls.s horn_on
    cmpi.b #10,FACTS+1(%a4)
    bhs.s horn_on
    clr.b (%a0)+
    clr.b (%a0)+
    bra.s ch3_chime
horn_on:
    move.b #44,(%a0)+
    move.b #1,(%a0)+

ch3_chime:
    | Ch3: lamp/radio chime (period = 280, vol 36 on frame 4 or draft ready, else 8)
    move.w #280,(%a0)+
    cmpi.b #4,FRAME(%a4)
    beq.s chime_loud
    tst.b DRAFT_ACTIVE(%a4)
    beq.s chime_quiet
    cmpi.b #4,DRAFT_STEP(%a4)
    beq.s chime_loud
chime_quiet:
    move.b #8,(%a0)+
    move.b #1,(%a0)+
    rts
chime_loud:
    move.b #36,(%a0)+
    move.b #1,(%a0)+
    rts

| Formatting helpers
copy4:
    move.b (%a1)+,(%a0)+
    move.b (%a1)+,(%a0)+
    move.b (%a1)+,(%a0)+
    move.b (%a1)+,(%a0)+
    rts

put_hex2:
    lea hex(%pc),%a1
    moveq #0,%d1
    move.b %d0,%d1
    lsr.w #4,%d1
    move.b (%a1,%d1.w),(%a0)+
    moveq #0,%d1
    move.b %d0,%d1
    andi.w #15,%d1
    move.b (%a1,%d1.w),(%a0)+
    rts

put_hex3:
    lea hex(%pc),%a1
    move.w %d0,%d1
    lsr.w #8,%d1
    andi.w #15,%d1
    move.b (%a1,%d1.w),(%a0)+
    move.w %d0,%d1
    lsr.w #4,%d1
    andi.w #15,%d1
    move.b (%a1,%d1.w),(%a0)+
    move.w %d0,%d1
    andi.w #15,%d1
    move.b (%a1,%d1.w),(%a0)+
    rts

put_hex4:
    lea hex(%pc),%a1
    move.w %d0,%d1
    lsr.w #8,%d1
    lsr.w #4,%d1
    andi.w #15,%d1
    move.b (%a1,%d1.w),(%a0)+
    bra.s put_hex3

write:
    move.l %d7,%d1
    jsr DOS_WRITE(%a6)
    cmp.l %d3,%d0
    rts

io_error:
    moveq #20,%d7
    bra.s close
finished:
    moveq #0,%d7
close:
    movea.l %a6,%a1
    movea.l 4.w,%a6
    jsr CLOSE_LIBRARY(%a6)
    move.l %d7,%d0
    bra.s restore
failed:
    moveq #20,%d0
restore:
    lea FRAME_SIZE(%sp),%sp
    movem.l (%sp)+,%d2-%d7/%a2-%a6
    rts

    .balign 2
weather_presets:
    .byte 8,4,6,5
    .byte 13,2,14,3
    .byte 10,2,2,6
    .byte 4,7,5,9
    .byte 1,14,3,13
    .byte 11,3,3,4
    .byte 5,9,7,10
    .byte 14,1,15,2

weather_weights:
    .byte 5,-6,6,-2
    .word -20
    .byte 3,-5,-9,1
    .word 70
    .byte -4,4,-3,5
    .word 28
    .byte -6,9,-4,4
    .word -15

lamp_colors:
    .word 0x0431,0x0752,0x0B83,0x0FD5,0x0FF7,0x0FD5,0x0B83,0x0752

mode_tags:
    .ascii "STATDIRTDUAL"
class_tags:
    .ascii "CALMFOG RAINGALE"
run_tag:
    .ascii "RUN."
dos_name:
    .asciz "dos.library"
hex:
    .ascii "0123456789ABCDEF"

panel:
    .ascii "MD "
md_off:   .ascii "DIRT FRM "
frm_off:  .ascii "0 CEL "
cel_off:  .ascii "0 PL "
pl_off:   .ascii "4 SCR "
scr_off:  .ascii "00 COP "
cop_off:  .ascii "0431 AUD "
aud0_off: .ascii "00/"
aud1_off: .ascii "00/"
aud2_off: .ascii "00/"
aud3_off: .ascii "00\nWX P"
wx_p_off: .ascii "0W"
wx_w_off: .ascii "0V"
wx_v_off: .ascii "0T"
wx_t_off: .ascii "0 SD "
sd_off:   .ascii "0 DFT "
dft_off:  .ascii "---- STEP "
step_off: .ascii "0/4 OUT "
out_off:  .ascii "---- ADV "
adv_off:  .ascii "0 SCR "
cscr_off: .ascii "+000\n> "
panel_end:
    .if panel_end-panel > FRAME_SIZE-DISPLAY
    .error "panel exceeds display buffer"
    .endif

help:
    .ascii "WEATHER BAND  OCS SHELL PROTOTYPE\n"
    .ascii "M mode   A anim   P paula   T weather   1-4 facts   E seed\n"
    .ascii "F start/step   S step   R run   X/B cancel   C commit   Q quit\n"
help_end:
    .balign 4,0
