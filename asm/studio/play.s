| Four-channel player. CIA-B timer A gives the musical tick, timer B restarts Paula's
| DMA a safe moment later, so nothing ever spins waiting for the sound chip.
| Cells are four bytes: note (1..36, 37 = off), instrument, effect, parameter.
.equ ROWS, 64
.equ PATTERN_BYTES, 1024
.equ NOTE_OFF, 37

| Channel record
.equ C_START, 0                 | sample now playing
.equ C_LENGTH, 4                | words
.equ C_LOOP, 6                  | loop start address
.equ C_LOOPLEN, 10              | loop words
.equ C_PERIOD, 12               | base period
.equ C_VOLUME, 14
.equ C_TARGET, 16               | tone slide goal
.equ C_NOTE, 18                 | byte, for the eye
.equ C_INS, 19
.equ C_FX, 20
.equ C_PARAM, 21
.equ C_SLIDE, 22
.equ C_VIB, 23                  | speed and depth
.equ C_VIBPOS, 24
.equ C_MUTE, 25
.equ C_OFFSET, 26               | sample offset memory, words
.equ C_LIVE, 28                 | 1 while the voice sounds
.equ C_HIT, 29                  | counts triggers for the lanterns
.equ C_SCOPE, 30                | 24.8 position the picture code follows
.equ C_LEVEL, 34                | loudness seen this frame 0..64
.equ C_REGS, 36                 | Paula register offset
.equ C_BIT, 38                  | DMA bit
.equ C_OUTPER, 40               | period as sent
.equ C_SHAPE, 44                | address of the eight bytes that shape its sound
.equ C_ENV, 48                  | how far the shape has opened, 0 to FULL
.equ C_OUTVOL, 50               | volume as sent
.equ C_FADING, 52               | the slow start is over
.equ C_WOBBLE, 53
.equ C_LET, 54                  | ticks left after a key let the note go, or 0
.equ C_SIZE, 56
.equ FULL, 0x4000

| How a song shapes a sound: eight bytes each, all 0 for the sound as it was built.
.equ S_TUNE, 0                  | eighths of a half step, -8 to 8
.equ S_RISE, 1                  | 0 to 9: slow start
.equ S_FADE, 2                  | 0 to 9: dies away, 9 the quickest
.equ S_WOBBLE, 3                | 0 to 9: depth
.equ S_FROM, 4                  | 0 to 9: sixteenths of the sample left out at the front

| Instrument record in the sample bank: start.l, words.w, loop start words.w,
| loop words.w, volume.b, role.b, name 12 bytes. 24 bytes.
.equ I_START, 0
.equ I_WORDS, 4
.equ I_LOOP, 6
.equ I_LOOPWORDS, 8
.equ I_VOLUME, 10
.equ I_ROLE, 11
.equ I_NAME, 12
.equ I_SIZE, 24

play_init:
    lea channels,a0
    move.w #C_SIZE*4/2-1,d0
1:  clr.w (a0)+
    dbra d0,1b
    lea channels,a0
    moveq #0,d0
    move.w #AUD0,d1
2:  move.w d1,C_REGS(a0)
    moveq #1,d2
    lsl.w d0,d2
    move.w d2,C_BIT(a0)
    move.w #428,C_PERIOD(a0)
    move.l #sound_shapes,C_SHAPE(a0)
    addi.w #16,d1
    lea C_SIZE(a0),a0
    addq.w #1,d0
    cmpi.w #4,d0
    jne 2b
    move.w #0x00ff,ADKCON(a5)   | no voice modulates another
    bset #1,CIAA_PRA            | open the low-pass filter (power light dims)
    move.w #125,d0
    jbsr set_tempo
    move.b #0x11,CIAB_CRA
    move.b #0x83,CIAB_ICR
    move.w #0xa000,INTENA(a5)
    rts

| d0 = beats per minute. 1773447 is the PAL clock times 2.5.
set_tempo:
    move.w d0,song_tempo
    move.l #1773447,d1
    divu d0,d1
    move.w d1,tick_latch
    move.b d1,CIAB_TALO
    lsr.w #8,d1
    move.b d1,CIAB_TAHI
    rts

