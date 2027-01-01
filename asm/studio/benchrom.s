| Test bench only, never on the disk. A few hundred bytes of original code stand where a
| Kickstart would, so the finished disk can be started in an emulator on an A500 with
| exactly 512 KiB and nothing else. It does what the boot block relies on and no more:
| three calls (Supervisor, AllocMem, DoIO), a boot block load, and the checksum test.
.include "asm/studio/hw.inc"
.equ FAKE_EXEC, 0x2000
.equ GRANT, 0x3000              | overlaps where the kernel will go, on purpose
.text
.globl _start
_start:
    .long 0x00060000, start
start:
    move.w #0x2700,sr
    lea CUSTOM,a5
    move.w #0x7fff,INTENA(a5)
    move.w #0x7fff,DMACON(a5)
    move.b #3,0xbfe201
    move.b #2,CIAA_PRA          | RAM takes the place of ROM at address zero
    move.b #0xff,0xbfd300
    move.b #0xff,CIAB_PRB
    lea 0.w,a0                  | memory starts dirty, as it does on a real machine
    move.w #0x80000/8-1,d0
    move.l #0xdeadbeef,d1
1:  move.l d1,(a0)+
    move.l d1,(a0)+
    dbra d0,1b
    lea 0x60000,sp
    lea 8.w,a0                  | any surprise shows red
    moveq #61,d0
11: move.l #bad,(a0)+
    dbra d0,11b
    move.l #frame_tick,0x6c.w
    lea bss_start,a0
2:  clr.l (a0)+
    cmpa.l #bss_end,a0
    bcs 2b
    move.w #-1,head_cylinder
    move.w #0xc020,INTENA(a5)
    move.w #0x8200,DMACON(a5)
    move.w #0x2000,sr
    move.w #0x0224,COLOR(a5)
    moveq #0,d0
    lea boot_track,a0
    bsr track_read
    tst.w d0
    bne bad
    | the ROM's own test of a boot block
    lea boot_track,a0
    cmpi.l #0x444f5300,(a0)
    bne bad
    moveq #0,d0
    move.w #255,d1
3:  add.l (a0)+,d0
    bcc 4f
    addq.l #1,d0
4:  dbra d1,3b
    not.l d0
    bne bad
    lea FAKE_EXEC,a6
    move.w #0x4ef9,-30(a6)
    move.l #supervisor,-28(a6)
    move.w #0x4ef9,-198(a6)
    move.l #alloc,-196(a6)
    move.w #0x4ef9,-456(a6)
    move.l #do_io,-454(a6)
    move.l a6,4.w
    lea request,a1
    jsr boot_track+12
bad:
    move.w #0x0f00,CUSTOM+COLOR
    bra bad
alloc:
    move.l #GRANT,d0
    rts
supervisor:                     | already in supervisor mode: just make the frame rte expects
    move.w sr,-(sp)
    jmp (a5)
do_io:
    movem.l d2-d7/a2-a6,-(sp)
    lea CUSTOM,a5
    move.l 44(a1),d2
    move.l 36(a1),d3
    movea.l 40(a1),a2
    cmpi.w #2,28(a1)
    bne 9f
1:  move.l d2,d0
    divu #5632,d0
    move.l d0,d4
    lea work_track,a0
    bsr track_read
    tst.w d0
    bne bad
    swap d4
    lea work_track,a0
    adda.w d4,a0
    move.w #5632,d5
    sub.w d4,d5
2:  move.w (a0)+,(a2)+
    addq.l #2,d2
    subq.l #2,d3
    beq 9f
    subq.w #2,d5
    bne 2b
    bra 1b
9:  moveq #0,d0
    movem.l (sp)+,d2-d7/a2-a6
    rts
frame_tick:
    addq.w #1,frame_count
    move.w #0x20,CUSTOM+INTREQ
    rte
frame_sync:
    move.w d0,-(sp)
    move.w frame_count,d0
1:  cmp.w frame_count,d0
    beq 1b
    move.w (sp)+,d0
load_progress:
    rts
.include "asm/studio/disk.s"
.bss
bss_start:
frame_count: .space 2
head_cylinder: .space 2
drive_running: .space 2
disk_changed: .space 1
request: .space 64
boot_track: .space 5632
work_track: .space 5632
verify_buffer: .space 5632
mfm_buffer: .space MFM_WORDS*2
    .balign 4
bss_end:
