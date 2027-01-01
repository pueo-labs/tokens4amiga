| The desk: keys, mouse, cells, panels. Everything a hand does goes through here.
| Pattern 26 is only the tail of the song file; the keeper works beyond it.
.equ DRAFT, 27
.equ BACKUP, 28
.equ UNDO_SLOTS, 64

.equ PANEL_KEEPER, 0
.equ PANEL_SOUNDS, 1
.equ PANEL_SONG, 2
.equ PANEL_DISK, 3
.equ PANEL_HELP, 4

desk_open:
    lea ui_text,a0
    move.w #UI_LINES*160/4-1,d0 | both planes
1:  clr.l (a0)+
    dbra d0,1b
    lea pattern_map,a0
    move.w #(ROWS+MIDDLE*2+1)*640/4-1,d0
2:  clr.l (a0)+
    dbra d0,2b
    move.b #0xff,draft_source
    bsr draw_piano
    bsr refresh_all
    lea m_ready,a0
    bsr say
    rts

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
1:  move.w edit_row,d0
    cmp.w status_row,d0
    beq 2f
    st status_dirty
2:  bsr keeper_step
    moveq #6,d6
    bsr draw_waiting
    bsr light_piano
    tst.b status_dirty
    beq 3f
    sf status_dirty
    bsr draw_status
3:  tst.b panel_dirty
    beq 4f
    sf panel_dirty
    bsr draw_panel
4:  tst.w message_time
    beq 5f
    subq.w #1,message_time
5:  rts

| a0 = words for the line under the pattern.
say:
    lea ui_text,a1
    move.w #147,d1
say_line:
    moveq #3,d0
    moveq #79,d3
    bra print_pad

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
    moveq #20,d1
    bsr add_title
    move.b #32,(a2)+
    cmpi.b #DRAFT,play_pattern
    bne 1f
    lea t_draft_name,a0
    moveq #19,d1
    bsr add_padded
    bra 2f
1:  lea t_place,a0
    bsr add_text
    move.w song_place,d0
    addq.w #1,d0
    bsr add_two
    lea t_of,a0
    bsr add_text
    move.w song_length,d0
    bsr add_two
    lea t_pattern,a0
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
    moveq #0,d0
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

| Names over the four voices, from what each one actually plays.
draw_heads:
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
2:  move.w d7,d0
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
    lea ui_mark+MIDDLE_Y*80,a0
    moveq #7,d1
1:  moveq #12,d0
    movea.l a0,a1
2:  clr.l (a1)+
    dbra d0,2b
    lea 80(a0),a0
    dbra d1,1b
    tst.b panel_focus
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
    bsr desk_key
    bra desk_keys
9:  rts

desk_key:
    move.w d0,d7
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
    cmpi.w #0x40,d7
    beq key_space
    tst.b key_down+0x63
    bne control_key
    tst.b panel_focus
    bne panel_key
    cmpi.w #0x45,d7
    beq key_escape
    cmpi.w #0x4c,d7
    beq key_up
    cmpi.w #0x4d,d7
    beq key_right_or_down
    cmpi.w #0x4e,d7
    beq key_right
    cmpi.w #0x4f,d7
    beq key_left
    cmpi.w #0x42,d7
    beq key_tab
    cmpi.w #0x44,d7
    beq key_arm
    cmpi.w #0x46,d7
    beq key_delete
    cmpi.w #0x41,d7
    beq key_backspace
    cmpi.w #0x1a,d7
    beq key_octave_down
    cmpi.w #0x1b,d7
    beq key_octave_up
    cmpi.w #0x0b,d7
    beq key_sound_down
    cmpi.w #0x0c,d7
    beq key_sound_up
    bra type_cell

function_keys:
    .word key_song-function_keys, key_loop-function_keys, key_keeper-function_keys
    .word key_sounds-function_keys, key_songdesk-function_keys, key_disk-function_keys
    .word key_switch-function_keys, key_context-function_keys, key_nothing-function_keys
    .word key_perform-function_keys
key_nothing:
    rts

key_song:
    move.w song_place,d0
    lea song_order,a0
    move.b (a0,d0.w),play_pattern
    sf play_once
    moveq #PLAY_SONG,d0
    moveq #0,d1
    bsr play_start
    bra after_transport
key_loop:
    moveq #PLAY_LOOP,d0
    moveq #0,d1
    bsr play_start
    bra after_transport