| Level 6: both timers.
music_interrupt:
    movem.l d0-d7/a0-a6,-(sp)
    lea CUSTOM,a5
    move.b CIAB_ICR,d7
    btst #1,d7
    jeq 1f
    jbsr voice_stage
1:  btst #0,d7
    jeq 2f
    jbsr music_tick
2:  move.w #0x2000,INTREQ(a5)
    move.w #0x2000,INTREQ(a5)
    movem.l (sp)+,d0-d7/a0-a6
    rte

| Timer B: first start the voices, then hand Paula their loops.
voice_stage:
    move.w voice_mask,d0
    tst.b voice_step
    jne 1f
    ori.w #0x8000,d0
    move.w d0,DMACON(a5)
    move.b #1,voice_step
    jra start_timer_b
1:  lea channels,a0
    moveq #3,d1
2:  move.w C_BIT(a0),d2
    and.w d0,d2
    jeq 3f
    move.w C_REGS(a0),d2
    move.l C_LOOP(a0),(a5,d2.w)
    move.w C_LOOPLEN(a0),4(a5,d2.w)
3:  lea C_SIZE(a0),a0
    dbra d1,2b
    clr.w voice_mask
    rts
start_timer_b:
    move.w #VOICE_GAP,d0
timer_b:
    move.b d0,CIAB_TBLO
    lsr.w #8,d0
    move.b d0,CIAB_TBHI
    move.b #0x19,CIAB_CRB
    rts

| The work of a tick takes longer while the beam draws the picture, by up to 2.5 ms. Notes must
| not: they start a fixed time after the tick began, or at the soonest the safe gap from now.
.equ VOICE_GAP, 420             | 0.6 ms for Paula to notice that the voice has stopped
.equ VOICE_START, 2600          | 3.7 ms
voices_on_time:
    move.b CIAB_TAHI,d1         | timer A counts down from the latch: what is left of this tick
1:  move.b d1,d0
    lsl.w #8,d0
    move.b CIAB_TALO,d0
    move.b CIAB_TAHI,d1
    move.w d0,d2
    lsr.w #8,d2
    cmp.b d1,d2
    jne 1b                      | the low byte ran out in between
    add.w #VOICE_START,d0
    sub.w tick_from,d0
    cmpi.w #VOICE_GAP,d0
    jge timer_b
    jra start_timer_b

music_tick:
    move.w tick_latch,tick_from
    clr.w trigger_mask
    jbsr jam_watch
    tst.b playing
    jeq at_rest
    addq.b #1,tick
    move.b tick,d0
    cmp.b song_speed,d0
    jcs effects_only
    clr.b tick
    jbsr advance_row
    tst.b playing
    jeq jam_only
    | a3 = row cells
    jbsr pattern_address
    move.w play_row,d0
    lsl.w #4,d0
    lea (a0,d0.w),a3
    lea channels,a4
    moveq #3,d6
1:  jbsr read_cell
    addq.l #4,a3
    lea C_SIZE(a4),a4
    dbra d6,1b
    addq.w #1,row_count
    jra jam_only
effects_only:
    lea channels,a4
    moveq #3,d6
1:  jbsr run_effect
    lea C_SIZE(a4),a4
    dbra d6,1b
    jra jam_only
at_rest:                        | no song, but a note struck by hand still takes its shape
    lea channels,a4
    moveq #3,d6
1:  tst.b C_LIVE(a4)
    jeq 2f
    jbsr send_voice
2:  lea C_SIZE(a4),a4
    dbra d6,1b
jam_only:
    | A note struck by hand uses the same path as the song.
    tst.b jam_note
    jeq 2f
    move.w jam_channel,d0
    mulu #C_SIZE,d0
    lea channels,a4
    adda.l d0,a4
    moveq #0,d0
    moveq #0,d1
    move.b jam_note,d0
    move.b jam_instrument,d1
    clr.b jam_note
    clr.w C_FX(a4)
    move.b C_MUTE(a4),-(sp)
    clr.b C_MUTE(a4)
    jbsr strike
    jbsr send_voice
    move.b (sp)+,C_MUTE(a4)
    move.l a4,jam_voice
    move.b jam_source,jam_key
    clr.w jam_age
