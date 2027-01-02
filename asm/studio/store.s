| Songs and memory on the floppy. Every save goes to the older of two copies, is read
| back, and only then counts, so losing power in the middle never loses a song.
.equ SONG_BYTES, SONG_TRACKS*5632
.equ MEMORY_MAGIC, 0x50424d31   | PBM1
.equ MEMORY_NONE, 0x50424e30    | PBN0, as it leaves the builder

| d0 = first track. Reads a song into song_store and checks it. d0 = 0 when good.
fetch_song:
    move.w #SONG_TRACKS,d1
    lea song_store,a0
    jbsr tracks_read
    tst.w d0
    jne 9f
    lea song_store,a0
| a0 = song file: d0 = 0 when the magic, sum and limits are right.
check_song:
    cmpi.l #0x50425331,(a0)
    jne 8f
    move.w H_LENGTH(a0),d0
    jeq 8f
    cmpi.w #64,d0
    jhi 8f
    move.w H_PATTERNS(a0),d0
    jeq 8f
    cmpi.w #SONG_PATTERNS,d0
    jhi 8f
    move.w H_TEMPO(a0),d0       | the sum says it was written whole; this says it is sane
    cmpi.w #60,d0
    jcs 8f
    cmpi.w #220,d0
    jhi 8f
    move.w H_SPEED(a0),d0
    cmpi.w #2,d0
    jcs 8f
    cmpi.w #15,d0
    jhi 8f
    lea H_ORDER(a0),a1
    move.w H_LENGTH(a0),d1
    subq.w #1,d1
1:  moveq #0,d0
    move.b (a1)+,d0
    cmp.w H_PATTERNS(a0),d0
    jcc 8f
    dbra d1,1b
    lea 1024(a0),a1
    move.w #SONG_PATTERNS*ROWS*4-1,d1
2:  cmpi.b #NOTE_OFF,(a1)
    jhi 8f
    cmpi.b #INSTRUMENTS,1(a1)
    jhi 8f
    cmpi.b #15,2(a1)
    jhi 8f
    addq.l #4,a1
    dbra d1,2b
    jra song_sum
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
    jeq 2f
    moveq #1,d0
2:  rts

| Put the song in song_store on the desk.
adopt_song:
    jbsr play_stop
    lea song_store,a0
    lea song_file,a1
    move.w #SONG_BYTES/4-1,d0
1:  move.l (a0)+,(a1)+
    dbra d0,1b
    jbsr bind_instruments
    jbsr song_volumes
    sf unsaved
    addq.l #1,song_opened
    move.w song_header+H_TEMPO,d0
    jbsr set_tempo
    move.b song_header+H_SPEED+1,song_speed
    clr.w edit_row
    clr.w song_place
    move.b song_order,play_pattern
    jbsr keeper_reset
    jbsr span_for_song
    jbsr history_reset
    sf mark_kind
    sf past_end
    clr.b home_last             | whoever read it from a shelf says so afterwards
    clr.b home_shelves
    tst.l song_header+H_ID
    jne 2f
    jbsr new_id
    move.l d0,song_header+H_ID
2:  jbsr find_voices
    st view_pattern
    st status_dirty
    st panel_dirty
    jra draw_heads

| d0 = a number no other song on this desk is likely to have. Never 0.
new_id:
    move.w VHPOSR(a5),d0        | the moment a hand pressed the key
    swap d0
    move.w frame_count,d0
    add.l memory_serial,d0
    ror.l #5,d0
    addq.w #7,id_salt
    add.w id_salt,d0
    add.w memory_nights,d0
    jne 1f
    addq.w #1,d0
1:  rts

| Each song may carry its own loudness for each sound.
song_volumes:
    lea song_header+H_VOLUMES,a0
    lea instruments+I_VOLUME,a1
    lea sample_bank+I_VOLUME,a2
    moveq #INSTRUMENTS-1,d0
1:  move.b (a0)+,d1
    jeq 2f
    subq.b #1,d1
    cmpi.b #64,d1
    jls 3f
2:  move.b (a2),d1
3:  move.b d1,(a1)
    lea I_SIZE(a1),a1
    lea I_SIZE(a2),a2
    dbra d0,1b
    lea song_header+H_SHAPES,a0 | and its own shape, held to what the player can do
    lea sound_shapes,a1
    moveq #INSTRUMENTS-1,d0
4:  move.b (a0)+,d1
    cmpi.b #8,d1
    jle 5f
    moveq #8,d1
