| The desk: keys, mouse, cells, panels. Everything a hand does goes through here.
| Pattern 26 is only the tail of the song file; the keeper works beyond it.
.equ DRAFT, 27
.equ BACKUP, 28
.equ BEFORE, 29                 | the draft as it was before the keeper or a hand replaced it
.equ EARLIER, 30                | takes that left the offer
.equ TAKES_KEPT, 8
.equ SLOTS, EARLIER+TAKES_KEPT

.equ PANEL_KEEPER, 0
.equ PANEL_SOUNDS, 1
.equ PANEL_SONG, 2
.equ PANEL_DISK, 3
.equ PANEL_HELP, 4
.equ PANEL_STEPS, 5
.equ PANEL_SHAPE, 6             | one sound, opened by F4 from the list of sounds

desk_open:
    lea ui_text,a0
    move.w #UI_LINES*160/4-1,d0 | both planes
1:  clr.l (a0)+
    dbra d0,1b
    lea pattern_map,a0
    move.w #(ROWS+MIDDLE*2+1)*640/4-1,d0
2:  clr.l (a0)+
    dbra d0,2b
    bsr draw_piano
    bsr refresh_all
    bsr draw_log
    move.b shelves_hurt,d0      | said once
    beq 3f
    clr.b shelves_hurt
    lea m_list_again,a0
    subq.b #1,d0
    beq say
    lea m_list_lost,a0
    bra say
3:  lea m_ready,a0
    tst.b playing
    beq say_still
    lea m_play_along,a0
    bra say

refresh_all:
    bsr sync_view
    bsr redraw_pattern
    bsr draw_status
    bsr draw_heads
    bsr draw_panel
    bsr draw_cursor
    bra draw_hint

| The pattern in view: what is playing, or what is being edited.
sync_view:
    move.b play_pattern,d0
    cmpi.b #KEEPER_WORKING,keeper_state
    bne 2f
    moveq #DRAFT,d0             | watch the draft being written while A plays on
2:  cmp.b view_pattern,d0
    beq 1f
    move.b d0,view_pattern
    sf past_end
    bsr redraw_pattern
    st status_dirty
    st panel_dirty
1:  rts

| One pass of the desk. Called once a frame.
desk_step:
    bsr frame_sync
    bsr desk_keys
    bsr desk_mouse
    bsr sync_view
    tst.b playing
    beq 1f
    move.w play_row,edit_row
    cmpi.b #1,mark_kind         | the needle has left the anchor behind
    bne 1f
    sf mark_kind
1:  move.w edit_row,d0
    cmp.w status_row,d0
    beq 2f
    st status_dirty
    move.b mark_kind,d0
    or.b mark_drawn,d0
    beq 2f
    bsr draw_cursor
2:  bsr keeper_step
    moveq #6,d6
    bsr draw_waiting
    bsr light_piano
    tst.b status_dirty
    beq 3f
    sf status_dirty
    bsr draw_status
3:  tst.b heads_dirty
    beq 31f
    sf heads_dirty
    bsr draw_heads
31: tst.b panel_dirty
    beq 4f
    sf panel_dirty
    bsr draw_panel
4:  tst.b said_switch           | the words about the next bar are true until it comes
    beq 5f
    tst.b switch_wanted
    bne 5f
    lea n_now_a,a0
    cmpi.b #DRAFT,play_pattern
    bne say
    lea n_now_draft,a0
    bra say
5:  rts

| a0 = words for the line under the pattern. They answer one key or click, and the next one that
| has nothing to say takes them away, so that none stays until it is no longer true.
say:
    st said
    st message_on
    sf said_switch
say_now:
    lea ui_text,a1
    move.w #147,d1
say_line:
    moveq #3,d0
    moveq #79,d3
    bra print_pad

say_still:                      | these promise that keys write, so the cursor must be in the pattern
    tst.b panel_focus
    beq say
    lea m_stopped_panel,a0
    bra say
hush:                           | after a key or click
    tst.b said
    bne 1f
    tst.b message_on
    beq 1f
    sf message_on
    sf said_switch
    lea t_space,a0
    bra say_now
1:  rts

draw_hint:
    lea h_pattern,a0
    tst.b renaming
    beq 1f
    lea h_rename,a0
    bra 2f
1:  tst.b panel_focus
    beq 2f
    lea h_panel,a0
2:  lea ui_text,a1
    move.w #HINT_Y,d1
    moveq #0,d0
    moveq #80,d3
    bra print_pad

| ---- Status line ----
draw_status:
    move.w edit_row,status_row
    bsr line_start
    lea song_header+H_TITLE,a0
    tst.b renaming
    beq 0f
    lea rename_text,a0
0:  moveq #20,d1
    bsr add_title
    tst.b renaming
    beq 22f
    move.w rename_at,d0
    lea line_buffer,a0
    move.b #'_',(a0,d0.w)
22: move.b #32,(a2)+
    cmpi.b #DRAFT,play_pattern
    bne 1f
    lea t_draft_name,a0
    moveq #19,d1
    bsr add_padded
    bra 2f
1:  bsr in_place
    beq 11f
    lea t_no_place,a0
    bsr add_text
    bra 12f
11: lea t_place,a0
    bsr add_text
    move.w song_place,d0
    addq.w #1,d0
    bsr add_two
    lea t_of,a0
    bsr add_text
    move.w song_length,d0
    bsr add_two
12: lea t_pattern,a0
    bsr add_text
    moveq #0,d0
    move.b play_pattern,d0
    bsr add_two