2:  move.w trigger_mask,d0
    jeq 3f
    move.w d0,voice_mask
    clr.b voice_step
    jbsr voices_on_time
3:  rts

| A note struck by hand ends when its key does, or a click its button; a sample without an end
| would ring for good. A tap is long enough to hear, and a sound that is only tried out is short.
.equ JAM_MOUSE, 0xff
.equ JAM_TRY, 0xfe
jam_watch:
    moveq #0,d0
    move.b jam_key,d0           | raw key plus one
    jeq 9f
    movea.l jam_voice,a4
    addq.w #1,jam_age
    cmpi.w #1,C_LOOPLEN(a4)
    jls 7f                      | it ends by itself
    cmpi.w #12,jam_age
    jcs 9f
    cmpi.b #JAM_TRY,d0
    jcs 1f
    jne 2f
    movea.l C_SHAPE(a4),a1
    moveq #32,d0
    tst.b S_RISE(a1)
    jeq 11f
    moveq #120,d0               | a slow start has to arrive
11: cmp.w jam_age,d0
    jhi 9f
    jra 3f
1:  lea key_held-1,a1
    tst.b (a1,d0.w)
    jne 9f
    jra 3f
2:  btst #0,mouse_buttons
    jne 9f
3:  move.b #8,C_LET(a4)
8:  clr.b jam_key
9:  rts
7:  tst.b C_LIVE(a4)
    jeq 8b
    rts

| Which pattern is under the needle? a0 = its cells. Keeps d0-d1 free.
pattern_address:
    moveq #0,d0
    move.b play_pattern,d0
pattern_cells:                  | d0 = pattern number
    mulu #PATTERN_BYTES,d0
    lea patterns,a0
    adda.l d0,a0
    rts

read_cell:
    moveq #0,d0
    moveq #0,d1
    move.b (a3),d0
    move.b 1(a3),d1
    move.w 2(a3),C_FX(a4)
    move.b 2(a3),d2
    cmpi.b #3,d2
    jeq 1f
    cmpi.b #5,d2
    jne 3f
1:  tst.b d1                    | slides keep the voice and aim at the new note
    jeq 2f
    jbsr instrument_volume
2:  tst.b d0
    jeq 4f
    cmpi.b #NOTE_OFF,d0
    jeq 3f
    jbsr period_of
    move.w d2,C_TARGET(a4)
    move.b d0,C_NOTE(a4)
    jra 4f
3:  jbsr strike
4:  move.b C_FX(a4),d2
    move.b C_PARAM(a4),d3
    cmpi.b #0xc,d2
    jne 5f
    moveq #0,d4
    move.b d3,d4
    cmpi.w #64,d4
    jls 41f
    moveq #64,d4
41: move.w d4,C_VOLUME(a4)
    jra send_voice
5:  cmpi.b #0xf,d2
    jne 6f
    tst.b d3
    jeq send_voice
    cmpi.b #32,d3
    jcc 51f
    move.b d3,song_speed
    jra send_voice
51: moveq #0,d0
    move.b d3,d0
    jbsr set_tempo
    jra send_voice
6:  cmpi.b #0xd,d2
    jne 7f
    st pattern_break
    jra send_voice
7:  cmpi.b #3,d2
    jne 8f
    tst.b d3
    jeq send_voice
    move.b d3,C_SLIDE(a4)
    jra send_voice
8:  cmpi.b #4,d2
    jne 9f
    tst.b d3
    jeq send_voice
    move.b d3,C_VIB(a4)
9:  jra send_voice

| d1 = instrument: set its stored volume and remember it. Keeps d0.
instrument_volume:
    move.b d1,C_INS(a4)
    move.w d1,d2
    subq.w #1,d2
    mulu #I_SIZE,d2
    lea instruments,a1
    move.b I_VOLUME(a1,d2.l),C_VOLUME+1(a4)
    clr.b C_VOLUME(a4)
    rts

| d0 = note 1..36. d2 = period.
period_of:
    move.w d0,d2
    add.w d2,d2
    lea periods-2,a1
    move.w (a1,d2.w),d2
    rts

