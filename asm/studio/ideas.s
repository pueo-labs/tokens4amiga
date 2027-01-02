| The keeper's ideas for a tune, and for what goes under one. The tools write through draft_put
| like every other. Before one is chosen, T_HEAR tries them all in a pattern nobody sees and
| weighs each, so that what you hear first is the best of them.

| ---- A tune, four bars, each moved as a whole ----
| A bar never folds: when it runs off the piano, all of it moves by an octave.
.equ FIT_BAR, 0                 | each bar finds its own octave
.equ FIT_PHRASE, 1              | the four bars move together, so that the steps between them stay
.equ FIT_EXACT, 2               | no other octave will do; the tool writes nothing instead
.equ NO_STEP, 0x80
.equ HALF_STEP, 64              | added to the steps: the second half bar goes one further
.equ OCTAVE_DOWN, 0x40
.equ OCTAVE_UP, 0x80

| Four bars, each: where from and how, then steps of the key to move it.
turn_ways:
    .byte MIRROR,0, MIRROR+1,0, FROM_B,0, MIRROR+SOFTLY+FROM_B,0
    .byte BY_FORM+MIRROR,0, BY_FORM+MIRROR+1,0, BY_FORM+MIRROR+2,0, BY_FORM+MIRROR+3,0
    .byte BACKWARD,0, BACKWARD+1,0, FROM_B,0, FROM_B+1,0
    .byte MIRROR+BACKWARD+2,0, MIRROR+BACKWARD+3,0, FROM_B,0, FROM_B+1,0
echo_ways:
    .byte BY_FORM,0, BY_FORM+SOFTLY,0, BY_FORM+2,0, BY_FORM+SOFTLY+2,0
    .byte BY_FORM+1,0, BY_FORM+SOFTLY+1,0, BY_FORM+3,0, BY_FORM+SOFTLY+3,0
    .byte 0,0, SOFTLY,2, FROM_B,0, SOFTLY+FROM_B,2
    .byte BY_FORM+HALVES,0, BY_FORM+HALVES+1,0, BY_FORM+HALVES+2,0, BY_FORM+HALVES+3,0
climb_ways:
    .byte 0,0, 0,1, 0,2, 0,3
    .byte 0,0, 0,-1, 0,-2, 0,-3
    .byte FROM_B,-3, FROM_B,-2, FROM_B,-1, FROM_B,0
    .byte 0,0, 0,2, FROM_B,-2, FROM_B,0
rise_ways:
    .byte 0,0, 1,0, 0,2, 1,2
    .byte 0,0, 0,2, 0,4, 0,6
    .byte HALVES,HALF_STEP, HALVES,HALF_STEP+2, HALVES,HALF_STEP+4, HALVES,HALF_STEP+6
| How each way fits the piano, then whether its strong beats settle upward.
turn_fit: .byte FIT_BAR,FIT_BAR,FIT_BAR,FIT_BAR, 0,0,0,0
echo_fit: .byte FIT_BAR,FIT_BAR,FIT_EXACT,FIT_BAR, 0,0,0,0
climb_fit: .byte FIT_PHRASE,FIT_PHRASE,FIT_EXACT,FIT_EXACT, 1,0,1,1
rise_fit: .byte FIT_PHRASE,FIT_PHRASE,FIT_PHRASE,FIT_PHRASE, 1,1,1,1
    .balign 2
tool_turn:
    lea turn_ways(pc),a3
    lea turn_fit(pc),a2
    jra lay_tune
tool_echo:
    lea echo_ways(pc),a3
    lea echo_fit(pc),a2
    jra lay_tune
tool_climb:
    lea climb_ways(pc),a3
    lea climb_fit(pc),a2
    jra lay_tune
tool_rise:
    cmpi.w #3,tool_shape
    jeq rise_chord
    lea rise_ways(pc),a3
    lea rise_fit(pc),a2
lay_tune:
    move.w tool_shape,d0
    move.b (a2,d0.w),fit_mode
    move.b 4(a2,d0.w),settle_up
    lsl.w #3,d0
    adda.w d0,a3
    clr.w phrase_shift
    tst.b fit_mode
    jeq 5f
    move.l a3,-(sp)             | first look how far the whole phrase reaches
    jbsr span_start
    moveq #0,d7
1:  jbsr bar_at
    jeq 8f
    jbsr read_bar
    addq.w #1,d7
    cmpi.w #4,d7
    jne 1b
    jbsr fit_shift
    jeq 8f
    movea.l (sp)+,a3
    cmpi.b #FIT_EXACT,fit_mode
    jne 2f
    tst.w d0
    jne 85f
2:  move.w d0,phrase_shift
    jeq 5f
    jmi 3f
    move.b #OCTAVE_UP,octave_moved
    jra 5f
3:  move.b #OCTAVE_DOWN,octave_moved
5:  moveq #0,d7
6:  jbsr bar_at
    jeq 85f
    jbsr span_start
    jbsr read_bar
    move.w phrase_shift,d0
    tst.b fit_mode
    jne 7f
    jbsr fit_shift
    jeq 85f
7:  jbsr write_bar
    addq.w #1,d7
    cmpi.w #4,d7
    jne 6b
    rts
8:  addq.l #4,sp
85: st tune_failed
    rts

| a3 = the two bytes for bar d7, and moves past them. a4 = where its cells come from, d5 = steps,
| d6 = how. Z set when there is no tune anywhere.
bar_at:
    moveq #0,d6
    move.b (a3)+,d6
    move.b (a3)+,d5
    ext.w d5
    cmpi.w #32,d5
    jlt 1f
    subi.w #HALF_STEP,d5
    bset #9,d6
