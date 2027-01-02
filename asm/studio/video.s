| Copper lists, the harbour and its water, sprites and the blitter.
.equ ART_ROW, 44*4              | one row of four interleaved planes
.equ FETCH, 42                  | the scene fetches one extra word so lines can slide
.equ SCREEN_TOP, 44
.equ NULL_MOVE, 0x01fe0000

.macro CMOVE reg, value
    move.l #((\reg)<<16)+(\value),(a1)+
.endm

blit_wait:
    tst.b DMACONR(a5)
1:  btst #6,DMACONR(a5)
    jne 1b
    rts

| Emit a wait. d0 = display line 0..255, d1 = horizontal position. Keeps d0.
cop_wait:
    move.w d0,-(sp)
    addi.w #SCREEN_TOP,d0
    cmpi.w #256,d0
    jcs 1f
    tst.b cop_low
    jne 1f
    st cop_low
    move.l #0xffdffffe,(a1)+    | step over the 8-bit line counter
1:  lsl.w #8,d0
    move.b d1,d0
    ori.w #1,d0
    move.w d0,(a1)+
    move.w #0xfffe,(a1)+
    move.w (sp)+,d0
    rts

| Emit a colour that takes part in fades. d2 = register, d3 = colour.
cop_fade_colour:
    move.w d2,(a1)+
    move.l a1,(a2)+             | a2 = fade list
    move.w d3,(a2)+
    move.w d3,(a1)+
    rts

| Emit d3 with register d2 for an address in d3 (two moves).
cop_pointer:
    swap d3
    move.w d2,(a1)+
    move.w d3,(a1)+
    swap d3
    addq.w #2,d2
    move.w d2,(a1)+
    move.w d3,(a1)+
    addq.w #2,d2
    rts

| Start a list: sprites, window and common registers.
cop_begin:
    sf cop_low
    lea fade_list,a2
    lea sprite_table,a0
    move.w #SPR0PT,d2
    moveq #7,d4
1:  move.l (a0)+,d3
    jbsr cop_pointer
    dbra d4,1b
    CMOVE COLOR,0x0000
    CMOVE DIWSTRT,0x2c81
    CMOVE DIWSTOP,0x2cc1
    CMOVE BPLCON2,0x0024
    CMOVE 0x106,0x0000          | AGA machines: plain palette bank
    CMOVE 0x1fc,0x0000          | AGA machines: plain fetch mode
    CMOVE COLOR+36,0x0210       | pointer edge
    CMOVE COLOR+38,0x0fff       | pointer and the amber lantern's core
    CMOVE COLOR+46,0x0ffe
    CMOVE COLOR+54,0x0ffe
    rts

| The harbour. d6 = first display line, d5 = first art row, a3 = water steps.
| scene_water = number of reflected lines. scene_logo set = metal lettering colours.
cop_scene:
    move.l #scene_art,d3
    move.w d5,d0
    mulu #ART_ROW,d0
    add.l d0,d3
    move.w #BPL1PT,d2
    moveq #3,d4
1:  jbsr cop_pointer
    addi.l #44,d3
    dbra d4,1b
    CMOVE DDFSTRT,0x0030
    CMOVE DDFSTOP,0x00d0
    CMOVE BPLCON1,0x0088
    CMOVE BPL1MOD,ART_ROW-FETCH
    CMOVE BPL2MOD,ART_ROW-FETCH
    lea scene_palette+2,a0
    move.w #COLOR+2,d2
    moveq #14,d4
2:  move.w (a0)+,d3
    jbsr cop_fade_colour
    addq.w #2,d2
    dbra d4,2b
    CMOVE BPLCON0,0x4200
    move.w d5,d4                | art row
    move.w d6,d0                | display line
sky_line:
    moveq #7,d1
    jbsr cop_wait
    lea sky_colours,a0
    move.w d4,d3
    add.w d3,d3
    move.w (a0,d3.w),d3
    move.w #COLOR,d2
    jbsr cop_fade_colour
    tst.b scene_logo
    jeq 3f
    move.w d4,d3
    subi.w #LOGO_Y,d3
    cmpi.w #LOGO_H,d3
    jcc 3f
    add.w d3,d3
    lea logo_colours,a0
    move.w (a0,d3.w),d3
    move.w #COLOR+24,d2
    jbsr cop_fade_colour
3:  addq.w #1,d4
    addq.w #1,d0
    cmpi.w #150,d4
    jcs sky_line
    | After row 149 is fetched the pointer turns round and climbs back up.
    subq.w #1,d0
    CMOVE BPL1MOD,-ART_ROW-FETCH
    CMOVE BPL2MOD,-ART_ROW-FETCH
    move.w #0xd9,d1
    jbsr cop_wait
    lea deep_palette+2,a0       | the same colours under water
    move.w #COLOR+2,d2
    moveq #14,d4
