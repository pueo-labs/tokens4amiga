| Floppy driver for DF0: whole tracks, standard eleven-sector MFM, so any disk
| image writer can make this disk. Music keeps playing: everything here runs in the
| foreground and waits by polling.
.equ MFM_WORDS, 6700

drive_on:
    tst.b drive_running
    bne 9f
    move.b #0x7f,CIAB_PRB       | motor line low while nothing is selected
    nop
    nop
    bclr #3,CIAB_PRB            | selecting DF0 latches the motor on
    st drive_running
    btst #2,CIAA_PRA            | low since a disk came out, until the next step pulse
    bne 2f
    st disk_changed
2:  moveq #40,d0                | up to 0.8 s for the ready line
1:  btst #5,CIAA_PRA
    beq 9f
    bsr frame_sync
    dbra d0,1b
9:  rts

| Is there a disk? The change line goes low when one comes out and stays low until the head
| is stepped with a disk in the drive. Z set when the drive is empty.
disk_there:
    bsr drive_on
    btst #2,CIAA_PRA
    bne 1f
    st disk_changed
    bclr #1,CIAB_PRB            | one step inward, and the head must find its place again
    bsr step_once
    move.w #-1,head_cylinder
    move.w #280,d0
    bsr wait_lines
    btst #2,CIAA_PRA
1:  rts

| After a failed try: Z set when the disk has come out. One that was changed is found again.
pulled_out:
    btst #2,CIAA_PRA
    bne 1f
    bra disk_there
1:  rts

drive_off:
    move.b #0xff,CIAB_PRB
    nop
    nop
    bclr #3,CIAB_PRB
    nop
    nop
    bset #3,CIAB_PRB
    sf drive_running
    rts

| Wait d0 raster lines (64 us each).
wait_lines:
    move.l d1,-(sp)
1:  move.b VHPOSR(a5),d1
2:  cmp.b VHPOSR(a5),d1
    beq 2b
    dbra d0,1b
    move.l (sp)+,d1
    rts

step_once:
    bclr #0,CIAB_PRB
    nop
    nop
    bset #0,CIAB_PRB
    moveq #50,d0
    bra wait_lines

seek_zero:
    bset #1,CIAB_PRB            | outward
    moveq #85,d2
1:  btst #4,CIAA_PRA
    beq 2f
    bsr step_once
    dbra d2,1b
2:  clr.w head_cylinder
    moveq #0,d0
    move.w #280,d0
    bra wait_lines

| d0 = track 0..159. Moves the head and picks the side.
seek:
    movem.l d2-d3,-(sp)
    move.w d0,d3
    lsr.w #1,d3
    tst.w head_cylinder
    bpl 1f
    move.w d0,-(sp)
    bsr seek_zero
    move.w (sp)+,d0
1:  bset #2,CIAB_PRB            | side line high is the lower head
    btst #0,d0
    beq 2f
    bclr #2,CIAB_PRB
2:  move.w d3,d2
    sub.w head_cylinder,d2
    beq 9f
    bmi 3f
    bclr #1,CIAB_PRB            | inward
    bra 4f
3:  neg.w d2
    bset #1,CIAB_PRB
4:  subq.w #1,d2
5:  bsr step_once
    dbra d2,5b
    move.w d3,head_cylinder
    move.w #280,d0              | 18 ms for the head to settle
    bsr wait_lines
9:  moveq #3,d0
    bsr wait_lines
    movem.l (sp)+,d2-d3
    rts

| Wait for the disk block interrupt bit. Z clear means it timed out.
disk_done:
    move.w frame_count,d1
1:  btst #1,INTREQR+1(a5)
    bne 2f
    move.w frame_count,d0
    sub.w d1,d0
    cmpi.w #40,d0
    bcs 1b
    move.w #0x4000,DSKLEN(a5)
    moveq #1,d0
    rts
2:  move.w #0x4000,DSKLEN(a5)
    move.w #2,INTREQ(a5)
    moveq #0,d0
    rts

| d0 = track, a0 = 5632-byte destination. Returns d0 = 0 when all eleven sectors are good.
track_read:
    movem.l d2-d7/a2-a4,-(sp)
    move.w d0,d7
    movea.l a0,a3
    bsr drive_on
    moveq #5,d6                 | tries