2:
    lea t_row,a0
    bsr add_text
    move.w edit_row,d0
    bsr add_two
    move.b #32,(a2)+
    move.b #32,(a2)+
    move.w song_tempo,d0
    bsr add_number
    lea t_bpm,a0
    bsr add_text
    lea t_octave,a0
    bsr add_text
    move.w octave,d0
    addq.w #1,d0
    bsr add_number
    move.b #32,(a2)+
    move.b #32,(a2)+
    lea t_stop,a0
    tst.b armed
    beq 21f
    lea t_armed_stop,a0
21: moveq #0,d0
    move.b playing,d0
    beq 3f
    lea t_armed,a0
    tst.b armed
    bne 3f
    lea t_play_song,a0
    subq.b #1,d0
    beq 3f
    lea t_play_loop,a0
    subq.b #1,d0
    beq 3f
    lea t_play_place,a0
3:  bsr add_text
    clr.b (a2)+
    lea line_buffer,a0
    lea ui_text,a1
    moveq #2,d1
    moveq #1,d0
    moveq #80,d3
    bra print_pad

add_title:                      | d1 characters, stored without an ending zero
    move.b (a0)+,d0
    bne 1f
    moveq #32,d0
1:  move.b d0,(a2)+
    subq.w #1,d1
    bne add_title
    rts

| Names over the four voices, from what each one plays, with the sound the hand will write.
draw_heads:
    bsr line_start
    move.b #'+',(a2)+           | rows the cursor moves after each cell
    move.w edit_step,d0
    bsr add_number
    clr.b (a2)+
    lea line_buffer,a0
    lea ui_text,a1
    moveq #2,d0
    moveq #5,d3
    moveq #PANEL_Y,d1
    bsr print_pad
    moveq #0,d7
1:  lea t_muted,a0
    move.w d7,d0
    mulu #C_SIZE,d0
    lea channels,a1
    tst.b C_MUTE(a1,d0.l)
    bne 2f
    bsr voice_role
    tst.w d0
    bne 11f
    move.w d7,d0                | resting here: the usual seat
    addq.w #1,d0
11: subq.w #1,d0
    lea t_drums,a0
    beq 2f
    lea t_bass,a0
    subq.w #1,d0
    beq 2f
    lea t_harmony,a0
    subq.w #1,d0
    beq 2f
    lea t_tune,a0
2:  bsr line_start
    moveq #8,d1
    bsr add_padded
    lea song_voices,a0
    move.b (a0,d7.w),d0
    bsr hex_digit
    move.b d0,(a2)+
    clr.b (a2)+
    lea line_buffer,a0
    move.w d7,d0
    mulu #12,d0
    addq.w #6,d0
    move.w d0,d3
    addi.w #9,d3
    lea ui_text,a1
    moveq #PANEL_Y,d1
    bsr print_pad
    addq.w #1,d7
    cmpi.w #4,d7
    bne 1b
    rts

| What does voice d7 play in this pattern? d0 = role of its first sound, 0 if it rests.
voice_role:
    moveq #0,d0
    move.b play_pattern,d0
voice_role_in:                  | d0 = pattern
    bsr pattern_cells
    move.w d7,d0
    lsl.w #2,d0
    adda.w d0,a0
    moveq #ROWS-1,d2
1:  moveq #0,d1
    move.b 1(a0),d1
    bne 2f
    lea 16(a0),a0
    dbra d2,1b
    moveq #0,d0
    rts
2:  bsr role_of
    moveq #0,d0
    move.b d1,d0
    rts

| ---- Cursor ----
| A solid box on the needle row in the mark plane; text over it turns dark.
draw_cursor:
    movem.l d2-d7,-(sp)
    move.b mark_kind,d0
    or.b mark_drawn,d0
    beq 0f
    bsr draw_mark
    tst.b mark_kind
    bne 22f
0:
    lea ui_mark+MIDDLE_Y*80,a0
    moveq #7,d1
1:  moveq #12,d0
    movea.l a0,a1
2:  clr.l (a1)+
    dbra d0,2b
    lea 80(a0),a0
    dbra d1,1b
22: tst.b panel_focus
    bne 9f
    move.w edit_voice,d0
    mulu #12,d0
    move.w edit_field,d1
    lea field_columns(pc),a0
    move.b (a0,d1.w),d2
    ext.w d2
    add.w d2,d0
    lea ui_mark+MIDDLE_Y*80+4,a0
    adda.w d0,a0
    moveq #7,d2
3:  st (a0)
    tst.w d1
    bne 4f
    st 1(a0)
    st 2(a0)
4:  lea 80(a0),a0
    dbra d2,3b
9:  movem.l (sp)+,d2-d7
    rts
field_columns: .byte 2,6,8,9,10
    .balign 2

| ---- Keys ----
desk_keys:
    bsr get_key
    tst.w d0
    bmi 9f
    cmpi.w #0x60,d0
    bcc 1f                      | shift and its neighbours say nothing alone
    sf said
    st pointer_away
    bsr desk_key
    bsr hush
    bra desk_keys
1:  bsr desk_key
    bra desk_keys
9:  rts

desk_key:
    move.w d0,d7
    cmpi.w #0x60,d7             | shift, control and their neighbours do nothing alone
    bcc 9b
    cmpi.w #0x44,d7
    beq 0f
    sf sure_of                  | any other key withdraws a half-given yes