key_space:
    tst.b playing
    bne 1f
    moveq #PLAY_LOOP,d0         | carry on from the cursor
    move.w edit_row,d1
    cmpi.b #DRAFT,play_pattern
    beq 2f
    moveq #PLAY_SONG,d0
2:  bsr play_start
    bra after_transport
1:  move.w play_row,edit_row
    bsr play_stop
    tst.b armed
    beq after_transport
    sf armed
    lea m_disarmed,a0
    bsr say
after_transport:
    st status_dirty
    st panel_dirty
    rts

key_arm:
    not.b armed
    lea m_armed,a0
    tst.b armed
    bne 1f
    lea m_disarmed,a0
1:  st status_dirty
    bra say

key_escape:
    bra keeper_cancel

key_up:
    tst.b playing
    bne 9f
    move.w edit_row,d0
    moveq #1,d1
    bsr 5f
    sub.w d1,d0
    andi.w #ROWS-1,d0
    move.w d0,edit_row
9:  rts
5:  tst.b key_down+0x60         | shift moves a beat
    bne 6f
    tst.b key_down+0x61
    beq 7f
6:  moveq #4,d1
7:  rts
key_right_or_down:
    tst.b playing
    bne 9b
    move.w edit_row,d0
    moveq #1,d1
    bsr 5b
    add.w d1,d0
    andi.w #ROWS-1,d0
    move.w d0,edit_row
    rts
key_right:
    addq.w #1,edit_field
    cmpi.w #5,edit_field
    bne 1f
    clr.w edit_field
    addq.w #1,edit_voice
    andi.w #3,edit_voice
1:  bra draw_cursor
key_left:
    subq.w #1,edit_field
    bpl 1f
    move.w #4,edit_field
    subq.w #1,edit_voice
    andi.w #3,edit_voice
1:  bra draw_cursor
key_tab:
    moveq #1,d0
    tst.b key_down+0x60
    beq 1f
    moveq #-1,d0
1:  add.w d0,edit_voice
    andi.w #3,edit_voice
    clr.w edit_field
    bra draw_cursor

key_octave_down:
    clr.w octave
    bra 1f
key_octave_up:
    move.w #1,octave
1:  st status_dirty
    rts
key_sound_down:
    subq.w #1,sound
    bne 1f
    move.w #INSTRUMENTS,sound
1:  bra sound_changed
key_sound_up:
    addq.w #1,sound
    cmpi.w #INSTRUMENTS,sound
    bls sound_changed
    move.w #1,sound
sound_changed:
    bsr line_start
    lea t_sound+2,a0
    bsr add_text
    move.w sound,d0
    bsr add_two
    move.b #32,(a2)+
    move.w sound,d0
    bsr sound_name
    moveq #12,d1
    bsr add_title
    clr.b (a2)+
    lea line_buffer,a0
    bsr say
    st panel_dirty
    rts

| d0 = instrument 1.., a0 = its name.
sound_name:
    subq.w #1,d0
    mulu #I_SIZE,d0
    lea instruments+I_NAME,a0
    adda.l d0,a0
    rts

key_keeper:
    moveq #PANEL_KEEPER,d0
    bra open_panel
key_sounds:
    moveq #PANEL_SOUNDS,d0
    bra open_panel
key_songdesk:
    moveq #PANEL_SONG,d0
    bra open_panel
key_disk:
    moveq #PANEL_DISK,d0
    bra open_panel
key_help:
    moveq #PANEL_HELP,d0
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
2:  bsr draw_cursor
    bsr draw_hint
    bra draw_panel
close_panel:
    sf panel_focus
    bsr draw_cursor
    bsr draw_hint
    bra draw_panel
panel_first: .word 8,1,2,2,0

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

| Remember the cell at a0 before changing it.
remember_cell:
    movem.l d0-d1/a1,-(sp)
    move.w undo_head,d0
    lsl.w #3,d0
    lea undo_ring,a1
    adda.w d0,a1
    move.l a0,(a1)+
    move.l (a0),(a1)
    addq.w #1,undo_head
    andi.w #UNDO_SLOTS-1,undo_head
    cmpi.w #UNDO_SLOTS,undo_count
    bcc 1f
    addq.w #1,undo_count
1:  sf can_unkeep               | a later edit closes the door on un-keeping
    st unsaved
    addq.w #1,notes_written
    movem.l (sp)+,d0-d1/a1
    rts

