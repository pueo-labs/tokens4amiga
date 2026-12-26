# Tokens4Amiga

68000 assembly language model and agent experiments for Amiga, with a Rust host toolkit.

**Status: Rust host memory inspector.** No native executable, model, benchmark, or physical hardware pass is claimed. This is independent homebrew, not affiliated with or endorsed by the hardware makers. Platform names describe compatibility.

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

Next for [issue 1](https://github.com/pueo-labs/tokens4amiga/issues/1) are checking the estimate against a real linker map, measuring a disk boot with user-supplied media, and recording live editor and Paula costs before sizing the integer bench.

## Why this machine

The A500 deserves a music tool that sounds and looks like an Amiga: colorful tracker channels, original samples, a moving playhead, and a quick way to hear what an edit changes.

**First playable experiment:** **Pattern B.** On a stock A500, audition and edit a short bridge between two original tracker patterns. The model proposes a few rows in a scratch slot; one-key A/B lets you hear what changed, and the source patterns stay intact until you commit. [First-slice plan](https://github.com/pueo-labs/tokens4amiga/issues/1). Weather Band After Midnight is a later idea.

**Baseline:** Start on a stated stock A500/68000/512 KiB configuration. Choose a disk-loaded executable first; account for OS/loader overhead if applicable, frame buffers, audio, stack and loaded weights. Keep RAM expansions, accelerators and later chipset profiles separate.

## Same promises across the family

- Target code, game framework, math kernels, and in-game agent harness in native assembly. Host-side model inspection, packing, integer reference, build and eval tools in Rust. Standard assemblers/linkers and emulators are tools, not runtime dependencies. No required Python, cloud inference, or cross-repo toolkit.
- A small, documented open-weight model on the target itself. Host arithmetic is a reference, not a hidden inference path. Record checkpoint/tokenizer rights, identity and hashes, quantization and packed sizes. A hardcoded or authored fallback is useful but never labeled inference.
- One example people can play, inspect, and build from source. Include a repeatable starter recipe and exact steps for an emulator replay before advertising the kit as usable.
- The game owns state, saves, and allowed actions. The on-target harness gives the model only relevant state, validates output, applies a fixed budget, and supports cancel and a truthful fallback. Model output never directly edits game state.
- Keep builds reproducible offline after explicit asset/tool acquisition. Record tool versions on receipts; test newer supported versions before adopting them. No proprietary firmware, commercial games, or borrowed art/audio in the repository. Audit weights, boot/header requirements, branding and assets before any public binary release.
- Keep separate receipts for host math, target math, visible gameplay, and physical hardware. Show measured input latency, memory and inference timing beside the exact build used. A synthetic kernel fixture is not a completed model, and an emulator pass is not a hardware pass.

## This platform’s Rust tools

Rust inspects the executable memory budget. Planned tools pack a disk image with owned assets and run emulator replays. Choose a 68000 assembler and UAE-family emulator after verifying boot configuration and whether user-supplied system media is needed. Never bundle Kickstart or Workbench.

## Build order

1. Measure the platform’s real memory and timing envelope; boot a visible original screen and play one fully authored interaction, including cancel.
2. Match the Rust reference on the target assembly kernels, verify packed weights, and generate one exact token from a real small checkpoint. A corrupted-weight or wrong-output fixture must fail.
3. Add the scoped agent interaction. Cold boot on a documented emulator configuration with legal system inputs, visible Pattern B editor and one exact reference-matching local token. Measure chip-memory high-water and audible underruns with audio and rendering active; test stock hardware separately.
4. Document a fresh checkout, first playable replay, and one modification from the starter. Publish a short capture, honest limits, and how to reproduce it. Real hardware and public ROM distribution are separate gates.

References: [Commodore A500 service manual](https://amiga.net.au/files/Tech_Amiga/Commodore_Amiga_500_Technical_Manual.pdf) and [WinUAE](https://www.winuae.net/).
