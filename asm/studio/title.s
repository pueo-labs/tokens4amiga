| Loading, title, the desk and the performance: one evening from start to end.

studio_main:
    | The picture comes first so the wait has something to look at.
    move.w #SCENE_TRACK,d0
    move.w #SCENE_TRACKS,d1
    lea scene_art,a0
    jbsr tracks_read
    tst.w d0
    jne read_trouble
    jbsr build_harbour
    moveq #0,d0
    jbsr fade_scene
    lea title_list,a0
    jbsr cop_show
    move.l #ripple_water,frame_hook
    st loading
    move.w #BANK_TRACK,d0
    move.w #BANK_TRACKS,d1
    lea sample_bank,a0
    jbsr tracks_read
    tst.w d0
    jne read_trouble
    move.w #FACTORY_TRACK,d0
    jbsr fetch_song
    tst.w d0
    jne read_trouble
    jbsr adopt_song
    jbsr read_memory
    sf disk_changed
    jbsr drive_off
    sf loading
    addq.w #1,memory_nights
    move.w #1,edit_step
    move.w #3,edit_voice
    jbsr use_voice
    jbsr fade_up
    jbsr title_words
    st in_title
    moveq #PLAY_SONG,d0
    moveq #0,d1
    jbsr play_start
title_wait:
    jbsr frame_sync
    jbsr get_key
    move.w d0,d2
    jbsr take_clicks
    jbsr last_shelf             | d5 = the song to go on with, or minus
    tst.w d0
    jeq 1f
    move.w #2*236,d1            | a click on the words does what they say
    tst.w d5
    jmi 11f
    cmpi.w #2*246,mouse_y       | the upper line goes on with the last song
    jcs 3f
    addi.w #2*10,d1
11: cmp.w mouse_y,d1
    jhi to_desk
    addi.w #2*10,d1
    cmp.w mouse_y,d1
    jls to_desk
    cmpi.w #8*40,mouse_x
    jcs to_desk
    jra 2f
1:  tst.w d2
    jmi title_wait
    cmpi.w #0x59,d2
    jeq 2f
    cmpi.w #0x44,d2             | RETURN, when there is something to go on with
    jne to_desk
    tst.w d5
    jmi to_desk
3:  cmpi.w #2*236,mouse_y
    jcc 31f
    tst.w d2                    | a click beside the words
    jmi to_desk
31: move.b d5,open_first
    addq.b #1,open_first
    jra to_desk
2:  jbsr play_stop
    sf in_title
    jbsr perform
    jra to_desk

to_desk:
    sf in_title
    sf play_once
    jbsr fade_down
    jbsr desk_open
    jbsr build_desk
    moveq #0,d0
    jbsr fade_scene
    jbsr sprites_desk
    jbsr span_for_song
    cmpi.b #KEEPER_OFFER,keeper_state
    jne 2f
    moveq #9,d0
    jbsr show_span
2:
    jbsr draw_panel
    jbsr draw_cursor
    lea desk_list,a0
    jbsr cop_show
    move.l #desk_frame,frame_hook
    jbsr fade_up
    clr.w worst_line
    sf leave_desk
    moveq #0,d5
    move.b open_first,d5
    clr.b open_first
    subq.w #1,d5
    jmi 1f
    jbsr open_shelf
1:  jbsr desk_step
    tst.b leave_desk
    jeq 1b
    jbsr fade_down
    clr.l frame_hook
    jbsr sprites_title
    jbsr perform_scene
    jbsr perform
    jra to_desk

key_perform:
    tst.b renaming
    jne 1f
    jbsr keeper_cancel           | does nothing unless it is writing
    st leave_desk
1:
    rts

| Part of the disk would not read. Say so over the water, and stop there.
read_trouble:
    jbsr drive_off
    sf loading
    jbsr build_harbour
    lea title_list,a0
    jbsr cop_show
    jbsr fade_up
    lea w_trouble,a0
    lea w_trouble2,a1
    jbsr harbour_words
    st trouble
1:  jbsr frame_sync
    jra 1b
w_trouble: .asciz "                 PART OF THIS DISK CANNOT BE READ."
w_trouble2: .asciz "           TURN THE MACHINE OFF AND START FROM ANOTHER COPY."
    .balign 2

fade_up:
    jbsr frame_sync
    move.w fade_level,d0
    cmpi.w #16,d0
    jcc 1f
    addq.w #1,d0
    jbsr fade_scene
    jra fade_up
1:  rts
fade_down:
    jbsr frame_sync
    move.w fade_level,d0
    jeq 1f
    subq.w #1,d0
    jbsr fade_scene
    jra fade_down
1:  rts

| Called by tracks_read after each track. The dusk comes up as the disk turns.
load_progress:
    tst.b loading
    jeq 9f
    movem.l d0-d3/a0-a3,-(sp)
    addq.w #1,load_count
    move.w load_count,d0
    mulu #14,d0
    divu #BANK_TRACKS+SONG_TRACKS,d0
    jbsr fade_scene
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
    jra sprites_common

build_harbour:
    jbsr sprites_title
    lea logo_image,a0
    jbsr blit_logo
    lea title_list,a1
    jra build_scene_list
perform_scene:
    move.l #null_sprite,sprite_table | no pointer on the water
    lea logo_plain,a0
    jbsr blit_logo
    lea title_list,a1