read_again:
    move.w d7,d0
    bsr seek
    move.w #0x4000,DSKLEN(a5)
    move.w #0x7f00,ADKCON(a5)
    move.w #0x9500,ADKCON(a5)   | MFM, word sync, 2 us cells
    move.w #0x4489,DSKSYNC(a5)
    move.l #mfm_buffer,DSKPT(a5)
    move.w #0x8210,DMACON(a5)
    move.w #2,INTREQ(a5)
    move.w #0x8000+MFM_WORDS,DSKLEN(a5)
    move.w #0x8000+MFM_WORDS,DSKLEN(a5)
    bsr disk_done
    bne read_failed
    move.w d6,-(sp)
    bsr decode_track
    move.w (sp)+,d6
    tst.w d0
    beq read_ok
read_failed:
    bsr pulled_out
    beq read_gone
    dbra d6,1f
read_gone:
    moveq #1,d0
    bra read_ok
1:  cmpi.w #2,d6
    bne read_again
    move.w #-1,head_cylinder    | lost the place: find track zero again
    bra read_again
read_ok:
    movem.l (sp)+,d2-d7/a2-a4
    rts

| a3 = destination, d7 = track. Returns d0 = 0 when every sector arrived intact.
decode_track:
    lea mfm_buffer,a0
    lea mfm_buffer+MFM_WORDS*2-1088,a4
    move.l #0x55555555,d5
    moveq #0,d4                 | sectors found
find_sector:
    cmpa.l a4,a0
    bcc 8f
    cmpi.w #0x4489,(a0)+
    bne find_sector
1:  cmpi.w #0x4489,(a0)
    bne 2f
    addq.l #2,a0
    bra 1b
2:  bsr get_long                | format, track, sector, sectors to gap
    move.l d0,d1
    swap d1
    move.w d1,d2
    lsr.w #8,d2
    cmpi.b #0xff,d2
    bne find_sector
    cmp.b d7,d1
    bne find_sector
    move.w d0,d3
    lsr.w #8,d3
    cmpi.w #11,d3
    bcc find_sector
    lea 40(a0),a0               | label and header sum are not needed
    bsr get_long
    move.l d0,d2                | data sum
    move.w d3,d0
    mulu #512,d0
    lea (a3,d0.l),a1
    lea 512(a0),a2
    moveq #0,d1
    move.w #127,d0
    move.l d4,-(sp)
3:  move.l (a0)+,d4
    move.l (a2)+,d6
    eor.l d4,d1
    eor.l d6,d1
    and.l d5,d4
    and.l d5,d6
    add.l d4,d4
    or.l d6,d4
    move.l d4,(a1)+
    dbra d0,3b
    move.l (sp)+,d4
    and.l d5,d1
    lea 512(a0),a0
    cmp.l d1,d2
    bne find_sector
    bset d3,d4
    bra find_sector
8:  moveq #0,d0
    cmpi.w #0x7ff,d4
    beq 9f
    moveq #1,d0
9:  rts

get_long:
    move.l (a0)+,d0
    move.l (a0)+,d1
    and.l d5,d0
    and.l d5,d1
    add.l d0,d0
    or.l d1,d0
    rts

| Turn a long of data bits into MFM: a clock bit is set between two zero data bits.
| d0 = data in the 0x55555555 positions, d4 = last long written. Writes to (a1)+.
put_mfm:
    move.l d0,d1
    add.l d1,d1                 | data to the right of each clock bit
    move.l d0,d2
    lsr.l #1,d2                 | data to the left
    btst #0,d4
    beq 1f
    bset #31,d2
1:  or.l d2,d1
    not.l d1
    andi.l #0xaaaaaaaa,d1
    or.l d1,d0
    move.l d0,(a1)+
    move.l d0,d4
    rts

| d0 = long: writes the odd bits then the even bits, and folds both into checksum d6.
put_long:
    move.l d0,d3
    lsr.l #1,d0
    and.l d5,d0
    eor.l d0,d6
    bsr put_mfm
    move.l d3,d0
    and.l d5,d0
    eor.l d0,d6
    bra put_mfm

| d7 = track, a3 = 5632 bytes. Fills mfm_buffer with a whole track.
encode_track:
    lea mfm_buffer,a1
    move.w #349,d0              | the gap, longer than any speed error
1:  move.w #0xaaaa,(a1)+
    dbra d0,1b
    move.l #0x55555555,d5
    moveq #0,d4
    suba.l a4,a4                | sector