1:  move.w d6,d0
    andi.w #7,d0
    btst #7,d6
    jeq 2f
    jbsr form_bar                | d0 is the bar whose chord this is
    move.b (a2),d0
2:  moveq #ROLE_LEAD,d2
    jbsr near_source
    jeq 9f
    movea.l a0,a4
    move.w d0,source_bar
    moveq #1,d0
9:  rts

| d0 = a bar, d2 = role. a0 = that bar, or the nearest that has notes in it, and d0 = the bar it
| really is. Z set when the role is nowhere.
near_source:
    movem.l d1-d5,-(sp)
    move.w d2,d5
    move.w d0,d3
    moveq #0,d4
1:  move.b nearby(pc,d4.w),d0
    eor.w d3,d0
    andi.w #7,d0
    move.w d5,d2
    jbsr bar_source
    jeq 9f
    jbsr bar_sounds
    jne 4f
    st borrowed
    addq.w #1,d4
    cmpi.w #8,d4
    jne 1b
    moveq #0,d0
    jra 9f
4:  moveq #0,d0
    move.b real_bar,d0
    moveq #1,d1
9:  movem.l (sp)+,d1-d5
    rts
nearby: .byte 0,4,1,5,2,6,3,7
    .balign 2

| a0 = the cells of a bar of bass or tune. Z clear when a note is struck in it. Keeps everything.
bar_sounds:
    movem.l d0-d3/a0,-(sp)
    moveq #15,d3
1:  move.l (a0),d2
    jbsr pitched
    jne 3f
    lea 16(a0),a0
    dbra d3,1b
    moveq #0,d0
3:  movem.l (sp)+,d0-d3/a0
    rts

span_start:
    move.w #127,bar_low
    move.w #-127,bar_high
    rts
| d1 = a step of the key that will be used.
span_take:
    cmp.w bar_low,d1
    jge 1f
    move.w d1,bar_low
1:  cmp.w bar_high,d1
    jle 2f
    move.w d1,bar_high
2:  rts

| d3 = row of the bar: d2 = the cell it comes from. a4 = source, d6 = how.
bar_cell:
    move.w d3,d0
    btst #5,d6
    jeq 1f
    neg.w d0                    | backward, but the first beat stays first
    andi.w #15,d0
1:  btst #6,d6
    jeq 2f
    andi.w #7,d0
2:  lsl.w #4,d0
    move.l (a4,d0.w),d2
    rts

| The steps of the key this bar wants, mirrored and moved, in bar_steps; and how far they reach.
read_bar:
    movem.l d2-d5/a0/a2,-(sp)
    lea bar_steps,a2
    moveq #0,d4                 | pivot of the mirror
    moveq #0,d3
1:  jbsr bar_cell
    jbsr pitched
    jne 2f
    move.b #NO_STEP,(a2)+
    jra 6f
2:  jbsr degree_of
    btst #4,d6
    jeq 4f
    tst.w d4
    jne 3f
    move.w d1,d4
3:  neg.w d1
    add.w d4,d1
    add.w d4,d1
4:  add.w d5,d1
    btst #9,d6
    jeq 5f
    cmpi.w #8,d3
    jcs 5f
    addq.w #1,d1
5:  move.b d1,(a2)+
    jbsr span_take
6:  addq.w #1,d3
    cmpi.w #16,d3
    jne 1b
    movem.l (sp)+,d2-d5/a0/a2
    rts
| d0 = note 1 to 36: d1 = its step of the key, or the one below it. Never under 1.
degree_of:
    move.l a0,-(sp)
    lea note_degree,a0
    moveq #0,d1
    move.b (a0,d0.w),d1
    movea.l (sp)+,a0
    andi.w #127,d1
    jne 1f
    moveq #1,d1
1:  rts

| d0 = octaves, in steps, that bring all of it onto the piano. Z set when none does.
fit_shift:
    movem.l d1-d3/a0,-(sp)
    moveq #0,d0
    cmpi.w #127,bar_low         | nothing struck
    jeq 3f
    moveq #0,d3
    move.b scale_size,d3
    lea shifts(pc),a0
1:  move.b (a0)+,d0
    cmpi.b #99,d0
    jeq 8f
    ext.w d0
    move.w bar_low,d1
    add.w d0,d1
    jle 1b
    move.w bar_high,d2
    add.w d0,d2
    cmp.w d3,d2
    jgt 1b
3:  moveq #1,d1
    jra 9f
8:  moveq #0,d0
9:  movem.l (sp)+,d1-d3/a0
    rts
shifts: .byte 0,-7,7,-14,14,-21,21,99
    .balign 2

| Bar d7 of the draft, from bar_steps and the cells at a4. d0 = octaves in steps.
write_bar:
    movem.l d3-d7/a2-a3,-(sp)
    move.w d0,d4
    move.w d7,d0
    jbsr form_bar
    moveq #0,d0
    move.b (a2),d0
    cmp.w source_bar,d0         | a bar of tune over its own chord needs no care
    jne 1f
    move.w d6,d0
    andi.w #SOFTLY+MIRROR+BACKWARD+HALVES,d0
    or.w d4,d0
    or.w d5,d0
    jne 1f
    bset #8,d6
1:  lea bar_steps,a3
    lsl.w #4,d7                 | first row
    moveq #0,d3                 | row in the bar
2:  jbsr bar_cell
    btst #8,d6
    jne 8f
    move.b (a3,d3.w),d1
    cmpi.b #NO_STEP,d1
    jeq 5f
    ext.w d1
    add.w d4,d1
    lea scale_notes,a0
    moveq #0,d0
    move.b (a0,d1.w),d0
    jbsr set_note
5:  move.w d2,d0                | slides belong to the old shape
    andi.w #0x0f00,d0
    cmpi.w #0x0c00,d0
    jeq 8f
    clr.w d2
