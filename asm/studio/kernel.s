| Pattern B: kernel. Everything that runs after the boot block.
.include "asm/studio/hw.inc"
.include "target/patternb/layout.inc"
.text
.globl _start
_start:
    lea stack_top,sp
    lea bss_start,a0
    lea bss_end,a1
1:  clr.l (a0)+
    cmpa.l a1,a0
    jcs 1b
    lea CUSTOM,a5
    jbsr take_machine
    jbsr build_tables
    jbsr sprites_init
    jbsr play_init
    jbsr studio_main
1:  jra 1b

take_machine:
    | A 68010 or later may keep its vectors elsewhere. Bring them back to zero.
    move.l #1f,0x10.w
    move.l sp,d0
    moveq #0,d1
    .word 0x4e7b,0x1801         | movec d1,vbr with d1 = 0 on machines that have it
1:  movea.l d0,sp
    lea vectors(pc),a0
2:  move.w (a0)+,d0
    jeq 3f
    movea.w d0,a1
    move.l (a0)+,(a1)
    jra 2b
3:  move.w #0xff00,POTGO(a5)    | right mouse button line high
    move.b #0xff,CIAB_PRB
    move.b #0x88,CIAA_ICR       | keyboard byte ready
    move.w #-1,head_cylinder
    move.w #320,mouse_x         | the pointer starts on the words under the pattern
    move.w #2*(UI_TOP+156),mouse_y
    move.w JOY0DAT(a5),mouse_last
    move.w #0x8240,DMACON(a5)   | the blitter works before there is a picture
    move.w #0xc028,INTENA(a5)   | frame and keyboard
    move.w #0x2000,sr
    rts
vectors:
    .word 0x68
    .long keyboard_interrupt
    .word 0x6c
    .long frame_interrupt
    .word 0x78
    .long music_interrupt
    .word 0x08
    .long stopped
    .word 0x0c
    .long stopped
    .word 0x10
    .long stopped
    .word 0x14
    .long stopped
    .word 0

| A bus, address or opcode fault: silence the sound and show one dull red screen.
stopped:
    move.w #0x7fff,CUSTOM+INTENA
    move.w #0x01ff,CUSTOM+DMACON
    move.l (sp),fault_note
    move.l 4(sp),fault_note+4
    move.l 8(sp),fault_note+8
1:  move.w #0x0400,CUSTOM+COLOR
    jra 1b

frame_sync:
    move.w d0,-(sp)
    move.w frame_count,d0
1:  cmp.w frame_count,d0
    jeq 1b
    move.w (sp)+,d0
    rts

frame_interrupt:
    movem.l d0-d7/a0-a6,-(sp)
    lea CUSTOM,a5
    move.w #0x20,INTREQ(a5)
    move.w #0x20,INTREQ(a5)
    addq.w #1,frame_count
    jbsr read_mouse
    tst.b lanterns_on           | sprites first: their fetches begin at line 25
    jeq 1f
    jbsr move_lanterns
1:  jbsr follow_voices
    move.l frame_hook,d0
    jeq 1f
    movea.l d0,a0
    jsr (a0)
1:  | how far down the screen did that take?
    move.l VPOSR(a5),d0
    lsr.l #8,d0
    andi.w #0x1ff,d0
    cmp.w worst_line,d0
    jls 2f
    move.w d0,worst_line
2:  movem.l (sp)+,d0-d7/a0-a6
    rte

keyboard_interrupt:
    movem.l d0-d1/a0/a5,-(sp)
    lea CUSTOM,a5
    move.b CIAA_ICR,d0
    btst #3,d0
    jeq 9f
    move.b CIAA_SDR,d0
    bset #6,CIAA_CRA            | hold the data line to say "got it"
    not.b d0
    ror.b #1,d0
    lea key_ring,a0
    moveq #0,d1
    move.b key_head,d1
    move.b d0,(a0,d1.w)
    addq.b #1,d1
    andi.b #31,d1
    move.b d1,key_head
    moveq #127,d1
    and.w d0,d1
    lea key_held,a0
    not.b d0
    andi.b #0x80,d0
    move.b d0,(a0,d1.w)
    moveq #2,d0                 | at least 85 us
    jbsr wait_lines
    bclr #6,CIAA_CRA