5:  cmpi.b #-8,d1
    jge 6f
    moveq #-8,d1
6:  move.b d1,(a1)+
    moveq #6,d2
7:  move.b (a0)+,d1
    cmpi.b #9,d1
    jls 8f
    moveq #9,d1
8:  move.b d1,(a1)+
    dbra d2,7b
    dbra d0,4b
    rts

busy:                           | a0 = words to show while the disk turns
    jbsr say
    jra frame_sync

open_factory:                   | d5 = 0 or 1
    lea m_reading,a0
    jbsr busy
    jbsr same_disk
    jne 9f
    move.w d5,d0
    mulu #SONG_TRACKS,d0
    addi.w #FACTORY_TRACK,d0
    jbsr fetch_song
opened:
    tst.w d0
    jne 1f
    jbsr drive_off
    jbsr adopt_song
    lea m_loaded,a0
    jra say
1:  jbsr disk_there
    jeq no_disk
    jbsr drive_off
    lea m_read_bad,a0
    jra say
9:  rts
no_disk:
    jbsr drive_off
    lea m_no_disk,a0
    jra say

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
    jbsr new_id
    move.l d0,song_store+H_ID
    jbsr new_name
    jbsr adopt_song
    sf panel_focus              | the next key is a note, so it has to land in the pattern
    jbsr draw_cursor
    jbsr draw_hint
    lea m_blank,a0
    jra say

| A name for a new song, from two short lists, that neither the new song before it nor any of the
| shelves has. d0 = its id.
new_name:
    movem.l d2-d4/a2,-(sp)
    move.l d0,d4
    swap d4
    eor.w d0,d4
1:  cmp.b last_name,d4
    jne 11f
    addi.w #17,d4
11: lea song_store+H_TITLE,a1
    move.w d4,d0
    lea name_first(pc),a0
    jbsr name_word
    move.b #32,(a1)+
    move.w d4,d0
    lsr.w #4,d0
    lea name_second(pc),a0
    jbsr name_word
2:  cmpa.l #song_store+H_TITLE+20,a1
    jcc 3f
    move.b #32,(a1)+
    jra 2b
3:  lea memory_shelves,a2
    moveq #3,d3
4:  lea song_store+H_TITLE,a0
    movea.l a2,a1
    moveq #19,d2
5:  cmpm.b (a0)+,(a1)+
    jne 6f
    dbra d2,5b
    addi.w #17,d4               | taken: another pair
    jra 1b
6:  lea 20(a2),a2
    dbra d3,4b
    move.b d4,last_name
    movem.l (sp)+,d2-d4/a2
    rts
name_word:                      | a0 = sixteen words that end in zero, d0 = which
    andi.w #15,d0
1:  subq.w #1,d0
    jmi 3f
2:  tst.b (a0)+
    jne 2b
    jra 1b
3:  move.b (a0)+,d0
    jeq 4f
    move.b d0,(a1)+
    jra 3b
4:  rts
name_first:
    .ascii "AMBER\0SLOW\0QUIET\0COPPER\0SECOND\0LATE\0PAPER\0BLUE\0"
    .ascii "HOLLOW\0SMALL\0SILVER\0FAR\0WARM\0HIDDEN\0LONG\0BRIGHT\0"
name_second:
    .ascii "HARBOUR\0SIGNAL\0FERRY\0WINDOW\0TIDE\0LANTERN\0AVENUE\0RAIN\0"
    .ascii "ANCHOR\0STAIRS\0MORNING\0RADIO\0CRANE\0CORNER\0LETTER\0CROSSING\0"
    .balign 2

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
    jbsr shelf_used
    jne 1f
    lea m_nothing,a0
    lea memory_copy,a1
    tst.b (a1,d5.w)
    jpl say
    jra shelf_back
1:  lea m_reading,a0
    jbsr busy
    jbsr same_disk
    jne 9f
    lea memory_copy,a0
    moveq #1,d1
    and.b (a0,d5.w),d1
    jbsr shelf_track
    jbsr fetch_song
    tst.w d0
    jeq 2f
    lea memory_copy,a0          | the newest is hurt: the one before it may not be
    moveq #1,d1
    sub.b (a0,d5.w),d1
    andi.w #1,d1
    move.w d1,d6
    jbsr shelf_track
    jbsr fetch_song
    tst.w d0
    jne 2f
    lea memory_copy,a0          | the next save goes over the damaged one, never over the good one
    move.b d6,(a0,d5.w)
    move.w d5,-(sp)
    jbsr opened
    move.w (sp)+,d5
    jbsr at_home
    lea m_older,a0
    jra say