encode_sector:
    move.l #0xaaaaaaaa,(a1)+
    move.l #0x44894489,(a1)+
    moveq #1,d4                 | the sync mark ends in a one
    moveq #0,d6
    move.w d7,d0                | ff, track, sector, sectors left
    ori.w #0xff00,d0
    swap d0
    move.w a4,d0
    lsl.w #8,d0
    moveq #11,d1
    sub.w a4,d1
    move.b d1,d0
    bsr put_long
    moveq #3,d2
2:  move.w d2,-(sp)
    moveq #0,d0
    bsr put_long
    move.w (sp)+,d2
    dbra d2,2b
    move.l d6,d0                | header sum
    bsr put_long
    | data sum: every odd and even half folded together
    moveq #0,d6
    movea.l a3,a0
    moveq #127,d1
3:  move.l (a0)+,d0
    eor.l d0,d6
    lsr.l #1,d0
    eor.l d0,d6
    dbra d1,3b
    and.l d5,d6
    move.l d6,d0
    bsr put_long
    movea.l a3,a0
    moveq #127,d6
4:  move.l (a0)+,d0
    lsr.l #1,d0
    and.l d5,d0
    bsr put_mfm
    dbra d6,4b
    moveq #127,d6
5:  move.l (a3)+,d0
    and.l d5,d0
    bsr put_mfm
    dbra d6,5b
    addq.w #1,a4
    cmpa.w #11,a4
    bne encode_sector
    move.l #0xaaaaaaaa,(a1)+
    move.l #0xaaaaaaaa,(a1)+
    rts

| d0 = track, a0 = 5632 bytes to write, then read back and compare.
| Returns d0 = 0 good, 1 failed, 2 write protected.
track_write:
    movem.l d2-d7/a2-a4,-(sp)
    move.w d0,d7
    movea.l a0,a3
    move.l a0,-(sp)
    bsr drive_on
    move.w d7,d0
    bsr seek
    moveq #2,d0
    btst #3,CIAA_PRA
    beq write_out
    bsr encode_track
    moveq #2,d6
write_again:
    move.w #0x4000,DSKLEN(a5)
    move.w #0x7f00,ADKCON(a5)
    move.w #0x9100,d0           | MFM, 2 us cells
    cmpi.w #80,d7
    bcs 1f
    ori.w #0x2000,d0            | 140 ns precompensation on the inner half
1:  move.w d0,ADKCON(a5)
    move.l #mfm_buffer,DSKPT(a5)
    move.w #0x8210,DMACON(a5)
    move.w #2,INTREQ(a5)
    move.w #0xc000+(700+11*1088+8)/2,d0
    move.w d0,DSKLEN(a5)
    move.w d0,DSKLEN(a5)
    bsr disk_done
    move.w d0,d5
    moveq #30,d0                | let the erase head finish before moving
    bsr wait_lines
    tst.w d5
    bne 3f
    | Read it back into the spare track buffer and compare every byte.
    move.w d7,d0
    lea verify_buffer,a0
    bsr track_read
    tst.w d0
    bne 2f
    movea.l (sp),a0
    lea verify_buffer,a1
    move.w #5632/4-1,d1
4:  cmpm.l (a0)+,(a1)+
    bne 2f
    dbra d1,4b
    moveq #0,d0
    bra write_out
2:  movea.l (sp),a3             | reading used the same buffer
    move.w d6,-(sp)
    bsr encode_track
    move.w (sp)+,d6
3:  bsr pulled_out              | nobody waits for a disk that is not there
    beq 5f
    dbra d6,write_again
5:
    moveq #1,d0
write_out:
    addq.l #4,sp
    movem.l (sp)+,d2-d7/a2-a4
    rts

| d0 = first track, d1 = count, a0 = destination. Calls load_progress after each.
tracks_read:
    movem.l d2-d3/a2,-(sp)
    move.w d0,d2
    move.w d1,d3
    movea.l a0,a2
1:  move.w d2,d0
    movea.l a2,a0
    bsr track_read
    tst.w d0
    bne 9f
    lea 5632(a2),a2
    addq.w #1,d2
    bsr load_progress
    subq.w #1,d3
    bne 1b
    moveq #0,d0
9:  movem.l (sp)+,d2-d3/a2
    rts