9:  move.w #8,INTREQ(a5)
    move.w #8,INTREQ(a5)
    movem.l (sp)+,d0-d1/a0/a5
    rte

| d0 = raw key 0..127 pressed, or -1. Tracks shift and control. The key map is by
| position, so the piano keys sit in the same place on every national keyboard.
get_key:
    move.b key_tail,d1
    cmp.b key_head,d1
    jeq 9f
    andi.w #31,d1
    lea key_ring,a0
    moveq #0,d0
    move.b (a0,d1.w),d0
    addq.b #1,d1
    andi.b #31,d1
    move.b d1,key_tail
    move.b d0,d1
    andi.w #127,d1
    lea key_down,a0
    tst.b d0
    smi d2                      | bit 7 set is a release
    not.b d2
    move.b d2,(a0,d1.w)
    tst.b d0
    jmi get_key
    andi.w #127,d0
    rts
9:  moveq #-1,d0
    rts

read_mouse:
    move.w JOY0DAT(a5),d0
    move.w mouse_last,d1
    move.w d0,mouse_last
    move.b d0,d2
    sub.b d1,d2
    ext.w d2
    add.w mouse_x,d2
    jpl 1f
    moveq #0,d2
1:  cmpi.w #639,d2
    jls 2f
    move.w #639,d2
2:  move.w d2,mouse_x           | hires steps across
    lsr.w #8,d0
    lsr.w #8,d1
    sub.b d1,d0
    ext.w d0
    add.w mouse_y,d0
    jpl 3f
    moveq #0,d0
3:  cmpi.w #2*252,d0           | its tip and a little more always shows
    jls 4f
    move.w #2*252,d0
4:  move.w d0,mouse_y           | half lines down
    lsr.w #1,d0
    move.w d0,d1
    move.w d2,d0
    lsr.w #1,d0
    move.l mouse_x,d2           | it hides from the keys until the mouse moves
    cmp.l mouse_was,d2
    jeq 41f
    move.l d2,mouse_was
    sf pointer_away
41: tst.b pointer_away
    jeq 42f
    clr.l pointer_sprite
    jra 43f
42: moveq #11,d2
    lea pointer_sprite,a0
    jbsr sprite_place
43:
    | buttons: bit 0 left, bit 1 right. mouse_hit keeps presses until someone takes them.
    moveq #0,d0
    btst #6,CIAA_PRA
    jne 5f
    bset #0,d0
5:  btst #2,POTGOR(a5)
    jne 6f
    bset #1,d0
6:  move.b mouse_buttons,d1
    move.b d0,mouse_buttons
    not.b d1
    and.b d0,d1
    or.b d1,mouse_hit
    rts

| d0 = buttons newly pressed since last asked.
take_clicks:
    moveq #0,d0
    move.b mouse_hit,d0
    clr.b mouse_hit
    rts

| The kernel is longer than the 32 KiB a bsr or bra reaches, and a forward one that is too long is
| cut off without a word. So these files use jbsr, jra and jcc, and the assembler picks the length.
| What everybody calls sits in the middle, where the short ones reach.
.include "asm/studio/video.s"
.include "asm/studio/title.s"
.include "asm/studio/disk.s"
.include "asm/studio/ideas.s"
.include "asm/studio/store.s"
.include "asm/studio/keeper.s"
.include "asm/studio/play.s"
.include "asm/studio/text.s"
.include "asm/studio/view.s"
.include "asm/studio/editor.s"
.include "asm/studio/history.s"
.include "asm/studio/blocks.s"
.include "asm/studio/panels.s"
.include "asm/studio/words.s"
.include "asm/studio/keeper_words.s"
.include "asm/studio/data.s"