8:  btst #3,d6
    jne 81f
    btst #6,d6
    jeq 82f
    btst #9,d6
    jne 82f
    cmpi.w #8,d3
    jcs 82f
81: jbsr soften
82: move.w d7,d0
    add.w d3,d0
    moveq #0,d1
    move.b voice_for+ROLE_LEAD,d1
    jbsr draft_put
    addq.w #1,d3
    cmpi.w #16,d3
    jne 2b
    btst #8,d6
    jne 9f
    move.w d7,d0
    jbsr settle
    move.w d7,d0
    addq.w #8,d0
    jbsr settle
9:  movem.l (sp)+,d3-d7/a2-a3
    rts

| d0 = a strong row. If the tune strikes there between two notes of the chord, it takes one step
| onto the chord: up where the tune is meant to rise, else down. Counted, and said.
settle:
    movem.l d2-d5/a2,-(sp)
    move.w d0,d4
    lsl.w #4,d0
    movea.l draft_at,a2
    adda.w d0,a2
    moveq #0,d3
    move.b voice_for+ROLE_LEAD,d3
    cmpi.b #0xff,d3
    jeq 9f
    lsl.w #2,d3
    move.l (a2,d3.w),d2
    jbsr pitched
    jeq 9f
    jbsr degree_of
    move.w d1,d5
    move.w d4,d0
    jbsr chord_at
    cmpi.w #ROLE_CHORD,d1
    jne 9f
    move.w d5,d1
    sub.w d0,d1
    addi.w #28,d1
    ext.l d1
    divu #7,d1
    swap d1
    btst #0,d1                  | 0 2 4 6 are root, third, fifth, seventh
    jeq 9f
    move.w d5,d1
    tst.b settle_up
    jeq 3f
    addq.w #1,d1
    cmp.b scale_size,d1
    jle 4f
    move.w d5,d1
3:  subq.w #1,d1
    jne 4f
    moveq #2,d1
4:  lea scale_notes,a0
    moveq #0,d0
    move.b (a0,d1.w),d0
    jbsr set_note
    addq.b #1,settled
    move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_LEAD,d1
    jbsr draft_put
9:  movem.l (sp)+,d2-d5/a2
    rts

| d0 = row of the draft. d0 = the step its harmony stands on: that of the last chord struck, or
| with no chord the last bass note, or with neither the home of the key. d1 = the role that said so.
chord_at:
    movem.l d2-d4/a0/a2,-(sp)
    move.w d0,d4
    moveq #ROLE_CHORD,d3
1:  lea voice_for,a0
    moveq #0,d1
    move.b (a0,d3.w),d1
    cmpi.b #0xff,d1
    jeq 4f
    lsl.w #2,d1
    move.w d4,d0
    lsl.w #4,d0
    add.w d1,d0
    movea.l draft_at,a2
    adda.w d0,a2
    move.w d4,-(sp)
2:  move.l (a2),d2
    jbsr pitched
    jne 3f
    lea -16(a2),a2
    dbra d4,2b
    move.w (sp)+,d4
4:  subq.w #1,d3
    cmpi.w #ROLE_BASS,d3
    jeq 1b
    jbsr home_step
    moveq #0,d3
    jra 5f
3:  addq.l #2,sp
    jbsr degree_of
    move.w d1,d0
5:  move.w d3,d1
    movem.l (sp)+,d2-d4/a0/a2
    rts
home_step:                      | d0 = the step of the key's home, 1 to 7
    moveq #1,d0
    add.b key_tonic,d0
    move.l d1,-(sp)
    jbsr degree_of
    move.w d1,d0
    move.l (sp)+,d1
    rts
| d0 = a step: the same one in the lowest octave, 1 to 7.
low_step:
    cmpi.w #7,d0
    jle 1f
    subq.w #7,d0
    jra low_step
1:  rts

| d6 = the sound a tune is written with: the song's own, or the keys.
tune_sound:
    movem.l d0-d3/a0,-(sp)
    move.l #7<<16,d6
    moveq #0,d0
    moveq #ROLE_LEAD,d2
    jbsr near_source
    jeq 9f
    moveq #15,d3
1:  move.l (a0),d2
    jbsr pitched
    jne 2f
    lea 16(a0),a0
    dbra d3,1b
    jra 9f
2:  andi.l #0x00ff0000,d2
    move.l d2,d6
9:  sf borrowed
    movem.l (sp)+,d0-d3/a0
    rts
| d2 = the note of step d1 with the sound in d6, written at row d4 of the tune.
put_tune_step:
    lea scale_notes,a0
    moveq #0,d0
    move.b (a0,d1.w),d0
    move.l d6,d2
    jbsr set_note
put_tune:                       | d2 = cell
    move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_LEAD,d1
    jra draft_put
| d0 = row: d2 = the cell of the bass there, d0 = its note, Z set when none is struck.
bass_cell:
    moveq #0,d2
    tst.w d0
    jmi 1f
    lsl.w #4,d0
    movea.l draft_at,a0
    adda.w d0,a0
    moveq #0,d0
    move.b voice_for+ROLE_BASS,d0
    cmpi.b #0xff,d0
    jeq 1f
    lsl.w #2,d0
    move.l (a0,d0.w),d2
1:  jra pitched

| ---- The tune answers the bass ----
| What it says comes from the bass line of this draft: the bar before, the half bar before, or
| one beat before. Where the bass has the word the tune is still. A stretch moves as a whole into
| the tune's own octaves.
tool_reply:
    jbsr tune_sound
    lea reply_ways(pc),a2
    move.w tool_shape,d0
    lsl.w #2,d0
    adda.w d0,a2
    moveq #0,d4                 | first row of a stretch
