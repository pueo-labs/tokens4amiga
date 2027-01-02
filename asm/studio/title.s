| Loading, title, the desk and the performance: one evening from start to end.

studio_main:
    | The picture comes first so the wait has something to look at.
    move.w #SCENE_TRACK,d0
    move.w #SCENE_TRACKS,d1
    lea scene_art,a0
    bsr tracks_read
    tst.w d0
    bne read_trouble
    bsr build_harbour
    moveq #0,d0
    bsr fade_scene
    lea title_list,a0
    bsr cop_show
    move.l #ripple_water,frame_hook
    st loading
    move.w #BANK_TRACK,d0
    move.w #BANK_TRACKS,d1
    lea sample_bank,a0
    bsr tracks_read
    tst.w d0
    bne read_trouble
    move.w #FACTORY_TRACK,d0
    bsr fetch_song
    tst.w d0
    bne read_trouble
    bsr adopt_song
    bsr read_memory
    sf disk_changed
    bsr drive_off
    sf loading
    addq.w #1,memory_nights
    move.w #1,edit_step
    move.w #3,edit_voice
    bsr use_voice
    bsr fade_up
    bsr title_words
    st in_title
    moveq #PLAY_SONG,d0
    moveq #0,d1
    bsr play_start
title_wait:
    bsr frame_sync
    bsr get_key
    move.w d0,d2
    bsr take_clicks
    tst.w d0
    beq 1f
    cmpi.w #2*236,mouse_y       | a click on the words does what they say
    bcs to_desk
    cmpi.w #2*246,mouse_y
    bcc to_desk
    cmpi.w #8*40,mouse_x
    bcs to_desk
    bra 2f
1:  tst.w d2
    bmi title_wait
    cmpi.w #0x59,d2
    bne to_desk
2:  bsr play_stop
    sf in_title
    bsr perform
    bra to_desk

to_desk:
    sf in_title
    sf play_once
    bsr fade_down
    bsr desk_open
    bsr build_desk
    moveq #0,d0
    bsr fade_scene
    bsr sprites_desk
    bsr span_for_song
    cmpi.b #KEEPER_OFFER,keeper_state
    bne 2f
    moveq #9,d0
    bsr show_span
2:
    bsr draw_panel
    bsr draw_cursor
    lea desk_list,a0
    bsr cop_show
    move.l #desk_frame,frame_hook
    bsr fade_up
    clr.w worst_line
    sf leave_desk
1:  bsr desk_step
    tst.b leave_desk
    beq 1b
    bsr fade_down
    clr.l frame_hook
    bsr sprites_title
    bsr perform_scene
    bsr perform
    bra to_desk

key_perform:
    tst.b renaming
    bne 1f
    bsr keeper_cancel           | does nothing unless it is writing
    st leave_desk
1:
    rts

| Part of the disk would not read. Say so over the water, and stop there.
read_trouble:
    bsr drive_off
    sf loading
    bsr build_harbour
    lea title_list,a0
    bsr cop_show
    bsr fade_up
    lea w_trouble,a0
    lea w_trouble2,a1
    bsr harbour_words
    st trouble
1:  bsr frame_sync
    bra 1b
w_trouble: .asciz "                 PART OF THIS DISK CANNOT BE READ."
w_trouble2: .asciz "           TURN THE MACHINE OFF AND START FROM ANOTHER COPY."
    .balign 2

fade_up:
    bsr frame_sync
    move.w fade_level,d0
    cmpi.w #16,d0
    bcc 1f
    addq.w #1,d0
    bsr fade_scene
    bra fade_up
1:  rts
fade_down:
    bsr frame_sync
    move.w fade_level,d0
    beq 1f
    subq.w #1,d0
    bsr fade_scene
    bra fade_down
1:  rts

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

sprites_title:
    move.w #150,horizon_line
    move.w #96,lantern_range
    move.w #66,mirror_limit
    move.w #84,scene_water
    st scene_logo
sprites_common:
    lea sprite_table,a0
    move.l #pointer_sprite,(a0)
    move.l #lantern_sprites,4(a0)
    move.l #lantern_sprites+LANTERN_BYTES,8(a0)
    move.l #lantern_sprites+LANTERN_BYTES*2,16(a0)
    move.l #lantern_sprites+LANTERN_BYTES*3,20(a0)
    st lanterns_on
    rts
sprites_desk:
    move.w #36,horizon_line
    move.w #18,lantern_range
    move.w #7,mirror_limit
    bra sprites_common

build_harbour:
    bsr sprites_title
    lea logo_image,a0
    bsr blit_logo
    lea title_list,a1
    bra build_scene_list
perform_scene:
    move.l #null_sprite,sprite_table | no pointer on the water
    lea logo_plain,a0
    bsr blit_logo
    lea title_list,a1