4:  move.w (a0)+,d3
    jbsr cop_fade_colour
    addq.w #2,d2
    dbra d4,4b
    addq.w #1,d0
    lea ripple_slots,a4
    moveq #0,d4
water_line:
    tst.w d4
    jeq 5f
    moveq #7,d1
    jbsr cop_wait
5:  lea water_colours,a0
    move.w d4,d3
    tst.b scene_logo
    jne 51f
    move.w d3,d1                | the short strip uses every fourth shade
    add.w d1,d1
    add.w d1,d3
51: add.w d3,d3
    move.w (a0,d3.w),d3
    move.w #COLOR,d2
    jbsr cop_fade_colour
    move.w #BPLCON1,(a1)+
    move.l a1,(a4)+
    move.w #0x0088,(a1)+
    moveq #0,d3
    move.b (a3)+,d3             | art rows to climb for the next line
    mulu #ART_ROW,d3
    neg.w d3
    subi.w #FETCH,d3
    move.w #BPL1MOD,(a1)+
    move.w d3,(a1)+
    move.w #BPL2MOD,(a1)+
    move.w d3,(a1)+
    addq.w #1,d0
    addq.w #1,d4
    cmp.w scene_water,d4
    jcs water_line
    rts

| Blanking between two kinds of screen. d0 = display line.
cop_gap:
    moveq #7,d1
    jbsr cop_wait
    CMOVE BPLCON0,0x0200
    CMOVE BPLCON1,0x0000
    CMOVE DDFSTRT,0x003c
    CMOVE DDFSTOP,0x00d4
    rts

cop_end:
    move.w #256,d0
    moveq #7,d1
    jbsr cop_wait
    CMOVE COLOR,0x0000
    move.l #0xfffffffe,(a1)+
    move.l #0xfffffffe,(a1)+
    clr.l (a2)+
    rts

| Show list a0 from the next frame.
cop_show:
    jbsr frame_sync
    move.l a0,COP1LC(a5)
    move.w d0,COPJMP1(a5)
    move.w #0x83e0,DMACON(a5)   | master, planes, copper, blitter, sprites
    rts

| Scale every colour on the fade list. d0 = 0 dark .. 16 full.
fade_scene:
    movem.l d2-d5/a2-a3,-(sp)
    move.w d0,fade_level
    lsl.w #4,d0
    lea fade_table,a3
    adda.w d0,a3
    lea fade_list,a2
    moveq #15,d5
1:  move.l (a2)+,d1
    jeq 9f
    movea.l d1,a0
    move.w (a2)+,d2
    move.w d2,d3
    and.w d5,d3
    move.b (a3,d3.w),d4
    lsr.w #4,d2
    move.w d2,d3
    and.w d5,d3
    move.b (a3,d3.w),d0
    lsl.b #4,d0
    or.b d4,d0
    lsr.w #4,d2
    move.b (a3,d2.w),(a0)+
    move.b d0,(a0)
    jra 1b
9:  movem.l (sp)+,d2-d5/a2-a3
    rts

| fade_table[level][value] = value * level / 16, rounded.
build_tables:
    lea fade_table,a0
    moveq #0,d1
1:  moveq #0,d2
2:  move.w d1,d0
    mulu d2,d0
    addq.w #8,d0
    lsr.w #4,d0
    move.b d0,(a0)+
    addq.w #1,d2
    cmpi.w #16,d2
    jne 2b
    addq.w #1,d1
    cmpi.w #17,d1
    jne 1b
    rts

| Slide each water line. Loudness enters at the horizon and rolls toward the viewer, so
| a drum hit is a wave you can watch arrive.
ripple_water:
    addq.b #1,wave_head
    moveq #0,d0
    move.b wave_head,d0
    andi.w #127,d0
    lea wave_ring,a0
    move.w loudness,d1
    cmpi.w #160,d1
    jls 1f
    move.w #160,d1
1:  lsr.w #2,d1
    move.b d1,(a0,d0.w)
    lea ripple_slots,a4
    lea sine,a1
    lea ripple_double,a3
    move.w scene_water,d7
    subq.w #1,d7
    jmi 9f
    addq.b #3,wave_phase
    moveq #0,d6
    move.b wave_phase,d6
    swap d6
    moveq #0,d5                 | line
    moveq #0,d2
2:  move.w d5,d1
    lsr.w #1,d1
    neg.w d1
    add.w d0,d1
    andi.w #127,d1
    move.b (a0,d1.w),d2         | how loud it was when this wave set out
    addq.w #4,d2
    move.w d5,d1                | small waves far away, larger at your feet
    lsr.w #1,d1
    addi.w #14,d1
    mulu d1,d2
    lsr.w #6,d2
    swap d6
    move.b (a1,d6.w),d3
    ext.w d3
    muls d2,d3
    asr.w #8,d3
    asr.w #1,d3
    addi.w #23,d6
    andi.w #255,d6
    swap d6
    addq.w #8,d3
    jpl 3f
    moveq #0,d3
