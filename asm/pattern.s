| Pattern B. Position-independent 68000 Shell entry, no Workbench startup.
| A4 frame offsets: active and scratch masks for eight rows, undo, input.
.equ ACTIVE, 0
.equ SCRATCH, 8
.equ PREVIOUS, 16
.equ CAN_UNDO, 24
.equ INPUT_BYTE, 25
.equ DISPLAY, 26
.equ LOCKS, 112
.equ DISABLED, 120
.equ CHANGES, 128
.equ PROPOSAL, 136          | 0 none, 1..8 conflict, 9 ready
.equ BEST, 137
.equ END_MASK, 138
.equ COSTS, 140            | two banks of sixteen bytes
.equ HISTORY, 172          | eight rows of sixteen predecessors
.equ FRAME_SIZE, 300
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
    bsr write
    bne io_error

    moveq #0,%d4              | row 0..7
    clr.l ACTIVE(%a4)
    clr.l ACTIVE+4(%a4)
discard:
    moveq #0,%d5              | 0 idle, 1 A with draft, 2 B with draft
    clr.l SCRATCH(%a4)
    clr.l SCRATCH+4(%a4)
    clr.l PREVIOUS(%a4)
    clr.l PREVIOUS+4(%a4)
    clr.b CAN_UNDO(%a4)
    clr.b PROPOSAL(%a4)
    clr.l LOCKS(%a4)
    clr.l LOCKS+4(%a4)
    clr.l DISABLED(%a4)
    clr.l DISABLED+4(%a4)

draw:
    lea DISPLAY(%a4),%a0
    lea panel(%pc),%a1
    moveq #panel_end-panel-1,%d0
copy_panel:
    move.b (%a1)+,(%a0)+
    dbra %d0,copy_panel
    lea hex(%pc),%a1
    lea DISPLAY+2(%a4),%a0
    lea ACTIVE(%a4),%a2
    bsr print_masks
    tst.b %d5
    beq show_row
    lea DISPLAY+14(%a4),%a0
    lea SCRATCH(%a4),%a2
    bsr print_masks
    cmpi.b #2,%d5
    bne show_row
    move.b #'B',DISPLAY+29(%a4)
show_row:
    lea DISPLAY+lock_text-panel(%a4),%a0
    lea LOCKS(%a4),%a2
    bsr print_masks
    lea DISPLAY+off_text-panel(%a4),%a0
    lea DISABLED(%a4),%a2
    bsr print_masks
    move.b PROPOSAL(%a4),%d0
    beq cursor
    cmpi.b #9,%d0
    beq show_changes
    addi.b #'0',%d0
    move.b %d0,DISPLAY+status_text-panel(%a4)
    bra cursor
show_changes:
    lea DISPLAY+change_text-panel(%a4),%a0
    lea CHANGES(%a4),%a2
    bsr print_masks
    move.b #'K',DISPLAY+status_text-panel(%a4)
cursor:
    move.b %d4,%d0
    addi.b #'1',%d0
    move.b %d0,DISPLAY+36(%a4)
    lea DISPLAY(%a4),%a0
    move.l %a0,%d2
    moveq #panel_end-panel,%d3
    bsr write
    bne io_error

    | Accept exactly one character per line. A malformed line never
    | turns a trailing C into permission to commit a scratch slot.
    lea INPUT_BYTE(%a4),%a0
    move.l %a0,%d2
    moveq #1,%d3
    suba.l %a3,%a3
read_byte:
    move.l %d6,%d1
    jsr DOS_READ(%a6)
    tst.l %d0
    beq finished
    cmpi.l #1,%d0
    bne io_error
    moveq #0,%d0
    move.b INPUT_BYTE(%a4),%d0
    cmpi.b #13,%d0
    beq read_byte
    cmpi.b #10,%d0
    beq command
    cmpa.l #0,%a3
    bne malformed
    tst.b %d0
    beq malformed
    movea.l %d0,%a3
    bra read_byte
malformed:
    movea.w #-1,%a3
    bra read_byte

command:
    move.l %a3,%d0
    cmpi.b #'+',%d0
    beq next_row
    cmpi.b #'-',%d0
    beq prev_row
    cmpi.b #'1',%d0
    blo draw
    cmpi.b #'4',%d0
    bls toggle
    cmpi.b #'8',%d0
    bls lock_cell
    andi.b #0xdf,%d0
    cmpi.b #'Q',%d0
    beq finished
    cmpi.b #'X',%d0
    beq discard
    cmpi.b #'N',%d0
    beq new_draft
    tst.b %d5
    beq draw
    cmpi.b #'V',%d0
    beq swap_view
    cmpi.b #2,%d5
    bne draw
    cmpi.b #'R',%d0
    beq repair
    cmpi.b #'K',%d0
    beq accept
    cmpi.b #'F',%d0
    blo check_undo
    cmpi.b #'I',%d0
    bls limit_cell