0:
    tst.b renaming
    bne rename_key
    | function keys work from anywhere
    cmpi.w #0x50,d7
    bcs 1f
    cmpi.w #0x59,d7
    bhi 1f
    move.w d7,d0
    subi.w #0x50,d0
    add.w d0,d0
    lea function_keys(pc),a0
    adda.w (a0,d0.w),a0
    jmp (a0)
1:  cmpi.w #0x5f,d7
    beq key_help
    tst.b key_down+0x63
    bne control_key
    tst.b key_down+0x64
    bne alt_key
    tst.b key_down+0x65
    bne alt_key
    cmpi.w #0x40,d7
    beq key_space
    tst.b panel_focus
    bne panel_key
    lea pattern_keys(pc),a0
2:  move.w (a0)+,d0
    bmi type_cell
    move.w (a0)+,d1
    cmp.w d0,d7
    bne 2b
    jmp pattern_keys(pc,d1.w)
pattern_keys:
    .word 0x45,key_escape-pattern_keys, 0x4c,key_up-pattern_keys
    .word 0x4d,key_go_down-pattern_keys, 0x4e,key_right-pattern_keys
    .word 0x4f,key_left-pattern_keys, 0x42,key_tab-pattern_keys
    .word 0x44,key_return-pattern_keys, 0x46,key_delete-pattern_keys
    .word 0x41,key_backspace-pattern_keys, 0x1a,key_octave_down-pattern_keys
    .word 0x1b,key_octave_up-pattern_keys, 0x0b,key_sound_down-pattern_keys
    .word 0x0c,key_sound_up-pattern_keys, -1

function_keys:
    .word key_song-function_keys, key_loop-function_keys, key_keeper-function_keys
    .word key_sounds-function_keys, key_songdesk-function_keys, key_disk-function_keys
    .word key_switch-function_keys, key_context-function_keys, key_here-function_keys
    .word key_perform-function_keys

key_song:                       | F1: from the top of the song
    clr.w song_place
    move.b song_order,play_pattern
    sf play_once
    moveq #PLAY_SONG,d0
    moveq #0,d1
    lea m_from_top,a0
    bra start_playing
key_loop:                       | F2: this pattern, round and round
    moveq #PLAY_LOOP,d0
    moveq #0,d1
    lea m_looping,a0
    bra start_playing
key_here:                       | F9: from the row under the cursor
    lea m_playing,a0
    tst.b playing
    bne say
    move.w edit_row,d1
    lea m_from_here,a0
    bra play_this
key_space:                      | play this place from its first row, or stop
    tst.b playing
    bne 1f
    moveq #0,d1
    lea m_from_place,a0
play_this:
    bsr in_place
    bne 2f
    cmpi.b #DRAFT,play_pattern
    beq 2f
    moveq #PLAY_SONG,d0
    bra start_playing
2:  lea m_looping,a0            | the draft, or a pattern that has no place
    moveq #PLAY_LOOP,d0
start_playing:                  | d0 = how, d1 = first row, a0 = words
    sf past_end
    bsr play_start
    bsr say
    bra after_transport
1:  move.w play_row,edit_row
    bsr play_stop
    lea m_stopped,a0
    tst.b armed
    beq 2f
    sf armed
    lea m_disarmed,a0
2:  bsr say_still
after_transport:
    st status_dirty
    st panel_dirty
    rts

key_return:
    tst.b key_down+0x60
    bne row_in
    tst.b key_down+0x61
    bne row_in
    not.b armed
    lea m_disarmed,a0
    tst.b armed
    beq 1f
    lea m_armed,a0
    tst.b playing
    beq 1f
    lea m_armed_now,a0
1:  st status_dirty
    bra say

key_escape:
    tst.b mark_kind
    bne unmark
    cmpi.w #PANEL_HELP,panel
    beq close_help
    bra keeper_cancel

| Up and down. While music plays the needle leads.
key_up:
    bsr row_step
    neg.w d1
    bra 1f
key_go_down:
    bsr row_step
1:  lea m_needle,a0
    tst.b playing
    bne say
    add.w edit_row,d1
    andi.w #ROWS-1,d1
    move.w d1,edit_row
    sf past_end
    rts
row_step:                       | d1 = rows to go: shift moves a beat
    moveq #1,d1
    tst.b key_down+0x60
    bne 1f
    tst.b key_down+0x61
    beq 2f
1:  moveq #4,d1
2:  rts
shift_held:                     | Z clear when it is
    tst.b key_down+0x60
    bne 1f
    tst.b key_down+0x61
1:  rts
key_right:
    moveq #1,d6
    bsr shift_held
    bne place_step_by
    addq.w #1,edit_field
    cmpi.w #5,edit_field
    bne draw_cursor
    clr.w edit_field
    moveq #1,d0
    bra next_voice
key_left:
    moveq #-1,d6
    bsr shift_held
    bne place_step_by
    subq.w #1,edit_field
    bpl draw_cursor
    move.w #4,edit_field
    moveq #-1,d0
    bra next_voice
key_tab:
    clr.w edit_field
    moveq #1,d0
    tst.b key_down+0x60
    beq next_voice
    moveq #-1,d0
next_voice:
    add.w d0,edit_voice
    andi.w #3,edit_voice
    sf past_end
    bsr use_voice
    bra draw_cursor

| ---- From place to place, and from pattern to pattern ----
| Z set when the pattern in view is the one of this place, or the draft. Only d0 changes.
in_place:
    move.b play_pattern,d0
    cmpi.b #DRAFT,d0
    beq 1f
    move.l a0,-(sp)
    move.w song_place,d0
    lea song_order,a0
    move.b (a0,d0.w),d0
    movea.l (sp)+,a0            | leaves the flags
    cmp.b play_pattern,d0
