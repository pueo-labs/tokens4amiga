| Songs and memory on the floppy. Every save goes to the older of two copies, is read
| back, and only then counts, so losing power in the middle never loses a song.
.equ SONG_BYTES, SONG_TRACKS*5632
.equ MEMORY_MAGIC, 0x50424d31   | PBM1

| d0 = first track. Reads a song into song_store and checks it. d0 = 0 when good.
fetch_song:
    move.w #SONG_TRACKS,d1
    lea song_store,a0
    bsr tracks_read
    tst.w d0
    bne 9f
    lea song_store,a0
| a0 = song file: d0 = 0 when the magic, sum and limits are right.
check_song:
    cmpi.l #0x50425331,(a0)
    bne 8f
    move.w H_LENGTH(a0),d0
    beq 8f
    cmpi.w #64,d0
    bhi 8f
    move.w H_PATTERNS(a0),d0
    beq 8f
    cmpi.w #SONG_PATTERNS,d0
    bhi 8f
    move.w H_TEMPO(a0),d0       | the sum says it was written whole; this says it is sane
    cmpi.w #60,d0
    bcs 8f
    cmpi.w #220,d0
    bhi 8f
    move.w H_SPEED(a0),d0
    cmpi.w #2,d0
    bcs 8f
    cmpi.w #15,d0
    bhi 8f
    lea H_ORDER(a0),a1
    move.w H_LENGTH(a0),d1
    subq.w #1,d1
1:  moveq #0,d0
    move.b (a1)+,d0
    cmp.w H_PATTERNS(a0),d0
    bcc 8f
    dbra d1,1b
    lea 1024(a0),a1
    move.w #SONG_PATTERNS*ROWS*4-1,d1
2:  cmpi.b #NOTE_OFF,(a1)
    bhi 8f
    cmpi.b #INSTRUMENTS,1(a1)
    bhi 8f
    cmpi.b #15,2(a1)
    bhi 8f
    addq.l #4,a1
    dbra d1,2b
    bra song_sum
8:  moveq #1,d0
9:  rts
song_sum:                       | a0 = file, d0 = sum of every longword
    move.l a0,-(sp)
    moveq #0,d0
    move.w #SONG_BYTES/4-1,d1
1:  add.l (a0)+,d0
    dbra d1,1b
    movea.l (sp)+,a0
    tst.l d0
    beq 2f
    moveq #1,d0
2:  rts

| Put the song in song_store on the desk.
adopt_song:
    bsr play_stop
    lea song_store,a0
    lea song_file,a1
    move.w #SONG_BYTES/4-1,d0
1:  move.l (a0)+,(a1)+
    dbra d0,1b
    bsr bind_instruments
    bsr song_volumes
    sf unsaved
    addq.l #1,song_opened
    move.w song_header+H_TEMPO,d0
    bsr set_tempo
    move.b song_header+H_SPEED+1,song_speed
    clr.w edit_row
    clr.w song_place
    move.b song_order,play_pattern
    bsr keeper_reset
    bsr span_for_song
    bsr forget_edits
    st view_pattern
    st status_dirty
    st panel_dirty
    sf can_unkeep
    bra draw_heads

| Each song may carry its own loudness for each sound.
song_volumes:
    lea song_header+H_VOLUMES,a0
    lea instruments+I_VOLUME,a1
    lea sample_bank+I_VOLUME,a2
    moveq #INSTRUMENTS-1,d0
1:  move.b (a0)+,d1
    beq 2f
    subq.b #1,d1
    cmpi.b #64,d1
    bls 3f
2:  move.b (a2),d1
3:  move.b d1,(a1)
    lea I_SIZE(a1),a1
    lea I_SIZE(a2),a2
    dbra d0,1b
    rts

busy:                           | a0 = words to show while the disk turns
    bsr say
    bra frame_sync

open_factory:                   | d5 = 0 or 1
    lea m_reading,a0
    bsr busy
    move.w d5,d0
    mulu #SONG_TRACKS,d0
    addi.w #FACTORY_TRACK,d0
    bsr fetch_song
opened:
    bsr drive_off
    tst.w d0
    bne 1f
    bsr adopt_song
    lea m_loaded,a0
    bra say
1:  lea m_read_bad,a0
    bra say

