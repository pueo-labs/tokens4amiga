| Tables, then everything that is only space.
    .balign 2
scene_palette: .incbin "target/patternb/palette.bin"
deep_palette: .incbin "target/patternb/deep.bin"
sky_colours: .incbin "target/patternb/sky.bin"
water_colours: .incbin "target/patternb/water.bin"
logo_colours: .incbin "target/patternb/logo.bin"
sine: .incbin "target/patternb/sine.bin"
strip_steps: .incbin "target/patternb/steps_strip.bin"
    .balign 2
title_steps: .incbin "target/patternb/steps.bin"
periods:
    .word 856,808,762,720,678,640,604,570,538,508,480,453
    .word 428,404,381,360,339,320,302,285,269,254,240,226
    .word 214,202,190,180,170,160,151,143,135,127,120,113
font: .incbin "target/patternb/font.bin"
    .balign 4

.bss
    .balign 4
bss_start:
frame_hook: .space 4
fault_note: .space 12
frame_count: .space 2
worst_line: .space 2
head_cylinder: .space 2
drive_running: .space 1
disk_changed: .space 1        | another disk may have gone in since the shelves were read
cop_low: .space 1
scene_logo: .space 1
loading: .space 1
bank_bound: .space 1
lanterns_on: .space 1
mouse_buttons: .space 1
mouse_hit: .space 1
panel_focus: .space 1
pointer_away: .space 1
said: .space 1                | the line under the pattern was written by this key
said_switch: .space 1
message_on: .space 1
shelves_hurt: .space 1        | 1: the list was made again, 2: and nothing was found
panel_dirty: .space 1
status_dirty: .space 1
renaming: .space 1
armed: .space 1
view_pattern: .space 1
scale_size: .space 1
clash_fix: .space 1
in_title: .space 1
leave_desk: .space 1
trouble: .space 1
unsaved: .space 1
sure_of: .space 1
past_end: .space 1            | the last cell went to the last row: there is no next one
mark_kind: .space 1
mark_drawn: .space 1
help_page: .space 1
heads_dirty: .space 1
rename_fresh: .space 1
step_pending: .space 1
step_way: .space 1            | 4 after an undo, 8 after a redo
head_touched: .space 1
tempo_touched: .space 1
move_fault: .space 1
next_take: .space 1
draft_form: .space 1
tool_reason: .space 1
tastes_of: .space 1           | counts the disks whose memory was read, for undo
steps_top: .space 1
ideas_skipped: .space 1         | ideas passed over because they had come before
tried_again: .space 1
last_name: .space 1             | which pair of words the last new song got
new_take: .space 1              | 0 when this draft had come before
open_first: .space 1          | the shelf to open as soon as the desk is there, plus one
borrowed: .space 1
wish_chosen: .space 1         | a hand picked the wish, so it is not suggested any more
fixed_voices: .space 1        | bit n: voice n of A is copied as written
sides_have: .space 1          | the roles that have notes, before any voice was given out
mended_out: .space 1
left_alone: .space 1
ideas_heard: .space 1
hear_at: .space 1             | the next idea to try, or minus when none is being tried
weigh_plain: .space 1
tune_failed: .space 1
settled: .space 1             | strong notes of the tune that took a step onto the chord
settle_up: .space 1
octave_moved: .space 1
fit_mode: .space 1
real_bar: .space 1
home_last: .space 1           | the shelf this song was last read from or saved to, plus one
home_shelves: .space 1        | bit n: what shelf n holds is an earlier state of this very song
key_head: .space 1
key_tail: .space 1
wave_head: .space 1
wave_phase: .space 1
    .balign 2
