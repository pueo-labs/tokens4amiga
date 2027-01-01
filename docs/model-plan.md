# Model plan

**Status of this page:** background. Designing and training a custom model is one separate open item, and no milestone, tool, app or game waits for it. The shapes, costs and training notes below are sizing examples, not work in progress. `stories260K` is kept as a parity fixture and is not the model for any app or game.

No model has been trained or run here. Sizes and times are the estimates from the [hardware budget](hardware-budget.md).

## Five designs compared

| Design | Fits a stock game? | Time | Strength | Weakness |
| --- | --- | --- | --- | --- |
| 1. stories260K transformer, int8 | Bench only | 2 to 4 s per token | Existing weights, same reference as the sister projects | Children's stories, not game tasks; 40 KB cache |
| 2. Small transformer trained for the task, ternary | Yes | Kernel similar to design 3, attention grows with context | Recalls exact earlier tokens | Cache costs Chip RAM |
| 3. Ternary gated recurrence | Yes | 0.18 to 1.4 s per token | Constant memory and constant time per token | Weak exact recall over long prompts |
| 4. N-gram or lookup table, alone or added to 3 | Yes, with small tables | Nearly free per token | Cheap and honest baseline | The ROM-sized tables used on SNES do not fit in RAM |
| 5. Logic-gate network | Yes, for pictures | See below | Uses the blitter | Unproven for text; not a language model |

The SNES project's [small-scale comparison](https://github.com/pueo-labs/tokens4snes/blob/main/docs/models/arch-experiments.md) at matched estimated cost reports held-out bits per byte (lower is better) of 1.888 for an int8 transformer, 1.621 for a ternary transformer, 1.493 for a ternary recurrence and 1.231 for a recurrence with n-gram tables in ROM. Those runs used a different cost model and big ROM tables. They justify trying design 3 first and do not predict the Amiga result.

An Amiga table budget of 2 orders x 512 buckets x 80 bytes is 81,920 bytes, against about 1.3 MB on SNES. Bucket collisions must be measured at that size.

## Lane A: exact port, no training

Run stories260K in int8 to establish T0 to T3 and the standalone bench. It is the parity vehicle and not the game model. It also gives the sister projects a shared reference. Nothing in M0 to M4 waits for training.

## Lane B: one small language core, needs a GPU machine

Train **Quick** first, with **Desk** if Quick fails its quality gate. Rules taken from the SNES work:

- The training forward pass uses the same integers as the target. Scales are powers of two. Exported logits must match the trainer exactly.
- Compare each candidate with an n-gram-only model of equal bytes. If the neural model does not win on held-out game tasks, ship the table.
- Split by source family, not by line.
- Record rights and a pinned revision for each data source. The [TinyStories](https://huggingface.co/datasets/roneneldan/TinyStories) terms need review before any published weight depends on it.

The text task is narrow: turn supplied facts into one short line. Recall of facts is the job of the harness, which passes the record and checks the line against it. That fits the known weakness of a small recurrent state.

## Lane C: the bridge model for Pattern B, needs a GPU machine

**Bridge** emits tracker events rather than text: about 128 symbols for row advance, channel, pitch class, octave, sample and end. Input is the end of pattern A, the start of pattern B, channel locks and a mood.

Output goes through a mask that forbids locked cells, out-of-range notes and more than four channels, so an invalid row cannot be produced. The mask runs on the target and is part of parity.

Baselines on the same held-out pairs, scored before training begins:

1. hold the last row
2. the authored cut
3. the existing exact repair search
4. an n-gram table of equal bytes

The model is worth shipping only if listeners who do not know the source prefer it to baselines 2 to 4. Training patterns must be original, or carry clear terms. Public tracker archives do not grant that as a whole. [Groove MIDI](https://magenta.tensorflow.org/datasets/groove) is CC BY 4.0 and could supply drum timing with attribution.

## Lane D: an open chat checkpoint, no training

[TINY 2.1](https://github.com/WollyMonjac/Tiny-2.1) has about 367,000 parameters and now carries an MIT license for its code, with separate terms for its data files. Its author-reported A500 demonstration used 512K+512K. It is a candidate for the separate 1 MB profile after a rights review of the weights. We would write our own kernel: the demonstration's repository has no license.

## Design 5: logic gates on the blitter

A [differentiable logic cellular automaton](https://google-research.github.io/self-organising-systems/difflogic-ca/) learns a small circuit of two-input gates that each cell applies to itself and its neighbors. The published lizard uses 128 bits per cell, 577 active gates and 12 steps, and it regrows after damage.

One bit per cell is one bitplane, so each gate becomes one blit over the whole picture. Estimate at 6 ticks per word and 300 cycles of setup:

| Grid | Words per plane | Cycles per step, 577 gates | Time per step | 12 steps | State, two copies |
| --- | ---: | ---: | ---: | ---: | ---: |
| 64 x 64 | 256 | 577 x 1,836 = 1.06M | 0.15 s | 1.8 s | 131,072 bytes |
| 128 x 128 | 1,024 | 577 x 6,444 = 3.72M | 0.52 s | 6.3 s | 524,288 bytes, does not fit |

Intermediate gate results need extra planes, which this table omits. At 64 x 64 a learned picture could grow on screen in about two seconds while the CPU mostly waits. Neighbor bits come from a shift in the A or B channel, so no multiply is involved. This is a proposal with its own go or no-go, and it can start with Conway's Life as an untrained check.

## Shared runtime contract

The assembly interface follows the NES kit: `init`, `begin` with a request number, bounded `step`, read a fragment once, `cancel`. States are ready, busy, fragment, done, cancelled, context full and error. One request runs at a time. A changed request number makes earlier output unusable. The game clears the bridge slot itself on commit, and only the game writes a save.

## Model package

One file with a magic value, format version, architecture, dimensions, row scales, tokenizer, hashes, source and rights fields, memory needed and the expected first token for a fixed prompt. The loader refuses a package whose stated memory exceeds what it was given. The same Rust code sizes, packs and verifies it.

## Decisions recorded

- **Assembler:** stay on GNU binutils and our packer. The current [vasm manual](http://sun.hasenbraten.de/vasm/release/vasm.html) discourages use in projects with generative AI and forbids using the material to train or improve machine learning. vlink carries similar terms. Both were candidates in #1.
- **Language:** target code in assembly, host tools in Rust.
- **Label:** a hand-set scorer is called a rule, whatever its number format.
