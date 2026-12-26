| The proposal stores XOR differences, never a pointer into a mutable draft.
| No input or operating system calls until draw. A5 holds the cursor.
repair:
    movea.l %d4,%a5
    moveq #0,%d4
    lea bitcounts(%pc),%a3
    lea COSTS(%a4),%a0
    lea COSTS+16(%a4),%a1
    lea HISTORY(%a4),%a2
    | A virtual all-zero row reaches every one- or two-bit first mask.
    moveq #15,%d0
init_cost:
    move.b #127,(%a0,%d0.w)
    dbra %d0,init_cost
    clr.b (%a0)

repair_row:
    move.b #127,BEST(%a4)
    moveq #0,%d0
candidate:
    move.b #127,(%a1,%d0.w)
    tst.b %d0
    beq advance
    cmpi.b #2,(%a3,%d0.w)
    bhi advance
    move.b DISABLED(%a4,%d4.w),%d3
    and.b %d0,%d3
    bne advance
    move.b SCRATCH(%a4,%d4.w),%d3
    eor.b %d0,%d3
    and.b LOCKS(%a4,%d4.w),%d3
    bne advance

    | Ascending masks and strict improvements resolve numeric ties.
    moveq #0,%d1
    moveq #127,%d2
predecessor:
    cmp.b (%a0,%d1.w),%d2
    bls skip_prior
    move.w %d1,%d3
    eor.w %d0,%d3
    cmpi.b #2,(%a3,%d3.w)
    bhi skip_prior
    move.b (%a0,%d1.w),%d2
    move.b %d1,(%a2,%d0.w)
skip_prior:
    addq.w #1,%d1
    cmpi.w #16,%d1
    bne predecessor
    cmpi.b #127,%d2
    beq advance
    moveq #0,%d3
    move.b SCRATCH(%a4,%d4.w),%d3
    eor.b %d0,%d3
    add.b (%a3,%d3.w),%d2
    move.b %d2,(%a1,%d0.w)
    cmp.b BEST(%a4),%d2
    bhs advance
    move.b %d2,BEST(%a4)
    move.b %d0,END_MASK(%a4)
advance:
    addq.w #1,%d0
    cmpi.w #16,%d0
    bne candidate
    addq.w #1,%d4
    cmpi.b #127,BEST(%a4)
    beq impossible
    exg %a0,%a1
    lea 16(%a2),%a2
    cmpi.w #8,%d4
    bne repair_row

    move.b END_MASK(%a4),%d0
    lea CHANGES(%a4),%a1
recover:
    lea -16(%a2),%a2
    subq.w #1,%d4
    move.b SCRATCH(%a4,%d4.w),%d3
    eor.b %d0,%d3
    move.b %d3,(%a1,%d4.w)
    move.b (%a2,%d0.w),%d0
    tst.w %d4
    bne recover
    moveq #9,%d4
impossible:
    move.b %d4,PROPOSAL(%a4)
    move.l %a5,%d4
    bra draw

accept:
    cmpi.b #9,PROPOSAL(%a4)
    bne draw
    clr.b PROPOSAL(%a4)
    tst.b BEST(%a4)
    beq draw
    bsr save_undo
    move.l CHANGES(%a4),%d0
    eor.l %d0,SCRATCH(%a4)
    move.l CHANGES+4(%a4),%d0
    eor.l %d0,SCRATCH+4(%a4)
    bra draw

bitcounts:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