build_scene_list:
    bsr cop_begin
    moveq #0,d6
    moveq #0,d5
    lea title_steps,a3
    bsr cop_scene
    move.w #234,d0
    bsr cop_gap
    CMOVE COLOR,0x0001
    move.l #title_text,d3
    move.w #BPL1PT,d2
    bsr cop_pointer
    CMOVE BPL1MOD,0
    move.w #236,d0
    moveq #7,d1
    bsr cop_wait
    CMOVE BPLCON0,0x9200
    CMOVE COLOR+2,0x0fca
    move.w #246,d0
    bsr cop_wait
    CMOVE COLOR+2,0x089c
    bra cop_end

blit_logo:
    move.l #LOGO_OFFSET,d0
    moveq #LOGO_BYTES/2,d1
    moveq #LOGO_H,d2
    bsr blit_block
    bra blit_wait

| a0 = first line, a1 = second line, both centred by their own spaces.
harbour_words:
    move.l a1,-(sp)
    lea title_text,a1
    moveq #0,d1
    moveq #0,d0
    moveq #80,d3
    bsr print_pad
    movea.l (sp)+,a0
    lea title_text,a1
    moveq #10,d1
    moveq #0,d0
    moveq #80,d3
    bra print_pad

title_words:
    lea w_title,a0
    lea w_title2,a1
    bra harbour_words

| ---- The performance ----
| The desk goes dark and the song plays once from first place to last over the water.
| If a bridge was kept, the two banks are joined.
perform:
    sf song_ended
    clr.w song_place
    move.w #-1,shown_place
    move.b song_order,play_pattern
    sf switch_wanted            | a draft on offer waits at the desk
    bsr span_for_song
    bsr perform_scene
    lea title_list,a0
    bsr cop_show
    move.l #ripple_water,frame_hook
    bsr fade_up
    st play_once
    moveq #PLAY_SONG,d0
    moveq #0,d1
    bsr play_start
1:  bsr frame_sync
    move.w song_place,d0
    cmp.w shown_place,d0
    beq 2f
    move.w d0,shown_place
    bsr place_card
2:  tst.b playing
    beq 3f
    bsr get_key
    cmpi.w #0x45,d0
    beq 5f
    cmpi.w #0x40,d0
    beq 5f
    bsr take_clicks
    tst.w d0
    beq 1b
    | stopped early: no card, straight back
5:  bsr play_stop
    sf play_once
    bra fade_down
3:  bsr last_card
    bsr keep_night
    clr.b key_tail
    move.b key_head,key_tail
    bsr take_clicks
    lea memory_nights,a0
4:  bsr frame_sync
    bsr get_key
    tst.w d0
    bpl 6f
    bsr take_clicks
    tst.w d0
    beq 4b
6:  sf play_once
    clr.w song_place
    move.b song_order,play_pattern
    bra fade_down

| While it plays: the title, where we are, and whose bridge this is.
place_card:
    bsr line_start
    moveq #24,d1
    lea t_space+1,a0
    bsr add_padded
    lea song_header+H_TITLE,a0
    moveq #20,d1
    bsr add_title
    lea w_part,a0
    bsr add_text
    move.w song_place,d0
    addq.w #1,d0
    bsr add_two
    lea t_of,a0
    bsr add_text
    move.w song_length,d0
    bsr add_two
    clr.b (a2)+
    lea w_blank,a1
    lea song_header+H_KEPT,a0
    moveq #0,d0
    move.b play_pattern,d0
    tst.b (a0,d0.w)
    beq 1f
    lea w_bridge,a1
1:  lea line_buffer,a0
    bra harbour_words

last_card:
    bsr line_start
    moveq #15,d1
    lea t_space+1,a0
    bsr add_padded
    lea w_end,a0
    bsr add_text
    move.w memory_nights,d0
    bsr add_number
    lea w_notes,a0
    bsr add_text
    move.w notes_written,d0
    bsr add_number
    lea w_kept,a0
    bsr add_text
    bsr bridges_standing
    bsr add_number
    clr.b (a2)+
    lea w_end2,a1
    lea line_buffer,a0
    bra harbour_words
w_title: .asciz "            SPACE  OPEN THE DESK            F10  HEAR THE SONG THROUGH"
w_title2: .asciz "      FOUR VOICES, TWO SONGS, ONE FLOPPY. YOUR BRIDGE GOES BETWEEN THE BANKS."
w_blank: .asciz " "
w_bridge: .asciz "                     THIS IS THE BRIDGE YOU KEPT"
w_part: .asciz "  PART "
w_end: .asciz "GOOD NIGHT.   NIGHT "
w_notes: .asciz "   CELLS WRITTEN "
w_kept: .asciz "   BRIDGES STANDING "
w_end2: .asciz "              SPACE GOES BACK TO THE DESK. F6 SAVES WHAT YOU MADE."
    .balign 2