open_blank:
    lea song_store,a0
    move.w #SONG_BYTES/4-1,d0
1:  clr.l (a0)+
    dbra d0,1b
    lea song_store,a0
    move.l #0x50425331,(a0)
    move.w #125,H_TEMPO(a0)
    move.w #6,H_SPEED(a0)
    move.w #1,H_LENGTH(a0)
    move.w #1,H_PATTERNS(a0)
    lea H_TITLE(a0),a1
    lea d_blank+2,a0
    moveq #20,d1
2:  move.b (a0)+,d0
    bne 3f
    subq.l #1,a0
    moveq #32,d0
3:  move.b d0,(a1)+
    subq.w #1,d1
    bne 2b
    bsr adopt_song
    lea m_blank,a0
    bra say

| d5 = shelf. d0 = first track of its copy number d1.
shelf_track:
    move.w d5,d0
    add.w d0,d0
    add.w d1,d0
    mulu #SONG_TRACKS,d0
    addi.w #SAVE_TRACK,d0
    rts

open_shelf:
    move.w d5,d0
    mulu #20,d0
    lea memory_shelves,a0
    tst.b (a0,d0.w)
    bne 1f
    lea m_nothing,a0
    bra say
1:  lea m_reading,a0
    bsr busy
    bsr same_disk
    bne 9f
    lea memory_copy,a0
    moveq #0,d1
    move.b (a0,d5.w),d1
    bsr shelf_track
    bsr fetch_song
    tst.w d0
    beq opened
    lea memory_copy,a0          | the newest is hurt: the one before it may not be
    moveq #1,d1
    sub.b (a0,d5.w),d1
    bsr shelf_track
    bsr fetch_song
    bra opened
9:  rts

save_shelf:
    lea m_writing,a0
    bsr busy
    bsr same_disk
    bne 9b
    bsr our_disk
    bne disk_gone
    lea song_file,a0
    clr.l H_SUM(a0)
    addq.l #1,H_SERIAL(a0)
    moveq #0,d0
    move.w #SONG_BYTES/4-1,d1
1:  sub.l (a0)+,d0
    dbra d1,1b
    move.l d0,song_file+H_SUM
    lea memory_copy,a0
    moveq #1,d1
    sub.b (a0,d5.w),d1
    andi.w #1,d1
    move.w d1,d4                | the copy we are about to write
    bsr shelf_track
    move.w d0,d3
    moveq #SONG_TRACKS-1,d2
    lea song_file,a2
2:  move.w d3,d0
    movea.l a2,a0
    bsr track_write
    tst.w d0
    bne save_failed
    addq.w #1,d3
    lea 5632(a2),a2
    dbra d2,2b
    | now, and only now, point the shelf at it
    lea memory_copy,a0
    move.b (a0,d5.w),d6
    move.b d4,(a0,d5.w)
    move.w d5,d0
    mulu #20,d0
    lea memory_shelves,a1
    adda.w d0,a1
    lea song_header+H_TITLE,a0
    moveq #19,d0
3:  move.b (a0)+,(a1)+
    dbra d0,3b
    bsr write_memory
    tst.w d0
    bne 4f
    bsr drive_off
    st panel_dirty
    sf unsaved
    lea m_saved,a0
    bra say
4:  lea memory_copy,a0
    move.b d6,(a0,d5.w)
save_failed:
    move.w d0,-(sp)
    bsr drive_off
    move.w (sp)+,d0
    lea m_protected,a0
    cmpi.w #2,d0
    beq say
    lea m_write_bad,a0
    bra say

| What we know of the shelves belongs to the disk it was read from. If another went in,
| read that one's memory and ask again. Z set when nothing changed; otherwise it has spoken.
same_disk:
    bsr drive_on
    tst.b disk_changed
    beq 9f
    bsr our_disk
    bne 8f
    move.b memory_side,-(sp)
    lea memory_end,a0
    moveq #MEMORY_SIZE/2-1,d0
1:  move.w -(a0),-(sp)
    dbra d0,1b
    bsr read_memory
    sf disk_changed
    move.l memory_serial,d0     | the same one back, perhaps with its tab closed?
    cmp.l memory_serial-memory_block(sp),d0
    bne 3f
    move.l memory_sum,d0
    cmp.l memory_sum-memory_block(sp),d0
    bne 3f
    lea memory_block,a0         | then what was learned since stays
    moveq #MEMORY_SIZE/2-1,d0
