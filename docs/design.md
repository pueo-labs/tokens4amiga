# Design guide: Amiga

The guide for finished disks in this repository. Pattern B is the first and sets the tone.

## The idea

A harbour city at night has two banks. A song has an A and a B. The bridge between them is the
part you write together with the keeper, and on screen it is a real bridge: it goes up span by
span while the draft is written, stays if you keep it, and is gone if you let it go.

The signature moment is the water. Nothing in it is a canned loop. The loudness of the four
voices, as the replayer really sends it to Paula, enters at the horizon and rolls toward you
line by line. Every voice also has a lantern that rises with its pitch and glows when struck,
and a second one in the reflection. Mute the bass and the water calms.

## Machine and budget

Target: PAL A500, 68000 at 7.09 MHz, OCS, 512 KiB Chip RAM, one drive, nothing else.

| Item | Budget | Measured |
| --- | --- | --- |
| Memory, everything included | 512 KiB | about 370 KiB used, 140 KiB free |
| Boot block | 1024 bytes | 288 bytes |
| Program | 48 KiB | about 27 KiB |
| Samples, 15 sounds | 128 KiB | 100,772 bytes |
| Picture work per frame | 312 raster lines | ends by line 145 in the worst case seen |
| Power on to music | 15 s | about 13 s with the bench ROM |
| Disk | 160 tracks | 49 program and factory tracks, 42 for saves |

Measured in an emulator. See [real-hardware.md](real-hardware.md) for what that does not prove.

## Type

One original 5 by 7 face in an 8 pixel cell, upper case, drawn for high resolution so it is
narrow and tall on a 1084 monitor. Rows of text sit 8 or 9 lines apart. Never smaller, never
over a busy picture: text has its own dark ground. Symbols for play, stop, bar, lock and the
changed mark are in the same face.

## Palette

OCS gives 4096 colours. The scene uses 16 at a time and the Copper adds a new sky colour on
nearly every line, so the sunset costs no bitplanes.

| Role | Colour |
| --- | --- |
| Night, top of sky and grounds | 001 to 012 |
| Dusk | 236, 648, 966, E95 at the horizon |
| Drums | amber FB4 |
| Bass | rose F6A |
| Harmony | cyan 4CE |
| Tune | green 7C9 |
| Plain text | BCD, quiet text 678 |
| What return will do | white on 269 |

A voice keeps its colour everywhere: heading, scope, cell, needle glow, lantern. Position and
words always say the same thing as the colour, so nothing depends on seeing the hue.

## Motion

50 frames a second, always. The pattern scrolls by whole rows with the music. Fades take 16
frames. Nothing flashes the full screen. Water waves are small at the horizon and wide at your
feet.

## Sound

Fifteen sounds made by the Rust tool from sines, noise and filters, all original. Drums and tune
come from the left, bass and harmony from the right, as Paula wires them. Chords are single
samples so harmony costs one voice. Peaks stay below clipping in the emulator's output. The
mix was checked by analysis only. Nobody has listened to it yet.

## Input

Everything works by keyboard and by mouse. F1 to F10 mean the same thing everywhere. ESC always
steps back and stops the keeper. Nothing that would lose work happens on one press. Undo is
always CTRL Z.

## The keeper

The collaborator is a small agent with a closed loop:

1. Read: voices, roles, key and both patterns.
2. Choose: one tool from a catalog of fourteen. The choice is made by `policy_choose`.
3. Check: unknown tool, held voice, spent budget and out of range cells are refused.
4. Act: only in the draft slot. It cannot write to the song at all.
5. Observe: count notes outside the key and semitone rubs against the bass.
6. Remember: what you kept and what you let go, on the floppy.

The policy is a set of authored rules in 68000 code. It is not a learned model and the product
never says otherwise. Its rules are the plans and comments in `asm/studio/policy.s`.

### The policy interface

`policy_entry` holds the address of one routine.

| | |
| --- | --- |
| In | `a0` points at a 48 byte context, to be read only |
| Out | `d0` is a tool number, 0 to 14, where 0 means done |
| May use | `d0` to `d3`, `a0` to `a2` |
| Time | less than one frame |

Context bytes: 0 brief, 1 take, 2 held voices as bits, 3 plan step, 4 last tool, 5 notes outside
the key, 6 rubs, 7 tools used, 8 what was already mended, 16 to 30 liking of each tool from -4
to 4. At most 20 tools are run for one draft. `patternb verify` swaps in hostile policies and
checks that the gate around them holds.

## Files on the disk

| Tracks | Contents |
| --- | --- |
| 0 to 11 | boot block and program |
| 12 on | pictures, samples, two factory songs |
| 116 to 155 | four shelves, two copies each, five tracks a copy |
| 156 and 157 | the keeper's memory, two copies by turns |

A save writes the older copy, reads it back, compares every byte, and only then points the shelf
at it. If the newest copy is damaged later, the one before it opens.

A song file is 28,160 bytes, big endian: `PBS1`, a longword that makes the file sum to zero, a
serial, tempo, ticks a row, places, patterns, a 20 byte title, flags for kept bridges, sound
volumes, and the order at byte 128. Patterns follow from byte 1024, 64 rows of 4 cells, each
cell a note (1 is C-1, 37 is off), a sound, an effect and its value. `patternb modules DIR`
writes the two songs as M.K. modules.

## Title and media identity

The name is always PATTERN B, set in the sunset lettering over the harbour, reflected below. A
label should show the two banks and the bridge, the name, "FOUR VOICES, TWO SONGS, ONE FLOPPY",
and "A500, 512K, PAL". Do not use any platform holder's marks.
