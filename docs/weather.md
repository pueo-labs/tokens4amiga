# Weather Band After Midnight: Compact OCS Illustration, Audio, and Forecast Study

Optional companion experiment for [issue 7](https://github.com/pueo-labs/tokens4amiga/issues/7). Pattern B remains the primary playable milestone and stays untouched.

## Verification tier and honest limits

- **Verified locally now:** static stock PAL OCS A500 Chip RAM and DMA contention analysis in pure Rust stdlib ([src/weather.rs](../src/weather.rs)), position-independent Motorola 68000 assembly ([asm/weather.s](../asm/weather.s)) linked at two bases (`$4000` and `$34000`), packed Hunk budget validation via `a500 inspect`, and bit-for-bit `m68000 0.2.3` CPU replay parity ([replay/src/weather.rs](../replay/src/weather.rs)) including three planted-fault negative controls.
- **Not claimed yet:** no WinUAE display capture, no live Paula audio playback or underrun measurement, no floppy disk boot with Kickstart/Workbench media, and no physical A500 hardware pass. No proprietary system ROMs or borrowed assets are included.

## Target profile and assembled Hunk receipts

Baseline machine: stock PAL OCS Amiga 500, Motorola 68000, `524,288` bytes (`512 KiB`) Chip RAM, `0` Fast RAM, `320 x 256` low-resolution PAL active display (`312` total scanlines at `50 Hz`, `227` color clocks / DMA slots per scanline, `70,824` DMA slots per frame, `35,256` CPU-eligible even slots per frame).

| Artifact | Link bases compared | Raw 68000 `.text` | Packed Hunk file | RELOC32 | Stack frame + saved regs | Status |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `target/PatternB` (unchanged) | `$0`, `$10000` | `1,456 B` | `1,492 B` | `0` | `300 B + 44 B` | Intact, green |
| `target/WeatherBand` (companion) | `$4000`, `$34000` | `2,068 B` | `2,104 B` | `0` | `216 B + 44 B` | Position-independent, green |

Build tools recorded on receipt: `rustc 1.99.1 (58cf8f9c3 2026-10-13)`, `GNU assembler (GNU Binutils for Debian) 2.44`, `m68000 0.2.3` (replay crate only; root `a500` crate stays 100% Rust stdlib).

## Chip RAM breakdown at equal timing, audio, and visual asset budgets

Every mode holds the exact same OS/loader reserve (`131,072 B`), 4-channel Paula audio loop buffers (`16,384 B`: rain `6 KiB`, surf `4 KiB`, foghorn `4 KiB`, lamp/radio chime `2 KiB`), visual asset budget (`16,384 B`), forecast model/state (`1,024 B`), stack (`4,096 B`), disk/working buffers (`8,192 B`), and assembled `WeatherBand` code Hunk (`2,068 B`). All totals are checked against `524,288 B` via `a500::inspect` and `Usage::remaining`.

| Line item (bytes) | Static / prepacked (`STAT`, 4 bpl) | 1-PF dirty-rect + Copper (`DIRT`, 4 bpl) | Dual-playfield parallax (`DUAL`, 3+3 bpl) |
| --- | ---: | ---: | ---: |
| OS / loader / bookkeeping reserve | `131,072` | `131,072` | `131,072` |
| Assembled `WeatherBand` code Hunk | `2,068` | `2,068` | `2,068` |
| Visible display bitplanes (`320 x 256`) | `40,960` | `40,960` | `61,440` |
| Fine horizontal scroll fetch padding (`BPLCON1`) | `0` | `0` | `1,536` |
| Copper list in Chip RAM | `128` | `512` | `512` |
| Paula 4-channel audio sample buffers | `16,384` | `16,384` | `16,384` |
| Visual asset storage (equal budget) | `16,384` | `16,384` | `16,384` |
| Integer forecast weights + state | `1,024` | `1,024` | `1,024` |
| 68000 user stack | `4,096` | `4,096` | `4,096` |
| Disk / working scratch buffers | `8,192` | `8,192` | `8,192` |
| **Total Chip RAM allocated** | **`220,308`** | **`220,692`** | **`242,708`** |
| **Unassigned Chip RAM headroom** | **`303,980`** | **`303,596`** | **`281,580`** |
| Delta vs `DIRT` | `-384 B` | baseline | `+22,016 B` |

## Equal-budget visual and OCS DMA contention comparison

Worst visible scene with all 4 Paula audio channels active (`4` odd slots/line), refresh DMA (`4` odd slots/line), `0` sprites, and `BLTPRI=0`:

| Metric | `STAT` (4 bpl, 1 PF) | `DIRT` (4 bpl, 1 PF + Copper) | `DUAL` (3+3 bpl, fine scroll) |
| --- | --- | --- | --- |
| Palette layout | `16` shared colors | `16` shared colors + Copper sky/lamp splits | `7` FG + transparent, `7` BG + backdrop (palette split, not free alpha blending) |
| What fits in `16,384 B` visual assets | `2` independent `128x128` 4-bpl inset frames (`0` full `320x256` extra frames fit) | `8` changing-region `64x48` 4-bpl cels (`12,288 B`) + `4,096 B` shared rock/fog blocks | `8,192 B` PF1 fixed lighthouse strips + `8,192 B` PF2 scrolling fog/rain silhouettes |
| Fetch groups per active scanline | `20` | `20` | `21` (earlier `DDFSTRT` + modulo `-2` for fine scroll) |
| Bitplane even-slot 68000 CPU stalls | `0 / line` (`0 / frame`) | `0 / line` (`0 / frame`) | `42 / line` (`10,752 / frame` from planes 5 and 6) |
| Worst-case Blitter load (`A+B+C->D`) | `0` slots/frame steady-state | `3,072` slots/frame (`768` words, fits VBlank) | `768` slots/frame (`192` words, fits VBlank) |
| Total Chip-RAM DMA bus utilization | `32.4%` (`23,008 / 70,824`) | `37.0%` (`26,240 / 70,824`) | `50.4%` (`35,712 / 70,824`) |
| 68000 free even slots / frame | `35,224 / 35,256` (`99.9%`) | `33,528 / 35,256` (`95.0%`) | `23,928 / 35,256` (`67.8%`) |

### Tradeoff takeaway and stop condition

- **Default recommendation:** keep `DIRT` (1-playfield 4-bitplane dirty-rectangle + Copper sky/lamp gradient) as the default OCS weather illustration route. It adds only `+384 B` over `STAT`, keeps the full `16`-color palette and text contrast, fits `8` animation cels plus shared blocks inside the same `16,384 B` asset budget, introduces `0` CPU-blocking bitplane DMA cycles, fits its worst-case `3,072`-slot masked blit inside PAL VBlank (`12,264` free VBlank slots), and retains `95.0%` of 68000 Chip-RAM bus slots.
- **Dual-playfield tradeoff (`DUAL`):** low-res `3+3` dual-playfield parallax costs `+22,016 B` extra Chip RAM (`+20,480 B` for planes 5 and 6 plus `+1,536 B` for 3-plane fine horizontal scroll padding), splits the palette to `7+7` colors plus transparent (requiring careful text-contrast reservation and authored ordered texture rather than free alpha blending), and steals `10,752` even CPU cycles per frame, cutting 68000 Chip-RAM headroom by `9,600` slots/frame (`-28.6%` relative to `DIRT`).
- **Stop condition:** do not promote `DUAL` over `DIRT` unless a future WinUAE and stock A500 capture proves the parallax depth improves visual clarity without Paula underruns or input/cancel lag under active 68000 forecast steps. Revert to `STAT` if live hardware testing shows even `DIRT` hurts legibility or interactivity.

## Deterministic 68000 forecast kernel and interactive controls

`asm/weather.s` runs entirely in native 68000 integer arithmetic (`muls.w`, `add.w`, signed 16-bit accumulators, zero floating point) and writes a 40-byte OCS hardware shadow block (cel/blitter descriptor, 8-word `$0RGB` Copper color table, 4-channel Paula period/volume table) into its Chip-RAM working frame on every redraw.

| Key | Action |
| --- | --- |
| `M` | Cycle OCS visual mode (`STAT`, `DIRT`, `DUAL`) |
| `A` | Advance lighthouse animation frame (`0..7`), updating cel, Copper lamp beam, and Paula chime without disturbing forecast state |
| `P` | Toggle Paula 4-channel audio mute/active in the OCS shadow register table |
| `T` | Cycle 8 authored coastal weather presets (`P/W/V/T`); immediately invalidates any pending or ready forecast draft |
| `1`-`4` | Increment authorized fact (`1` pressure, `2` wind, `3` visibility, `4` tide) mod 16; invalidates pending draft |
| `E` | Increment forecast seed nibble (`0..15`); invalidates pending draft |
| `F` / `S` | Start or advance one bounded integer forecast step (`0..4`; yields between steps so input stays responsive) |
| `R` | Run remaining bounded steps to completion (`STEP 4/4`) |
| `X` / `B` | One-key skip/cancel: clears pending/ready draft with zero stale leak on subsequent `C` |
| `C` | Commit ready (`4/4`) draft into active bulletin and derive authorized advisory mask (`LAMP`, `HORN`, `PORT SHUT`) |
| `Q` | Return cleanly to the AmigaDOS Shell |

### Planted-fault negative controls verified on `m68000 0.2.3`

`replay/src/weather.rs` verifies three explicit negative controls alongside positive bit-for-bit parity:

1. **Stale draft leak on cancel:** patches the assembled `WeatherBand` 68000 machine code in memory to replace `bsr.w clear_draft` in `cmd_cancel` with `nop; nop` (`$4E71 $4E71`), runs `R, X, C` on `m68000 0.2.3`, and asserts the verifier catches the leaked commit.
2. **Stale forecast on weather change:** patches `bsr.w clear_draft` in `cmd_preset` with `nop; nop`, runs `R, T, C` on `m68000 0.2.3`, and asserts the verifier catches committing a forecast built from superseded weather facts.
3. **Chip RAM over-budget rejection:** checks an over-budget Chip RAM allocation against the packed `WeatherBand` Hunk and asserts `Err("over 512 KiB Chip RAM budget")`.

## Reproduce locally

~~~sh
cargo fmt --check
cargo clippy --all-targets --frozen -- -D warnings
cargo test --frozen
cargo fmt --manifest-path replay/Cargo.toml --check
cargo clippy --manifest-path replay/Cargo.toml --frozen --all-targets -- -D warnings
sh assemble.sh
sh verify.sh
~~~

To print only the stock PAL OCS A500 budget and DMA comparison report (static baseline or against an assembled Hunk):

~~~sh
cargo run --frozen -- weather
cargo run --frozen -- weather target/WeatherBand
~~~