| d0 = note or 0, d1 = instrument or 0.
strike:
    tst.b d1
    jeq 1f
    jbsr instrument_volume
1:  tst.b d0
    jeq 9f
    cmpi.b #NOTE_OFF,d0
    jne 2f
    clr.w C_VOLUME(a4)
    clr.b C_LIVE(a4)
    rts
2:  move.b d0,C_NOTE(a4)
    jbsr period_of
    move.w d2,C_PERIOD(a4)
    move.w d2,C_TARGET(a4)
    clr.b C_VIBPOS(a4)
    clr.b C_LET(a4)
    cmpa.l jam_voice,a4
    jne 21f
    clr.b jam_key               | the voice belongs to this note now
21: moveq #0,d2
    move.b C_INS(a4),d2
    jeq 9f
    subq.w #1,d2
    move.w d2,d3
    lsl.w #3,d3
    lea sound_shapes,a1
    adda.w d3,a1
    move.l a1,C_SHAPE(a4)
    clr.b C_FADING(a4)
    clr.b C_WOBBLE(a4)
    move.w #FULL,C_ENV(a4)
    tst.b S_RISE(a1)
    jeq 22f
    clr.w C_ENV(a4)
22: mulu #I_SIZE,d2
    lea instruments,a1
    adda.l d2,a1
    tst.w I_WORDS(a1)
    jeq 9f
    move.l I_START(a1),d2
    move.w I_WORDS(a1),d3
    cmpi.b #9,C_FX(a4)          | start part way into the sample
    jeq 23f
    move.l a1,-(sp)
    movea.l C_SHAPE(a4),a1
    moveq #0,d4
    move.b S_FROM(a1),d4
    movea.l (sp)+,a1
    jeq 3f
    mulu d3,d4
    lsr.l #4,d4
    jra 24f
23: moveq #0,d4
    move.b C_PARAM(a4),d4
    lsl.w #7,d4
24: cmp.w d3,d4
    jcc 3f
    sub.w d4,d3
    ext.l d4
    add.l d4,d4
    add.l d4,d2
3:  move.l d2,C_START(a4)
    move.w d3,C_LENGTH(a4)
    move.l d2,d4
    lsl.l #8,d4
    move.l d4,C_SCOPE(a4)
    move.l I_START(a1),d2
    moveq #0,d4
    move.w I_LOOP(a1),d4
    add.l d4,d4
    add.l d4,d2
    move.w I_LOOPWORDS(a1),d3
    cmpi.w #1,d3
    jhi 4f
    move.l #silence,d2          | one-shot: rest on a silent word
    moveq #1,d3
4:  move.l d2,C_LOOP(a4)
    move.w d3,C_LOOPLEN(a4)
    move.b #1,C_LIVE(a4)
    addq.b #1,C_HIT(a4)
    move.w C_BIT(a4),d2
    or.w d2,trigger_mask
    move.w d2,DMACON(a5)        | stop now, timer B starts it again
    move.w C_REGS(a4),d2
    move.l C_START(a4),(a5,d2.w)
    move.w C_LENGTH(a4),4(a5,d2.w)
9:  rts

| Send period and volume, once a tick for each voice. May use d2-d5 and a1.
send_voice:
    move.w C_PERIOD(a4),d3
send_period:                    | d3 = period to use this tick
    move.w C_VOLUME(a4),d4
    movea.l C_SHAPE(a4),a1
    tst.l (a1)
    jne 3f
1:  move.b C_LET(a4),d2         | let go: eight ticks to silence
    jeq 2f
    subq.b #1,d2
    move.b d2,C_LET(a4)
    jne 11f
    clr.w C_VOLUME(a4)
    clr.b C_LIVE(a4)
11: ext.w d2
    mulu d2,d4
    lsr.w #3,d4
2:  move.w C_REGS(a4),d2
    move.w d3,C_OUTPER(a4)
    move.w d3,6(a5,d2.w)
    move.w d4,C_OUTVOL(a4)
    tst.b C_MUTE(a4)
    jeq 21f
    cmpa.l jam_voice,a4         | a hand is heard on a muted voice too
    jne 20f
    tst.b jam_key
    jne 21f
