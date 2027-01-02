# Roadmap

This file orders the work that [#1](https://github.com/pueo-labs/tokens4amiga/issues/1) already commits to. Issue #1 remains the full scope. Arithmetic is in the [hardware budget](docs/hardware-budget.md), architecture choices in the [model plan](docs/model-plan.md), and outside work in [prior art](docs/prior-art.md).

## Where the repository is today

**2027-01-02:** one finished disk exists. `patternb build` writes a bootable Pattern B floppy with its own boot block, a color tracker, four Paula voices, original sounds, mouse and keyboard, saves that survive a power cut, and the Keeper, a helper made of written rules. It covers M0 and M1 in an emulator with an open system ROM, and the rule half of M5 except the listening test. It has not run on hardware and has no model. The table below is about the five earlier Shell programs.

Five position-independent 68000 Shell programs exist: Pattern B, Weather Band, Harbor Survey, Low Water and After Hours. An interpreter on the host runs their instructions with simulated library calls and compares them with Rust.

| Shown by the current tests | Not shown |
| --- | --- |
| Instruction-level logic matches Rust, including cancel, undo, stale results and injected I/O faults | Any program starting under an operating system |
| Planted faults are rejected | Any write to a real custom chip register. The OCS, Copper and Paula "shadow" is a 32 to 48 byte block of RAM |
| Hunk sizes and static Chip RAM sums | Free memory on a booted machine. The 131,072 byte OS reserve is an assumption |
| Pattern B finds the fewest bit flips on 100 frozen repair cases | Pixels, sound, sample data, a disk image or a cycle count |
| Small integer scorers match between Rust and the 68000 | A trained model, a tokenizer or a generated token |

The look-back scorer (18 hand-set values), producer scorer (15) and forecast scorer (16 weights and 4 biases) are authored rules in integer form. They are useful fixtures for bounded work and are not inference.

## Rules for every milestone

- The reference profile is a PAL OCS A500, 68000, 512 KiB Chip RAM and no expansion. Results on 512K+512K are reported as a separate profile.
- Each receipt names its evidence level: host arithmetic, CPU replay, system emulator or physical machine. One level never stands in for the next.
- Each check must reject a named bad input. A check that has never failed is unfinished.
- The system tests use AROS or media the tester already owns. Kickstart and Workbench are never stored here, in CI or in a release.
- Parity has four steps, as in [Tokens4NES](https://github.com/pueo-labs/Tokens4NES): T0 kernel, T1 layer, T2 token, T3 fidelity of the integer reference to the float model. A speed figure always carries its step.

## Milestones

| | Milestone | Exit evidence | Must fail on | Training |
| --- | --- | --- | --- | --- |
| M0 | Real boot | Pattern B runs under a cycle-driven emulator from a documented legal boot, with a transcript, screenshot and free-memory reading. A disk image made by our Rust tool starts it from cold | A disk with one wrong bootblock checksum byte; a Hunk with a changed panel digit | No |
| M1 | Playable Pattern B, no model | Color tracker, four audible original samples, A/B on the next downbeat, edit, undo, cancel, commit. Screenshot and WAV receipts | A build with one Paula channel masked; a build that swaps patterns mid-bar | No |
| M2 | Kernel bench | Multiply, table, bit-plane and ternary kernels exact against Rust, with measured cycles at four display and audio loads | One flipped weight bit; a timer reading outside the calibrated loop's tolerance | No |
| M3 | First exact token | stories260K produces the reference token on the target. First differing layer and element are kept on failure | A changed weight, tokenizer entry or scale | No, existing weights |
| M4 | Standalone prompt bench | Typed prompt, streaming, cancel, model card, two sequential prompts, context limit, memory high-water | A result from a cancelled request; a prompt one token over the limit | No |
| M5 | First game with bridges | Pattern B Ghost Mode proposes rows into the scratch slot while music plays. The proposal comes from the best of four rule baselines, rated by listeners on held-out pattern pairs, and is labeled as a rule | A proposal that edits a locked cell or slot A; an audible underrun | No |
| M6 | Model maker | A Rust tool sizes, exports and verifies a model package for a stated memory reserve. A maker swaps models without editing assembly | A package that does not fit; a package with the wrong tokenizer hash | No |
| M7 | Music, pictures and speech | After Hours plays its set through Paula; Low Water and Harbor show their cards on screen; an original formant voice speaks a name the player typed | Silence, a wrong channel, a swapped card or a missing caption | No |
| M8 | Second game | Weather Band plays from boot to an ending, and every fact in a bulletin comes from game state | A bulletin that contradicts the forecast; a strategy that always holds every boat and wins | No |
| M9 | Physical A500 | Cold start, play, type, cancel and reset on a named board revision, with video, audio and a serial or on-screen receipt | A run with a different disk hash | No |

M0 comes first. M1 and M2 can then run side by side. M3 needs M2's chosen kernel. M5 needs M1 and the runtime interface. The first M9 attempt should follow M1 rather than wait for a model, because display, sound and disk errors are cheaper to find early.

## Boot decision

Two routes run in M0, since published experience conflicts ([prior art](docs/prior-art.md#legal-boot)).

1. **Shell route.** The current Hunks start from AmigaDOS. This keeps them as they are and costs whatever the system keeps resident.
2. **Bootblock route.** A 1,024 byte bootblock loads one image through the ROM's disk device and then takes over the machine. One published game reports doing this on 512 KiB with the AROS replacement ROM and on a real A500.

If the Shell route cannot start on 512 KiB under AROS, it moves to the 512K+512K profile and the bootblock route carries the stock claim.

## Custom model work

Custom model work is one separate open item, described by its limits and interface. Where a milestone mentions a trained model, its exit is reached with the best rules or authored version, and a model may take the slot later if it wins on held-out cases. Interfaces, packers, baselines and scoring do not wait.

## Outside this roadmap

Accelerators, AGA and FPU builds as the headline result; cloud inference; a bundled Kickstart; a borrowed music engine; public binary releases without a review of every included asset. A 68060 result would be a separate profile.