build_scene_list:
    jbsr cop_begin
    moveq #0,d6
    moveq #0,d5
    lea title_steps,a3
    jbsr cop_scene
    move.w #234,d0
    jbsr cop_gap
    CMOVE COLOR,0x0001
    move.l #title_text,d3
    move.w #BPL1PT,d2
    jbsr cop_pointer
    CMOVE BPL1MOD,0
    move.w #236,d0
    moveq #7,d1
    jbsr cop_wait
    CMOVE BPLCON0,0x9200
    CMOVE COLOR+2,0x0fca
    move.w #246,d0
    jbsr cop_wait
    CMOVE COLOR+2,0x089c
    jra cop_end

blit_logo:
    move.l #LOGO_OFFSET,d0
    moveq #LOGO_BYTES/2,d1
    moveq #LOGO_H,d2
    jbsr blit_block
    jra blit_wait

| a0 = first line, a1 = second line, both centred by their own spaces.
harbour_words:
    move.l a1,-(sp)
    lea title_text,a1
    moveq #0,d1
    moveq #0,d0
    moveq #80,d3
    jbsr print_pad
    movea.l (sp)+,a0
    lea title_text,a1
    moveq #10,d1
    moveq #0,d0
    moveq #80,d3
    jra print_pad

title_words:
    lea w_title,a0
    lea w_title2,a1
    jbsr last_shelf
    jmi harbour_words
    jbsr line_start             | the song you left comes first, by name
    moveq #24,d1
    lea t_space+1,a0
    jbsr add_padded
    lea w_go_on,a0
    jbsr add_text
    move.w d5,d0
    mulu #20,d0
    lea memory_shelves,a0
    adda.w d0,a0
    moveq #20,d1
    jbsr add_title
    clr.b (a2)+
    lea line_buffer,a0
    lea w_title,a1
    jra harbour_words
| d5 = the shelf last opened or saved to, or minus. The flags say so too. Keeps the rest.
last_shelf:
    moveq #0,d5
    move.b memory_last,d5
    subq.w #1,d5
    jmi 1f
    cmpi.w #4,d5
    jcc 2f
    jbsr shelf_used
    jne 1f
2:  moveq #-1,d5
1:  tst.w d5
    rts

| ---- The performance ----
| The desk goes dark and the song plays once from first place to last over the water.
| If a bridge was kept, the two banks are joined.
perform:
    sf song_ended
    clr.w song_place
    move.w #-1,shown_place
    move.b song_order,play_pattern
    sf switch_wanted            | a draft on offer waits at the desk
    jbsr span_for_song
    jbsr perform_scene
    lea title_list,a0
    jbsr cop_show
    move.l #ripple_water,frame_hook
    jbsr fade_up
    st play_once
    moveq #PLAY_SONG,d0
    moveq #0,d1
    jbsr play_start
1:  jbsr frame_sync
    move.w song_place,d0
    cmp.w shown_place,d0
    jeq 2f
    move.w d0,shown_place
    jbsr place_card
2:  tst.b playing
    jeq 3f
    jbsr get_key
    cmpi.w #0x45,d0
    jeq 5f
    cmpi.w #0x40,d0
    jeq 5f
    jbsr take_clicks
    tst.w d0
    jeq 1b
    | stopped early: no card, straight back
5:  jbsr play_stop
    sf play_once
    jra fade_down
3:  jbsr last_card
    jbsr keep_night
    clr.b key_tail
    move.b key_head,key_tail
    jbsr take_clicks
    lea memory_nights,a0
4:  jbsr frame_sync
    jbsr get_key
    tst.w d0
    jpl 6f
    jbsr take_clicks
    tst.w d0
    jeq 4b
6:  sf play_once
    clr.w song_place
    move.b song_order,play_pattern
    jra fade_down

| While it plays: the title, where we are, and whose bridge this is.
place_card:
    jbsr line_start
    moveq #24,d1
    lea t_space+1,a0
    jbsr add_padded
    lea song_header+H_TITLE,a0
    moveq #20,d1
    jbsr add_title
    lea w_part,a0
    jbsr add_text
    move.w song_place,d0
    addq.w #1,d0
    jbsr add_two
    lea t_of,a0
    jbsr add_text
    move.w song_length,d0
    jbsr add_two
    clr.b (a2)+
    lea w_blank,a1
    lea song_header+H_KEPT,a0
    moveq #0,d0
    move.b play_pattern,d0
    tst.b (a0,d0.w)
    jeq 1f
    lea w_bridge,a1
1:  lea line_buffer,a0
    jra harbour_words

last_card:
    jbsr line_start
    moveq #15,d1
    lea t_space+1,a0
    jbsr add_padded
    lea w_end,a0
    jbsr add_text
    move.w memory_nights,d0
    jbsr add_number
    lea w_notes,a0
    jbsr add_text
    move.w notes_written,d0
    jbsr add_number
    lea w_kept,a0
    jbsr add_text
    jbsr bridges_standing
    jbsr add_number
    clr.b (a2)+
    lea w_end2,a1
    lea line_buffer,a0
    jra harbour_words
w_title: .asciz "            SPACE  OPEN THE DESK            F10  HEAR THE SONG THROUGH"
w_go_on: .asciz "RETURN  GO ON WITH "
w_title2: .asciz "      FOUR VOICES, TWO SONGS, ONE FLOPPY. YOUR BRIDGE GOES BETWEEN THE BANKS."
w_blank: .asciz " "
w_bridge: .asciz "                     THIS IS THE BRIDGE YOU KEPT"
w_part: .asciz "  PART "
w_end: .asciz "GOOD NIGHT.   NIGHT "
w_notes: .asciz "   CELLS WRITTEN "
w_kept: .asciz "   BRIDGES STANDING "
w_end2: .asciz "              SPACE GOES BACK TO THE DESK. F6 SAVES WHAT YOU MADE."
    .balign 2