1:  rts
place_step_by:                  | d6 = 1 or -1: SHIFT and an arrow
    cmpi.b #KEEPER_WORKING,keeper_state
    beq 2f
    move.w song_place,d0
    add.w d6,d0
    lea m_first_place,a0
    bmi say
    lea m_last_place,a0
    cmp.w song_length,d0
    bcc say
    bra go_to_place
2:  lea n_busy,a0
    bra say
pattern_back:
    moveq #-1,d6
    bra 1f
pattern_on:
    moveq #1,d6
1:  lea n_busy,a0               | CTRL and an arrow: by number, wherever it is in the song
    cmpi.b #KEEPER_WORKING,keeper_state
    beq say
    move.b play_pattern,d0
    cmpi.b #DRAFT,d0
    bne 2f
    move.b draft_source,d0      | from the draft to either side of it
    tst.w d6
    bmi 3f
    move.b keeper_next,d0
3:  ext.w d0
    bra show_pattern
2:  add.b d6,d0
    ext.w d0
    lea m_first_pattern,a0
    bmi say
    lea m_last_pattern,a0
    cmp.w song_header+H_PATTERNS,d0
    bcc say
| d0 = pattern: go to its nearest place from here on, or look at it where it has none.
show_pattern:
    lea song_order,a0
    move.w song_place,d1
    move.w song_length,d2
    subq.w #1,d2
1:  cmp.b (a0,d1.w),d0
    beq 3f
    addq.w #1,d1
    cmp.w song_length,d1
    bcs 2f
    moveq #0,d1
2:  dbra d2,1b
    move.b d0,play_pattern
    sf switch_wanted
    sf past_end
    tst.b playing
    beq 21f
    move.b #PLAY_LOOP,playing
21: bsr sync_view
    st status_dirty
    st panel_dirty
    bsr draw_heads
    lea m_no_place,a0
    bra say
3:  move.w d1,d0
    bra go_to_place

| ALT and a digit: the row step at once.
alt_key:
    lea hex_keys,a0
    moveq #9,d0
1:  cmp.b (a0,d0.w),d7
    beq 2f
    dbra d0,1b
    lea m_alt,a0
    bra say
2:  move.w d0,edit_step
    bra step_said

| ---- Each voice remembers its sound and its octave ----
use_voice:
    movem.l d0-d1/a0,-(sp)
    move.w edit_voice,d1
    moveq #0,d0
    lea song_voices,a0
    move.b (a0,d1.w),d0
    move.w d0,sound
    lea voice_octave,a0
    move.b (a0,d1.w),d0
    move.w d0,octave
    st status_dirty
    movem.l (sp)+,d0-d1/a0
    rts
keep_voice:
    movem.l d1/a0,-(sp)
    move.w edit_voice,d1
    lea song_voices,a0
    move.b sound+1,(a0,d1.w)
    lea voice_octave,a0
    move.b octave+1,(a0,d1.w)
    st status_dirty
    st heads_dirty
    movem.l (sp)+,d1/a0
    rts
| A song that names no sounds for its voices gets them from its cells: what each voice plays
| most, a kick where it drums, and the usual seats where it rests.
find_voices:
    movem.l d2-d7/a2-a4,-(sp)
    moveq #0,d7
1:  lea line_buffer,a3          | sixteen counters
    moveq #15,d0
2:  clr.w (a3)+
    dbra d0,2b
    lea line_buffer,a3
    lea patterns,a0
    move.w d7,d0
    lsl.w #2,d0
    lea 1(a0,d0.w),a0
    move.w #SONG_PATTERNS*ROWS-1,d1
3:  moveq #0,d0
    move.b (a0),d0
    add.w d0,d0
    addq.w #1,(a3,d0.w)
    lea 16(a0),a0
    dbra d1,3b
    lea usual_sounds(pc),a0
    moveq #0,d3
    move.b (a0,d7.w),d3
    moveq #0,d4
    moveq #1,d0
4:  move.w d0,d1
    add.w d1,d1
    move.w (a3,d1.w),d1
    cmp.w d4,d1
    bls 5f
    move.w d1,d4
    move.w d0,d3
5:  addq.w #1,d0
    cmpi.w #INSTRUMENTS,d0
    bls 4b
    lea song_voices,a4
    moveq #0,d1
    move.b (a4,d7.w),d1         | the song's own choice comes first
    beq 6f
    cmpi.w #INSTRUMENTS,d1
    bhi 6f
    move.w d1,d3
    bra 7f
6:  move.w d3,d1
    bsr role_of
    cmpi.b #ROLE_DRUM,d1
    bne 7f
    moveq #1,d3
7:  move.b d3,(a4,d7.w)
    move.w d3,d1
    bsr role_of
    cmpi.b #ROLE_DRUM,d1        | drums sit where their own pitch is, the rest lower,
    seq d1                      | so that every piano key has a note
    neg.b d1
    lea voice_octave,a0
    move.b d1,(a0,d7.w)
    addq.w #1,d7
    cmpi.w #4,d7
    bne 1b
    movem.l (sp)+,d2-d7/a2-a4
    bra use_voice
usual_sounds: .byte 1,6,8,7
    .balign 2

key_octave_down:
    lea m_low_octave,a0
    tst.w octave
    beq say
    clr.w octave
    lea m_octave_1,a0
    bra 1f
