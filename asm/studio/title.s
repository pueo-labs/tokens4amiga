| Loading, title and the performance: one harbour, three uses.

studio_main:
    | The picture comes first so the wait has something to look at.
    move.w #SCENE_TRACK,d0
    move.w #SCENE_TRACKS,d1
    lea scene_art,a0
    bsr tracks_read
    bne read_trouble
    bsr build_title
    moveq #0,d0
    bsr fade_scene
    lea title_list,a0
    bsr cop_show
    move.l #title_frame,frame_hook
    st loading
    move.w #BANK_TRACK,d0
    move.w #BANK_TRACKS,d1
    lea sample_bank,a0
    bsr tracks_read
    bne read_trouble
    moveq #0,d0
    bsr load_factory
    bne read_trouble
    sf loading
1:  bsr frame_sync
    cmpi.w #16,fade_level
    bcc 2f
    move.w fade_level,d0
    addq.w #1,d0
    bsr fade_scene
    bra 1b
2:  bsr start_song
3:  bsr frame_sync
    bra 3b

read_trouble:
    move.w #0x0840,CUSTOM+COLOR
    bra read_trouble

| d0 = factory song 0 or 1
load_factory:
    mulu #SONG_TRACKS,d0
    addi.w #FACTORY_TRACK,d0
    move.w #SONG_TRACKS,d1
    lea song_file,a0
    bsr tracks_read
    bne 9f
    bsr bind_instruments
    moveq #0,d0
9:  rts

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

start_song:
    clr.w song_place
    move.b song_order,play_pattern
    move.w song_header+H_TEMPO,d0
    bsr set_tempo
    move.b song_header+H_SPEED+1,song_speed
    moveq #PLAY_SONG,d0
    moveq #0,d1
    bra play_start

| Called by tracks_read after each track. The dusk comes up as the disk turns.
load_progress:
    tst.b loading
    beq 9f
    movem.l d0-d3/a0-a3,-(sp)
    addq.w #1,load_count
    move.w load_count,d0
    mulu #14,d0
    divu #BANK_TRACKS+SONG_TRACKS,d0
    bsr fade_scene
    movem.l (sp)+,d0-d3/a0-a3
9:  rts

title_frame:
    bra ripple_water

build_title:
    move.w #150,horizon_line
    move.w #96,lantern_range
    move.w #66,mirror_limit
    move.w #84,scene_water
    st scene_logo
    st lanterns_on
    lea sprite_table,a0
    move.l #lantern_sprites,4(a0)
    move.l #lantern_sprites+LANTERN_BYTES,8(a0)
    move.l #lantern_sprites+LANTERN_BYTES*2,16(a0)
    move.l #lantern_sprites+LANTERN_BYTES*3,24(a0)
    lea logo_image,a0
    move.l #LOGO_OFFSET,d0
    moveq #LOGO_BYTES/2,d1
    moveq #LOGO_H,d2
    bsr blit_block
    lea title_list,a1
    bsr cop_begin
    moveq #0,d6
    moveq #0,d5
    lea title_steps,a3
    bsr cop_scene
    move.w #234,d0
    bsr cop_gap
    CMOVE COLOR,0x0001
    bra cop_end
