# Tokens4Amiga

**New work for the Amiga 500, made with everything we know now.**

In 1987 this machine turned people into artists. It had its own paint programs, its own musicians and a whole culture built on showing what it should not have been able to do. The chips have not changed since. What we can do with them has.

We can test thousands of versions of a routine, watch every cycle of the blitter, and spend hours of modern computing on a picture that appears in an instant. And we are building something few imagined for a 7 MHz computer: small agents with goals, tools and memories, running right there beside the music.

We want you to say "wow, I had no idea it could do that", and then to keep it in the drive because you love it. Apps, games, instruments and the tools to make your own, in 68000 assembly, for a stock machine with 512 KiB and a floppy drive.

**Where it is today.** One finished disk and five small experiments. Pattern B boots a stock A500 from its own floppy in an emulator, with sound, mouse, keyboard and saves. Nobody has run it on hardware or judged its sound by ear yet. Next steps are on the [roadmap](ROADMAP.md). Background: [design guide](docs/design-guide.md), [hardware budget](docs/hardware-budget.md), [model plan](docs/model-plan.md) and [prior art](docs/prior-art.md). The scorers in the small companion programs use hand-set values. They are authored rules, not trained models.

This is independent homebrew, not affiliated with or endorsed by the hardware makers.

## Pattern B

![The title: a harbor city at dusk between two banks, with the water moving to the music.](docs/showcase/patternb-title.png)

Everybody has a pattern A. Eight bars that are good, and then nothing. Pattern B is a music desk for the moment after that. You write a pattern, and a helper called the Keeper drafts the one that leads on from it. On screen it is a bridge, and it goes up span by span while the Keeper explains what it is doing and why. Keep it and it stays. Let it go and it is gone.

| | |
| --- | --- |
| ![The desk, with four voices in four colors](docs/showcase/patternb-desk.png) | ![A draft from the Keeper, with its reasons](docs/showcase/patternb-draft.png) |

### Why it belongs on this machine

This is the computer that gave four voices to everybody. The water on screen is not a loop of pictures: it is the loudness of the four voices as the replayer sends it to Paula, rolling toward you line by line. Mute the bass and the water calms. The sky is a new color on nearly every line, drawn by the Copper for free. And it is all one floppy, for 512 KiB and nothing else.

The Keeper is an agent made of written rules in 68000 code. It looks at your song, picks an idea that suits it, checks its own draft and says what it did in words you can hold against the notes. There is no model on the disk. It never touches what you wrote unless you say so.

### Play it

~~~sh
cargo run --release --bin patternb build    # target/patternb/PatternB.adf
~~~

Put the disk in an A500 emulator and start from it. See [how to put it on a real A500](docs/real-hardware.md).

1. SPACE at the title opens the desk. Z to M and Q to P are a piano. SPACE plays and stops.
2. Write a few notes, then press F3 and Return. The Keeper reads them and builds.
3. Keep the draft, change a note, lock a voice, ask for another take, or call an old one back.
4. CTRL S saves to the floppy. The title offers your last song first.
5. HELP has the rest on three pages. F4 twice shapes a sound.

Your songs are yours. `patternb export DISK.ADF 1 SONG.MOD` writes the song on shelf 1 as a ProTracker module that other players can open.

### What is measured, and what is not

~~~sh
cargo run --release --bin patternb verify   # plays it in the PUAE core and judges the result
~~~

- Every sentence the Keeper says is compared with the written notes by separate code, over 2,100 random songs.
- Power is cut at many moments during a save. The old song or the new one is always there, whole.
- An exported song opened and played through in libopenmpt and ModPlug. The same notes, volumes and starts were checked against the machine by a player written for the test.
- Whether the music is good has not been measured. The Keeper ranks ideas by rules about chords, range and variety.
- It has not run on a real Amiga. Verify needs an emulator core, so CI builds and inspects the disk and does not play it.

On a busy machine, `PATTERNB_JOBS=1` runs one emulator at a time. The [design notes](docs/design.md) hold the budget and the rules.

## Build the first Pattern B editor

Use a POSIX shell, Rust with rustfmt and Clippy, GNU binutils for the 68000 (Ubuntu package binutils-m68k-linux-gnu), cmp and sha256sum. Start at the repository root. No system media is needed for the CPU replay.

~~~sh
cargo fetch --locked --manifest-path replay/Cargo.toml
# Offline after acquisition
sh assemble.sh
sh verify.sh
cargo fmt --manifest-path replay/Cargo.toml --check
cargo clippy --manifest-path replay/Cargo.toml --all-targets --frozen -- -D warnings
~~~

