| Boot block. The ROM loads these 1024 bytes, checks the sum, and calls entry with
| a1 = the trackdisk request and a6 = exec. One read brings in the kernel, then the
| machine belongs to this disk: no system library is used after that.
.include "asm/studio/hw.inc"
.include "target/patternb/layout.inc"
.equ EXEC_SUPERVISOR, -30
.equ EXEC_ALLOCMEM, -198
.equ EXEC_DOIO, -456
.text
.globl _start
_start:
    .ascii "DOS\0"
    .long 0                     | checksum, filled in by the disk tool
    .long 880
entry:
    movea.l a1,a4
    move.l #KERNEL_BYTES,d0
    moveq #2,d1                 | MEMF_CHIP
    jsr EXEC_ALLOCMEM(a6)
    move.l d0,d7
    beq failed
    movea.l d7,a3
    movea.l a4,a1
    move.w #2,28(a1)            | CMD_READ
    move.l #KERNEL_BYTES,36(a1)
    move.l a3,40(a1)
    move.l #1024,44(a1)
    jsr EXEC_DOIO(a6)
    tst.l d0
    bne failed
    | The kernel carries a longword that makes its sum zero. A bad read stops here.
    movea.l a3,a0
    move.l #KERNEL_BYTES/4-1,d1
sum:
    add.l (a0)+,d0
    subq.l #1,d1
    bpl sum
    tst.l d0
    bne damaged
    lea takeover(pc),a5
    jmp EXEC_SUPERVISOR(a6)
failed:
    moveq #-1,d0
    rts
damaged:
    move.w #0x0a00,CUSTOM+COLOR
    bra damaged
takeover:
    move.w #0x2700,sr
    lea CUSTOM,a5
    move.w #0x7fff,d0
    move.w d0,INTENA(a5)
    move.w d0,INTREQ(a5)
    move.w d0,DMACON(a5)
    move.w #0,COLOR(a5)
    move.b #0x7f,CIAA_ICR
    move.b #0x7f,CIAB_ICR
    | The copy may run over this code, so it runs from the unused user vectors.
    lea mover(pc),a0
    lea 0x100.w,a1
    moveq #(mover_end-mover)/2-1,d0
1:  move.w (a0)+,(a1)+
    dbra d0,1b
    lea KERNEL_BASE,a1
    move.l #KERNEL_BYTES/4,d0
    jmp 0x100.w
mover:
    cmpa.l a1,a3
    bcs backward
1:  move.l (a3)+,(a1)+
    subq.l #1,d0
    bne 1b
    jmp KERNEL_BASE
backward:
    adda.l #KERNEL_BYTES,a3
    adda.l #KERNEL_BYTES,a1
1:  move.l -(a3),-(a1)
    subq.l #1,d0
    bne 1b
    jmp KERNEL_BASE
mover_end:
    .ascii "PATTERN B BOOT. ORIGINAL CODE FOR A STOCK A500."
    .balign 4,0