key_octave_up:
    lea m_high_octave,a0
    tst.w octave
    bne say
    move.w #1,octave
    lea m_octave_2,a0
1:  bsr keep_voice
    bra say
key_sound_down:
    subq.w #1,sound
    bne sound_changed
    move.w #INSTRUMENTS,sound
    bra sound_changed
key_sound_up:
    addq.w #1,sound
    cmpi.w #INSTRUMENTS,sound
    bls sound_changed
    move.w #1,sound
sound_changed:
    bsr keep_voice
    bsr line_start
    lea t_voice,a0
    bsr add_text
    move.w edit_voice,d0
    addq.w #1,d0
    bsr add_number
    lea t_sound,a0
    bsr add_text
    move.w sound,d0
    bsr add_two
    move.b #32,(a2)+
    move.w sound,d0
    bsr sound_name
    moveq #12,d1
    bsr add_title
    st panel_dirty
    lea t_space,a0
    bra say_built

| d0 = instrument 1.., a0 = its name.
sound_name:
    subq.w #1,d0
    mulu #I_SIZE,d0
    lea instruments+I_NAME,a0
    adda.l d0,a0
    rts

step_less:                      | CTRL - and =: the steps that music uses
    lea step_stops_end(pc),a0
1:  move.b -(a0),d0
    bmi step_said
    ext.w d0
    cmp.w edit_step,d0
    bcc 1b
    move.w d0,edit_step
    bra step_said
step_more:
    lea step_stops(pc),a0
1:  move.b (a0)+,d0
    bmi step_said
    ext.w d0
    cmp.w edit_step,d0
    bls 1b
    move.w d0,edit_step
    bra step_said
    .byte -1
step_stops: .byte 0,1,2,3,4,6,8,12,16
step_stops_end: .byte -1
    .balign 2
step_said:
st heads_dirty
    bsr line_start
    lea m_step,a0
    bsr add_text
    move.w edit_step,d0
    bsr add_number
    lea m_step_end,a0
    bra say_built

| ---- Panels ----
key_keeper:
    moveq #PANEL_KEEPER,d0
    bra open_panel
key_sounds:
    tst.b panel_focus
    beq 1f
    cmpi.w #PANEL_SOUNDS,panel
    beq open_shape
    cmpi.w #PANEL_SHAPE,panel
    beq close_panel
1:  moveq #PANEL_SOUNDS,d0
    bra open_panel
key_songdesk:
    moveq #PANEL_SONG,d0
    bra open_panel
key_disk:
    moveq #PANEL_DISK,d0
open_panel:
    cmp.w panel,d0
    bne 1f
    tst.b panel_focus
    bne close_panel             | the same key again goes back to the pattern
1:  move.w d0,panel
    lea panel_first(pc),a0
    add.w d0,d0
    move.w (a0,d0.w),panel_row
    st panel_focus
    cmpi.w #PANEL_SOUNDS,panel
    bne 2f
    move.w sound,panel_row
2:  cmpi.w #PANEL_DISK,panel
    bne show_panel
    tst.b unsaved               | with work to save, the cursor waits on the shelf for it
    beq show_panel
    bsr pick_shelf
show_panel:
    bsr draw_cursor
    bsr draw_hint
    bra draw_panel
close_panel:
    sf panel_focus
    bra show_panel
panel_first: .word 8,1,2,2,0

| The key list leaves the hand on the pattern, so every key it names can be tried at once.
key_help:
    cmpi.w #PANEL_HELP,panel
    beq 1f
    move.w panel,panel_before
    move.w #PANEL_HELP,panel
    sf help_page
    sf panel_focus
    lea m_help,a0
    bsr say
    bra show_panel
1:  not.b help_page
    bne show_panel
close_help:
    move.w panel_before,panel
    sf help_page
    bra show_panel

| panel_row = where this song would be saved: its own shelf, else the first empty one.
pick_shelf:
    moveq #9,d0
    add.b home_last,d0
    tst.b home_last
    bne 3f
    lea memory_shelves,a0
    moveq #10,d0
1:  tst.b (a0)
    beq 3f
    lea 20(a0),a0
    addq.w #1,d0
    cmpi.w #14,d0
    bne 1b
    moveq #10,d0
3:  move.w d0,panel_row
    rts

| CTRL S: to the shelf it came from; the first time, one RETURN more to say where.
key_save:
    moveq #0,d5
    move.b home_last,d5
    beq 1f
    subq.w #1,d5
    bra save_shelf
1:  move.w #PANEL_DISK,panel
    st panel_focus
    bsr pick_shelf
    bsr show_panel
    lea m_pick_shelf,a0
    move.w panel_row,d0
    subi.w #10,d0
    mulu #20,d0
    lea memory_shelves,a1
    tst.b (a1,d0.w)
    beq say
    lea m_pick_full,a0
    bra say

| ---- Cells ----
| a0 = the cell under the cursor.
cursor_cell:
    moveq #0,d0
    move.b play_pattern,d0
    bsr pattern_cells
    move.w edit_row,d0
    lsl.w #4,d0
    adda.w d0,a0
    move.w edit_voice,d0
    lsl.w #2,d0
    adda.w d0,a0
    rts

copy_cells:                     | a0 to a1, one pattern
    move.w #PATTERN_BYTES/4-1,d0
1:  move.l (a0)+,(a1)+
    dbra d0,1b
    rts

| Is the hand allowed to write? Not while the keeper reads the song and fills the draft.
may_write:                      | Z clear when it may not
    cmpi.b #KEEPER_WORKING,keeper_state
    bne 1f
    lea n_busy,a0
    bsr say
    moveq #1,d0
    rts
