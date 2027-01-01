# Prior art

Pages were last read on 1 January 2027. Results are the authors' reports and were not reproduced here. Repositories without a license are read for ideas only. No code is copied from any of them.

## Language models on this family of machines

| Work | What it reports | What we take |
| --- | --- | --- |
| [tiny68k](https://github.com/azha2005/tiny68k), no license | A 367K-parameter letter model on a real A500, Kickstart 1.2, 512K+512K. "Lima." in 35.8 s with the screen off and "I am a tiny neural network." in 67.4 s. Bit-plane lookup instead of multiply. Author found real time about 1.13 times an interpreter's cycle sum | Running on the hardware is possible. Use lookup tables and an integer oracle. The stock 512 KiB case is still open |
| [amiga260k](https://github.com/azha2005/amiga260k), no license | stories260K port with static time estimates | The nearest comparison for M3. We found no measured result there |
| [Tiny 2.1](https://github.com/WollyMonjac/Tiny-2.1), MIT code | The model and its training kit | A possible open checkpoint for the 1 MB profile |
| [LLM on an Amiga 1200](https://blog.alb42.de/2026/12/03/llm-on-an-amiga-1200/) | 15M-parameter models on a 68060 accelerator with about 60 MB in use, at 0.22 to about 0.4 token per second | Accelerated results belong to a different class from a stock A500 |
| [AmigaGPT](https://github.com/sacredbanana/AmigaGPT) | A client for remote services | Not local inference |

Lookup arithmetic follows the idea in [T-MAC](https://arxiv.org/abs/2407.00088).

## Recent games and tools, several made with AI assistance

| Work | What it reports | What we take |
| --- | --- | --- |
| [First Rain](https://github.com/fabriziofiorucci/first-rain), GPL-3.0 | A 50 fps game on one floppy for a stock 512 KiB PAL A500. Tested cycle-exact in FS-UAE with the AROS ROM at 512 KiB, and on a real A500 | The bootblock route. Generated art and sound keep the source free of borrowed media |
| [amiga-game-kit](https://github.com/codebase/amiga-game-kit), MIT | Headless build, run and test with golden screenshots, including an AROS run in CI | A maker needs one command from edit to visible result |
| [Frostfist](https://github.com/ruehof/frostfist-a500) and [Tideblade](https://github.com/ruehof/tideblade-a500), MIT | 68000 assembly games at 50 fps, tested in WinUAE with the AROS ROM and 1 MB | The bar for color, motion and sound is high |
| [Fathom](https://github.com/Keitark/fathom-amiga), no license | Model data stored inside music samples | Data can serve two purposes |
| [amiga-llm](https://github.com/svetzal/amiga-llm), MIT | An emulator harness that compares logged Paula events with a model of the music | Check the events as well as the WAV |

## Legal boot

AROS is a freely redistributable replacement ROM under the [AROS Public License](https://github.com/aros-development-team/AROS/blob/master/LICENSE). Reports differ by build and memory:

- First Rain boots from its bootblock in FS-UAE with AROS at 512 KiB Chip RAM only.
- [Copperline](https://github.com/CopperlineHQ/Copperline) bundles AROS. Its [ROM notes](https://github.com/CopperlineHQ/Copperline/blob/main/assets/aros/README.md) list 882,736 of 1,048,576 bytes free on 512K+512K, with 522,744 bytes of Chip RAM free. They do not list 512 KiB alone.
- amiga-game-kit's [notes](https://github.com/codebase/amiga-game-kit/blob/main/docs/spike-results.md) say the AROS build shipped with vAmiga hangs on a 1 MB machine and needs Fast RAM.

So the emulator, AROS build and memory layout all belong on the receipt. The replacement is used for emulator tests. A physical machine uses the ROM already in it.

### Emulators

Copperline is a Rust program under GPL-3.0 with headless runs, scripted keys, screenshots, WAV capture and exit codes. We would call it as a separate tool and not link it. [vAmiga](https://github.com/dirkwhoffmann/vAmiga) also runs scripts without a window and can act as an independent second opinion. [FS-UAE](https://fs-uae.net/docs/kickstart-roms/) includes an AROS replacement and describes it as less compatible than Kickstart.

## Learned circuits

[Differentiable logic cellular automata](https://google-research.github.io/self-organising-systems/difflogic-ca/) turn a learned rule into two-input gates. Conway's Life is learned as 336 active gates and a 128-bit-per-cell lizard as 577. The wider method is described in [Deep Differentiable Logic Gate Networks](https://arxiv.org/abs/2210.08277). We found no Amiga version, which does not prove there is none.

## What transfers from the sister projects

| Lesson | Ports? | Here |
| --- | --- | --- |
| Integer reference, per-row scales, exact rounding | Yes | The 68000 has 16-bit registers and a multiply, so the kernels are new |
| Parity steps T0 to T3 and keeping the first differing element | Yes | Same names |
| Request lifecycle and single in-flight job | Yes | Assembly macros for the 68000 |
| Model card, hashes, rights fields | Yes | One package file on disk |
| Grouped ternary lookup | Idea only | 162 byte tables and seven rows in data registers |
| Quarter-square tables and the picture-chip multiplier | No | Different hardware |
| Bank switching and code placement per bank | No | One flat address space |
| Big tables in ROM | No | Everything loads into RAM from an 880 KB disk |
| Battery saves | No | A save is a disk write and can fail or find a protected disk |

See the Tokens4NES [math notes](https://github.com/pueo-labs/Tokens4NES/blob/main/docs/math.md), [kit guide](https://github.com/pueo-labs/Tokens4NES/blob/main/docs/kit-guide.md) and [release policy](https://github.com/pueo-labs/Tokens4NES/blob/main/docs/homebrew-release-policy.md), and the SNES [architecture experiments](https://github.com/pueo-labs/tokens4snes/blob/main/docs/models/arch-experiments.md).