3:  cmpi.w #15,d3
    jls 4f
    moveq #15,d3
4:  movea.l (a4)+,a2
    move.b (a3,d3.w),1(a2)
    addq.w #1,d5
    dbra d7,2b
9:  rts
ripple_double:
    .byte 0x00,0x11,0x22,0x33,0x44,0x55,0x66,0x77,0x88,0x99,0xaa,0xbb,0xcc,0xdd,0xee,0xff

| Copy a saved block of the scene back. a0 = source, d0 = art byte offset,
| d1 = words wide, d2 = rows. Four planes are interleaved, so one blit does it all.
blit_block:
    jbsr blit_wait
    move.l #scene_art,d3
    add.l d0,d3
    move.l #0x09f00000,BLTCON0(a5)
    move.l #0xffffffff,BLTAFWM(a5)
    move.l a0,BLTAPT(a5)
    move.l d3,BLTDPT(a5)
    clr.w BLTAMOD(a5)
    moveq #44,d3
    sub.w d1,d3
    sub.w d1,d3
    move.w d3,BLTDMOD(a5)
    lsl.w #2,d2
    lsl.w #6,d2
    or.w d1,d2
    move.w d2,BLTSIZE(a5)
    rts

| Lay d0 = 0..9 sections of the bridge; the rest is open water.
show_span:
    movem.l d2-d7,-(sp)
    move.w d0,d7
    move.w d0,span_shown
    moveq #0,d6
1:  lea span_bridged,a0
    cmp.w d7,d6
    jcs 2f
    lea span_plain,a0
2:  jbsr blit_wait
    move.w d6,d0
    add.w d0,d0
    adda.w d0,a0
    move.l #scene_art+SPAN_OFFSET,d3
    ext.l d0
    add.l d0,d3
    move.l #0x09f00000,BLTCON0(a5)
    move.l #0xffffffff,BLTAFWM(a5)
    move.l a0,BLTAPT(a5)
    move.l d3,BLTDPT(a5)
    move.w #SPAN_BYTES-2,BLTAMOD(a5)
    move.w #42,BLTDMOD(a5)
    move.w #SPAN_H*4*64+1,BLTSIZE(a5)
    addq.w #1,d6
    cmpi.w #SPAN_BYTES/2,d6
    jcs 1b
    jbsr blit_wait
    movem.l (sp)+,d2-d7
    rts

| Clear d1 rows of d0 bytes at a0 in a screen 80 bytes wide.
blit_clear:
    jbsr blit_wait
    move.l #0x01000000,BLTCON0(a5)
    move.l a0,BLTDPT(a5)
    move.w #80,d2
    sub.w d0,d2
    move.w d2,BLTDMOD(a5)
    lsl.w #6,d1
    lsr.w #1,d0
    or.w d0,d1
    move.w d1,BLTSIZE(a5)
    rts

| ---- Sprites ----
| Each voice is a paper lantern. It rises with the pitch and flares when struck, and the
| same sprite channel is used again lower down for its reflection.
.equ LANTERN_H, 13
.equ MIRROR_H, 7
.equ LANTERN_BYTES, 4+LANTERN_H*4+4+MIRROR_H*4+4

sprites_init:
    | Sprite pairs share three colours, so each pair holds two lantern colours and a common
    | bright core: odd voices light plane one, even voices plane two.
    lea lantern_sprites,a1
    moveq #0,d1
1:  addq.l #4,a1
    lea lantern_image,a0
    moveq #LANTERN_H+MIRROR_H-1,d0
2:  movem.w (a0)+,d2-d3         | body, core
    btst #0,d1
    jne 23f
    move.w d2,(a1)+
    move.w d3,(a1)+
    jra 24f
23: move.w d3,(a1)+
    move.w d2,(a1)+
24: cmpi.w #MIRROR_H,d0
    jne 25f
    addq.l #4,a1                | control words of the reflection
25: dbra d0,2b
    clr.l (a1)+
    addq.w #1,d1
    cmpi.w #4,d1
    jne 1b
    lea pointer_sprite+4,a1
    lea pointer_image,a0
    moveq #10,d0
4:  move.l (a0)+,(a1)+
    dbra d0,4b
    clr.l (a1)
    lea sprite_table,a0
    moveq #7,d0
5:  move.l #null_sprite,(a0)+
    dbra d0,5b
    rts