2:  move.w (sp)+,(a0)+
    dbra d0,2b
    move.b (sp)+,memory_side
    moveq #0,d0
    rts
3:  lea MEMORY_SIZE+2(sp),sp
    addq.w #1,memory_nights
    st panel_dirty
    bsr drive_off
    lea m_other_disk,a0
    bra 7f
8:  bsr drive_off
    lea m_disk_gone,a0
7:  bsr say
    moveq #1,d0
9:  rts
disk_gone:
    bsr drive_off
    lea m_disk_gone,a0
    bra say

| Never write on somebody else's disk. Z set when the first factory song is where it belongs.
our_disk:
    move.w #-1,head_cylinder
    move.w #FACTORY_TRACK,d0
    lea verify_buffer,a0
    bsr track_read
    tst.w d0
    bne 9f
    cmpi.l #0x50425331,verify_buffer
9:  rts

| The ending keeps the night without being asked. A protected disk is no fault.
keep_night:
    bsr same_disk
    bne 1f
    bsr our_disk
    bne 1f
    bsr write_memory
1:  bra drive_off

| ---- Memory: what the keeper learned, the shelves, the nights ----
| Two tracks take turns. The one with the higher serial and a good sum wins.
read_memory:
    lea memory_block,a0
    move.w #MEMORY_SIZE/2-1,d0
1:  clr.w (a0)+
    dbra d0,1b
    move.l #MEMORY_MAGIC,memory_block
    moveq #0,d4
2:  move.w #MEMORY_TRACK,d0
    add.w d4,d0
    lea verify_buffer,a0
    bsr track_read
    tst.w d0
    bne 4f
    lea verify_buffer,a0
    cmpi.l #MEMORY_MAGIC,(a0)
    bne 4f
    moveq #0,d0
    move.w #5632/4-1,d1
3:  add.l (a0)+,d0
    dbra d1,3b
    tst.l d0
    bne 4f
    move.l verify_buffer+8,d0
    cmp.l memory_serial,d0
    bls 4f
    lea verify_buffer,a0
    lea memory_block,a1
    move.w #MEMORY_SIZE/2-1,d1
5:  move.w (a0)+,(a1)+
    dbra d1,5b
    move.b d4,memory_side
4:  addq.w #1,d4
    cmpi.w #2,d4
    bne 2b
    rts

| Returns d0 as track_write does. Serial and sum always name what is on the disk.
write_memory:
    move.l memory_sum,-(sp)
    addq.l #1,memory_serial
    clr.l memory_sum
    lea song_store,a0           | spare space for a whole track
    move.w #5632/4-1,d0
1:  clr.l (a0)+
    dbra d0,1b
    lea memory_block,a0
    lea song_store,a1
    move.w #MEMORY_SIZE/2-1,d0
2:  move.w (a0)+,(a1)+
    dbra d0,2b
    lea song_store,a0
    moveq #0,d0
    move.w #5632/4-1,d1
3:  sub.l (a0)+,d0
    dbra d1,3b
    move.l d0,song_store+4
    moveq #1,d0
    sub.b memory_side,d0
    andi.w #1,d0
    move.w d0,-(sp)
    addi.w #MEMORY_TRACK,d0
    lea song_store,a0
    bsr track_write
    move.w (sp)+,d1
    move.l (sp)+,memory_sum
    tst.w d0
    bne 8f
    move.b d1,memory_side
    move.l song_store+4,memory_sum
    rts
8:  subq.l #1,memory_serial     | what is on the disk is still the one before
    rts

| The bank stores offsets. Turn them into addresses once.
bind_instruments:
    tst.b bank_bound
    bne 9f
    st bank_bound
    lea sample_bank,a0
    lea instruments,a1
    moveq #INSTRUMENTS-1,d0
1:  move.l (a0)+,d1
    addi.l #sample_bank,d1
    move.l d1,(a1)+
    moveq #4,d2
2:  move.l (a0)+,(a1)+
    dbra d2,2b
    dbra d0,1b
9:  rts