1:  moveq #0,d7
    move.b 2(a2),d7             | its length
    move.b (a2),d0              | does the tune speak in it
    jeq 2f
    and.b d4,d0
    jne 2f
    jbsr still
    jra 6f
2:  jbsr span_start
    moveq #0,d3
    jbsr 7f                      | how far it reaches
    moveq #0,d5
    cmpi.w #127,bar_low
    jne 21f
    jbsr still                   | the bass said nothing there
    jra 6f
21: lea reply_shifts(pc),a3
3:  move.b (a3)+,d5
    cmpi.b #99,d5
    jeq 85b
    ext.w d5
    move.w bar_low,d0
    add.w d5,d0
    cmpi.w #8,d0
    jlt 3b
    move.w bar_high,d0
    add.w d5,d0
    cmp.b scale_size,d0
    jgt 3b
    moveq #1,d3
    jbsr 7f
6:  add.w d7,d4
    cmpi.w #ROWS,d4
    jne 1b
    rts
| One pass over the stretch: d3 = 0 to measure it, 1 to write it.
7:  movem.l d4/d7,-(sp)
    clr.w pivot
71: move.w d4,d0
    moveq #0,d1
    move.b 1(a2),d1             | rows back to the bass it answers
    sub.w d1,d0
    jbsr bass_cell
    jne 72f
    tst.w d3
    jeq 75f
    moveq #0,d2
    jbsr put_tune
    jra 75f
72: jbsr degree_of
    tst.b 3(a2)
    jeq 74f
    tst.w pivot                 | upside down, around its first note
    jne 73f
    move.w d1,pivot
73: neg.w d1
    add.w pivot,d1
    add.w pivot,d1
74: tst.w d3
    jne 76f
    jbsr span_take
    jra 75f
76: add.w d5,d1
    jbsr put_tune_step
75: addq.w #1,d4
    subq.w #1,d7
    jne 71b
    movem.l (sp)+,d4/d7
    rts
| The bit that says whether it speaks, rows back, rows in a stretch, upside down.
reply_ways: .byte 16,16,16,0, 8,8,8,0, 16,16,16,1, 0,4,64,0
reply_shifts: .byte 7,14,0,21,-7,-14,99
    .balign 2
| The tune is still for d7 rows from d4: what was sounding stops, then it rests.
still:
    movem.l d4/d7,-(sp)
    move.l #NOTE_OFF<<24,d2
1:  jbsr put_tune
    moveq #0,d2
    addq.w #1,d4
    subq.w #1,d7
    jne 1b
    movem.l (sp)+,d4/d7
    rts

| The rhythm of the bass on root, third, fifth and octave of the chord, up and down. Or the other
| way round: the chord's notes wherever, on even steps, the bass is silent.
tool_sing:
    jbsr tune_sound
    lea sing_ways(pc),a2
    move.w tool_shape,d0
    lsl.w #2,d0
    adda.w d0,a2
    moveq #0,d4
1:  moveq #0,d3                 | where in the figure
    move.b 3(a2),d3
    moveq #0,d7
    move.b 2(a2),d7
    move.b (a2),d0
    jeq 2f
    and.b d4,d0
    jne 2f
    jbsr still
    add.w d7,d4
    jra 6f
2:  move.w d4,d0
    moveq #0,d1
    move.b 1(a2),d1
    sub.w d1,d0
    jbsr bass_cell
    sne d1
    tst.b (a2)
    jne 3f
    not.b d1                    | between the bass notes, and only on even steps
    btst #0,d4
    jeq 3f
    sf d1
3:  moveq #0,d2
    tst.b d1
    jne 4f
    jbsr put_tune
    jra 5f
4:  move.w d4,d0
    jbsr chord_at
    jbsr low_step
    move.w d0,d1
    addq.w #7,d1
    moveq #0,d0
    move.b figure(pc,d3.w),d0
    add.w d0,d1
    jbsr put_tune_step
    addq.w #1,d3
    cmpi.w #6,d3
    jne 5f
    moveq #0,d3
5:  addq.w #1,d4
    subq.w #1,d7
    jne 2b
6:  cmpi.w #ROWS,d4
    jne 1b
    rts
sing_ways: .byte 16,16,16,0, 16,16,16,3, 8,8,8,0, 0,0,64,0
figure: .byte 0,2,4,7,4,2
    .balign 2

| The notes of the chord, each bar beginning higher than the one before.
rise_chord:
    jbsr tune_sound
    moveq #0,d4
1:  move.w d4,d0
    andi.w #15,d0
    move.b arch(pc,d0.w),d5     | notes of the chord above where the bar begins
    jpl 2f
    moveq #0,d2
    jbsr put_tune
    jra 6f
2:  ext.w d5
    move.w d4,d0
    jbsr chord_at
    move.w d0,d3                | root
    move.w d4,d1
    lsr.w #4,d1
    mulu #3,d1
    addq.w #3,d1                | 3, 6, 9, 12
3:  jbsr chord_tone              | the first note of the chord from there up
    jeq 4f
    addq.w #1,d1
    jra 3b
4:  tst.w d5
    jeq 5f
    subq.w #1,d5
    addq.w #1,d1
    jra 3b
5:  jbsr put_tune_step
6:  addq.w #1,d4
    cmpi.w #ROWS,d4
    jne 1b
    rts
arch: .byte 0,-1,-1,1,-1,-1,2,-1,1,-1,-1,2,-1,-1,3,-1
    .balign 2
| d1 = a step, d3 = root: Z set when it is root, third or fifth. Keeps both.
chord_tone:
    move.w d1,d0
    sub.w d3,d0
    addi.w #28,d0
    ext.l d0
    divu #7,d0
    swap d0
    tst.w d0
    jeq 1f
    cmpi.w #2,d0
    jeq 1f
    cmpi.w #4,d0