1:  moveq #0,d0
    rts
| The same for a new cell, which also needs a row to land on.
may_type:
    bsr may_write
    bne no_write
    tst.b playing
    beq 2f
    tst.b armed
    bne 1b
    lea m_not_armed,a0
    bra 3f
2:  tst.b past_end
    beq 1b
    lea m_end,a0
3:  bsr say
    moveq #1,d0
no_write:
    rts

after_cell:
    bsr commit_cell
    move.w edit_row,d0
    lea row_dirty,a0
    move.b #1,(a0,d0.w)
    st heads_dirty
    tst.b playing
    bne 1f
    add.w edit_step,d0
    cmpi.w #ROWS,d0
    bcc 2f
    move.w d0,edit_row
1:  rts
2:  st past_end                 | never round to the top, where a tune may already be
    rts

key_delete:
    tst.b key_down+0x60
    bne row_out
    tst.b key_down+0x61
    bne row_out
    tst.b mark_kind
    bne clear_block
    bsr may_write
    bne no_write
    bsr cursor_cell
    bsr hold_cell
    tst.w edit_field
    beq 2f
    cmpi.w #1,edit_field
    bne 1f
    clr.b 1(a0)
    bra 3f
1:  clr.w 2(a0)
    bra 3f
2:  clr.l (a0)
3:  bsr after_cell
    sf past_end                 | the last row is free to write again
    rts

key_backspace:
    tst.b key_down+0x60
    bne row_out
    tst.b key_down+0x61
    bne row_out
    bsr may_write
    bne no_write
    tst.b playing
    bne stop_first
    tst.b past_end              | at the very end the last cell is the one under the cursor
    bne 1f
    lea m_top,a0
    move.w edit_row,d0
    beq say
    sub.w edit_step,d0
    bpl 11f
    moveq #0,d0
11: move.w d0,edit_row
1:  sf past_end
    bsr cursor_cell
    bsr hold_cell
    clr.l (a0)
    move.w edit_row,-(sp)
    bsr after_cell
    move.w (sp)+,edit_row
    sf past_end
    rts

type_cell:
    tst.w edit_field
    bne type_digit
    cmpi.w #0x01,d7
    beq type_off
    move.w d7,d0
    bsr key_to_note
    ble not_a_note
    move.b d7,jam_from          | it sounds for as long as the key is down
    addq.b #1,jam_from
type_note:                      | d0 = note: sound it, and write it if the desk is listening
    move.w d0,d6
    move.w sound,d1
    move.w edit_voice,d2
    bsr play_note
    tst.b playing
    beq 1f
    lea m_heard,a0
    tst.b armed
    beq say
1:  bsr may_type
    bne no_write
    bsr cursor_cell
    bsr hold_cell
    move.w (a0),d5              | note and sound
    move.b d6,(a0)
    move.b sound+1,1(a0)
    cmp.w (a0),d5
    bne 1f
    moveq #0,d5                 | the same again: nothing was replaced
1:  lsr.w #8,d5
    bsr after_cell
    lea m_over,a0
    tst.b d5
    bne say
    rts
not_a_note:                     | d0 = 0 past the top of the scale, minus for other keys
    lea m_too_high,a0
    beq say
    lea m_no_key,a0
    bra say
type_off:
    bsr may_type
    bne no_write
    bsr cursor_cell
    bsr hold_cell
    move.b #NOTE_OFF,(a0)
    clr.b 1(a0)
    bra after_cell
type_digit:
    cmpi.w #2,edit_field
    bcs 0f
    lea m_fx_stop,a0            | three digits would land on three rows
    tst.b playing
    bne say
0:
    lea hex_keys,a0
    moveq #15,d0
1:  cmp.b (a0,d0.w),d7
    beq 2f
    dbra d0,1b
    lea m_digits,a0
    bra say
2:  move.w d0,d6
    bsr may_type
    bne no_write
    bsr cursor_cell
    bsr hold_cell
    move.w edit_field,d0
    subq.w #1,d0
    bne 3f
    move.b d6,1(a0)
    bra after_cell
3:  subq.w #1,d0
    bne 4f
    move.b d6,2(a0)
    bra next_digit
4:  subq.w #1,d0
    bne 5f
    andi.b #0x0f,3(a0)
    lsl.b #4,d6
    or.b d6,3(a0)
next_digit:                     | the three of an effect are typed in one go
    move.w edit_row,-(sp)
    bsr after_cell
    move.w (sp)+,edit_row
    sf past_end
    addq.w #1,edit_field
    bra draw_cursor
5:  andi.b #0xf0,3(a0)
    or.b d6,3(a0)
    bsr after_cell
    move.w #2,edit_field        | and the next row takes the next effect
    bra draw_cursor
hex_keys:                       | raw positions of 0..9 A..F
    .byte 0x0a,1,2,3,4,5,6,7,8,9,0x20,0x35,0x33,0x22,0x12,0x23
    .balign 2

| d0 = raw key. d0 = note 1..36, 0 when that key is past the top, minus when it is no piano key.
key_to_note:
    lea piano_keys,a0
    moveq #31,d1
1:  cmp.b (a0,d1.w),d0
    beq 2f
    dbra d1,1b
    moveq #-1,d0
    rts
2:  cmpi.w #15,d1               | the upper row starts an octave up
    bcs 3f
    subi.w #15-12,d1
