# Hardware budget

Labels: **measured** means run in this repository, **sourced** means read at the linked page, and **estimate** means the arithmetic is shown and nothing has been timed.

## The machine

| Quantity | Value | Basis |
| --- | ---: | --- |
| CPU clock, PAL | 7.09 MHz | Sourced: [blitter speed](http://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/node012A.html) |
| DMA slots per line | 227.5 color clocks, 226 usable | Sourced: [DMA allocation](http://amigadev.elowar.com/read/ADCD_2.1/Hardware_Manual_guide/node012B.html) |
| CPU cycles per frame | 312 x 227 x 2 = 141,648 | Estimate, the static model in `src/weather.rs` |
| Chip RAM | 524,288 bytes | Profile definition |
| Double-density disk | 2 x 80 x 11 x 512 = 901,120 bytes | Estimate from geometry |

The line count is not settled: this repository uses 312, while the [First Rain notes](https://github.com/fabriziofiorucci/first-rain/blob/main/docs/TECHNICAL.md) count 313. The difference is 0.3 percent. The M0 frame timer should settle it.

Four low-resolution bitplanes leave the CPU its even slots. Six take half of the open slots. Four high-resolution planes lock the CPU out while the line is displayed (sourced, DMA page above). The model profile is therefore **four low-resolution planes or fewer**.

## Instruction costs that decide the kernel

Sourced from the 68000 [standard instruction](https://oldwww.nvg.ntnu.no/amiga/MC680x0_Sections/timstandard.HTML) and [move](https://oldwww.nvg.ntnu.no/amiga/MC680x0_Sections/timmove.HTML) tables. They exclude bus contention.

| Step | Cycles |
| --- | ---: |
| `MULS.W` register | 38 + 2n, at most 70 |
| `MOVE.B (A0)+,D1` | 8 |
| `ADD.W 0(A2,D1.W),D0` | 4 + 10 = 14 |
| `LEA` with 16-bit displacement | 8 |

### Kernel candidates (estimates)

| Kernel | Arithmetic | Cycles per weight | Weight bytes per weight |
| --- | --- | ---: | ---: |
| `MULS`, int8 expanded to word | author-reported figure in [tiny68k](https://github.com/azha2005/tiny68k) | about 76 | 1 |
| int8 bit-planes, groups of 6 | 8 planes x 28 / 6 | 37.3 | 1.33 |
| int8 bit-planes, groups of 8 | 8 x 28 / 8 | 28.0 | 1 |
| Ternary, 4 trits per byte, 7 rows in registers | (7 x 22 + 8) / 28 | 5.8 | 0.25 |

These are inner-loop costs. Table construction, row scaling and clamping come on top. A 4-trit table has 81 words, or 162 bytes, so a doubled code fits in a byte and needs no shift. At about 12 cycles an entry, one table costs 972 cycles for four inputs. A signed 16-bit sum holds 258 products of magnitude 127 (32,766), so a row of up to 258 inputs cannot overflow.

The ternary advantage is the main reason to train for this machine rather than only port. The SNES project found its early cycle sums 2.3 to 2.5 times too low, so planning below applies a range of 1.5 to 2.4 to every static sum.

## Does stories260K fit?

Shape from the Tokens4NES [math notes](https://github.com/pueo-labs/Tokens4NES/blob/main/docs/math.md). Plain low-resolution display with two planes, 128 positions of context, groups-of-8 tables. All rows are estimates.

| Item | Bytes |
| --- | ---: |
| int8 weights with row scales | 266,352 |
| Normalization values | 1,408 |
| Key and value cache, 5 x 2 x 32 x 128 | 40,960 |
| Key and value scales | 2,560 |
| Lookup tables, 22 groups x 256 x 4 | 22,528 |
| Vocabulary text | 8,192 |
| Logits | 2,048 |
| Activations and scratch | 4,096 |
| Code | 24,576 |
| Stack | 4,096 |
| Display, 2 planes x 10,240 | 20,480 |
| Copper list | 512 |
| **Total** | **397,808** |
| **Left of 524,288** | **126,480** |

That is 4,592 bytes short of the 131,072 byte system reserve used elsewhere in this repository. The reserve is a guess, so the answer depends on M0. A bootblock takeover would leave room. A smaller context or smaller tables would also close the gap. It fits as a bench and does not fit beside a game with samples and art.

**Time, estimate.** tiny68k's author reports 2.28 s for a letter at position 0 with about 367,000 parameters. 2.28 x 7,093,790 / 367,000 = 44 cycles per parameter. That figure comes from an interpreter's cycle count, and the author found the real machine about 1.13 times slower, or 50 cycles. stories260K has 259,328 weight multiplies per token, and attention averages 640 x 64.5 = 41,280 more over 128 positions, here at 76 cycles each. That gives 11.41M + 3.14M = 14.5M cycles, or **about 2.1 s per token**. At 50 cycles per weight it is 2.3 s. Allow 2 to 4 s until it is measured.

## Sizes worth training

Each layer is a gated recurrence (3d x d) and a gated feed-forward block (3 x d x f). Weights are ternary at 4 per byte, including a separate output head of d x vocabulary. The input embedding is int8 and is stored beside them. Each row adds 4 bytes of scale. Static cycles = 5.875 per weight + 150 per output row + 280 per input of each table set.

| Candidate | Shape (d, layers, f, vocabulary) | Weights | Package bytes | Static cycles | Planning range |
| --- | --- | ---: | ---: | ---: | --- |
| Bridge | 64, 2, 128, 128 | 81,920 | 33,280 | 0.85M | 0.18 to 0.29 s per event |
| Quick | 96, 2, 192, 256 | 190,464 | 79,360 | 1.68M | 0.36 to 0.57 s per token |
| Desk | 128, 3, 256, 512 | 507,904 | 206,848 | 4.09M | 0.87 to 1.39 s per token |

All estimates, untrained. State would be 512, 768 and 1,536 bytes at four bytes per cell, against 40,960 for the cache above. Dropping the cache matters as much as the faster kernel.

## A game beside a model

For Pattern B with Bridge:

| Item | Bytes |
| --- | ---: |
| Display, 4 planes x 10,240 | 40,960 |
| Four samples | 32,768 |
| Code, Copper, patterns, stack | 32,768 |
| Model package | 33,280 |
| Tables and scratch | 16,384 |
| **Total** | **156,160** |

This leaves 368,128 bytes, or 237,056 after the 131,072 reserve. Quick fits the same way. Desk leaves 63,488, which is possible and tight.

Time, estimate: a 16-event bridge takes 16 x 0.18 to 0.29 = 2.9 to 4.6 s of all CPU time. Eight rows at 125 BPM and six ticks per row last 8 x 0.12 = 0.96 s. The model cannot answer within one pass of the pattern. The loop keeps playing and the candidate waits for a later downbeat.

## What the blitter can add

The blitter transfers D = function of A, B and C for whole words, at 4 to 8 clock ticks per word (sourced above). For a two-input function at 6 ticks, 32 pixels cost 12 ticks. The same work with `MOVE.L`, `AND.L` and `MOVE.L` costs about 12 + 14 + 12 = 38 CPU cycles. That is roughly three times faster before setup and contention, for bitwise work only. It does not add or multiply words. See the logic-network option in the [model plan](model-plan.md#design-5-logic-gates-on-the-blitter).

## To measure first

1. Largest free block and total free Chip RAM at the Shell and after a bootblock load.
2. Cycles of a known loop against CIA timers, screen off and on.
3. Each kernel at four loads: blank screen, 2 planes, 4 planes, 4 planes with 4 Paula channels and a blitter copy.
4. Disk load time for a 300 KB image.