1:  rts

| ---- A band under what is there ----
| A as it was written, for every voice that has notes. Only the first bar written, or the first
| two: then they come round again, or there would be nothing to play under.
tool_keep:
    moveq #0,d0
    move.b draft_source,d0
    jbsr pattern_cells
    movea.l a0,a3
    lea ROWS*16(a0),a0
    move.w #ROWS*4-1,d4         | the last note of all
1:  move.l -(a0),d2
    jbsr struck
    jne 2f
    dbra d4,1b
    rts
2:  lsr.w #6,d4                 | its bar
    moveq #ROWS-1,d6
    clr.w tool_shape
    cmpi.w #2,d4
    jcc 3f
    move.w d4,tool_shape
    addq.w #1,tool_shape
    moveq #15,d6
    tst.w d4
    jeq 3f
    moveq #31,d6
3:  moveq #0,d4
4:  moveq #0,d3
5:  move.w d4,d0
    and.w d6,d0
    add.w d0,d0
    add.w d0,d0
    add.w d3,d0
    add.w d0,d0
    add.w d0,d0
    move.l (a3,d0.w),d2
    move.w d4,d0
    move.w d3,d1
    jbsr draft_put
    addq.w #1,d3
    cmpi.w #4,d3
    jne 5b
    addq.w #1,d4
    cmpi.w #ROWS,d4
    jne 4b
    moveq #3,d7                 | and from here on it may not be touched
6:  moveq #0,d0
    move.b draft_source,d0
    jbsr voice_role_in
    jeq 7f
    bset d7,fixed_voices
7:  dbra d7,6b
    rts
| d2 = cell. Z clear when a note is struck, of any sound. Changes d0.
struck:
    move.l d2,d0
    swap d0
    tst.b d0
    jeq 1f
    lsr.w #8,d0
    jeq 1f
    cmpi.w #NOTE_OFF,d0
1:  rts

| A bass from the chords, or where there are none from the tune itself.
tool_under:
    jbsr bar_roots
    lea under_ways(pc),a2
    move.w tool_shape,d0
    lsl.w #4,d0
    adda.w d0,a2
    moveq #0,d4
1:  moveq #0,d2
    move.w d4,d0
    andi.w #15,d0
    move.b (a2,d0.w),d1
    jmi 2f
    ext.w d1
    move.w d4,d0
    lsr.w #4,d0
    lea roots,a0
    move.b (a0,d0.w),d0
    ext.w d0
    add.w d0,d1
    lea scale_notes,a0
    moveq #0,d0
    move.b (a0,d1.w),d0
    move.l #6<<16,d2
    jbsr set_note
2:  move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_BASS,d1
    jbsr draft_put
    addq.w #1,d4
    cmpi.w #ROWS,d4
    jne 1b
    rts
under_ways:                     | steps above the root, or a rest
    .byte 0,-1,-1,-1,-1,-1,-1,-1,4,-1,-1,-1,-1,-1,-1,-1
    .byte 0,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1,-1
    .byte 0,-1,-1,-1,0,-1,-1,-1,0,-1,-1,-1,0,-1,-1,-1
    .byte 0,-1,-1,-1,-1,-1,7,-1,0,-1,-1,-1,-1,-1,4,-1
    .balign 2

| roots = the step, 1 to 7, that each bar stands on.
bar_roots:
    moveq #0,d7
1:  move.w d7,d0
    lsl.w #4,d0
    jbsr chord_at
    cmpi.w #ROLE_CHORD,d1
    jeq 8f
    | no chords: of six triads the one that holds most of this bar's tune, home when in doubt
    jbsr home_step
    move.w d0,d6
    moveq #-127,d5              | best so far
    lea tried(pc),a3
2:  move.b (a3)+,d3             | steps above home
    jmi 7f
    ext.w d3
    moveq #0,d4                 | its weight
    move.w d3,d0
    move.b bias(pc,d0.w),d4
    tst.w d3
    jne 21f
    tst.w d7                    | the first bar leans home
    jne 21f
    addq.w #3,d4
21: add.w d6,d3
    move.w d3,d0
    jbsr low_step
    move.w d0,d3
    jbsr is_dim                  | the seventh of the scale has no steady triad
    jeq 2b
    jbsr weigh_root
    cmp.w d5,d4
    jle 2b
    move.w d4,d5
    move.w d3,root_best
    jra 2b
7:  move.w root_best,d0
8:  jbsr low_step
    lea roots,a0
    move.b d0,(a0,d7.w)
    addq.w #1,d7
    cmpi.w #4,d7
    jne 1b
    rts
tried: .byte 0,4,3,5,1,2,6,-1
bias: .byte 2,0,0,1,1,0,0,0
    .balign 2
| d3 = step, d6 = home. Z set when its triad is the diminished one.
is_dim:
    moveq #6,d0
    tst.b key_minor
    jeq 1f
    moveq #1,d0
1:  add.w d6,d0
    jbsr low_step
    cmp.w d0,d3
    rts
| d3 = a root, d7 = bar: adds to d4 what the tune of that bar says for and against it.
weigh_root:
    movem.l d2-d3/d5-d7/a0/a2,-(sp)
    moveq #0,d0
    move.b voice_for+ROLE_LEAD,d0
    cmpi.b #0xff,d0
    jeq 9f
    lsl.w #2,d0
    lsl.w #8,d7
    add.w d7,d0
    movea.l draft_at,a2
    adda.w d0,a2
    moveq #0,d5