check_undo:
    cmpi.b #'U',%d0
    beq undo
    cmpi.b #'C',%d0
    bne draw
    tst.b PROPOSAL(%a4)
    bne draw
    move.l SCRATCH(%a4),ACTIVE(%a4)
    move.l SCRATCH+4(%a4),ACTIVE+4(%a4)
    bra discard

new_draft:
    tst.b %d5
    bne draw
    move.l ACTIVE(%a4),SCRATCH(%a4)
    move.l ACTIVE+4(%a4),SCRATCH+4(%a4)
    moveq #2,%d5
    bra draw
swap_view:
    clr.b PROPOSAL(%a4)
    eori.b #3,%d5
    bra draw
next_row:
    addq.w #1,%d4
    bra wrap
prev_row:
    subq.w #1,%d4
wrap:
    andi.w #7,%d4
    bra draw
lock_cell:
    cmpi.b #2,%d5
    bne draw
    subi.b #'5',%d0
    bchg %d0,LOCKS(%a4,%d4.w)
    bra constraints
limit_cell:
    subi.b #'F',%d0
    bchg %d0,DISABLED(%a4,%d4.w)
constraints:
    clr.b CAN_UNDO(%a4)
    clr.b PROPOSAL(%a4)
    bra draw
toggle:
    cmpi.b #2,%d5
    bne draw
    clr.b PROPOSAL(%a4)
    subi.b #'1',%d0
    btst %d0,LOCKS(%a4,%d4.w)
    bne draw
    bsr save_undo
    bchg %d0,SCRATCH(%a4,%d4.w)
    bra draw
save_undo:
    move.l SCRATCH(%a4),PREVIOUS(%a4)
    move.l SCRATCH+4(%a4),PREVIOUS+4(%a4)
    st CAN_UNDO(%a4)
    rts
undo:
    tst.b PROPOSAL(%a4)
    beq undo_edit
    clr.b PROPOSAL(%a4)
    bra draw
undo_edit:
    tst.b CAN_UNDO(%a4)
    beq draw
    move.l PREVIOUS(%a4),SCRATCH(%a4)
    move.l PREVIOUS+4(%a4),SCRATCH+4(%a4)
    clr.b CAN_UNDO(%a4)
    bra draw

.include "asm/repair.inc"

print_masks:
    moveq #7,%d1
    moveq #0,%d0
digit:
    move.b (%a2)+,%d0
    move.b (%a1,%d0.w),(%a0)+
    dbra %d1,digit
    rts
write:
    move.l %d7,%d1
    jsr DOS_WRITE(%a6)
    cmp.l %d3,%d0
    rts
io_error:
    moveq #20,%d7
    bra close
finished:
    moveq #0,%d7
close:
    movea.l %a6,%a1
    movea.l 4.w,%a6
    jsr CLOSE_LIBRARY(%a6)
    move.l %d7,%d0
    bra restore
failed:
    moveq #20,%d0
restore:
    lea FRAME_SIZE(%sp),%sp
    movem.l (%sp)+,%d2-%d7/%a2-%a6
    rts

dos_name:
    .asciz "dos.library"
hex:
    .ascii "0123456789ABCDEF"
panel:
    .ascii "A 00000000  B --------  VIEW A  ROW 1\nLOCK "
lock_text: .ascii "00000000 OFF "
off_text: .ascii "00000000 XOR "
change_text: .ascii "-------- ! "
status_text: .ascii "-\n> "
panel_end:
    .if panel_end-panel > LOCKS-DISPLAY
    .error "panel would overwrite lock masks"
    .endif
help:
    .ascii "PATTERN B    SILENT CHANNEL MASKS\n"
    .ascii "N draft   1-4 toggle lane   +/- row   V compare\n"
    .ascii "U undo    X cancel    C commit B    Q quit\n"
    .ascii "5-8 lock lanes   F-I disable lanes for repair\n"
    .ascii "R preview XOR   K apply   ! digit conflict row\n"
    .ascii "One key then Return. Hex rows.\n"
help_end:
    .balign 4,0