2:  move.w d5,-(sp)
    move.w d0,-(sp)
    jbsr opened
    move.w (sp)+,d0
    movem.w (sp)+,d5
    jne 9f
| The song on the desk and shelf d5 now hold the same. Keeps d0.
at_home:
    move.b d5,home_last
    addq.b #1,home_last
    move.b home_last,memory_last | the title offers this one first
    bset d5,home_shelves
    st panel_dirty
9:  rts

save_shelf:
    lea m_writing,a0
    jbsr busy
    jbsr same_disk
    jne 9b
    jbsr our_disk
    jne disk_gone
    lea song_file,a0
    clr.l H_SUM(a0)
    addq.l #1,H_SERIAL(a0)
    move.l memory_serial,d0
    addq.l #1,d0
    move.l d0,H_STAMP(a0)       | so that the newest copy is known without the list of shelves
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
    jbsr shelf_track
    move.w d0,d3
    moveq #SONG_TRACKS-1,d2
    lea song_file,a2
2:  move.w d3,d0
    movea.l a2,a0
    jbsr track_write
    tst.w d0
    jne save_failed
    addq.w #1,d3
    lea 5632(a2),a2
    dbra d2,2b
    | Now, and only now, point the shelf at it. If that cannot be written, what we know of the
    | shelves goes back to what the disk still says.
    jbsr spare_memory
    lea memory_copy,a0
    move.b d4,(a0,d5.w)
    lea song_header,a3
    jbsr name_shelf
    move.b d5,memory_last
    addq.b #1,memory_last
    jbsr write_memory
    tst.w d0
    jne 4f
    bsr drive_off
    jbsr at_home
    sf unsaved
    lea m_saved,a0
    cmpi.b #KEEPER_OFFER,keeper_state
    jne say
    lea m_saved_draft,a0
    jra say
4:  jbsr spare_back
save_failed:
    move.w d0,-(sp)
    jbsr disk_there
    jne 5f
    addq.l #2,sp
    jra no_disk
5:  jbsr drive_off
    move.w (sp)+,d0
    lea m_protected,a0
    cmpi.w #2,d0
    jeq say
    lea m_write_bad,a0
    jra say

spare_memory:                   | a copy of all that is known about this disk
    lea memory_block,a0
    lea memory_spare,a1
    jra 1f
spare_back:
    st panel_dirty
    lea memory_spare,a0
    lea memory_block,a1
1:  move.w d0,-(sp)
    move.w #MEMORY_SIZE/2-1,d0
2:  move.w (a0)+,(a1)+
    dbra d0,2b
    move.w (sp)+,d0
    rts

| a3 = the header of a song, d5 = shelf: its name, its number and what tells it from another one
| of the same name go on the list. Keeps d5 and a3.
name_shelf:
    movem.l d0-d1/a0-a1,-(sp)
    move.w d5,d0
    lsl.w #2,d0
    lea memory_ids,a0
    move.l H_ID(a3),(a0,d0.w)
    add.w d0,d0
    lea memory_facts,a0
    adda.w d0,a0
    move.b H_LENGTH+1(a3),(a0)+
    move.b H_TEMPO+1(a3),(a0)+
    clr.w (a0)+
    move.l H_STAMP(a3),(a0)
    move.w d5,d0
    mulu #20,d0
    lea memory_shelves,a0
    adda.w d0,a0
    lea H_TITLE(a3),a1
    moveq #4,d1
1:  move.l (a1)+,(a0)+
    dbra d1,1b
    movem.l (sp)+,d0-d1/a0-a1
    rts

| d5 = shelf. Z clear when a song is on it: it has a name, and was not emptied.
shelf_used:
    movem.l d0/a0,-(sp)
    lea memory_copy,a0
    tst.b (a0,d5.w)
    jmi 1f
    move.w d5,d0
    mulu #20,d0
    lea memory_shelves,a0
    tst.b (a0,d0.w)
    movem.l (sp)+,d0/a0
    rts
1:  cmp.w d0,d0
    movem.l (sp)+,d0/a0
    rts

| ---- Emptying a shelf ----
| Only the list changes. The song stays on the disk as it is, so RETURN brings it back for as long
| as nothing else is saved there.
.equ EMPTIED, 7                 | the bit in memory_copy
empty_shelf:                    | d5 = shelf
    lea m_nothing,a0
    jbsr shelf_used
    jeq say
    moveq #65,d0                | asked once: the same key again is the yes
    add.b d5,d0
    cmp.b sure_of,d0
    jeq 1f
    move.b d0,sure_of
    lea m_sure_empty,a0
    jra say