20: moveq #0,d4
21: move.w d4,8(a5,d2.w)
    rts
3:  move.b S_TUNE(a1),d2        | an eighth of a half step is one part in 139
    jeq 4f
    ext.w d2
    muls d3,d2
    divs #139,d2
    sub.w d2,d3
4:  move.b S_WOBBLE(a1),d2
    jeq 5f
    ext.w d2
    addi.b #20,C_WOBBLE(a4)
    moveq #0,d5
    move.b C_WOBBLE(a4),d5
    move.l a1,-(sp)
    lea sine,a1
    move.b (a1,d5.w),d5
    movea.l (sp)+,a1
    ext.w d5
    muls d2,d5
    muls d3,d5
    swap d5
    add.w d5,d3
5:  cmpi.w #113,d3              | Paula cannot fetch faster
    jcc 51f
    moveq #113,d3
51: move.w C_ENV(a4),d5
    moveq #0,d2
    tst.b C_FADING(a4)
    jne 6f
    move.b S_RISE(a1),d2
    jeq 52f
    add.w d2,d2
    add.w rise_steps(pc,d2.w),d5
    cmpi.w #FULL,d5
    jcs 7f
52: move.w #FULL,d5
    st C_FADING(a4)
    jra 7f
6:  move.b S_FADE(a1),d2
    jeq 7f
    add.w d2,d2
    sub.w fade_steps(pc,d2.w),d5
    jcc 7f
    moveq #0,d5
7:  move.w d5,C_ENV(a4)
    mulu d5,d4
    lsl.l #2,d4                 | FULL is a quarter of 65536
    swap d4
    jra 1b
| What is added or taken each tick, so that 9 is about two seconds, or an eighth of one.
rise_steps: .word 0,8192,4096,2048,1365,820,512,328,218,149
fade_steps: .word 0,82,117,164,234,341,512,819,1365,2730

run_effect:
    moveq #0,d0
    move.b C_FX(a4),d0
    moveq #0,d1
    move.b C_PARAM(a4),d1
    cmpi.w #15,d0
    jhi send_voice
    add.w d0,d0
    move.w effect_table(pc,d0.w),d0
    jmp effect_table(pc,d0.w)
effect_table:
    .word fx_arp-effect_table, fx_up-effect_table, fx_down-effect_table, fx_tone-effect_table
    .word fx_vib-effect_table, fx_tone_slide-effect_table, fx_vib_slide-effect_table, send_voice-effect_table
    .word send_voice-effect_table, send_voice-effect_table, fx_volume-effect_table, send_voice-effect_table
    .word send_voice-effect_table, send_voice-effect_table, fx_extra-effect_table, send_voice-effect_table

fx_arp:
    tst.b d1
    jeq send_voice
    moveq #0,d2
    move.b tick,d2
    divu #3,d2
    swap d2
    tst.w d2
    jeq send_voice
    cmpi.w #1,d2
    jne 1f
    lsr.w #4,d1
1:  andi.w #15,d1
    moveq #0,d0
    move.b C_NOTE(a4),d0
    add.w d1,d0
    cmpi.w #36,d0
    jls 2f
    moveq #36,d0
2:  jbsr period_of
    move.w d2,d3
    jra send_period
fx_up:
    sub.w d1,C_PERIOD(a4)
    cmpi.w #113,C_PERIOD(a4)
    jge send_voice
    move.w #113,C_PERIOD(a4)
    jra send_voice
fx_down:
    add.w d1,C_PERIOD(a4)
    cmpi.w #856,C_PERIOD(a4)
    jle send_voice
    move.w #856,C_PERIOD(a4)
    jra send_voice
fx_tone_slide:
    jbsr slide_volume
fx_tone:
    moveq #0,d1
    move.b C_SLIDE(a4),d1
    move.w C_TARGET(a4),d2
    cmp.w C_PERIOD(a4),d2
    jeq send_voice
    jgt 1f
    sub.w d1,C_PERIOD(a4)
    cmp.w C_PERIOD(a4),d2
    jlt send_voice
    move.w d2,C_PERIOD(a4)
    jra send_voice