load_count: .space 2
edit_row: .space 2
edit_voice: .space 2
edit_field: .space 2
octave: .space 2
sound: .space 2
panel: .space 2
panel_row: .space 2
status_row: .space 2
scroll_line: .space 2
hist_tail: .space 2
hist_now: .space 2
hist_top: .space 2
snap_from: .space 2
snap_count: .space 2
edit_step: .space 2
mark_row: .space 2
mark_voice: .space 2
scope_top: .space 2
scope_bottom: .space 2
scope_left: .space 2
scope_right: .space 2
clip_rows: .space 2
clip_voices: .space 2
move_by: .space 2
moved: .space 2
panel_before: .space 2
tool_shape: .space 2
id_salt: .space 2
rename_at: .space 2
notes_written: .space 2
keeper_wait: .space 2
cells_written: .space 2
phrase_shift: .space 2
bar_low: .space 2
bar_high: .space 2
source_bar: .space 2
pivot: .space 2
root_best: .space 2
kinds_wanted: .space 2
ideas_good: .space 2
allowance: .space 2
weighing: .space 36
bar_steps: .space 16
roots: .space 4
ways_at: .space 4
ways_used: .space TOOLS*4
take_serial: .space 2
bass_now: .space 2
lead_now: .space 2
glow_now: .space 8
shown_place: .space 2
fade_level: .space 2
scene_water: .space 2
horizon_line: .space 2
lantern_range: .space 2
mirror_limit: .space 2
span_shown: .space 2
mouse_last: .space 2
mouse_x: .space 2
mouse_y: .space 2
mouse_was: .space 4
loudness: .space 2
| player
trigger_mask: .space 2
voice_mask: .space 2
song_tempo: .space 2
song_place: .space 2
play_row: .space 2
tick_latch: .space 2           | timer A, for the tempo
tick_from: .space 2            | and as it was when this tick began
start_row: .space 2
row_count: .space 2
jam_channel: .space 2
voice_step: .space 1
playing: .space 1
tick: .space 1
song_speed: .space 1
play_pattern: .space 1
pattern_break: .space 1
fresh_start: .space 1
song_ended: .space 1
play_once: .space 1
place_step: .space 1
place_list: .space 3
switch_wanted: .space 1
switch_to: .space 1
switch_count: .space 1
jam_note: .space 1
jam_instrument: .space 1
jam_from: .space 1            | raw key plus one, or JAM_MOUSE, set before play_note
jam_source: .space 1
jam_key: .space 1             | what holds the note that sounds now, 0 when nothing does
    .balign 4
channels: .space C_SIZE*4
instruments: .space I_SIZE*16
lantern_state: .space 16
sprite_table: .space 32
wave_ring: .space 128
key_ring: .space 32
key_down: .space 128
key_held: .space 128            | as the keyboard itself says, also while the disk is busy
jam_voice: .space 4
jam_age: .space 2
    .balign 4
sound_shapes: .space 8*INSTRUMENTS
fade_table: .space 17*16
    .balign 4
fade_list: .space 6*400
ripple_slots: .space 4*84
silence: .space 4
null_sprite: .space 8
pointer_sprite: .space 4+11*4+4
lantern_sprites: .space LANTERN_BYTES*4
title_list: .space 6000
desk_list: .space 22000
song_opened: .space 4
window_lines: .space 4
window_pointer: .space 4
panel_slots: .space 4*140
shade_table: .space 16*104
class_table: .space 48+512+64
line_class: .space 104
line_buffer: .space 128
cell_text: .space 8
piano_lit: .space 4
row_dirty: .space 64
tools_used: .space 4
held_at: .space 4
held_was: .space 4
clip_at: .space 4
step_head: .space 8
rename_text: .space 20
voice_octave: .space 4
clip_cells: .space PATTERN_BYTES
voice_for: .space 8
voice_in_a: .space 8
voice_in_b: .space 8
pitch_weight: .space 24
scale_notes: .space 40
note_degree: .space 40
keeper_context: .space K_SIZE
    .balign 4