1:  sf sure_of
    lea m_emptying,a0
    jbsr change_list
    jne 9f
    lea memory_copy,a0
    bset #EMPTIED,(a0,d5.w)
    jbsr list_written
    jne 9f
    bclr d5,home_shelves
    move.b home_last,d0         | the song on the desk has lost its shelf
    subq.b #1,d0
    cmp.b d5,d0
    jne 2f
    clr.b home_last
    st unsaved
2:  lea m_emptied,a0
    jra say
9:  rts
shelf_back:                     | RETURN on a shelf that was emptied
    lea m_bringing,a0
    jbsr change_list
    jne 9b
    lea memory_copy,a0
    bclr #EMPTIED,(a0,d5.w)
    jbsr list_written
    jne 9b
    lea m_back_again,a0
    jra say
| a0 = words while the disk turns. Z set when it is our disk and the list may change.
change_list:
    move.w d5,-(sp)
    jbsr busy
    jbsr same_disk
    movem.w (sp)+,d5
    jne 1f
    move.w d5,-(sp)
    jbsr our_disk
    movem.w (sp)+,d5
    jeq 2f
    jbsr disk_gone
    moveq #1,d0
    rts
2:  jbsr spare_memory
    moveq #0,d0
1:  rts
list_written:
    move.w d5,-(sp)
    jbsr write_memory
    move.w (sp)+,d5
    st panel_dirty
    tst.w d0
    jeq 2f
    jbsr spare_back
    jbsr save_failed
    moveq #1,d0
    rts
2:  bsr drive_off
    moveq #0,d0
    rts

| What we know of the shelves belongs to the disk it was read from. If another went in,
| read that one's memory and ask again. Z set when nothing changed; otherwise it has spoken.
same_disk:
    jbsr disk_there
    jne 1f
    lea m_no_disk,a0
    jra 6f
1:
    tst.b disk_changed
    jeq 9f
    jbsr our_disk
    jne 8f
    move.b memory_side,-(sp)
    lea memory_end,a0
    move.w #MEMORY_SIZE/2-1,d0
1:  move.w -(a0),-(sp)
    dbra d0,1b
    jbsr read_memory
    sf disk_changed
    bsr disk_there              | pulled out while it was read: what we knew still stands
    jeq 4f
    move.l memory_serial,d0     | the same one back, perhaps with its tab closed?
    cmp.l memory_serial-memory_block(sp),d0
    jne 3f
    move.l memory_sum,d0
    cmp.l memory_sum-memory_block(sp),d0
    jne 3f
    lea memory_block,a0         | then what was learned since stays
    move.w #MEMORY_SIZE/2-1,d0
2:  move.w (sp)+,(a0)+
    dbra d0,2b
    move.b (sp)+,memory_side
    clr.b shelves_hurt
    moveq #0,d0
    rts
4:  lea memory_block,a0
    move.w #MEMORY_SIZE/2-1,d0
5:  move.w (sp)+,(a0)+
    dbra d0,5b
    move.b (sp)+,memory_side
    clr.b shelves_hurt
    st disk_changed
    jra 8f
3:  lea MEMORY_SIZE+2(sp),sp
    clr.b home_last             | the song on the desk came from no shelf of this disk
    clr.b home_shelves
    addq.w #1,memory_nights
    addq.b #1,tastes_of
    st panel_dirty
    jbsr drive_off
    lea m_other_disk,a0
    clr.b shelves_hurt
    jra 7f
8:  jbsr gone_words
6:  move.l a0,-(sp)
    jbsr drive_off
    movea.l (sp)+,a0
7:  jbsr say
    moveq #1,d0
9:  rts
disk_gone:
    jbsr gone_words
    move.l a0,-(sp)
    bsr drive_off
    movea.l (sp)+,a0
    jra say
gone_words:                     | a0 = no disk at all, or somebody else's?
    bsr disk_there
    lea m_disk_gone,a0
    jne 1f
    lea m_no_disk,a0
1:  rts

| Never write on somebody else's disk. Z set when the first factory song is where it belongs.
our_disk:
    move.w #-1,head_cylinder
    move.w #FACTORY_TRACK,d0
    lea verify_buffer,a0
    jbsr track_read
    tst.w d0
    jne 9f
    cmpi.l #0x50425331,verify_buffer
9:  rts