1:  add.w d1,C_PERIOD(a4)
    cmp.w C_PERIOD(a4),d2
    jgt send_voice
    move.w d2,C_PERIOD(a4)
    jra send_voice
fx_vib_slide:
    jbsr slide_volume
fx_vib:
    moveq #0,d1
    move.b C_VIB(a4),d1
    move.w d1,d2
    andi.w #15,d1
    lsr.w #4,d2
    lsl.w #2,d2
    add.b d2,C_VIBPOS(a4)
    moveq #0,d2
    move.b C_VIBPOS(a4),d2
    lea sine,a1
    move.b (a1,d2.w),d3
    ext.w d3
    muls d1,d3
    asr.w #6,d3
    add.w C_PERIOD(a4),d3
    jra send_period
fx_volume:
    jbsr slide_volume
    jra send_voice
slide_volume:
    move.w d1,d2
    lsr.w #4,d2
    jne 1f
    andi.w #15,d1
    sub.w d1,C_VOLUME(a4)
    jcc 2f
    clr.w C_VOLUME(a4)
    rts
1:  add.w d2,C_VOLUME(a4)
    cmpi.w #64,C_VOLUME(a4)
    jls 2f
    move.w #64,C_VOLUME(a4)
2:  rts
| E9x strike again every x ticks, ECx cut at tick x.
fx_extra:
    move.w d1,d2
    andi.w #15,d1
    lsr.w #4,d2
    cmpi.w #9,d2
    jeq 1f
    cmpi.w #12,d2
    jne send_voice
    cmp.b tick,d1
    jne send_voice
    clr.w C_VOLUME(a4)
    jra send_voice
1:  tst.w d1
    jeq send_voice
    moveq #0,d2
    move.b tick,d2
    divu d1,d2
    swap d2
    tst.w d2
    jne send_voice
    moveq #0,d0
    moveq #0,d1
    move.b C_NOTE(a4),d0
    jbsr strike
    jra send_voice

| Move the needle one row. Patterns only change here, on the beat.
advance_row:
    move.w play_row,d0
    addq.w #1,d0
    tst.b pattern_break
    jeq 1f
    moveq #ROWS,d0
    sf pattern_break
1:  tst.b fresh_start
    jeq 2f
    move.w start_row,d0
    sf fresh_start
2:  cmpi.w #ROWS,d0
    jcs 5f
    moveq #0,d0
    cmpi.b #PLAY_SONG,playing
    jne 3f
    move.w song_place,d1        | song order
    addq.w #1,d1
    cmp.w song_length,d1
    jcs 21f
    moveq #0,d1
    st song_ended
    tst.b play_once
    jeq 21f
    clr.b playing
    move.w #15,DMACON(a5)
    lea channels,a1             | the lanterns settle on the water
    moveq #3,d1
20: clr.b C_LIVE(a1)
    clr.w C_VOLUME(a1)
    clr.w C_OUTVOL(a1)
    lea C_SIZE(a1),a1
    dbra d1,20b
    rts
21: move.w d1,song_place
    lea song_order,a1
    move.b (a1,d1.w),play_pattern
    jra 5f
3:  cmpi.b #PLAY_PLACE,playing  | A, the draft, B: hear it where it would live
    jne 5f
    addq.b #1,place_step
    cmpi.b #3,place_step
    jcs 31f
    clr.b place_step
31: moveq #0,d1
    move.b place_step,d1
    lea place_list,a1
    move.b (a1,d1.w),play_pattern
    bsr place_of_step
5:  move.w d0,play_row
    | The A and B switch waits for the next bar line.
    andi.w #15,d0
    jne 9f
    tst.b switch_wanted
    jeq 9f
    move.b switch_to,play_pattern
    sf switch_wanted
    addq.b #1,switch_count
9:  rts

.equ PLAY_STOP, 0
.equ PLAY_SONG, 1
.equ PLAY_LOOP, 2
.equ PLAY_PLACE, 3

