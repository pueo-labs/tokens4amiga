# After Hours Mixdown: Autonomous 4-Channel Paula Club Set, OCS DMA Study, and 68000 Producer Replay

Companion implementation and verification study for [issue 3](https://github.com/pueo-labs/tokens4amiga/issues/3). `PatternB` (`asm/pattern.s`), `WeatherBand` (`asm/weather.s`), `HarborSurvey` (`asm/harbor.s`), `LowWater` (`asm/lowwater.s`), and the four host showcase SVGs (`docs/showcase/`) remain untouched byte-for-byte.

## Verification tier and honest limits

- **Verified locally now (CPU replay + static stock 512 KiB budget tier):**
  - Pure Rust stdlib 4-channel Paula club-set oracle, preloaded 8-stem signed 8-bit PCM Chip RAM accounting, PAL OCS DMA contention model, and stock vs separate non-DMA expansion profile comparison ([src/mixdown.rs](../src/mixdown.rs)).
  - Position-independent Motorola 68000 Shell companion ([asm/mixdown.s](../asm/mixdown.s)) assembled with `-m68000 --fatal-warnings`, dual-linked identically at `$4000` and `$34000`, packed to `target/AfterHours` (`0` relocations), and checked via `a500 inspect` and `a500 mixdown`.
  - Bit-for-bit `m68000 0.2.3` CPU replay parity ([replay/src/mixdown.rs](../replay/src/mixdown.rs)) across all 36 hands-off 8-bar finite sets (`3` producer modes x `3` musical intents x `4` seeds), verifying exact panel output and the 48-byte Chip-RAM OCS/Copper/Paula shadow block on one clock, signature transition non-masking (`CH0=A_KICK` vol `42` + `CH1=B_LEAD` vol `60`), deliberate missed edit deadline hold, stale candidate rejection, revert, skip, hardware `CH0` voice pin, zero stuck notes on `Stop` and `Done`, 5 Exec/DOS I/O fault injections, 4 planted 68000 bytecode negative controls, and `DUAL_DECK_8CH` Chip RAM over-budget rejection.
- **Not claimed yet (open gates for issue 3):**
  - No WinUAE stock PAL OCS A500 audio/display capture with user-supplied Kickstart/Workbench media.
  - No physical stock A500 hardware playback or human blind listening comparison.
  - Does not skip ahead of Pattern B ([issue 1](https://github.com/pueo-labs/tokens4amiga/issues/1)) hardware gates. No proprietary system ROMs, borrowed samples/art, or public binary distribution are included.

## Target profile and assembled Hunk receipts

Baseline machine: stock PAL OCS Amiga 500, Motorola 68000, `524,288` bytes (`512 KiB`) Chip RAM, `0` Fast RAM, `320 x 256` low-resolution PAL active cue-sheet display (`4` bitplanes, `16` shared colors, `0` bitplane even-slot CPU stalls, `4` Paula DMA channels with hardware LRRL panning, `0` audio-interval disk loads or sample swaps, no ECS/AGA or Fast RAM assumption).

| Artifact | Link bases compared | Raw 68000 `.text` | Packed Hunk file | RELOC32 | SHA-256 (Hunk) | Status |
| --- | --- | ---: | ---: | ---: | --- | --- |
| `target/PatternB` (unchanged) | `$0`, `$10000` | `1,456 B` | `1,492 B` | `0` | `83a41c7665e9...` | Intact, green |
| `target/WeatherBand` (unchanged) | `$4000`, `$34000` | `2,068 B` | `2,104 B` | `0` | `a79b1abc4666...` | Intact, green |
| `target/HarborSurvey` (unchanged) | `$4000`, `$34000` | `1,124 B` | `1,160 B` | `0` | `6aa8bac3334c...` | Intact, green |
| `target/LowWater` (unchanged) | `$4000`, `$34000` | `1,952 B` | `1,988 B` | `0` | `ab0a6e08c28e...` | Intact, green |
| `target/AfterHours` (new) | `$4000`, `$34000` | `2,870 B` (`2,872 B` hunk) | `2,908 B` | `0` | `9f3a129138b5...` | Position-independent, green |

Build tools recorded on receipt: `rustc 1.100.0 (0ef1bc386 2026-11-09)`, `GNU assembler (GNU Binutils for Ubuntu) 2.42`, `m68000 0.2.3` (replay crate only; root `a500` crate stays 100% Rust stdlib with zero external dependencies).

## Original 8-stem Chip RAM bank and 4-voice Paula contract

Two self-contained original song sketches are preloaded into `55,296 B` (`54 KiB`) of Chip RAM alongside a `4,096 B` double-buffered Paula DMA staging ring (`PAULA_BUFFER_SAFE_FLOOR = 1,024 B`). Paula never exceeds `4` active voices (`CH0` Left, `CH1` Right, `CH2` Right, `CH3` Left); voices are staged, thinned, traded, or reassigned cleanly rather than pretending two 4-voice decks play simultaneously.

- **Track A ("Warehouse Dub", 120 BPM):** `A_KICK` (`6,144 B`, CH0 L, `$01ac`), `A_BASS` (`8,192 B`, CH1 R, `$0210`), `A_CHORD` (`8,192 B`, CH2 R, `$0168`), `A_HAT` (`4,096 B`, CH3 L, `$0118`).
- **Track B ("Harbor Acid", 126 BPM):** `B_KICK` (`6,144 B`, CH0 L, `$0198`), `B_LEAD` (`10,240 B`, CH1 R, `$0124`), `B_BASS` (`8,192 B`, CH2 R, `$01e0`), `B_PERC` (`4,096 B`, CH3 L, `$0104`).
- **Signature transition (`PLAN_SIG_BRIDGE = 1` at Bar 4):** reintroduces Track A's syncopated kick (`A_KICK`, vol `42` on CH0) and hat (`A_HAT`, vol `28` on CH3) inside Track B while Track B's lead (`B_LEAD`, vol `60` on CH1) and bass (`B_BASS`, vol `46` on CH2) enter cleanly (`CH1_VOL > CH0_VOL`, `SIG_NON_MASKING_OK = 1`).

## Stock 512 KiB PAL OCS Chip RAM vs separate expansion profiles

Every fitting profile holds the exact same stock PAL OCS reserves: `131,072 B` OS/loader/Exec/DOS Shell, `40,960 B` 4-bitplane color cue sheet (`320 x 256`), `512 B` Copper cue-sheet list, `55,296 B` preloaded original A+B Paula stem bank, `4,096 B` Paula DMA ring, `4,096 B` pattern/order tables, `4,096 B` 68000 stack, `8,192 B` disk load buffer, and `2,872 B` assembled `AfterHours` code Hunk. Non-DMA expansion RAM is never counted as Chip RAM.

| Profile | Memory tier | Paula stems | Bitplanes | ML weights (Chip) | Non-DMA expansion | Total Chip RAM | Unassigned Chip headroom |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `STOCK_AUTH` | Stock 512 KiB A500 | `55,296 B` | `40,960 B` | `0 B` | `0 B` | `251,192 B` | `273,096 B` |
| `STOCK_AGENT` | Stock 512 KiB A500 | `55,296 B` | `40,960 B` | `2,048 B` | `0 B` | `253,240 B` | `271,048 B` |
| `TRAPDOOR_1M` | Separate A500 + 512 KiB Slow RAM | `55,296 B` | `40,960 B` | `0 B` | `524,288 B` | `251,192 B` | `273,096 B` |
| `DUAL_DECK_8CH` | Negative comparator (uncompressed 8-ch dual deck) | `327,680 B` | `81,920 B` | `2,048 B` | `0 B` | `566,584 B` | **OVER BUDGET (`+42,296 B`)** |

PAL OCS DMA contention at worst visible cue-sheet frame (`312` scanlines, `227` slots/line = `70,824` slots/frame): `4` bitplanes (`0` even-slot CPU stalls), `4` active Paula channels (`1,248` slots/frame), `4` refresh slots/line (`1,248` slots/frame), Copper cue sheet (`192` slots/frame), bounded Blitter scrolling cue tag (`48 x 16` px x `4` planes = `192` words = `768` slots/frame, fits in 56-line VBlank), `0` disk DMA slots in the audio-critical interval -> `33.7%` bus DMA, `34,680 / 35,256` (`98.3%`) free 68000 even slots/frame, `audio_deadline_met=true`.

## Level-matched 3-mode autopilot comparison (`m68000 0.2.3`)

All three producer modes run on the exact same preloaded stem kit, 4-bitplane cue sheet, 8-bar finite arrangement budget, and 12 visible briefs (`3` intents x `4` seeds = `36` complete hands-off sets replayed on `m68000 0.2.3`). Note that `m68000` instruction counts measure interpreter steps only, never physical A500 wall-clock time or Chip-bus DMA contention.

| Producer mode | Brief alignment (`3` intents x `4` seeds) | Seed `0` plans (`RHYTHM / DROP / HOLD`) | Bar 4 handoff | `SIG_NON_MASKING_OK` | Paula buffer low-water | Bar 4 `SIG` digest | `m68000` instrs (seed 0 set) | Stack high-water |
| --- | ---: | --- | ---: | ---: | ---: | --- | ---: | ---: |
| `AUTH` (authored cut) | `8 / 12` | `SIG / DROP / SIG` | `4` | `1` | `2,048 B` | `0xd4aa` | `4,775` | `212 B` |
| `RULE` (seeded rules) | `8 / 12` | `SIG / DROP / HOLD` | `4` | `1` | `2,048 B` | `0xd4aa` | `5,218` | `212 B` |
| `AGENT` (68000 integer) | `11 / 12` | `SIG / DROP / HOLD` | `4` | `1` | `2,048 B` | `0xd4aa` | `5,780` | `212 B` |

- **Same-seed changed-intent proof:** holding `SEED = 0` and `PIN_CH0 = 0` fixed while changing only the musical intent (`I`) moves the native 68000 integer `AGENT` across all three distinct valid transition plans (`SIG`, `DROP`, `HOLD`).
- **Deliberate missed edit deadline (`L`):** when armed before Bar 4, the sequencer never waits for inference; it holds the previous valid Track A groove (`ACTIVE_PLAN = 0`, `ACTUAL_HANDOFF_BAR = 0`, `LATE_COUNT = 1`, `UNDERRUNS = 0`, `BUFFER_LOW_WATER = 1,536 B >= 1,024 B`), and `Stop` (`X`) responds immediately with `DMACON_AUDIO = 0x0000` and zero stuck notes.

## Native 68000 controls

| Key | Action |
| --- | --- |
| `A` | Start Auto finite 8-bar club set (`SESSION_ID++`, `REV_ID = 1`, loads Bar 0 Track A intro) |
| `T` | Advance 1 musical bar on the sequencer clock (stages bounded producer steps across Bars 1..3, commits atomically at Bar 3 -> Bar 4, silences Paula at Bar 8 `DONE`) |
| `M` / `I` / `D` | Cycle producer mode (`AUTH`/`RULE`/`AGENT`), musical intent (`RHYTHM`/`DROP`/`HOLD`), or seed (`0..3`); bumps `REV_ID` and clears pending candidate |
| `P` | Toggle hardware `CH0` voice pin (locks Track A rhythm kick stem across transitions and Track B bars) |
| `W` | Manually execute 1 bounded producer step (`1/3 -> 2/3 -> 3/3`) |
| `K` | Optional Keep on fresh staged candidate (still waits for atomic Bar 4 boundary) |
| `U` | Revert accepted Bar 4 transition section cleanly |
| `S` | Skip current section (`BAR++`, bumps `SESSION_ID`, invalidates pending candidate) |
| `L` | Arm synthetic missed edit deadline for next handoff boundary |
| `Z` | Inject planted stale candidate completion (`SESSION_ID - 1` or while stopped; always rejected as `STAL`) |
| `X` | Stop immediately (`PLAYING = 0`, bumps `SESSION_ID`, silences all 4 Paula channels, `DMACON_AUDIO = 0x0000`) |
| `Q` | Return cleanly to the AmigaDOS Shell |

## Planted negative controls verified on `m68000 0.2.3`

`replay/src/mixdown.rs` verifies five Exec/DOS I/O fault injections (`Open`, `Input`, `Output`, `Read`, `ShortWrite`) plus five negative controls that must fail closed:

1. **Planted stale-edit acceptance:** patches `bne.s stale_reject` (`$6606`) in `cmd_stale` to `nop` (`$4E71`), runs `A T Z Q` on `m68000 0.2.3`, and asserts both panel output and `ocs[16..18]` arrangement digest catch the stale mutation.
2. **Planted stuck note on `Stop`:** patches `clr.b PLAYING(%a4)` (`$422C $0001`) in `cmd_stop` to `nop; nop`, runs `A T X Q`, and asserts both panel output and nonzero `DMACON_AUDIO` (`ocs[18..20]`) catch the stuck Paula voices.
3. **Planted late-deadline guard bypass:** patches `tst.b LATE_INJECT(%a4); beq.s` (`$67`) in `tick_bar3` to `bra.s` (`$60`), runs `A T T L T T Q`, and asserts both panel output and `LATE_COUNT` catch the bypassed deadline protection.
4. **Planted `PIN_CH0` hardware voice-lock bypass:** patches `beq.s pin_done` (`$67`) before `cmp.b #5,OCS_SHADOW+31(%a4)` in `update_ocs` to `bra.s` (`$60`), runs `I P A T T T T T Q`, and asserts both `CH0` stem (`ocs[31]`) and arrangement digest catch `STEM_B_KICK` overwriting pinned `STEM_A_KICK`.
5. **Oversized dual-deck Chip RAM rejection:** checks `DUAL_DECK_8CH` against the packed `target/AfterHours` Hunk and asserts `Err(...)` over `524,288 B`.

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
