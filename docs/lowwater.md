# Low Water Amiga: Chapter 1 Illustrated Journal, Paula Motif Shadow, and Bounded Look-Back Study

Companion implementation and verification study for [issue 4](https://github.com/pueo-labs/tokens4amiga/issues/4). `PatternB` (`asm/pattern.s`), `WeatherBand` (`asm/weather.s`), `HarborSurvey` (`asm/harbor.s`), and the four host showcase SVGs (`docs/showcase/`) remain untouched byte-for-byte.

## Verification tier and honest limits

- **Verified locally now (CPU replay + static budget tier):**
  - Pure Rust stdlib Chapter 1 reference, bounded 3-step integer look-back kernel, 40-byte Chip-RAM OCS/Paula/Journal shadow builder, and stock PAL OCS A500 Chip RAM profile comparison ([src/lowwater.rs](../src/lowwater.rs)).
  - Position-independent Motorola 68000 Shell companion ([asm/lowwater.s](../asm/lowwater.s)) assembled with `-m68000 --fatal-warnings`, dual-linked identically at `$4000` and `$34000`, packed to `target/LowWater` (`0` relocations), and checked via `a500 inspect` and `a500 lowwater`.
  - Bit-for-bit `m68000 0.2.3` CPU replay parity ([replay/src/lowwater.rs](../replay/src/lowwater.rs)) across all four canonical histories (`H0..H3`) start-to-ending BOTH model-off and model-on, verifying identical canonical state, canonical digest, Copper scene-card palette, and Paula 3-channel motif descriptors, plus 5 Exec/DOS I/O fault injections, 3 planted 68000 bytecode negative controls, and `OVERSIZED_CARDS` Chip RAM over-budget rejection.
- **Not claimed yet (open gates for issue 4):**
  - No WinUAE stock PAL OCS A500 display or live Paula audio capture with user-supplied Kickstart/Workbench media.
  - No human playtesting or blind authored-recombination vs learned-look-back comparison.
  - No physical stock A500 hardware pass. No proprietary system ROMs, borrowed art/audio, or public binary distribution are included.

## Target profile and assembled Hunk receipts

Baseline machine: stock PAL OCS Amiga 500, Motorola 68000, `524,288` bytes (`512 KiB`) Chip RAM, `0` Fast RAM, `320 x 256` low-resolution PAL active display (`4` bitplanes, `16` shared colors, `0` bitplane even-slot CPU stalls, `4` Paula DMA channels, no ECS/AGA or Fast RAM assumption).

| Artifact | Link bases compared | Raw 68000 `.text` | Packed Hunk file | RELOC32 | SHA-256 (Hunk) | Status |
| --- | --- | ---: | ---: | ---: | --- | --- |
| `target/PatternB` (unchanged) | `$0`, `$10000` | `1,456 B` | `1,492 B` | `0` | `83a41c7665e9...` | Intact, green |
| `target/WeatherBand` (unchanged) | `$4000`, `$34000` | `2,068 B` | `2,104 B` | `0` | `a79b1abc4666...` | Intact, green |
| `target/HarborSurvey` (unchanged) | `$4000`, `$34000` | `1,124 B` | `1,160 B` | `0` | `6aa8bac3334c...` | Intact, green |
| `target/LowWater` (new) | `$4000`, `$34000` | `1,952 B` | `1,988 B` | `0` | `ab0a6e08c28e...` | Position-independent, green |

Build tools recorded on receipt: `rustc 1.100.0 (0ef1bc386 2026-11-09)`, `GNU assembler (GNU Binutils for Ubuntu) 2.42`, `m68000 0.2.3` (replay crate only; root `a500` crate stays 100% Rust stdlib with zero external dependencies).

## Stock 512 KiB PAL OCS Chip RAM vs separate expansion profiles

Every fitting profile holds the exact same stock PAL OCS reserves: `131,072 B` OS/loader/Exec/DOS Shell, `40,960 B` 4-bitplane village display (`320 x 256`), `24,576 B` illustrated journal and compressed scene cards, `1,024 B` Copper gradient list, `20,480 B` spare 4-channel Paula village motif and ambient sample buffers, `4,096 B` 68000 user stack, `8,192 B` disk/save I/O buffer, and `1,952 B` assembled `LowWater` code Hunk. Non-DMA expansion RAM is never counted as Chip RAM.

| Profile | Memory tier | Scene cards / journal | Paula buffers | ML weights / card (Chip) | Non-DMA expansion | Total Chip RAM | Unassigned Chip headroom |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `STOCK_OFF` | Stock 512 KiB A500 | `24,576 B` | `20,480 B` | `0 B` | `0 B` | `232,352 B` | `291,936 B` |
| `STOCK_ML` | Stock 512 KiB A500 | `24,576 B` | `20,480 B` | `2,048 B` | `0 B` | `234,400 B` | `289,888 B` |
| `TRAPDOOR_1M` | Separate A500 + 512 KiB Slow RAM | `24,576 B` | `20,480 B` | `0 B` | `524,288 B` | `232,352 B` | `291,936 B` |
| `OVERSIZED_CARDS` | Negative comparator (8 raw 4-bpl cards) | `327,680 B` | `20,480 B` | `2,048 B` | `0 B` | `537,504 B` | **OVER BUDGET (`+13,216 B`)** |

## Four-history canonical parity and model-off vs model-on receipts (`m68000 0.2.3`)

Every chapter history (`H0..H3`) starts with a crossing hazard retry (`H`), resolves via one of the three named verbs (`B` Brace, `R` Relay, `A` Anchor), records Choice 1 (Gate: `1` Ferry vs `2` Seed beds) and Choice 2 (Aid with real cost or delay: `1` Reserve spend `-2` supply vs `2` Convoy `+2` delay cycles), advances to the return-village scene with a distinct 12-bit `$0RGB` Copper scene-card palette and distinct Paula town motif phrase before NPC explanation, commits the authored ending (`E`), and completes a save/reopen cycle (`S`).

Model-on runs execute the bounded 3-step native 68000 integer look-back (`L, L, L`) before ending and save/reopen. Note that `m68000` instruction counts measure interpreter steps only, never wall-clock A500 frame time or Chip-bus DMA contention.

| History | Route | Canonical digest (`ocs[16..18]`) | Paula phrase ID | Copper scene palette (`$0RGB`) | ML look-back class (`L,L,L`) | `off == on` canonical + OCS/Paula | `m68000` instrs (off / on) | Stack high-water |
| --- | --- | --- | ---: | --- | ---: | --- | ---: | ---: |
| `H0` | Ferry + Reserve (`H B 1 1 J E S`) | `0xa4ee` | `1` | `0134, 0468, 089a, 0ec6` | `1` | `true` | `3,471 / 5,367` | `200 B` |
| `H1` | Ferry + Convoy (`H R 1 2 J E S`) | `0xccf6` | `2` | `0124, 0356, 0678, 0cb5` | `3` | `true` | `3,473 / 5,371` | `200 B` |
| `H2` | Seeds + Reserve (`H A 2 1 J E S`) | `0xeb06` | `3` | `0132, 0364, 0685, 0bd6` | `2` | `true` | `3,475 / 5,373` | `200 B` |
| `H3` | Seeds + Convoy (`H R 2 2 J E S`) | `0x1303` | `4` | `0232, 0454, 0786, 0ca7` | `2` | `true` | `3,474 / 5,372` | `200 B` |

## Native 68000 controls and bounded look-back contract

`asm/lowwater.s` owns all canonical state, journal flags, and the 40-byte Chip-RAM OCS/Paula/Journal shadow (`ocs[0..40]`). Optional native ML look-back runs strictly in signed 16-bit integer arithmetic (`muls.w`, `add.w`, zero floats) over three bounded yield steps (`LB_STEP 0 -> 1 -> 2 -> 3`) bound to `(history_id, event1_id, event2_id, promise_id, seed)`:

| Key | Action |
| --- | --- |
| `B` / `R` / `A` | Apply chapter verb **Brace**, **Relay**, or **Anchor** at the crossing (`STAGE 0..1 -> 2`), recording `EVENT1` |
| `H` | Crossing hazard slip (`STAGE -> 1`, increments `RETRIES` without losing story progress; any verb recovers cleanly) |
| `1` / `2` | Gate Choice (`1` Ferry / `2` Seed beds, sets `PROMISE` and `JOURNAL_GATE_BIT`) then Aid Choice (`1` Reserve `-2` supply / `2` Convoy `+2` delay, sets `HISTORY 0..3` and `JOURNAL_AID_BIT`, enters `STAGE 4`) |
| `E` | Commit authored ending for active history (`STAGE 4 -> 5`, sets `ENDING_REACHED=1` and `JOURNAL_ENDING_BIT`); locked earlier |
| `S` | Save and reopen checkpoint (`VISITS` increments; preserves all canonical state and wipes ephemeral look-back cache) |
| `N` | Start a new chapter replay (resets canonical stage/choices and invalidates all look-back state so stale prose never leaks across branches) |
| `J` | Step illustrated journal cursor (`0..3`, keyboard/optional mouse index) |
| `M` | Toggle optional native ML look-back (`0` OFF / `1` ON); clears any pending look-back |
| `T` | Cycle look-back seed (`0..7`); clears any pending look-back |
| `L` | Advance one bounded native 68000 look-back step (`1/3`, `2/3`, `3/3`), yielding between steps; instant `AUTH` when model is OFF; `ABST` if ungrounded or below threshold |
| `K` | Complete remaining look-back steps to `3/3` (`MLOK` or honest `ABST`) |
| `U` | Simulate late / budget-exceeded deadline: aborts ML look-back and falls back immediately to authored recombination (`LATE`) |
| `X` | One-key cancel look-back: clears pending/cached recollection (`CANC`) |
| `Q` | Return cleanly to the AmigaDOS Shell |

## Planted negative controls verified on `m68000 0.2.3`

`replay/src/lowwater.rs` verifies five Exec/DOS I/O fault injections (`Open`, `Input`, `Output`, `Read`, `ShortWrite`) plus four negative controls that must fail closed:

1. **Planted canonical state corruption during look-back:** patches unique `move.b #9,STATUS(%a4)` (`$197C $0009 $0013`) in `lb_done` to write offset `$0004` (`SUPPLY(%a4)`), runs `M, B, 1, 1, K, Q` on `m68000 0.2.3`, and asserts both panel output and canonical digest (`ocs[16..18]`) catch the corruption.
2. **Planted stale look-back leak after cancel (`X`):** patches `bsr.w clear_lookback` in `cmd_cancel` to `nop; nop` (`$4E71 $4E71`), runs `M, B, 1, 1, K, X, Q` on `m68000 0.2.3`, and asserts the replay catches the leaked recollection.
3. **Planted ephemeral prose leak across save/reopen (`S`):** patches `bsr.w clear_lookback` in `cmd_save_reopen` to `nop; nop`, runs `M, B, 1, 1, K, S, Q` on `m68000 0.2.3`, and asserts the replay catches ephemeral generated state surviving into a reopened save.
4. **Oversized scene-card Chip RAM rejection:** checks `OVERSIZED_CARDS` against the packed `target/LowWater` Hunk and asserts `Err(...)` over `524,288 B`.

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