1:  move.l (a2),d2
    jbsr pitched
    jeq 4f
    jbsr degree_of
    sub.w d3,d1
    addi.w #14,d1
    ext.l d1
    divu #7,d1
    swap d1
    move.b for_root(pc,d1.w),d0
    ext.w d0
    move.w d5,d1
    andi.w #3,d1
    jne 3f
    add.w d0,d0                 | on the beat it counts twice
3:  add.w d0,d4
4:  lea 16(a2),a2
    addq.w #1,d5
    cmpi.w #16,d5
    jne 1b
9:  movem.l (sp)+,d2-d3/d5-d7/a0/a2
    rts
for_root: .byte 3,-1,2,-1,2,-1,0
    .balign 2

| Soft drums where there are none.
tool_pulse:
    lea pulse_ways(pc),a2
    move.w tool_shape,d0
    lsl.w #4,d0
    adda.w d0,a2
    moveq #0,d4
1:  move.w d4,d0
    andi.w #15,d0
    moveq #0,d1
    move.b (a2,d0.w),d1
    lsl.w #2,d1
    move.l hits(pc,d1.w),d2
    move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_DRUM,d1
    jbsr draft_put
    addq.w #1,d4
    cmpi.w #ROWS,d4
    jne 1b
    rts
hits: .long 0, 0x12010c28, 0x19030c12, 0x19020c1c | rest, F-2 kick, C-3 hat, C-3 snare
pulse_ways:
    .byte 1,0,0,0,2,0,0,0,1,0,0,0,2,0,0,0
    .byte 1,0,2,0,3,0,2,0,1,0,2,0,3,0,2,0
    .byte 1,0,2,0,1,0,2,0,1,0,2,0,1,0,2,0
    .byte 2,0,2,0,2,0,2,0,2,0,2,0,2,0,2,0

| Chords over a bass: the one of the two chord sounds that has no note outside the key. Where the
| bass stands on the fifth or the seventh step of the scale, that is the chord of the second.
tool_pad:
    jbsr home_step
    tst.b key_minor
    jeq 1f
    addq.w #2,d0                | the major key that shares its notes
1:  jbsr low_step
    move.w d0,d6
    move.w d6,d5                | the root of the bar before
    moveq #0,d4
2:  move.w d4,d0
    andi.w #15,d0
    jne 4f
    moveq #15,d3                | the first bass note of this bar
    move.w d4,d7
3:  move.w d7,d0
    jbsr bass_cell
    jne 31f
    addq.w #1,d7
    dbra d3,3b
    jra 4f
31: jbsr degree_of
    move.w d1,d5
4:  moveq #0,d2
    moveq #15,d0
    tst.w tool_shape
    jeq 41f
    moveq #7,d0
41: and.w d4,d0
    jne 6f
    move.w d5,d0
    sub.w d6,d0
    addi.w #14,d0
    ext.l d0
    divu #7,d0
    swap d0
    add.w d0,d0
    lea pad_for(pc),a0
    adda.w d0,a0
    moveq #0,d2
    move.b (a0)+,d2             | the sound
    move.b (a0),d0              | steps from the bass to its root
    ext.w d0
    add.w d5,d0
    jbsr low_step
    lea scale_notes,a0
    moveq #0,d1
    move.b (a0,d0.w),d1
    move.w d1,d0
    swap d2
    move.w #0x0c18,d2
    jbsr set_note
6:  move.w d4,d0
    moveq #0,d1
    move.b voice_for+ROLE_CHORD,d1
    jbsr draft_put
    addq.w #1,d4
    cmpi.w #ROWS,d4
    jne 2b
    rts
pad_for: .byte 9,0, 8,0, 8,0, 9,0, 8,4, 8,0, 8,2
    .balign 2

| ---- Trying them out ----
| Every idea for the next part, written into a pattern nobody sees and weighed, one a frame so that
| nothing stands still meanwhile. K_WORTH has the weights afterwards. A part that may not be
| written, or has no voice, needs no weighing.
hear_start:
    st ideas_heard
    clr.w ideas_good
    lea keeper_context+K_WORTH,a0
    moveq #TOOLS-1,d0
1:  clr.l (a0)+
    dbra d0,1b
    lea voice_for+ROLE_LEAD,a0
    cmpi.b #W_BAND,keeper_context+K_BRIEF
    jne 2f
    lea voice_for+ROLE_BASS,a0
2:  move.b (a0),d0
    jmi 3f
    btst d0,keeper_context+K_HELD
    jeq 4f
3:  lea keeper_context+K_WORTH,a0
    moveq #TOOLS-1,d0
31: move.l #0x64646464,(a0)+
    dbra d0,31b
    rts
4:  clr.b hear_at
    jbsr tune_kinds
    | What you wrote yourself sets the mark: where it is sparse, or stands still, an idea made from
    | it may be so too.
    clr.w allowance
    cmpi.b #W_ANSWER,keeper_context+K_BRIEF
    jeq 9f
    cmpi.b #W_BAND,keeper_context+K_BRIEF
    jeq 9f
    move.w #20,allowance
    tst.b voice_in_a+ROLE_LEAD
    jmi 9f
    moveq #0,d0
    move.b draft_source,d0
    jbsr pattern_cells
    lea trial,a1
    jbsr copy_cells
    move.l #trial,draft_at
    st weigh_plain
    move.w kinds_wanted,-(sp)
    clr.w kinds_wanted
    sf tune_failed
    st cells_written
    jbsr weigh_trial
    move.w (sp)+,kinds_wanted
    sf weigh_plain
    move.l #patterns+DRAFT*PATTERN_BYTES,draft_at
    moveq #80,d1
    sub.w d0,d1
    jmi 5f
    move.w d1,allowance
    rts
5:  clr.w allowance
9:  rts