undo_edit:
    tst.w undo_count
    beq 1f
    subq.w #1,undo_count
    tst.w notes_written
    beq 2f
    subq.w #1,notes_written
2:
    subq.w #1,undo_head
    andi.w #UNDO_SLOTS-1,undo_head
    move.w undo_head,d0
    lsl.w #3,d0
    lea undo_ring,a1
    adda.w d0,a1
    movea.l (a1)+,a0
    move.l (a1),(a0)
    bsr redraw_pattern
    lea m_undone,a0
    bra say
1:  lea m_no_undo,a0
    bra say

| Before a change too big for the ring: keep the whole pattern in play.
remember_all:
    movem.l d0-d1/a0-a1,-(sp)
    clr.w undo_count
    clr.w undo_head
    moveq #0,d0
    move.b play_pattern,d0
    move.b d0,large_undo
    addq.b #1,large_undo
    bsr pattern_cells
    lea large_cells,a1
    bsr copy_cells
    sf can_unkeep
    st unsaved
    movem.l (sp)+,d0-d1/a0-a1
    rts
undo_all:
    moveq #0,d0
    move.b large_undo,d0
    sf large_undo
    subq.w #1,d0
    bsr pattern_cells
    movea.l a0,a1
    lea large_cells,a0
    bsr copy_cells
    bsr redraw_pattern
    lea m_undone,a0
    bra say
copy_cells:                     | a0 to a1, one pattern
    move.w #PATTERN_BYTES/4-1,d0
1:  move.l (a0)+,(a1)+
    dbra d0,1b
    rts

| Is the hand allowed to write? Not into a draft the keeper is still writing.
may_write:                      | Z clear when it may not
    cmpi.b #KEEPER_WORKING,keeper_state
    bne 1f
    lea n_busy,a0
    bsr say
    moveq #1,d0
    rts
1:  moveq #0,d0
    rts

forget_edits:
    sf large_undo
    clr.w undo_count
    clr.w undo_head
    rts

no_write:
    rts
mark_row:
    move.w edit_row,d0
    lea row_dirty,a0
    move.b #1,(a0,d0.w)
    rts

after_cell:
    bsr mark_row
    tst.b playing
    bne 1f
    move.w edit_row,d0
    addq.w #1,d0
    andi.w #ROWS-1,d0
    move.w d0,edit_row
1:  rts

key_delete:
    bsr may_write
    bne no_write
    bsr cursor_cell
    bsr remember_cell
    tst.w edit_field
    beq 2f
    cmpi.w #1,edit_field
    bne 1f
    clr.b 1(a0)
    bra after_cell
1:  clr.w 2(a0)
    bra after_cell
2:  clr.l (a0)
    bra after_cell

key_backspace:
    bsr may_write
    bne no_write
    tst.b playing
    bne 9f
    move.w edit_row,d0
    beq 9f
    subq.w #1,edit_row
    bsr cursor_cell
    bsr remember_cell
    clr.l (a0)
    bra mark_row
9:  rts

type_cell:
    tst.w edit_field
    bne type_digit
    cmpi.w #0x01,d7
    beq type_off
    move.w d7,d0
    bsr key_to_note
    bmi 9f
type_note:                      | d0 = note: sound it, and write it if the desk is listening
    move.w d0,d6
    move.w sound,d1
    move.w edit_voice,d2
    bsr play_note
    tst.b playing
    beq 1f
    tst.b armed
    beq 9f
1:  bsr may_write
    bne no_write
    bsr cursor_cell
    bsr remember_cell
    move.b d6,(a0)
    move.b sound+1,1(a0)
    bra after_cell
9:  rts
type_off:
    bsr may_write
    bne no_write
    bsr cursor_cell
    bsr remember_cell
    move.b #NOTE_OFF,(a0)
    clr.b 1(a0)
    bra after_cell
type_digit:
    bsr may_write
    bne no_write
    lea hex_keys,a0
    moveq #15,d0
1:  cmp.b (a0,d0.w),d7
    beq 2f
    dbra d0,1b
    rts
2:  move.w d0,d6
    bsr cursor_cell
    bsr remember_cell
    move.w edit_field,d0
    subq.w #1,d0
    bne 3f
    move.b d6,1(a0)
    bra after_cell
3:  subq.w #1,d0
    bne 4f
    move.b d6,2(a0)
    bra after_cell