| d0 = mode, d1 = first row. Pattern already chosen in play_pattern.
play_start:
    move.w #0x2000,INTENA(a5)
    move.w d1,start_row
    move.w d1,play_row
    st fresh_start
    sf pattern_break
    sf switch_wanted
    sf song_ended
    move.b #31,tick
    move.b d0,playing
    move.w #0xa000,INTENA(a5)
    rts

play_stop:
    move.w #0x2000,INTENA(a5)
    clr.b playing
    sf switch_wanted
    clr.w voice_mask
    move.w #15,DMACON(a5)
    lea channels,a0
    moveq #3,d0
1:  clr.w C_VOLUME(a0)
    clr.w C_OUTVOL(a0)
    clr.b C_LIVE(a0)
    clr.b C_LET(a0)
    move.w C_REGS(a0),d1
    clr.w 8(a5,d1.w)
    clr.w C_FX(a0)
    clr.w C_SLIDE(a0)           | effects do not remember what played before
    lea C_SIZE(a0),a0
    dbra d0,1b
    clr.b jam_key
    move.w #0xa000,INTENA(a5)
    rts

| d0 = note, d1 = instrument, d2 = channel. jam_from says what holds it, or 0 for a short try.
play_note:
    move.b jam_from,jam_source
    jne 1f
    move.b #JAM_TRY,jam_source
1:  clr.b jam_from
    move.w d2,jam_channel
    move.b d1,jam_instrument
    move.b d0,jam_note
    rts

| Once a frame: follow each voice through its sample, so the picture shows the real wave.
follow_voices:
    lea channels,a4
    moveq #3,d7
    moveq #0,d6                 | total
1:  moveq #0,d5
    tst.b C_LIVE(a4)
    jeq 8f
    move.w C_OUTPER(a4),d0
    jeq 8f
    move.l #70938,d1            | bytes a voice reads in one PAL frame, times the period
    divu d0,d1
    andi.l #0xffff,d1
    move.l C_SCOPE(a4),d2
    lsr.l #8,d2
    movea.l d2,a0
    add.l d1,d2
    | Look at sixteen points of the stretch just heard.
    lsr.w #4,d1
    moveq #0,d3
    moveq #15,d4
    jbsr scope_limit
    tst.b C_LIVE(a4)
    jeq 8f
2:  cmpa.l a1,a0
    jcc 3f
    move.b (a0),d0
    jpl 21f
    neg.b d0
21: cmp.b d0,d3
    jcc 22f
    move.b d0,d3
22: adda.w d1,a0
    dbra d4,2b
3:  move.l d2,d0
    cmp.l a1,d0
    jcs 5f
    | Past the end: into the loop, or silence.
    cmpi.w #1,C_LOOPLEN(a4)
    jhi 4f
    clr.b C_LIVE(a4)
    jra 6f
4:  move.l C_LOOP(a4),d1
    moveq #0,d4
    move.w C_LOOPLEN(a4),d4
    add.l d4,d4
41: sub.l d4,d0
    cmp.l a1,d0
    jcc 41b
    cmp.l d1,d0
    jcc 5f
    move.l d1,d0
5:  lsl.l #8,d0
    move.l d0,C_SCOPE(a4)
6:  andi.w #255,d3
    mulu C_OUTVOL(a4),d3
    lsr.w #7,d3
    tst.b C_MUTE(a4)
    jne 8f
    move.w d3,d5
8:  move.w C_LEVEL(a4),d0       | fast up, slow down
    cmp.w d0,d5
    jcc 9f
    sub.w d0,d5
    asr.w #2,d5
    add.w d0,d5
9:  move.w d5,C_LEVEL(a4)
    add.w d5,d6
    lea C_SIZE(a4),a4
    dbra d7,1b
    move.w d6,loudness
    rts

| a1 = first address past the part of the sample that plays.
scope_limit:
    movea.l C_LOOP(a4),a1
    moveq #0,d0
    move.w C_LOOPLEN(a4),d0
    cmpi.w #1,d0
    jhi 1f
    movea.l C_START(a4),a1
    move.w C_LENGTH(a4),d0
1:  adda.l d0,a1
    adda.l d0,a1
    rts