hear_one:
    move.l #trial,draft_at
    moveq #0,d7
    move.b hear_at,d7
    addq.b #1,hear_at
    moveq #0,d0
    move.b keeper_context+K_BRIEF,d0
    add.w d0,d0
    move.w d7,d1
    lsr.w #2,d1
    add.w d1,d0
    lea hear_tools(pc),a0
    moveq #0,d6
    move.b (a0,d0.w),d6
    jeq 7f
    move.w d7,d0
    andi.w #3,d0
    move.w d0,tool_shape
    lea patterns+DRAFT*PATTERN_BYTES,a0
    lea trial,a1
    jbsr copy_cells
    jbsr tool_fresh
    movem.l d6-d7,-(sp)
    add.w d6,d6
    lea tool_table,a0
    adda.w (a0,d6.w),a0
    jsr (a0)
    movem.l (sp)+,d6-d7
    jbsr weigh_trial
    tst.w d0
    jeq 6f
    add.w allowance,d0
    cmpi.w #100,d0
    jls 5f
    moveq #100,d0
5:  cmpi.w #FLOOR,d0
    jcs 6f
    addq.w #1,ideas_good
6:  move.w d6,d1
    lsl.w #2,d1
    add.w tool_shape,d1
    lea keeper_context+K_WORTH,a0
    move.b d0,(a0,d1.w)
7:  move.l #patterns+DRAFT*PATTERN_BYTES,draft_at
    cmpi.w #7,d7
    jne 9f
    st hear_at
    jbsr tool_fresh              | and say how many were good enough
    clr.w tool_shape
    move.w ideas_good,cells_written
    moveq #T_HEAR,d7
    moveq #0,d0
    jbsr log_tool
    st panel_dirty
9:  rts
hear_tools: .byte T_REPLY,T_SING, T_ECHO,T_CLIMB, T_RISE,T_CLIMB, T_TURN,0, T_UNDER,0
    .balign 2
tool_fresh:                     | what every tool starts with
    clr.w cells_written
    clr.b tool_reason
    sf borrowed
    sf tune_failed
    clr.b settled
    clr.b octave_moved
    rts

| kinds_wanted = how many different notes an idea needs: three, or fewer where the song's own tune
| has fewer. An answer is made from the chord, so it always needs three.
tune_kinds:
    moveq #3,d6
    cmpi.b #W_ANSWER,keeper_context+K_BRIEF
    jeq 9f
    moveq #0,d5                 | a bit for each step
    moveq #0,d4                 | bar
1:  move.w d4,d0
    moveq #ROLE_LEAD,d2
    jbsr bar_source
    jeq 9f
    moveq #15,d3
2:  move.l (a0),d2
    jbsr pitched
    jeq 3f
    jbsr degree_of
    bset d1,d5
3:  lea 16(a0),a0
    dbra d3,2b
    addq.w #1,d4
    cmpi.w #8,d4
    jne 1b
    move.l d5,d0
    jbsr count_bits
    cmpi.w #3,d0
    jcc 9f
    move.w d0,d6
9:  move.w d6,kinds_wanted
    sf borrowed
    rts
count_bits:                     | d0 = long: d0 = how many are set
    movem.l d1-d2,-(sp)
    moveq #0,d1
    moveq #31,d2
1:  add.l d0,d0
    jcc 2f
    addq.w #1,d1
2:  dbra d2,1b
    move.w d1,d0
    movem.l (sp)+,d1-d2
    rts

| d0 = what the idea in draft_at is worth, 0 to 100. An idea that could not be written, has too few
| different notes, or is to lift and does not, is worth nothing. The rest loses for standing still,
| for strong notes outside the chord, for rubs against the bass, and for being thin.
weigh_trial:
    movem.l d1-d7/a0-a4,-(sp)
    moveq #0,d0
    tst.b tune_failed
    jne 99f
    tst.w cells_written
    jeq 99f
    lea weighing,a4
    moveq #W_LONGS-1,d1
1:  clr.l (a4)+
    dbra d1,1b
    lea weighing,a4
    movea.l draft_at,a2
    moveq #0,d4                 | row
    moveq #0,d5                 | step before, in one octave, plus one
    moveq #0,d6                 | step of the chord, or 0
    moveq #0,d7                 | bass
2:  moveq #ROLE_CHORD,d3
    jbsr 80f
    jeq 3f
    jbsr degree_of
    move.w d1,d6
3:  moveq #ROLE_BASS,d3
    jbsr 80f
    jeq 4f
    move.w d0,d7
4:  moveq #ROLE_LEAD,d3
    jbsr 80f
    jeq 7f
    addq.w #1,W_NOTES(a4)
    cmpi.w #56,d4
    jcc 40f
    addq.w #1,W_EARLY(a4)
40:
    jbsr degree_of
    move.l W_KINDS(a4),d2
    bset d1,d2
    move.l d2,W_KINDS(a4)
    move.w d4,d2
    lsr.w #4,d2
    add.w d2,d2
    addq.w #1,W_COUNTS(a4,d2.w)
    add.w d1,W_SUMS(a4,d2.w)
    cmpi.w #56,d4
    jcs 42f
    add.w d1,W_LATE(a4)
42:
    moveq #3,d2                 | rubs on the beat
    and.w d4,d2
    jne 5f
    tst.w d7
    jeq 5f
    sub.w d7,d0
    addi.w #48,d0
    ext.l d0
    divu #12,d0
    swap d0
    cmpi.w #1,d0
    jeq 41f
    cmpi.w #11,d0
    jne 5f
41: addq.w #1,W_RUBS(a4)
5:  moveq #7,d2                 | strong notes and their chord
    and.w d4,d2
    jne 6f
    tst.w d6
    jeq 6f
    move.w d1,d0
    sub.w d6,d0
    addi.w #28,d0
    ext.l d0
    divu #7,d0
    swap d0
    btst #0,d0
    jeq 6f
    addq.w #1,W_OFF(a4)