4:  subq.w #1,d0
    bne 5f
    andi.b #0x0f,3(a0)
    lsl.b #4,d6
    or.b d6,3(a0)
    bra after_cell
5:  andi.b #0xf0,3(a0)
    or.b d6,3(a0)
    bra after_cell
hex_keys:                       | raw positions of 0..9 A..F
    .byte 0x0a,1,2,3,4,5,6,7,8,9,0x20,0x35,0x33,0x22,0x12,0x23
    .balign 2

| d0 = raw key. d0 = note 1..36, or minus.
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
    moveq #36,d0
4:  tst.w d0
    rts
piano_keys:
    .byte 0x31,0x21,0x32,0x22,0x33,0x34,0x24,0x35,0x25,0x36,0x26,0x37,0x38,0x28,0x39
    .byte 0x10,0x02,0x11,0x03,0x12,0x13,0x05,0x14,0x06,0x15,0x07,0x16,0x17,0x09,0x18,0x0a,0x19
    .balign 2

| ---- Control keys ----
control_key:
    cmpi.w #0x31,d7             | Z
    beq undo_any
    cmpi.w #0x33,d7             | C
    beq copy_voice
    cmpi.w #0x34,d7             | V
    beq paste_voice
    move.w d7,d0
    subq.w #1,d0
    cmpi.w #4,d0
    bcc 9f
toggle_mute:                    | d0 = voice
    mulu #C_SIZE,d0
    lea channels,a0
    not.b C_MUTE(a0,d0.l)
    bra draw_heads
9:  rts
undo_any:
    tst.w undo_count
    bne undo_edit
    tst.b large_undo
    bne undo_all
    bra keeper_undo

copy_voice:
    bsr voice_top
    lea clip_voice,a1
    moveq #ROWS-1,d0
1:  move.l (a0),(a1)+
    lea 16(a0),a0
    dbra d0,1b
    st clip_full
    lea m_copied,a0
    bra say
voice_top:
    moveq #0,d0
    move.b play_pattern,d0
    bsr pattern_cells
    move.w edit_voice,d0
    lsl.w #2,d0
    adda.w d0,a0
    rts
paste_voice:
    bsr may_write
    bne no_write
    tst.b clip_full
    beq 9f
    bsr voice_top
    bsr remember_all
    lea clip_voice,a1
    moveq #ROWS-1,d3
1:
    move.l (a1)+,(a0)
    lea 16(a0),a0
    dbra d3,1b
    bsr redraw_pattern
    lea m_pasted,a0
    bra say
9:  rts

| ---- Song title ----
start_rename:
    st renaming
    st unsaved
    clr.w rename_at
    lea song_header+H_TITLE,a0
    moveq #19,d0
1:  move.b #32,(a0)+
    dbra d0,1b
    st status_dirty
    bra draw_hint
rename_key:
    cmpi.w #0x44,d7
    beq 5f
    cmpi.w #0x45,d7
    beq 5f
    lea song_header+H_TITLE,a0
    move.w rename_at,d0
    cmpi.w #0x41,d7
    bne 1f
    tst.w d0
    beq 9f
    subq.w #1,d0
    move.w d0,rename_at
    move.b #32,(a0,d0.w)
    bra 8f
1:  cmpi.w #0x41,d7
    bcc 9f
    cmpi.w #19,d0
    bcc 9f
    lea key_letters,a1
    move.b (a1,d7.w),d1
    beq 9f
    move.b d1,(a0,d0.w)
    addq.w #1,rename_at
8:  st status_dirty
9:  rts
5:  sf renaming
    lea song_header+H_TITLE,a0
    cmpi.b #32,(a0)
    bne 6f
    move.b #'B',(a0)
6:  st panel_dirty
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
    btst #1,d7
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
    cmpi.w #PIANO_Y,d6
    bcc mouse_piano
    cmpi.w #144,d6
    bcc 9f
    cmpi.w #52,d5
    bcc mouse_panel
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
    move.w d4,edit_voice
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
    bra type_note
white_notes: .byte 0,2,4,5,7,9,11
black_notes: .byte 1,3,6,8,10
    .balign 2

mouse_panel:
    move.w d6,d0
    subi.w #PANEL_Y,d0
    bmi 9f
    lsr.w #3,d0
    cmpi.w #16,d0
    bcc 9f
    st panel_focus
    bsr panel_row_ok
    beq 8f
    cmp.w panel_row,d0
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