| The ending keeps the night without being asked. A protected disk is no fault.
keep_night:
    jbsr same_disk
    jne 1f
    jbsr our_disk
    jne 1f
    jbsr write_memory
1:  jra drive_off

| ---- Memory: what the keeper learned, the shelves, the nights ----
| Two tracks take turns. The one with the higher serial and a good sum wins.
read_memory:
    lea memory_block,a0
    move.w #MEMORY_SIZE/2-1,d0
1:  clr.w (a0)+
    dbra d0,1b
    move.l #MEMORY_MAGIC,memory_block
    moveq #0,d5                 | tracks that are hurt, and in the high byte those that are blank
    moveq #0,d4
2:  move.w #MEMORY_TRACK,d0
    add.w d4,d0
    lea verify_buffer,a0
    move.w d5,-(sp)
    jbsr track_read
    move.w (sp)+,d5
    addq.w #1,d5
    tst.w d0
    jne 4f
    lea verify_buffer,a0
    cmpi.l #MEMORY_NONE,(a0)
    jne 20f
    subq.w #1,d5                | never written
    jra 4f
20: move.w #5632/4-1,d1
21: tst.l (a0)+
    jne 22f
    dbra d1,21b
    addi.w #0x100-1,d5          | a disk from before that mark, or wiped
    jra 4f
22: lea verify_buffer,a0
    cmpi.l #MEMORY_MAGIC,(a0)
    jne 4f
    moveq #0,d0
    move.w #5632/4-1,d1
3:  add.l (a0)+,d0
    dbra d1,3b
    tst.l d0
    jne 4f
    subq.w #1,d5
    move.l verify_buffer+8,d0
    cmp.l memory_serial,d0
    jls 4f
    lea verify_buffer,a0
    lea memory_block,a1
    move.w #MEMORY_SIZE/2-1,d1
5:  move.w (a0)+,(a1)+
    dbra d1,5b
    move.b d4,memory_side
4:  addq.w #1,d4
    cmpi.w #2,d4
    jne 2b
    clr.b shelves_hurt
    tst.l memory_serial         | two blank ones are a new disk. One may hide a later save
    jne 6f
    andi.w #0xff,d5
6:  tst.w d5
    jeq 9f
    bsr disk_there              | a disk that came out is not a hurt one
    jne make_list
9:  rts

| The list or its newest copy is gone, but each song carries its name, its number and the count of
| the save that wrote it. Read the first track of every copy. With no list at all the newest copy
| of each shelf makes it again. With the list before the last one, what was saved after it does.
make_list:
    movem.l d4-d7/a3,-(sp)
    move.l memory_serial,make_from
    jne 0f
    move.b #2,shelves_hurt      | nothing found so far
0:
    moveq #0,d5                 | shelf
1:  moveq #0,d6                 | copy
    moveq #0,d7                 | count of the best copy so far
2:  move.w d6,d1
    jbsr shelf_track
    lea verify_buffer,a0
    movem.l d5-d7,-(sp)
    jbsr track_read
    movem.l (sp)+,d5-d7
    tst.w d0
    jne 5f
    lea verify_buffer,a3
    cmpi.l #0x50425331,(a3)
    jne 5f
    cmpi.b #32,H_TITLE(a3)
    jcs 5f
    move.l H_STAMP(a3),d0
    jne 3f
    move.l H_SERIAL(a3),d0      | an old file: how often it was saved
3:  cmp.l d7,d0
    jcs 5f
    move.l make_from,d1
    jeq 4f
    cmp.l H_STAMP(a3),d1        | the list we have knows this one already
    jcc 5f
4:  move.l d0,d7
    move.b #1,shelves_hurt
    lea memory_copy,a0
    move.b d6,(a0,d5.w)
    jbsr name_shelf
    cmp.l memory_serial,d7
    jls 5f
    move.l d7,memory_serial
5:  addq.w #1,d6
    cmpi.w #2,d6
    jne 2b
    addq.w #1,d5
    cmpi.w #4,d5
    jne 1b
    movem.l (sp)+,d4-d7/a3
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
    jbsr track_write
    move.w (sp)+,d1
    move.l (sp)+,memory_sum
    tst.w d0
    jne 8f
    move.b d1,memory_side
    move.l song_store+4,memory_sum
    rts
8:  subq.l #1,memory_serial     | what is on the disk is still the one before
    rts

| The bank stores offsets. Turn them into addresses once.
bind_instruments:
    tst.b bank_bound
    jne 9f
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