3:  move.w octave,d0
    mulu #12,d0
    add.w d1,d0
    addq.w #1,d0
    cmpi.w #36,d0
    bls 4f
    moveq #0,d0
4:  tst.w d0
    rts
piano_keys:
    .byte 0x31,0x21,0x32,0x22,0x33,0x34,0x24,0x35,0x25,0x36,0x26,0x37,0x38,0x28,0x39
    .byte 0x10,0x02,0x11,0x03,0x12,0x13,0x05,0x14,0x06,0x15,0x07,0x16,0x17,0x09,0x18,0x0a,0x19
    .balign 2

| ---- Control keys ----
control_key:
    move.w d7,d0
    subq.w #1,d0
    cmpi.w #4,d0
    bcs toggle_mute
    lea control_keys(pc),a0
1:  move.w (a0)+,d1
    bmi 2f
    move.w (a0)+,d2
    cmp.w d1,d7
    bne 1b
    jmp control_keys(pc,d2.w)
2:  lea m_control,a0
    bra say
control_keys:
    .word 0x31,undo_any-control_keys, 0x15,redo_any-control_keys
    .word 0x21,key_save-control_keys, 0x33,copy_block-control_keys
    .word 0x32,cut_block-control_keys, 0x34,paste_block-control_keys
    .word 0x35,mark_block-control_keys, 0x20,mark_all-control_keys
    .word 0x4c,tune_up-control_keys, 0x4d,tune_down-control_keys
    .word 0x4e,pattern_on-control_keys, 0x4f,pattern_back-control_keys
    .word 0x44,row_in-control_keys, 0x41,row_out-control_keys, 0x46,row_out-control_keys
    .word 0x0b,step_less-control_keys, 0x0c,step_more-control_keys
    .word 0x40,key_space-control_keys, -1
tune_up:
    moveq #1,d0
    bra octave_or_step
tune_down:
    moveq #-1,d0
    bra octave_or_step
toggle_mute:                    | d0 = voice
    move.w d0,-(sp)
    mulu #C_SIZE,d0
    lea channels,a0
    not.b C_MUTE(a0,d0.l)
    move.b C_MUTE(a0,d0.l),d6
    bsr draw_heads
    bsr line_start
    lea t_voice,a0
    bsr add_text
    move.w (sp)+,d0
    addq.w #1,d0
    bsr add_number
    lea m_is_muted,a0
    tst.b d6
    bne say_built
    lea m_is_heard,a0
    bra say_built

| ---- Song title ----
| The new name is typed beside the old one, which stays until RETURN.
start_rename:
    bsr may_write
    bne no_write
    st renaming
    st rename_fresh             | the first letter replaces the old name
    lea song_header+H_TITLE,a0
    lea rename_text,a1
    moveq #19,d0
    moveq #0,d1
    clr.w rename_at
1:  move.b (a0)+,d2
    move.b d2,(a1)+
    addq.w #1,d1
    cmpi.b #32,d2
    bls 2f
    move.w d1,rename_at
2:  dbra d0,1b
    cmpi.w #19,rename_at
    bls 3f
    move.w #19,rename_at
3:  st status_dirty
    lea m_rename,a0
    bsr say
    bra draw_hint
rename_key:
    cmpi.w #0x44,d7
    beq rename_done
    cmpi.w #0x45,d7
    beq rename_stop
    lea rename_text,a0
    move.w rename_at,d0
    cmpi.w #0x46,d7
    beq 1f
    cmpi.w #0x41,d7
    bne 2f
1:  sf rename_fresh
    lea m_rename,a0
    tst.w d0
    beq say
    subq.w #1,d0
    move.w d0,rename_at
    lea rename_text,a0
    move.b #32,(a0,d0.w)
    bra 8f
2:  lea m_rename,a0
    cmpi.w #0x41,d7
    bcc say
    tst.b key_down+0x63
    bne say
    lea key_letters,a1
    move.b (a1,d7.w),d1
    beq say
    tst.b rename_fresh
    beq 3f
    sf rename_fresh
    bsr rename_clear
    moveq #0,d0
3:  lea m_name_long,a0
    cmpi.w #19,d0
    bcc say
    lea rename_text,a0
    move.b d1,(a0,d0.w)
    addq.w #1,d0
    move.w d0,rename_at
8:  st status_dirty
    rts
rename_clear:
    lea rename_text,a0
    moveq #19,d0
1:  move.b #32,(a0)+
    dbra d0,1b
    clr.w rename_at
    rts
rename_stop:
    sf renaming
    st status_dirty
    bsr draw_hint
    lea m_name_stays,a0
    bra say
rename_done:
    lea rename_text,a0
    moveq #19,d0
1:  cmpi.b #32,(a0)+            | the first real letter
    bhi 2f
    dbra d0,1b
    lea m_name_empty,a0         | stay here until there is a name
    bra say
2:  subq.l #1,a0
    move.l a0,-(sp)
    move.w d0,-(sp)
    moveq #STEP_SONG,d0
    bsr snap_head
    move.w (sp)+,d0
    movea.l (sp)+,a0
    lea song_header+H_TITLE,a1
    moveq #19,d1
    sub.w d0,d1                 | spaces left off the front go to the end
3:  move.b (a0)+,(a1)+
    dbra d0,3b
4:  subq.w #1,d1
    bmi 5f
    move.b #32,(a1)+
    bra 4b
5:  bsr close_step
    sf renaming
    st status_dirty
    st panel_dirty
    bsr draw_hint
    lea m_renamed,a0
    bra say
