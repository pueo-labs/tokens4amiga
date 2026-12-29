# Low Water Amiga: Baked-Camera Harbor Survey Study

Optional companion experiment for [issue 6](https://github.com/pueo-labs/tokens4amiga/issues/6). Pattern B (`asm/pattern.s`) and Weather Band (`asm/weather.s`) remain untouched.

## Verification tier and honest limits

- **Verified locally now:** static stock PAL OCS A500 Chip RAM and Blitter budget comparison in pure Rust stdlib ([src/harbor.rs](../src/harbor.rs)), position-independent Motorola 68000 assembly ([asm/harbor.s](../asm/harbor.s)) linked at two bases (`$4000` and `$34000`), packed Hunk budget validation via `a500 inspect` and `a500 harbor`, and bit-for-bit `m68000 0.2.3` CPU replay parity ([replay/src/harbor.rs](../replay/src/harbor.rs)) including 5 I/O fault injections and 2 planted bytecode negative controls plus `RAW8` over-budget rejection.
- **Not claimed yet:** no WinUAE display capture, no live Paula audio playback, no human playtest comparing turnable vs fixed views, no floppy disk boot with Kickstart/Workbench media, and no physical A500 hardware pass. No proprietary system ROMs or borrowed assets are included.

## Target profile and assembled Hunk receipts

Baseline machine: stock PAL OCS Amiga 500, Motorola 68000, `524,288` bytes (`512 KiB`) Chip RAM, `0` Fast RAM, `320 x 256` low-resolution PAL active display (`4` bitplanes, `16` shared colors, no AGA or Fast RAM dependency).

| Artifact | Link bases compared | Raw 68000 `.text` | Packed Hunk file | RELOC32 | SHA-256 (Hunk) | Status |
| --- | --- | ---: | ---: | ---: | --- | --- |
| `target/PatternB` (unchanged) | `$0`, `$10000` | `1,456 B` | `1,492 B` | `0` | `83a41c7665e9...` | Intact, green |
| `target/WeatherBand` (unchanged) | `$4000`, `$34000` | `2,068 B` | `2,104 B` | `0` | `a79b1abc4666...` | Intact, green |
| `target/HarborSurvey` (companion) | `$4000`, `$34000` | `1,124 B` | `1,160 B` | `0` | `6aa8bac3334c...` | Position-independent, green |

Build tools recorded on receipt: `rustc 1.99.1`, `GNU assembler (GNU Binutils for Debian) 2.44`, `m68000 0.2.3` (replay crate only; root `a500` crate stays 100% Rust stdlib).

## Stock 512 KiB PAL OCS Chip RAM and Blitter comparison

Every mode holds the exact same stock PAL OCS reserves (`131,072 B` OS/loader/Shell, `40,960 B` 4-bitplane base display, `16,384 B` 4-channel Paula harbor foghorn/bell motif buffers, `1,024 B` Copper fog/horizon gradient list, `4,096 B` 68000 stack, `8,192 B` journal/disk I/O buffer, and `1,124 B` assembled `HarborSurvey` code Hunk). All totals are checked against `524,288 B` via `a500::inspect` and `Usage::remaining`.

| Mode | Scene asset layout | Scene assets | Viewport double-buffer | Blitter work / turn | Total Chip RAM | Unassigned headroom | Occluded slip clue reachable |
| --- | --- | ---: | ---: | ---: | ---: | ---: | --- |
| `BAKED` | `16` shared `16x16` 4-bpl blocks (`2,048 B`) + `8` view maps (`384 B`) | `2,432 B` | `12,288 B` | `1,536` slots (`48` block blits) | `217,572 B` | `306,716 B` | `true` |
| `WIRE` | `8` sparse precomputed wireframe views (`24` edges x `4 B` each) | `768 B` | `12,288 B` | `960` slots (`24` edge draws) | `215,908 B` | `308,380 B` | `true` |
| `FIXED` | Static control: `16` shared blocks + `1` fixed north view map | `2,096 B` | `0 B` | `0` slots | `204,948 B` | `319,340 B` | `false` |
| `RAW8` | Negative size comparator: `8` raw full `320x256` 4-bpl bitmaps | `327,680 B` | `40,960 B` | `20,480` slots | `571,492 B` | **OVER BUDGET (`+47,204 B`)** | `true` |

### Tradeoff takeaway and stop condition

- **Why shared planar blocks (`BAKED`) beat raw bitmaps (`RAW8`):** storing eight full `320x256` 4-bitplane bitmaps consumes `327,680 B` of Chip RAM by itself and overflows a stock 512 KiB A500 by `+47,204 B` once OS, base display, double buffer, and Paula audio buffers are counted. Composing eight `128x96` (`8x6` tile) harbor views from `16` shared 4-bitplane blocks cuts scene assets by `134.7x` (`2,432 B` vs `327,680 B`) and leaves `306,716 B` free in Chip RAM while keeping `48` block blits (`1,536` DMA slots) well inside a single PAL frame.
- **Why turnable views (`BAKED` or `WIRE`) beat the static control (`FIXED`):** `FIXED` saves `12,624 B` (no second viewport buffer, `0` turn blits), but locks the camera at angle `0` (`N`), where the harbor slip mooring line (`angle 3`, `SE`) is occluded by fog and pilings. Filing the harbor report (`G`) stays locked until the player turns to `SE` and inspects the slip clue.
- **Stop condition:** keep `BAKED` as the default harbor survey candidate over `WIRE` (which saves `1,664 B` and `576` Blitter slots but drops filled fog/beacon shading). Do not commit to baked rotation for the full game unless a later WinUAE / human trial confirms players use the turn smoothly, spot the occluded slip clue without confusion, and prefer it over a static hand-painted scene.

## Deterministic 68000 harbor survey state machine and controls

`asm/harbor.s` runs natively on the 68000 with zero relocations and writes a 32-byte OCS/Blitter/Paula hardware shadow record (`mode`, `angle`, distinct per-view map digest, visible clue bit, journal bitmask, journal count, report filed flag, visit count, Blitter copy count, Copper fog/beacon `$0RGB` palette entries, and 4-channel Paula period/volume entries) on every redraw.

| Key | Action |
| --- | --- |
| `A` / `L` | Turn camera 45 degrees counter-clockwise across the 8 compass bearings (`N`, `NE`, `E`, `SE`, `S`, `SW`, `W`, `NW`); ignored in `FIXED` mode |
| `D` / `R` | Turn camera 45 degrees clockwise; ignored in `FIXED` mode |
| `I` / `Space` | Inspect current view: logs `CLUE_SLIP_MOORING` only at `SE` (angle `3`, blocked in `FIXED`), logs `CLUE_BREAKWATER_CHAIN` only at `W` (angle `6`, blocked in `FIXED`); duplicate inspects are idempotent (`DUP`, no inflated count) |
| `G` | File harbor survey report; refused (`LOCK`) until the occluded `SE` slip clue is recorded in the journal |
| `E` | Leave harbor overlook and reopen the scene (`visits` increments, camera resets to `N`, journal clues and filed status persist) |
| `V` | Cycle render mode (`BAKED`, `WIRE`, `FIXED`); switching to `FIXED` resets camera to angle `0` (`N`) |
| `Q` | Return cleanly to the AmigaDOS Shell |

### Verification and planted negative controls on `m68000 0.2.3`

`replay/src/harbor.rs` executes `target/HarborSurvey` at both `$4000` and `$34000`, checking the full controller script (`G, I, D, D, D, I, I, E, A, A, I, G, E, V, D, V, D, I, V, Q`), exact 32-byte OCS shadow parity, five Exec/DOS I/O fault injections (`Open`, `Input`, `Output`, `Read`, `ShortWrite`), and three negative controls:

1. **Planted angle-0 slip-clue leak:** patches `cmp.b #3,%d0` (`$0C00 $0003`) in `visible_clue` to `cmp.b #0,%d0` (`$0C00 $0000`) so angle `0` leaks the occluded slip clue, runs `I, Q` on `m68000 0.2.3`, and asserts the replay catches the divergence.
2. **Planted duplicate-clue count inflation:** patches `addq.b #1,JOURNAL_CNT(%a4)` (`$522C $0003`) to `addq.b #2,JOURNAL_CNT(%a4)` (`$542C $0003`), runs `D, D, D, I, Q` on `m68000 0.2.3`, and asserts the replay catches the corrupted journal count.
3. **Raw 8-bitmap over-budget check:** checks `RAW8` against the packed `target/HarborSurvey` Hunk and asserts `Err(...)` over stock 512 KiB Chip RAM.

## Reproduce locally

~~~sh
cargo fmt --check
cargo clippy --all-targets --frozen -- -D warnings
cargo test --frozen
cargo fetch --locked --manifest-path replay/Cargo.toml
sh assemble.sh
sh verify.sh
cargo fmt --manifest-path replay/Cargo.toml --check
cargo clippy --manifest-path replay/Cargo.toml --all-targets --frozen -- -D warnings
~~~
