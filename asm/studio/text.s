| Eighty-column text, one bitplane at a time. The Copper supplies the colours.
.equ UI_TOP, 54                 | display line where the two desk planes start
.equ UI_LINES, 202

| One glyph. d2 = character, a1 = plane address of its top byte. Keeps a1, d0, d1.
glyph:
    andi.w #127,d2
    subi.w #32,d2
    lsl.w #3,d2
    lea font,a3
    adda.w d2,a3
    move.b (a3)+,(a1)
    move.b (a3)+,80(a1)
    move.b (a3)+,160(a1)
    move.b (a3)+,240(a1)
    move.b (a3)+,320(a1)
    move.b (a3)+,400(a1)
    move.b (a3)+,480(a1)
    clr.b 560(a1)
    rts

| a0 = text ending in zero, a1 = plane, d0 = column, d1 = line in the plane.
| Returns d0 = next column.
print:
    move.l a1,-(sp)
    move.w d1,d2
    mulu #80,d2
    adda.l d2,a1
    adda.w d0,a1
1:  moveq #0,d2
    move.b (a0)+,d2
    jeq 2f
    cmpi.w #80,d0               | a line never runs into the next
    jcc 2f
    jbsr glyph
    addq.l #1,a1
    addq.w #1,d0
    jra 1b
2:  movea.l (sp)+,a1
    rts

| The same, padded with spaces to column d3.
print_pad:
    jbsr print
    cmp.w d3,d0
    jcc 2f
    move.l a1,-(sp)
    move.w d1,d2
    mulu #80,d2
    adda.l d2,a1
    adda.w d0,a1
1:  moveq #32,d2
    jbsr glyph
    addq.l #1,a1
    addq.w #1,d0
    cmp.w d3,d0
    jcs 1b
    movea.l (sp)+,a1
2:  rts

| ---- Building lines: a2 walks through line_buffer ----
line_start:
    lea line_buffer,a2
    rts
add_text:                       | a0 = text
    move.b (a0)+,(a2)+
    jne add_text
    subq.l #1,a2
    rts
add_padded:                     | a0 = text, d1 = width
    move.b (a0)+,d0
    jeq 1f
    move.b d0,(a2)+
    subq.w #1,d1
    jne add_padded
    rts
1:  move.b #32,(a2)+
    subq.w #1,d1
    jne 1b
    rts
add_two:                        | d0 = 0..99, always two digits
    andi.l #0xffff,d0
    divu #10,d0
    addi.b #48,d0
    move.b d0,(a2)+
    swap d0
    addi.b #48,d0
    move.b d0,(a2)+
    rts
add_number:                     | d0 = 0..65535, no leading zeros
    andi.l #0xffff,d0
    move.l d1,-(sp)
    moveq #0,d1
1:  divu #10,d0
    swap d0
    addi.w #48,d0
    move.w d0,-(sp)
    addq.w #1,d1
    clr.w d0
    swap d0
    tst.w d0
    jne 1b
2:  move.w (sp)+,d0
    move.b d0,(a2)+
    subq.w #1,d1
    jne 2b
    move.l (sp)+,d1
    rts
hex_digit:                      | d0 = 0..15 to its character
    andi.w #15,d0
    cmpi.w #10,d0
    jcs 1f
    addq.w #7,d0
1:  addi.w #48,d0
    rts
add_note:                       | d0 = note number
    andi.w #63,d0
    cmpi.w #NOTE_OFF,d0
    jne 1f
    move.b #'=',(a2)+
    move.b #'=',(a2)+
    move.b #'=',(a2)+
    rts
1:  subq.w #1,d0
    mulu #3,d0
    lea note_names(pc),a0
    adda.w d0,a0
    move.b (a0)+,(a2)+
    move.b (a0)+,(a2)+
    move.b (a0)+,(a2)+
    rts
note_names:
    .ascii "C-1C#1D-1D#1E-1F-1F#1G-1G#1A-1A#1B-1"
    .ascii "C-2C#2D-2D#2E-2F-2F#2G-2G#2A-2A#2B-2"
    .ascii "C-3C#3D-3D#3E-3F-3F#3G-3G#3A-3A#3B-3"
    .balign 2