The first script assembles [pattern.s](asm/pattern.s) for the original 68000, links at two addresses and compares the raw text. The second script wraps the code with the Rust packer, inspects the resulting target/PatternB file, prints its digest and runs the [CPU replay](replay/src/main.rs). No binary is published.

### Edit without touching the active pattern

Use one character and Return per command. Each digit on screen represents one row. Lanes 1, 2, 3 and 4 have bit values 1, 2, 4 and 8. For example, 5 enables lanes 1 and 3. There are no samples or note data yet.

| Keys in order | What to look for |
| --- | --- |
| N, 1, +, 4 | N copies active A into scratch B. The display reads A 00000000 and B 18000000. |
| V, C | View A. The commit request has no effect here. |
| V, U | Back in B, undo the last edit. B reads 10000000. |
| X, C | Cancel the draft. A stale commit does nothing. |
| N, 2, C | Only an explicit C while viewing B replaces A. The row cursor stayed on row 2, so A reads 02000000. |
| Q | Return to the Shell. No pattern is persisted. |

The row cursor wraps with + and -. A new draft cannot overwrite an existing one. To modify the starter, change the help text in the assembly file and rerun both scripts. The mask and state checks should still pass.

### Preview a minimum-change repair

While viewing B, use 5 through 8 to lock or unlock the current values of lanes 1 through 4, including zeroes. Locked cells resist manual toggles too. F, G, H and I toggle the corresponding OFF bits for this row. OFF restricts only the proposed repair. Changing a constraint clears undo. Committing or discarding the draft clears both masks.

Press R to find the fewest bit flips that leave one or two active lanes per row and at most two bit differences between consecutive rows. These rules apply only to repair. The [68000 search](asm/repair.inc) keeps the cheapest path ending at each of 16 masks. Ties favor the lower final mask, then the lower preceding mask, continuing backward. This is deterministic editing without a model.

| From a fresh launch | Result |
| --- | --- |
| N, R | XOR 11111111 shows exactly which cells would flip. Both patterns remain blank. |
| K, U | K applies all eight flips to B. U undoes them together. |
| 1, 5, F, R | Lane 1 is locked on and forbidden. The panel shows ! 1 for the earliest impossible row. A and B stay unchanged. |
| F, R, K, C | Allow lane 1 again, preview, accept into B and explicitly commit A as 11111111. |

C is ignored while a preview or conflict is visible. U dismisses it without consuming the previous undo. Editing or switching views invalidates a preview, so K cannot apply stale changes. X still discards the whole draft.

### Repair experiment

[The frozen cases](tests/fixtures/cases.rs) cover 100 drafts with per-row constraints. [Host tests](tests/repair.rs) enumerate all 65,536 four-row patterns for each prefix to check the Rust optimum, tie order and earliest impossible row. Both CPU loads agree with Rust on the full eight rows. Of 52 solvable cases, nearest-row greedy editing got stuck on five and used extra changes on another 16. All 48 impossible cases reported a conflict.

For each solvable case the replay also enters the same optimum manually, scanning forward from row 1 with + and one command per bit flip. The median was 12.5 commands versus two for R and K. Even excluding movement the median was six flips. Both paths exclude shared setup and final C. These counts measure scripted input, leaving player experience and latency open.

### What was executed

The local build used Rust 1.99.1 and m68k GNU binutils 2.34. Both links produced identical 1,456-byte text. The Hunk grew from 840 to 1,492 bytes, including 36 bytes of framing and no relocation records. The 652-byte code increase is separate from the 204 additional bytes of working RAM. Stack locals grew from 96 to 300 bytes, adding 32 cost bytes, 128 predecessors, 16 constraint bytes, eight XOR masks, four bytes for status and alignment, and 16 for the longer panel. Undo reuses the existing buffer. Saved registers take 44 bytes and two nested calls add eight bytes in the replay. An actual library implementation will have its own costs.

The standalone replay crate adds m68000 0.2.3 (MPL-2.0, default features, no transitive crates) to execute instructions without an installed Amiga OS. A std-only state test would miss calling convention, branch and address errors. The main packer and inspector use Rust std alone. Neither Rust nor the emulator enters the Hunk.