6:  ext.l d1                    | standing still, in whatever octave
    divu #7,d1
    swap d1
    addq.w #1,d1
    cmp.w d1,d5
    jeq 61f
    move.w d1,d5
    clr.w W_RUN(a4)
    jra 7f
61: addq.w #1,W_SAME(a4)
    addq.w #1,W_RUN(a4)
    move.w W_RUN(a4),d0
    cmp.w W_LONGEST(a4),d0
    jls 7f
    move.w d0,W_LONGEST(a4)
7:  lea 16(a2),a2
    addq.w #1,d4
    cmpi.w #ROWS,d4
    jne 2b

    cmpi.b #W_BAND,keeper_context+K_BRIEF
    jeq 70f
    moveq #0,d0
    move.w W_NOTES(a4),d3
    jeq 99f
    cmpi.b #W_ANSWER,keeper_context+K_BRIEF
    jne 71f
    cmpi.w #4,W_EARLY(a4)       | three notes are no answer, and a wind may cover the last half bar
    jcs 99f
71:
    move.l W_KINDS(a4),d0
    jbsr count_bits
    move.w d0,d1
    moveq #0,d0
    cmp.w kinds_wanted,d1
    jcs 99f
    tst.b weigh_plain
    jne 8f
    cmpi.b #W_LIFT,keeper_context+K_BRIEF
    jne 8f
    jbsr lifts
    jeq 72f
    move.w W_EARLY(a4),d2       | and once more as if the wind had taken the last half bar
    sub.w d3,d2
    add.w d2,W_COUNTS+6(a4)
    move.w W_LATE(a4),d0
    sub.w d0,W_SUMS+6(a4)
    jbsr lifts
    jne 73f
72: moveq #0,d0
    jra 99f
73: sub.w d2,W_COUNTS+6(a4)
    move.w W_LATE(a4),d0
    add.w d0,W_SUMS+6(a4)
8:  moveq #100,d0
    subq.w #5,d1                | fewer than five different notes
    jpl 81f
    neg.w d1
    mulu #6,d1
    sub.w d1,d0
81: move.w W_SAME(a4),d1
    mulu #40,d1
    divu d3,d1
    sub.w d1,d0
    move.w W_LONGEST(a4),d1     | four of the same in a row, and more
    subq.w #2,d1
    jle 82f
    lsl.w #3,d1
    sub.w d1,d0
82: moveq #8,d1
    sub.w d3,d1
    jle 83f
    mulu #6,d1
    sub.w d1,d0
83: move.w W_OFF(a4),d1
    mulu #6,d1
    sub.w d1,d0
    move.w W_RUBS(a4),d1
    lsl.w #3,d1
    sub.w d1,d0
    moveq #3,d2                 | more than two bars without a note
    moveq #-2,d1
    lea W_COUNTS(a4),a0
84: tst.w (a0)+
    jne 85f
    addq.w #1,d1
85: dbra d2,84b
    tst.w d1
    jle 86f
    mulu #15,d1
    sub.w d1,d0
86: tst.w d0
    jpl 99f
    moveq #0,d0
99: movem.l (sp)+,d1-d7/a0-a4
    rts
70: moveq #100,d0               | a bass: what rubs, then simply the order they are listed in
    move.w W_RUBS(a4),d1
    lsl.w #3,d1
    sub.w d1,d0
    move.w tool_shape,d1
    lsl.w #2,d1
    sub.w d1,d0
    cmpi.w #FLOOR,d0            | some bass is better than none
    jge 99b
    moveq #FLOOR,d0
    jra 99b
| d3 = role, a2 = row: d0 = the note struck there, Z set when there is none.
80: lea voice_for,a0
    moveq #0,d0
    move.b (a0,d3.w),d0
    cmpi.b #0xff,d0
    jeq 89f
    lsl.w #2,d0
    move.l (a2,d0.w),d2
    jra pitched
89: cmp.w d0,d0
    rts
.equ W_KINDS, 0
.equ W_NOTES, 4
.equ W_SAME, 6
.equ W_RUN, 8
.equ W_LONGEST, 10
.equ W_OFF, 12
.equ W_RUBS, 14
.equ W_COUNTS, 16
.equ W_SUMS, 24
.equ W_EARLY, 32
.equ W_LATE, 34
.equ W_LONGS, 9

| Does it go up? The second half lies at least a step of the key above the first, and the last bar
| that has notes is not under the first. Z clear when it does. a4 = weighing.
lifts:
    movem.l d0-d4,-(sp)
    move.w W_COUNTS(a4),d1
    add.w W_COUNTS+2(a4),d1
    move.w W_COUNTS+4(a4),d2
    add.w W_COUNTS+6(a4),d2
    tst.w d1
    jeq 8f
    tst.w d2
    jeq 8f
    move.w W_SUMS+4(a4),d3
    add.w W_SUMS+6(a4),d3
    mulu d1,d3
    move.w W_SUMS(a4),d4
    add.w W_SUMS+2(a4),d4
    mulu d2,d4
    sub.l d4,d3
    mulu d1,d2
    cmp.l d2,d3
    jlt 8f
    move.w W_COUNTS(a4),d1
    jeq 7f
    move.w W_COUNTS+6(a4),d2
    jeq 7f
    move.w W_SUMS+6(a4),d3
    mulu d1,d3
    move.w W_SUMS(a4),d4
    mulu d2,d4
    cmp.l d4,d3
    jlt 8f
7:  moveq #1,d0
    jra 9f
8:  moveq #0,d0
9:  movem.l (sp)+,d0-d4
    rts