| d0 = x 0..319, d1 = y 0..255, d2 = height, a0 = control words.
sprite_place:
    addi.w #0x80,d0
    addi.w #SCREEN_TOP,d1
    add.w d1,d2
    moveq #0,d3
    lsr.w #1,d0
    jcc 1f
    bset #0,d3
1:  btst #8,d1
    jeq 2f
    bset #2,d3
2:  btst #8,d2
    jeq 3f
    bset #1,d3
3:  move.b d1,(a0)
    move.b d0,1(a0)
    move.b d2,2(a0)
    move.b d3,3(a0)
    rts

| Float the four lanterns. horizon_line and lantern_range describe the screen in use.
move_lanterns:
    lea channels,a4
    lea lantern_sprites,a3
    lea lantern_state,a2
    moveq #0,d7
1:  moveq #0,d4
    move.b C_NOTE(a4),d4        | 1..36
    tst.b C_LIVE(a4)
    jne 2f
    moveq #0,d4
2:  mulu lantern_range,d4
    lsr.w #5,d4
    lsl.w #4,d4                 | goal height, 12.4
    move.w (a2),d5
    sub.w d5,d4
    asr.w #4,d4                 | glide
    add.w d4,d5
    move.w d5,(a2)
    lsr.w #4,d5
    | sway
    lea sine,a0
    move.w frame_count,d0
    move.w d7,d1
    lsl.w #6,d1
    add.w d1,d0
    andi.w #255,d0
    move.b (a0,d0.w),d0
    ext.w d0
    move.w d0,d6
    asr.w #5,d0
    move.w d7,d1
    mulu #72,d1
    add.w d1,d0
    addi.w #44,d0
    move.w d0,-(sp)
    move.w horizon_line,d1
    subi.w #LANTERN_H+1,d1
    asr.w #6,d6
    add.w d6,d1
    sub.w d5,d1
    moveq #LANTERN_H,d2
    movea.l a3,a0
    jbsr sprite_place
    | the reflection sits at half the height, and sways with the water
    move.w (sp)+,d0
    move.w loudness,d2
    lsr.w #6,d2
    btst #2,frame_count+1
    jeq 3f
    neg.w d2
3:  add.w d2,d0
    move.w horizon_line,d1
    addq.w #2,d1
    lsr.w #1,d5
    cmp.w mirror_limit,d5
    jls 4f
    move.w mirror_limit,d5
4:  add.w d5,d1
    moveq #MIRROR_H,d2
    lea 4+LANTERN_H*4(a3),a0
    jbsr sprite_place
    | brightness
    move.w C_LEVEL(a4),d0
    lsr.w #3,d0
    cmpi.w #3,d0
    jls 5f
    moveq #3,d0
5:  move.b d0,2(a2)
    addq.l #4,a2
    lea LANTERN_BYTES(a3),a3
    lea C_SIZE(a4),a4
    addq.w #1,d7
    cmpi.w #4,d7
    jne 1b
    | Colours go straight to the registers. Voice 1 shares its pair with the pointer.
    lea lantern_state,a2
    lea lantern_colours,a0
    lea lantern_slots(pc),a1
    moveq #3,d7
6:  moveq #0,d0
    move.b 2(a2),d0
    add.w d0,d0
    move.w (a1)+,d1
    move.w (a0,d0.w),(a5,d1.w)
    addq.l #8,a0
    addq.l #4,a2
    dbra d7,6b
    rts
lantern_slots: .word COLOR+34, COLOR+44, COLOR+50, COLOR+52

lantern_image:                  | body and core, one word each a line
    .word 0x0180,0x0000, 0x03c0,0x0000, 0x0ff0,0x0000, 0x1ff8,0x0000, 0x3ffc,0x0180
    .word 0x0ff0,0x03c0, 0x3ffc,0x03c0, 0x0ff0,0x03c0, 0x3ffc,0x0180, 0x1ff8,0x0000
    .word 0x0ff0,0x0000, 0x03c0,0x0000, 0x0180,0x0000
lantern_mirror:
    .word 0x07e0,0x0000, 0x0ff0,0x0000, 0x0000,0x0000, 0x1ff8,0x0180, 0x0000,0x0000
    .word 0x0ff0,0x0000, 0x03c0,0x0000
pointer_image:
    .word 0x8000,0x8000, 0xc000,0xc000, 0xa000,0xe000, 0x9000,0xf000, 0x8800,0xf800
    .word 0x8400,0xfc00, 0x8200,0xfe00, 0x8e00,0xfe00, 0xb800,0xf800, 0xcc00,0xcc00
    .word 0x0c00,0x0c00
| amber, rose, cyan, green, each at four levels
lantern_colours:
    .word 0xa60,0xc80,0xea2,0xfd6, 0xa35,0xc47,0xf6a,0xfac
    .word 0x178,0x29b,0x4ce,0x9ff, 0x364,0x586,0x7c9,0xbfc