- **CPU evidence.** The replay loads the Hunk code at $4000 and $34000 in 512 KiB of synthetic RAM. It simulates only the Exec OpenLibrary and CloseLibrary calls and DOS Input, Output, Read and Write. The 68000 code owns command parsing, all state changes and panel formatting. The Rust reference compares panels after each command, including every editable cell, invalid lines, cancellation and undo. Additional checks cover EOF, short writes, failed input and library cleanup. Each replay has a fixed instruction limit.
- **Manual verification still needed.** With your own authorized system media, start a PAL OCS A500 profile with 512 KiB Chip RAM and no expansion in [WinUAE](https://www.winuae.net/). Mount the local build directory as a readable volume, make sure PatternB is executable, then run it from an AmigaDOS Shell. Repeat the table above. Record OS and emulator versions, loader costs and the transcript. This is a CLI program without a Workbench startup handler.
- **Packing boundary.** The pack command accepts a nonempty, even-length flat code file up to 512 KiB with its entry first. It pads the last longword and writes a single HUNK_CODE to stdout. Only use trusted, position-independent inputs. The two-base check is a regression check, not proof of arbitrary code safety. Never run the test harness on an untrusted executable.

## Preflight a disk-loaded build

The initial profile is a PAL OCS A500 with a 68000 and 524,288 bytes of Chip RAM. Install Rust with rustfmt and Clippy. The inspector uses the standard library only. Tests need no emulator, system media or network.

~~~sh
cargo fmt --check
cargo clippy --frozen --all-targets -- -D warnings
cargo test --frozen
cargo run --frozen -- inspect path/to/stripped-program 131072
~~~

The last argument is a required decimal reserve in bytes. Replace the illustrative 131072 with your measured or explicitly estimated total for costs outside the executable allocations. Include the OS, loader, per-segment bookkeeping, stack, live display and audio buffers, samples, weights and scratch only where those are allocated separately. Keep the breakdown with your run. Avoid counting a buffer twice if already in BSS.

The report charges each segment its full header allocation, including padding and zero fill. All memory comes from Chip RAM here. The Chip-only figure is a subset of those allocations. The synthetic fixture in tests/layout.rs occupies 96 file bytes and allocates 8 code, 16 data and 8,192 BSS bytes. With that sample reserve, 385,000 bytes remain unassigned. Increasing the reserve to 524288 must fail. This is a static budget calculation. Fragmentation, actual high-water marks and DMA contention still need a loaded run.

### Input and limits

Use a stripped [Amiga Hunk load file](https://amiga-dev.wikidot.com/file-format%3Ahunk), not an object or disk image. This first reader accepts a single HUNK_HEADER with no resident libraries and 1 to 1,024 contiguous segments starting at zero. The first segment must contain code. Supported records are CODE, DATA, BSS, long RELOC32 groups on initialized bytes, and END. Use default or Chip memory flags in the allocation table. Fast RAM, extended flags, overlays, debug and symbol records are outside this profile.

The tool reads at most 1 MiB plus one byte, validates record lengths and relocation targets and offsets, and never applies relocations or executes input. Malformed or unsupported layouts and budgets over 512 KiB return nonzero. Passing does not establish executable safety or compatibility.

Next for [issue 1](https://github.com/pueo-labs/tokens4amiga/issues/1) are measuring a disk boot with user-supplied media, and recording live editor and Paula costs before sizing the integer bench.

## Why this machine

The A500 deserves a music tool that sounds and looks like an Amiga: colorful tracker channels, original samples, a moving playhead, and a quick way to hear what an edit changes.

**First playable experiment:** **Pattern B.** On a stock A500, audition and edit a short bridge between two original tracker patterns. The model proposes a few rows in a scratch slot; one-key A/B lets you hear what changed, and the source patterns stay intact until you commit. [First-slice plan](https://github.com/pueo-labs/tokens4amiga/issues/1). Optional companion experiments: After Hours Mixdown ([autonomous 4-channel Paula club set, 3-mode producer comparison, and stock vs expansion budget](docs/mixdown.md), [issue 3](https://github.com/pueo-labs/tokens4amiga/issues/3)), Low Water Amiga Chapter 1 ([4-history illustrated journal, Paula motif shadow, bounded 68000 look-back, and stock vs expansion budget](docs/lowwater.md), [issue 4](https://github.com/pueo-labs/tokens4amiga/issues/4)), Weather Band After Midnight ([OCS weather budget, 68000 companion, and DMA study](docs/weather.md), [issue 7](https://github.com/pueo-labs/tokens4amiga/issues/7)), Low Water Amiga Harbor Survey ([baked-camera 8-view budget, 68000 companion, and static-control study](docs/harbor.md), [issue 6](https://github.com/pueo-labs/tokens4amiga/issues/6)), and an exploratory **host showcase** PAL OCS monitor diorama around the Weather Band radio-dial frame ([Native](docs/showcase/native.svg) | [Left](docs/showcase/left.svg) | [Fixed](docs/showcase/fixed.svg) | [Right](docs/showcase/right.svg), [docs/showcase.md](docs/showcase.md), [issue 5](https://github.com/pueo-labs/tokens4amiga/issues/5); host showcase only, no WinUAE or hardware pass claimed).

**Baseline:** Start on a stated stock A500/68000/512 KiB configuration. Choose a disk-loaded executable first; account for OS/loader overhead if applicable, frame buffers, audio, stack and loaded weights. Keep RAM expansions, accelerators and later chipset profiles separate.

## Same promises across the family

- Target code, game framework, math kernels, and in-game agent harness in native assembly. Host-side model inspection, packing, integer reference, build and eval tools in Rust. Standard assemblers/linkers and emulators are tools, not runtime dependencies. No required Python, cloud inference, or cross-repo toolkit.
- A small, documented open-weight model on the target itself. Host arithmetic is a reference, not a hidden inference path. Record checkpoint/tokenizer rights, identity and hashes, quantization and packed sizes. A hardcoded or authored fallback is useful but never labeled inference.
- One example people can play, inspect, and build from source. Include a repeatable starter recipe and exact steps for an emulator replay before advertising the kit as usable.
- The game owns state, saves, and allowed actions. The on-target harness gives the model only relevant state, validates output, applies a fixed budget, and supports cancel and a truthful fallback. Model output never directly edits game state.
- Keep builds reproducible offline after explicit asset/tool acquisition. Record tool versions on receipts; test newer supported versions before adopting them. No proprietary firmware, commercial games, or borrowed art/audio in the repository. Audit weights, boot/header requirements, branding and assets before any public binary release.
- Keep separate receipts for host math, target math, visible gameplay, and physical hardware. Show measured input latency, memory and inference timing beside the exact build used. A synthetic kernel fixture is not a completed model, and an emulator pass is not a hardware pass.

## This platform’s Rust tools

Rust packs a position-independent Hunk, inspects its memory budget and checks a CPU replay. A disk image with owned assets and a full-system replay remain planned. Verify the emulator and boot configuration with user-supplied system media. Never bundle Kickstart or Workbench.

## Build order

The detailed milestones and their exit checks are in [ROADMAP.md](ROADMAP.md).

1. Measure the platform’s real memory and timing envelope; boot a visible original screen and play one fully authored interaction, including cancel.
2. Match the Rust reference on the target assembly kernels, verify packed weights, and generate one exact token from a real small checkpoint. A corrupted-weight or wrong-output fixture must fail.
3. Add the scoped agent interaction. Cold boot on a documented emulator configuration with legal system inputs, visible Pattern B editor and one exact reference-matching local token. Measure chip-memory high-water and audible underruns with audio and rendering active; test stock hardware separately.
4. Document a fresh checkout, first playable replay, and one modification from the starter. Publish a short capture, honest limits, and how to reproduce it. Real hardware and public ROM distribution are separate gates.

References: [Commodore A500 service manual](https://amiga.net.au/files/Tech_Amiga/Commodore_Amiga_500_Technical_Manual.pdf) and [WinUAE](https://www.winuae.net/).

## License and material scope

Copyright (c) 2027 Nick Seal (Pueo Labs project).

From this revision, the original assembly, Rust implementation, build/test source, and original written documentation owned by Nick Seal are available under the [Apache License 2.0](LICENSE). This grants no new rights in third-party material and does not withdraw any prior grant or change previous releases.

Generated or imported assets, model weights and checkpoints, tokenizers, fixture data, fonts, graphics and music (including material embedded in source) are outside this new grant unless their rights are separately established. Existing upstream rights, license terms, and attribution continue to apply. Cargo license metadata identifies the original package code; publication, asset redistribution and binary release remain separate review gates.

The generated SVG views in `docs/showcase/`, fixture data, tracker patterns and audio assets are not newly licensed as assets by this change. GNU binutils, WinUAE, the `m68000` replay dependency (MPL-2.0 as documented above), and Kickstart/Workbench media remain separate.

Amiga and related platform names describe compatibility only. No endorsement or trademark permission is implied.