draft_at: .space 4             | where the tools write: the draft, or an idea nobody sees
trial: .space PATTERN_BYTES
title_text: .space 80*20
ui_text: .space 80*202
ui_mark: .space 80*202
pattern_map: .space 77*640

| What survives the night. Written whole, twice, by turns. Older disks end sooner and have zeros
| where the fields at the end are.
memory_block: .space 4
memory_sum: .space 4
memory_serial: .space 4
memory_nights: .space 2
memory_kept: .space 2
memory_let_go: .space 2
memory_old_likes: .space 16      | disks written before the tastes below; not read any more
memory_copy: .space 4           | which of two copies is the newest; bit 7 when it was emptied
memory_shelves: .space 20*4
memory_ids: .space 4*4          | which song each shelf holds
memory_tastes: .space TOOLS*4   | a signed byte for each tool and shape: what you let go
memory_facts: .space 8*4        | of each shelf: places, tempo, spare word, which save of the disk
memory_last: .space 1           | the shelf last opened or saved to, plus one
    .balign 4
memory_end:
.equ MEMORY_SIZE, memory_end-memory_block
memory_side: .space 2
memory_spare: .space MEMORY_SIZE
make_from: .space 4
take_sums: .space 4*SUMS
    .balign 4
history: .space RECORDS*12
song_store: .space SONG_TRACKS*5632
mfm_buffer: .space MFM_WORDS*2
verify_buffer: .space 5632

| The song as it sits on disk: a header, then patterns.
.equ H_MAGIC, 0
.equ H_SUM, 4
.equ H_SERIAL, 8
.equ H_TEMPO, 12
.equ H_SPEED, 14
.equ H_LENGTH, 16
.equ H_PATTERNS, 18
.equ H_TITLE, 20
.equ H_KEPT, 40                 | one byte a pattern: 1 = a kept bridge
.equ H_VOLUMES, 72              | one byte a sound: 0 = as built, or volume plus one
.equ H_ID, 88                   | the same for as long as the song lives; 0 in old files
.equ H_VOICES, 92               | one byte a voice: the sound the hand writes there, 0 unset
.equ H_STAMP, 96                | which save of this disk wrote it; 0 in old files
.equ H_ORDER, 128
.equ H_SHAPES, 192              | eight bytes a sound, all 0 as built
.equ SONG_PATTERNS, 26
song_file:
song_header: .space 1024
patterns: .space PATTERN_BYTES*SLOTS
| What goes with the draft in pattern 27. History reaches this far: a take that is replaced, let
| go, kept or called back is a step like any other, and brings all of this with it.
    .balign 4
draft_card:
keeper_state: .space 1
draft_source: .space 1          | A
keeper_next: .space 1           | B
card_take: .space 1
keeper_place: .space 2
card_serial: .space 2           | tells one take from every other
card_brief: .space 1
card_held: .space 1
key_tonic: .space 1
key_minor: .space 1
card_learned: .space 4          | the tools whose taste sank when this draft was let go
keeper_cells: .space 2
steps_count: .space 2
used_shapes: .space TOOLS        | the way each tool was used, plus one
card_steps: .space 4*K_BUDGET   | tool and way, reason, cells
card_end:
.equ CARD_BYTES, card_end-draft_card
card_before: .space CARD_BYTES  | the card as it was, beside the pattern in BEFORE
take_cards: .space CARD_BYTES*TAKES_KEPT
.equ song_order, song_header+H_ORDER
.equ song_length, song_header+H_LENGTH
.equ song_voices, song_header+H_VOICES
    .balign 4
| The scene as it sits on disk.
scene_art: .space SCENE_BYTES
.equ span_bridged, scene_art+SPAN_BRIDGED
.equ span_plain, scene_art+SPAN_PLAIN
.equ logo_image, scene_art+LOGO_IMAGE
.equ logo_plain, scene_art+LOGO_PLAIN
sample_bank: .space BANK_BYTES
    .balign 4
bss_end:
.equ stack_top, 0x1000