key_letters:
    .ascii "\0" "1234567890-=\0\0" "0"
    .ascii "QWERTYUIOP\0\0\0" "123"
    .ascii "ASDFGHJKL;'\0\0" "456"
    .ascii "\0ZXCVBNM,./\0\0" "789"
    .ascii " "
    .balign 2

| ---- Mouse ----
desk_mouse:
    bsr take_clicks
    move.w d0,d7
    beq 9f
    sf said
    bsr 99f
    bra hush
99:
    tst.b renaming
    beq 0f
    bsr rename_done             | a click elsewhere keeps the name, as RETURN does
    tst.b renaming
    bne 9f
0:  btst #1,d7
    beq 1f
    bsr key_space
1:  btst #0,d7
    beq 9f
    move.w mouse_y,d6
    lsr.w #1,d6                 | display line
    subi.w #UI_TOP,d6           | desk line
    bmi 9f
    move.w mouse_x,d5
    lsr.w #3,d5                 | text column
    cmpi.w #HINT_Y-2,d6         | from the edge of its own ground down
    bcc mouse_hint
    cmpi.w #52,d5
    bcs 11f
    cmpi.w #PANEL_Y,d6
    bcs 11f
    cmpi.w #144,d6
    bcs mouse_panel
11: sf sure_of                  | a click anywhere else withdraws a half-given yes
    cmpi.w #PIANO_Y,d6
    bcc mouse_piano
    cmpi.w #144,d6
    bcc 9f
    cmpi.w #PANEL_Y,d6
    bcs 9f
    | over a voice?
    move.w d5,d4
    subq.w #4,d4
    bmi 9f
    ext.l d4
    divu #12,d4
    cmpi.w #40,d6
    bcc 2f
    move.w d4,d0                | names and scopes: mute
    bra toggle_mute
2:  sf panel_focus
    sf past_end
    move.b key_down+0x60,d0     | with shift the block reaches from here to there
    or.b key_down+0x61,d0
    beq 21f
    tst.b playing
    bne 21f
    cmpi.b #1,mark_kind
    beq 21f
    move.w edit_row,mark_row
    move.w edit_voice,mark_voice
    move.b #1,mark_kind
21: move.w d4,edit_voice
    bsr use_voice
    swap d4
    moveq #0,d0
    cmpi.w #5,d4
    bcs 3f
    moveq #1,d0
    cmpi.w #8,d4
    bcs 3f
    move.w d4,d0
    subq.w #6,d0
    cmpi.w #4,d0
    bls 3f
    moveq #4,d0
3:  move.w d0,edit_field
    tst.b playing
    bne 4f
    move.w d6,d0
    subi.w #40,d0
    lsr.w #3,d0
    subq.w #MIDDLE,d0
    add.w edit_row,d0
    bmi 4f
    cmpi.w #ROWS,d0
    bcc 4f
    move.w d0,edit_row
4:  bsr draw_cursor
    bsr draw_hint
    bra draw_panel
9:  rts

mouse_piano:
    cmpi.w #PIANO_Y+18,d6
    bcc 9b
    subq.w #4,d5
    bmi 9b
    cmpi.w #63,d5
    bcc 9b
    ext.l d5
    divu #21,d5
    move.w d5,d4                | octave
    mulu #12,d4
    swap d5                     | byte within the octave
    cmpi.w #PIANO_Y+11,d6
    bcc 2f
    lea black_keys,a0
    moveq #4,d3
1:  move.b (a0,d3.w),d0
    ext.w d0
    move.w d5,d1
    sub.w d0,d1
    cmpi.w #2,d1
    bcs 3f
    dbra d3,1b
2:  ext.l d5
    divu #3,d5
    lea white_notes(pc),a0
    bra 4f
3:  move.w d3,d5
    lea black_notes(pc),a0
4:  move.b (a0,d5.w),d0
    ext.w d0
    add.w d4,d0
    addq.w #1,d0
    st jam_from                 | JAM_MOUSE
    bra type_note
white_notes: .byte 0,2,4,5,7,9,11
black_notes: .byte 1,3,6,8,10
    .balign 2

| The line of keys at the bottom can be pressed too.
mouse_hint:
    sf sure_of
    tst.b panel_focus
    bne close_panel
    lea hint_ends(pc),a0
    moveq #0,d0
1:  cmp.b (a0,d0.w),d5
    bcs 2f
    addq.w #1,d0
    bra 1b
2:  lea hint_keys(pc),a0
    move.b (a0,d0.w),d0         | the rest of d0 is 0
    bra desk_key
hint_ends: .byte 9,17,25,36,47,56,65,75,80
hint_keys: .byte 0x50,0x58,0x51,0x52,0x53,0x54,0x55,0x59,0x5f
    .balign 2

mouse_panel:
    move.w d6,d0
    subi.w #PANEL_Y,d0
    lsr.w #3,d0
    cmpi.w #16,d0
    bcc 9f
    cmpi.w #PANEL_HELP,panel
    beq key_help
    st panel_focus
    bsr panel_row_ok
    beq 8f
    move.w d0,panel_row
    bsr draw_cursor
    bsr draw_hint
    | values: the left half turns them down, the right half up
    move.w panel_row,d0
    bsr panel_row_value
    beq 1f
    moveq #1,d0
    cmpi.w #66,d5
    bcc 2f
    moveq #-1,d0
2:  bsr panel_adjust
    bra draw_panel
1:  bsr panel_do
8:  bra draw_panel
9:  rts
