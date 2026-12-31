//! After Hours Mixdown (#3): autonomous 4-channel Paula club set from two
//! self-contained original tracker stem kits, stock 512 KiB PAL OCS Chip RAM
//! and DMA contention model, and bit-for-bit 68000 producer oracle.
//!
//! Pure Rust standard library reference matching the position-independent 68000
//! companion `asm/mixdown.s` bit-for-bit.
//!
//! Tier disclosure: static stock PAL OCS A500 Chip RAM / DMA analysis and
//! `m68000 0.2.3` CPU replay only. No WinUAE audio/display capture, Kickstart
//! disk boot, human blind listening test, or physical A500 hardware pass is
//! claimed here. Does not skip ahead of Pattern B (#1) hardware gates.

use crate::{CHIP, Usage};

pub const SET_BARS: u8 = 8;
pub const INTENDED_HANDOFF_BAR: u8 = 4;
pub const PRODUCER_STEPS: u8 = 3;
pub const PAULA_CHANNELS: usize = 4;
pub const MIXDOWN_OCS_SHADOW_LEN: usize = 48;
pub const REFERENCE_CODE_HUNK_BYTES: u64 = 2_872;

/// PAL OCS display and DMA timing constants (50 Hz PAL, 312 scanlines).
pub const PAL_TOTAL_SCANLINES: u32 = 312;
pub const PAL_ACTIVE_SCANLINES: u32 = 256;
pub const PAL_VBLANK_SCANLINES: u32 = PAL_TOTAL_SCANLINES - PAL_ACTIVE_SCANLINES;
pub const PAL_SLOTS_PER_LINE: u32 = 227;
pub const PAL_CPU_EVEN_SLOTS_PER_LINE: u32 = 113;
pub const PAL_FRAME_DMA_SLOTS: u32 = PAL_SLOTS_PER_LINE * PAL_TOTAL_SCANLINES;
pub const PAL_FRAME_CPU_EVEN_SLOTS: u32 = PAL_CPU_EVEN_SLOTS_PER_LINE * PAL_TOTAL_SCANLINES;

/// Paula DMA double-buffer ring telemetry (in Chip RAM bytes).
pub const PAULA_DMA_RING_BYTES: u64 = 4_096;
pub const PAULA_BUFFER_SAFE_FLOOR: u16 = 1_024;
pub const PAULA_BUFFER_NORMAL_LOW_WATER: u16 = 2_048;
pub const PAULA_BUFFER_LATE_LOW_WATER: u16 = 1_536;

/// Producer modes evaluated on the exact same sample kit, bitplanes, and brief.
pub const MODE_AUTH: u8 = 0; // Strong authored baseline (smart on-beat cut / signature bridge)
pub const MODE_RULE: u8 = 1; // Seeded musically informed rules-only producer
pub const MODE_AGENT: u8 = 2; // Native 68000 3-step signed 16-bit integer producer

/// Musical intents (brief goals).
pub const INTENT_KEEP_RHYTHM: u8 = 0;
pub const INTENT_CLEAN_DROP: u8 = 1;
pub const INTENT_EXTEND_GROOVE: u8 = 2;

/// Committed transition plans at Bar 4 handoff.
pub const PLAN_NONE_HOLD: u8 = 0; // Previous valid Track A groove held (late/reverted)
pub const PLAN_SIG_BRIDGE: u8 = 1; // Signature: Track A rhythm inside Track B without masking lead
pub const PLAN_CLEAN_DROP: u8 = 2; // Thinned 3-voice Track B drop
pub const PLAN_GROOVE_HOLD: u8 = 3; // Extended A/B voice trade

/// Panel status codes (exact 4-char ASCII tags in `asm/mixdown.s`).
pub const STATUS_IDLE: u8 = 0;
pub const STATUS_AUTO: u8 = 1;
pub const STATUS_STEP: u8 = 2;
pub const STATUS_STAG: u8 = 3;
pub const STATUS_HAND: u8 = 4;
pub const STATUS_LATE: u8 = 5;
pub const STATUS_STAL: u8 = 6;
pub const STATUS_KEPT: u8 = 7;
pub const STATUS_REVT: u8 = 8;
pub const STATUS_SKIP: u8 = 9;
pub const STATUS_STOP: u8 = 10;
pub const STATUS_DONE: u8 = 11;
pub const STATUS_NOOP: u8 = 12;

pub const STATUS_TAGS: [&str; 13] = [
    "IDLE", "AUTO", "STEP", "STAG", "HAND", "LATE", "STAL", "KEPT", "REVT", "SKIP", "STOP", "DONE",
    "NOOP",
];

/// Original 8-bit signed PCM stem IDs (0 = silent, 1..=4 = Track A, 5..=8 = Track B).
pub const STEM_SILENT: u8 = 0;
pub const STEM_A_KICK: u8 = 1;
pub const STEM_A_BASS: u8 = 2;
pub const STEM_A_CHORD: u8 = 3;
pub const STEM_A_HAT: u8 = 4;
pub const STEM_B_KICK: u8 = 5;
pub const STEM_B_LEAD: u8 = 6;
pub const STEM_B_BASS: u8 = 7;
pub const STEM_B_PERC: u8 = 8;

/// Preloaded original 8-bit signed PCM stem kit in Chip RAM (zero disk load or
/// sample swapping during active playback). Total = 55,296 B (54 KiB).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct StemDescriptor {
    pub id: u8,
    pub track: &'static str,
    pub name: &'static str,
    pub paula_channel: u8,
    pub pan: &'static str,
    pub sample_bytes: u64,
    pub pal_period: u16,
    pub nominal_vol: u8,
}

pub const ORIGINAL_STEMS: [StemDescriptor; 8] = [
    StemDescriptor {
        id: STEM_A_KICK,
        track: "A (Warehouse Dub, 120 BPM)",
        name: "A_KICK",
        paula_channel: 0,
        pan: "L",
        sample_bytes: 6_144,
        pal_period: 0x01ac,
        nominal_vol: 54,
    },
    StemDescriptor {
        id: STEM_A_BASS,
        track: "A (Warehouse Dub, 120 BPM)",
        name: "A_BASS",
        paula_channel: 1,
        pan: "R",
        sample_bytes: 8_192,
        pal_period: 0x0210,
        nominal_vol: 46,
    },
    StemDescriptor {
        id: STEM_A_CHORD,
        track: "A (Warehouse Dub, 120 BPM)",
        name: "A_CHORD",
        paula_channel: 2,
        pan: "R",
        sample_bytes: 8_192,
        pal_period: 0x0168,
        nominal_vol: 38,
    },
    StemDescriptor {
        id: STEM_A_HAT,
        track: "A (Warehouse Dub, 120 BPM)",
        name: "A_HAT",
        paula_channel: 3,
        pan: "L",
        sample_bytes: 4_096,
        pal_period: 0x0118,
        nominal_vol: 34,
    },
    StemDescriptor {
        id: STEM_B_KICK,
        track: "B (Harbor Acid, 126 BPM)",
        name: "B_KICK",
        paula_channel: 0,
        pan: "L",
        sample_bytes: 6_144,
        pal_period: 0x0198,
        nominal_vol: 56,
    },
    StemDescriptor {
        id: STEM_B_LEAD,
        track: "B (Harbor Acid, 126 BPM)",
        name: "B_LEAD",
        paula_channel: 1,
        pan: "R",
        sample_bytes: 10_240,
        pal_period: 0x0124,
        nominal_vol: 60,
    },
    StemDescriptor {
        id: STEM_B_BASS,
        track: "B (Harbor Acid, 126 BPM)",
        name: "B_BASS",
        paula_channel: 2,
        pan: "R",
        sample_bytes: 8_192,
        pal_period: 0x01e0,
        nominal_vol: 48,
    },
    StemDescriptor {
        id: STEM_B_PERC,
        track: "B (Harbor Acid, 126 BPM)",
        name: "B_PERC",
        paula_channel: 3,
        pan: "L",
        sample_bytes: 4_096,
        pal_period: 0x0104,
        nominal_vol: 36,
    },
];

pub const TOTAL_PRELOADED_STEM_BYTES: u64 = 55_296;

/// Signed 16-bit integer weights for the 3-step native 68000 producer kernel.
/// Layout per class: [w_intent, w_tempo, w_pin, w_seed, bias].
/// Exact match with `prod_weights` in `asm/mixdown.s`.
pub const PRODUCER_WEIGHTS: [[i16; 5]; 3] = [
    [-8, 2, 10, 0, 6], // Class 0 -> Plan 1 (SIG: signature rhythm bridge)
    [0, 2, -6, 1, 10], // Class 1 -> Plan 2 (DROP: clean 3-voice drop)
    [8, 2, 2, -1, 7],  // Class 2 -> Plan 3 (HOLD: extended groove trade)
];

/// Copper color cue-sheet 4-word 12-bit PAL OCS $0RGB palettes by set phase.
pub const PALETTE_IDLE: [u16; 4] = [0x0112, 0x0224, 0x0446, 0x0668];
pub const PALETTE_TRACK_A: [u16; 4] = [0x0124, 0x0247, 0x047a, 0x08be];
pub const PALETTE_STAGING: [u16; 4] = [0x0214, 0x0527, 0x094a, 0x0d7c];
pub const PALETTE_HANDOFF_HOLD: [u16; 4] = [0x0221, 0x0542, 0x0863, 0x0ca4];
pub const PALETTE_HANDOFF_COMMIT: [u16; 4] = [0x0134, 0x0368, 0x05ab, 0x09ef];
pub const PALETTE_TRACK_B: [u16; 4] = [0x0132, 0x0264, 0x04a6, 0x08e9];
pub const PALETTE_OUTRO: [u16; 4] = [0x0122, 0x0244, 0x0466, 0x0799];

/// Hardware Paula channel state (AUDxPER, AUDxVOL, stem_id).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PaulaChannelState {
    pub period: u16,
    pub volume: u8,
    pub stem_id: u8,
}

impl PaulaChannelState {
    pub const SILENT: Self = Self {
        period: 0,
        volume: 0,
        stem_id: STEM_SILENT,
    };

    pub const fn new(period: u16, volume: u8, stem_id: u8) -> Self {
        Self {
            period,
            volume,
            stem_id,
        }
    }

    pub const fn is_active(self) -> bool {
        self.stem_id != STEM_SILENT && self.volume > 0
    }
}

/// Stock PAL OCS A500 (524,288 B Chip RAM) allocation profile vs separate
/// non-DMA expansion and an oversized dual-deck negative comparator.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct MixdownChipBudget {
    pub profile_name: &'static str,
    pub is_stock_512k: bool,
    pub os_and_loader: u64,
    pub code_hunk: u64,
    pub stack_and_work: u64,
    pub cue_bitplanes_4bpl: u64,
    pub copper_cue_list: u64,
    pub paula_stem_bank: u64,
    pub paula_dma_ring: u64,
    pub pattern_and_order_tables: u64,
    pub disk_load_buffer: u64,
    pub producer_weights_chip: u64,
    pub non_dma_expansion_bytes: u64,
    pub audio_interval_disk_swaps: u32,
}

impl MixdownChipBudget {
    pub fn external_reserve(&self) -> u64 {
        self.os_and_loader
            + self.stack_and_work
            + self.cue_bitplanes_4bpl
            + self.copper_cue_list
            + self.paula_stem_bank
            + self.paula_dma_ring
            + self.pattern_and_order_tables
            + self.disk_load_buffer
            + self.producer_weights_chip
    }

    pub fn total_chip_bytes(&self) -> u64 {
        self.external_reserve().saturating_add(self.code_hunk)
    }

    pub fn headroom(&self) -> Result<u64, &'static str> {
        CHIP.checked_sub(self.total_chip_bytes())
            .ok_or("over 512 KiB Chip RAM budget")
    }

    pub fn check_with_hunk(&self, usage: &Usage) -> Result<u64, &'static str> {
        usage.remaining(self.external_reserve())
    }
}

pub fn compare_mixdown_profiles(code_hunk: u64) -> [MixdownChipBudget; 4] {
    let base = MixdownChipBudget {
        profile_name: "STOCK_AUTH",
        is_stock_512k: true,
        os_and_loader: 131_072,
        code_hunk,
        stack_and_work: 4_096,
        cue_bitplanes_4bpl: 40_960, // 320x256x4 bpl, 16 colors, 0 bpl even-slot CPU stalls
        copper_cue_list: 512,
        paula_stem_bank: TOTAL_PRELOADED_STEM_BYTES, // 55,296 B preloaded original A+B stems
        paula_dma_ring: PAULA_DMA_RING_BYTES,        // 4,096 B double-buffered DMA staging
        pattern_and_order_tables: 4_096,
        disk_load_buffer: 8_192,
        producer_weights_chip: 0,
        non_dma_expansion_bytes: 0,
        audio_interval_disk_swaps: 0,
    };

    let stock_agent = MixdownChipBudget {
        profile_name: "STOCK_AGENT",
        producer_weights_chip: 2_048, // Compact signed 16-bit weights + bounded state card
        ..base
    };

    // Separate non-DMA trapdoor expansion tier: never counted as DMA-capable Chip RAM.
    let trapdoor_1m = MixdownChipBudget {
        profile_name: "TRAPDOOR_1M",
        is_stock_512k: false,
        producer_weights_chip: 0,
        non_dma_expansion_bytes: 524_288,
        ..base
    };

    // Negative comparator: naive uncompressed 8-channel dual-deck PCM + second 4-bpl display.
    let dual_deck_8ch = MixdownChipBudget {
        profile_name: "DUAL_DECK_8CH",
        is_stock_512k: true,
        cue_bitplanes_4bpl: 81_920, // Two full 4-bpl screens
        paula_stem_bank: 327_680,   // Naive uncompressed full-track dual-deck buffers
        producer_weights_chip: 2_048,
        ..base
    };

    [base, stock_agent, trapdoor_1m, dual_deck_8ch]
}

/// PAL OCS Chip-bus DMA contention model for After Hours Mixdown with
/// 4 bitplanes, 4 active Paula DMA channels, Copper cue sheet, bounded Blitter
/// cue-sheet scroll (48x16 px x 4 planes = 192 words), and 0 audio-interval disk DMA.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct MixdownDmaReport {
    pub bitplanes: u8,
    pub paula_channels: u8,
    pub refresh_slots_per_line: u32,
    pub paula_slots_per_line: u32,
    pub bitplane_odd_slots_per_line: u32,
    pub bitplane_even_slots_per_line: u32,
    pub copper_frame_slots: u32,
    pub blitter_words_per_frame: u32,
    pub blitter_frame_slots: u32,
    pub disk_slots_in_audio_interval: u32,
    pub total_dma_slots_per_frame: u32,
    pub cpu_free_even_slots_per_frame: u32,
    pub blitter_fits_vblank: bool,
    pub audio_deadline_met: bool,
}

pub fn stock_mixdown_dma_report() -> MixdownDmaReport {
    let bitplanes = 4u8;
    let paula_channels = 4u8;
    let refresh_slots_per_line = 4u32;
    let paula_slots_per_line = 4u32; // 1 DMA word per active Paula channel per scanline
    let bitplane_odd_slots_per_line = 4 * 20; // 80 odd slots on 320px low-res 4-bpl line
    let bitplane_even_slots_per_line = 0; // 4 bpl steals 0 even 68000 bus cycles
    let copper_frame_slots = 192u32; // Cue-sheet color splits + bar cursor highlight
    let blitter_words_per_frame = 3 * 16 * 4; // 48x16 px scrolling pattern cue tag x 4 planes
    let blitter_frame_slots = blitter_words_per_frame * 4; // A+B+C->D masked blit = 768 slots
    let disk_slots_in_audio_interval = 0u32; // Preloaded stems: zero disk DMA during playback

    let total_dma_slots_per_frame = (refresh_slots_per_line + paula_slots_per_line)
        * PAL_TOTAL_SCANLINES
        + bitplane_odd_slots_per_line * PAL_ACTIVE_SCANLINES
        + copper_frame_slots
        + blitter_frame_slots
        + disk_slots_in_audio_interval;

    // Only even slots stolen from 68000 are Copper (all even) and Blitter (half of cycles on even bus).
    let stolen_even = copper_frame_slots + (blitter_frame_slots / 2);
    let cpu_free_even_slots_per_frame = PAL_FRAME_CPU_EVEN_SLOTS.saturating_sub(stolen_even);
    let vblank_free_slots = PAL_VBLANK_SCANLINES * (PAL_SLOTS_PER_LINE - 8);
    let blitter_fits_vblank = blitter_frame_slots <= vblank_free_slots;
    let audio_deadline_met = blitter_fits_vblank
        && disk_slots_in_audio_interval == 0
        && bitplane_even_slots_per_line == 0;

    MixdownDmaReport {
        bitplanes,
        paula_channels,
        refresh_slots_per_line,
        paula_slots_per_line,
        bitplane_odd_slots_per_line,
        bitplane_even_slots_per_line,
        copper_frame_slots,
        blitter_words_per_frame,
        blitter_frame_slots,
        disk_slots_in_audio_interval,
        total_dma_slots_per_frame,
        cpu_free_even_slots_per_frame,
        blitter_fits_vblank,
        audio_deadline_met,
    }
}

pub fn format_mixdown_report(rows: &[MixdownChipBudget; 4]) -> String {
    let dma = stock_mixdown_dma_report();
    let bus_pct_x10 = (dma.total_dma_slots_per_frame * 1000) / PAL_FRAME_DMA_SLOTS;
    let cpu_pct_x10 = (dma.cpu_free_even_slots_per_frame * 1000) / PAL_FRAME_CPU_EVEN_SLOTS;

    let mut out = String::new();
    out.push_str(
        "PAL A500 OCS After Hours Mixdown (#3) | 524288 B Chip RAM (stock vs separate expansion)\n",
    );
    out.push_str(&format!(
        "Stems: 8 preloaded original 8-bit signed Paula stems ({TOTAL_PRELOADED_STEM_BYTES} B Chip RAM, 0 audio-interval disk swaps, max {PAULA_CHANNELS} active voices)\n"
    ));
    out.push_str(&format!(
        "DMA  : {} bpl (0 even-slot CPU stalls) | {} Paula ch | Copper {} slots | Blitter {} slots (VBlank fit: {}) | bus {}.{}% | 68000 free even slots {}/{} ({}.{}%) | audio_deadline_met={}\n",
        dma.bitplanes,
        dma.paula_channels,
        dma.copper_frame_slots,
        dma.blitter_frame_slots,
        dma.blitter_fits_vblank,
        bus_pct_x10 / 10,
        bus_pct_x10 % 10,
        dma.cpu_free_even_slots_per_frame,
        PAL_FRAME_CPU_EVEN_SLOTS,
        cpu_pct_x10 / 10,
        cpu_pct_x10 % 10,
        dma.audio_deadline_met
    ));
    for r in rows {
        let tier = if r.is_stock_512k {
            "stock-512k"
        } else {
            "exp-nonDMA"
        };
        let status = match r.headroom() {
            Ok(free) => format!("fits ({free} B Chip free)"),
            Err(_) => format!(
                "OVER BUDGET (+{} B Chip)",
                r.total_chip_bytes().saturating_sub(CHIP)
            ),
        };
        out.push_str(&format!(
            "- {:<14} [{}] | stems {:6} B | bpl {:5} B | ml {:4} B | exp {:6} B | total {:6} B | {}\n",
            r.profile_name,
            tier,
            r.paula_stem_bank,
            r.cue_bitplanes_4bpl,
            r.producer_weights_chip,
            r.non_dma_expansion_bytes,
            r.total_chip_bytes(),
            status
        ));
    }
    out
}

/// Evaluate one class score of the native 68000 signed 16-bit integer producer.
pub fn agent_class_score(intent: u8, pin_ch0: u8, seed: u8, class_idx: usize) -> i16 {
    let x0 = i16::from(intent) - 1;
    let x1 = 1i16; // tempo ramp 120 -> 126 BPM
    let x2 = i16::from(pin_ch0 & 1);
    let x3 = i16::from(seed & 3);
    let w = PRODUCER_WEIGHTS[class_idx];
    let mut acc = w[0].wrapping_mul(x0);
    acc = acc.wrapping_add(w[1].wrapping_mul(x1));
    acc = acc.wrapping_add(w[2].wrapping_mul(x2));
    acc = acc.wrapping_add(w[3].wrapping_mul(x3));
    acc = acc.wrapping_add(w[4]);
    acc
}

/// Select transition plan (1..=3) from the 3 signed 16-bit class scores.
/// Strict `>` keeps lower class index on ties (matching `asm/mixdown.s`).
pub fn select_plan_from_scores(scores: [i16; 3]) -> u8 {
    let mut best_idx = 0usize;
    let mut best_val = scores[0];
    if scores[1] > best_val {
        best_val = scores[1];
        best_idx = 1;
    }
    if scores[2] > best_val {
        best_idx = 2;
    }
    (best_idx as u8) + 1
}

/// Deterministic authored baseline decision (smart on-beat cut / signature bridge).
pub fn authored_plan(intent: u8, pin_ch0: u8) -> u8 {
    if intent == INTENT_CLEAN_DROP && pin_ch0 == 0 {
        PLAN_CLEAN_DROP
    } else {
        PLAN_SIG_BRIDGE
    }
}

/// Deterministic seeded musically informed rules-only producer decision.
pub fn rules_plan(intent: u8, pin_ch0: u8, seed: u8) -> u8 {
    if pin_ch0 != 0 || intent == INTENT_KEEP_RHYTHM {
        PLAN_SIG_BRIDGE
    } else if intent == INTENT_CLEAN_DROP {
        if (seed & 1) == 0 {
            PLAN_CLEAN_DROP
        } else {
            PLAN_SIG_BRIDGE
        }
    } else if (seed & 1) == 0 {
        PLAN_GROOVE_HOLD
    } else {
        PLAN_CLEAN_DROP
    }
}

/// Pure-Rust reference state machine mirroring `asm/mixdown.s` bit-for-bit.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct MixdownMachine {
    pub bar: u8,
    pub playing: u8,
    pub auto: u8,
    pub mode: u8,
    pub intent: u8,
    pub seed: u8,
    pub pin_ch0: u8,
    pub active_plan: u8,
    pub actual_handoff_bar: u8,
    pub late_inject: u8,
    pub late_count: u8,
    pub underruns: u8,
    pub session_id: u8,
    pub rev_id: u8,
    pub cand_valid: u8,
    pub cand_plan: u8,
    pub cand_sess: u8,
    pub cand_rev: u8,
    pub prod_step: u8,
    pub user_kept: u8,
    pub undo_valid: u8,
    pub undo_plan: u8,
    pub undo_handoff: u8,
    pub status: u8,
    pub prod_scores: [i16; 3],
}

impl Default for MixdownMachine {
    fn default() -> Self {
        Self {
            bar: 0,
            playing: 0,
            auto: 0,
            mode: MODE_AUTH,
            intent: INTENT_KEEP_RHYTHM,
            seed: 0,
            pin_ch0: 0,
            active_plan: PLAN_NONE_HOLD,
            actual_handoff_bar: 0,
            late_inject: 0,
            late_count: 0,
            underruns: 0,
            session_id: 0,
            rev_id: 0,
            cand_valid: 0,
            cand_plan: 0,
            cand_sess: 0,
            cand_rev: 0,
            prod_step: 0,
            user_kept: 0,
            undo_valid: 0,
            undo_plan: 0,
            undo_handoff: 0,
            status: STATUS_IDLE,
            prod_scores: [0; 3],
        }
    }
}

impl MixdownMachine {
    fn clear_candidate(&mut self) {
        self.cand_valid = 0;
        self.cand_plan = 0;
        self.cand_sess = 0;
        self.cand_rev = 0;
        self.prod_step = 0;
        self.user_kept = 0;
        self.prod_scores = [0; 3];
    }

    fn stage_candidate(&mut self, plan: u8) {
        self.cand_valid = 1;
        self.cand_plan = plan;
        self.cand_sess = self.session_id;
        self.cand_rev = self.rev_id;
    }

    /// Run one bounded producer step. `AUTH` and `RULE` stage in 1 step;
    /// `AGENT` executes 3 bounded yield steps (`0 -> 1 -> 2 -> 3`).
    fn run_one_producer_step(&mut self) {
        if self.cand_valid != 0 {
            return;
        }
        match self.mode {
            MODE_AUTH => {
                self.prod_step = PRODUCER_STEPS;
                let plan = authored_plan(self.intent, self.pin_ch0);
                self.stage_candidate(plan);
            }
            MODE_RULE => {
                self.prod_step = PRODUCER_STEPS;
                let plan = rules_plan(self.intent, self.pin_ch0, self.seed);
                self.stage_candidate(plan);
            }
            _ => {
                let step = self.prod_step as usize;
                if step < 3 {
                    self.prod_scores[step] =
                        agent_class_score(self.intent, self.pin_ch0, self.seed, step);
                    self.prod_step += 1;
                    if self.prod_step == PRODUCER_STEPS {
                        let plan = select_plan_from_scores(self.prod_scores);
                        self.stage_candidate(plan);
                    }
                }
            }
        }
    }

    /// Apply one ASCII command byte. Returns `false` on `Q`/`q`.
    pub fn apply(&mut self, key: u8) -> bool {
        let k = key.to_ascii_uppercase();
        match k {
            b'Q' => return false,
            b'A' => {
                self.bar = 0;
                self.playing = 1;
                self.auto = 1;
                self.active_plan = PLAN_NONE_HOLD;
                self.actual_handoff_bar = 0;
                self.late_inject = 0;
                self.late_count = 0;
                self.underruns = 0;
                self.session_id = self.session_id.wrapping_add(1);
                self.rev_id = 1;
                self.undo_valid = 0;
                self.undo_plan = 0;
                self.undo_handoff = 0;
                self.clear_candidate();
                self.status = STATUS_AUTO;
            }
            b'T' => {
                if self.playing == 0 {
                    self.status = STATUS_NOOP;
                } else if self.bar == 0 {
                    self.bar = 1;
                    self.status = STATUS_STEP;
                } else if self.bar == 1 || self.bar == 2 {
                    if self.auto != 0 && self.late_inject == 0 && self.cand_valid == 0 {
                        self.run_one_producer_step();
                    }
                    self.bar += 1;
                    self.status = if self.cand_valid != 0 {
                        STATUS_STAG
                    } else {
                        STATUS_STEP
                    };
                } else if self.bar == 3 {
                    if self.late_inject != 0 {
                        self.late_inject = 0;
                        if self.late_count < 9 {
                            self.late_count += 1;
                        }
                        self.clear_candidate();
                        self.active_plan = PLAN_NONE_HOLD;
                        self.actual_handoff_bar = 0;
                        self.bar = 4;
                        self.status = STATUS_LATE;
                    } else {
                        if self.auto != 0 && self.cand_valid == 0 {
                            self.run_one_producer_step();
                        }
                        if self.cand_valid != 0
                            && self.cand_sess == self.session_id
                            && self.cand_rev == self.rev_id
                            && (1..=3).contains(&self.cand_plan)
                        {
                            self.undo_valid = 1;
                            self.undo_plan = self.active_plan;
                            self.undo_handoff = self.actual_handoff_bar;
                            self.active_plan = self.cand_plan;
                            self.actual_handoff_bar = INTENDED_HANDOFF_BAR;
                            self.rev_id = self.rev_id.wrapping_add(1);
                            self.clear_candidate();
                            self.bar = 4;
                            self.status = STATUS_HAND;
                        } else {
                            self.clear_candidate();
                            self.bar = 4;
                            self.status = STATUS_STEP;
                        }
                    }
                } else if self.bar < 7 {
                    self.bar += 1;
                    self.status = STATUS_STEP;
                } else {
                    self.bar = SET_BARS;
                    self.playing = 0;
                    self.auto = 0;
                    self.late_inject = 0;
                    self.clear_candidate();
                    self.status = STATUS_DONE;
                }
            }
            b'M' => {
                self.mode = (self.mode + 1) % 3;
                self.rev_id = self.rev_id.wrapping_add(1);
                self.clear_candidate();
                self.status = STATUS_STEP;
            }
            b'I' => {
                self.intent = (self.intent + 1) % 3;
                self.rev_id = self.rev_id.wrapping_add(1);
                self.clear_candidate();
                self.status = STATUS_STEP;
            }
            b'D' => {
                self.seed = (self.seed + 1) & 3;
                self.rev_id = self.rev_id.wrapping_add(1);
                self.clear_candidate();
                self.status = STATUS_STEP;
            }
            b'P' => {
                self.pin_ch0 ^= 1;
                self.rev_id = self.rev_id.wrapping_add(1);
                self.clear_candidate();
                self.status = STATUS_STEP;
            }
            b'W' => {
                if self.playing != 0 && self.bar < INTENDED_HANDOFF_BAR && self.cand_valid == 0 {
                    self.run_one_producer_step();
                    self.status = if self.cand_valid != 0 {
                        STATUS_STAG
                    } else {
                        STATUS_STEP
                    };
                } else {
                    self.status = STATUS_NOOP;
                }
            }
            b'K' => {
                if self.playing != 0
                    && self.cand_valid != 0
                    && self.cand_sess == self.session_id
                    && self.cand_rev == self.rev_id
                {
                    self.user_kept = 1;
                    self.status = STATUS_KEPT;
                } else {
                    self.status = STATUS_NOOP;
                }
            }
            b'U' => {
                if self.undo_valid != 0 {
                    self.active_plan = self.undo_plan;
                    self.actual_handoff_bar = self.undo_handoff;
                    self.undo_valid = 0;
                    self.rev_id = self.rev_id.wrapping_add(1);
                    self.clear_candidate();
                    self.status = STATUS_REVT;
                } else {
                    self.status = STATUS_NOOP;
                }
            }
            b'S' => {
                if self.playing != 0 && self.bar < 7 {
                    self.bar += 1;
                    self.session_id = self.session_id.wrapping_add(1);
                    self.clear_candidate();
                    self.status = STATUS_SKIP;
                } else {
                    self.status = STATUS_NOOP;
                }
            }
            b'L' => {
                if self.playing != 0 && self.bar < INTENDED_HANDOFF_BAR {
                    self.late_inject = 1;
                    self.clear_candidate();
                    self.status = STATUS_LATE;
                } else {
                    self.status = STATUS_NOOP;
                }
            }
            b'Z' => {
                // Planted stale candidate attempt from a superseded session (session_id - 1)
                // or while stopped. Must always be rejected by freshness validator!
                let stale_sess = self.session_id.wrapping_sub(1);
                if self.playing != 0 && stale_sess == self.session_id {
                    self.active_plan = PLAN_CLEAN_DROP;
                }
                self.status = STATUS_STAL;
            }
            b'X' => {
                self.playing = 0;
                self.auto = 0;
                self.late_inject = 0;
                self.session_id = self.session_id.wrapping_add(1);
                self.clear_candidate();
                self.status = STATUS_STOP;
            }
            _ => {
                self.status = STATUS_NOOP;
            }
        }
        true
    }

    /// Compute the exact 4-channel Paula DMA voice assignment for current state.
    /// Never exceeds 4 voices; returns all-silent when stopped or done.
    pub fn paula_channels(&self) -> [PaulaChannelState; PAULA_CHANNELS] {
        if self.playing == 0 || self.bar >= SET_BARS {
            return [PaulaChannelState::SILENT; PAULA_CHANNELS];
        }
        let mut ch = match self.bar {
            0 => [
                PaulaChannelState::new(0x01ac, 54, STEM_A_KICK),
                PaulaChannelState::new(0x0210, 46, STEM_A_BASS),
                PaulaChannelState::SILENT,
                PaulaChannelState::new(0x0118, 34, STEM_A_HAT),
            ],
            1 => [
                PaulaChannelState::new(0x01ac, 54, STEM_A_KICK),
                PaulaChannelState::new(0x0210, 46, STEM_A_BASS),
                PaulaChannelState::new(0x0168, 38, STEM_A_CHORD),
                PaulaChannelState::new(0x0118, 34, STEM_A_HAT),
            ],
            2 => [
                PaulaChannelState::new(0x01ac, 52, STEM_A_KICK),
                PaulaChannelState::new(0x0210, 44, STEM_A_BASS),
                PaulaChannelState::SILENT,
                PaulaChannelState::new(0x0118, 34, STEM_A_HAT),
            ],
            3 => [
                PaulaChannelState::new(0x01ac, 50, STEM_A_KICK),
                PaulaChannelState::new(0x0210, 40, STEM_A_BASS),
                PaulaChannelState::SILENT,
                PaulaChannelState::new(0x0104, 32, STEM_B_PERC),
            ],
            4 => match self.active_plan {
                PLAN_SIG_BRIDGE => [
                    PaulaChannelState::new(0x01ac, 42, STEM_A_KICK),
                    PaulaChannelState::new(0x0124, 60, STEM_B_LEAD),
                    PaulaChannelState::new(0x01e0, 46, STEM_B_BASS),
                    PaulaChannelState::new(0x0118, 28, STEM_A_HAT),
                ],
                PLAN_CLEAN_DROP => [
                    PaulaChannelState::new(0x0198, 52, STEM_B_KICK),
                    PaulaChannelState::new(0x0124, 62, STEM_B_LEAD),
                    PaulaChannelState::new(0x01e0, 50, STEM_B_BASS),
                    PaulaChannelState::SILENT,
                ],
                PLAN_GROOVE_HOLD => [
                    PaulaChannelState::new(0x01ac, 46, STEM_A_KICK),
                    PaulaChannelState::new(0x0124, 58, STEM_B_LEAD),
                    PaulaChannelState::new(0x0210, 44, STEM_A_BASS),
                    PaulaChannelState::new(0x0104, 34, STEM_B_PERC),
                ],
                _ => [
                    PaulaChannelState::new(0x01ac, 52, STEM_A_KICK),
                    PaulaChannelState::new(0x0210, 44, STEM_A_BASS),
                    PaulaChannelState::new(0x0168, 36, STEM_A_CHORD),
                    PaulaChannelState::new(0x0118, 32, STEM_A_HAT),
                ],
            },
            5 => {
                if self.active_plan == PLAN_NONE_HOLD {
                    [
                        PaulaChannelState::new(0x01ac, 52, STEM_A_KICK),
                        PaulaChannelState::new(0x0210, 44, STEM_A_BASS),
                        PaulaChannelState::new(0x0168, 36, STEM_A_CHORD),
                        PaulaChannelState::new(0x0118, 32, STEM_A_HAT),
                    ]
                } else {
                    [
                        PaulaChannelState::new(0x0198, 56, STEM_B_KICK),
                        PaulaChannelState::new(0x0124, 60, STEM_B_LEAD),
                        PaulaChannelState::new(0x01e0, 48, STEM_B_BASS),
                        PaulaChannelState::new(0x0104, 36, STEM_B_PERC),
                    ]
                }
            }
            6 => {
                if self.active_plan == PLAN_NONE_HOLD {
                    [
                        PaulaChannelState::new(0x01ac, 52, STEM_A_KICK),
                        PaulaChannelState::new(0x0210, 44, STEM_A_BASS),
                        PaulaChannelState::new(0x0168, 36, STEM_A_CHORD),
                        PaulaChannelState::new(0x0118, 32, STEM_A_HAT),
                    ]
                } else {
                    let ch3 = if self.active_plan == PLAN_SIG_BRIDGE {
                        PaulaChannelState::new(0x0118, 30, STEM_A_HAT)
                    } else {
                        PaulaChannelState::new(0x0104, 38, STEM_B_PERC)
                    };
                    [
                        PaulaChannelState::new(0x0198, 58, STEM_B_KICK),
                        PaulaChannelState::new(0x0124, 62, STEM_B_LEAD),
                        PaulaChannelState::new(0x01e0, 50, STEM_B_BASS),
                        ch3,
                    ]
                }
            }
            _ => {
                if self.active_plan == PLAN_NONE_HOLD {
                    [
                        PaulaChannelState::new(0x01ac, 48, STEM_A_KICK),
                        PaulaChannelState::new(0x0210, 44, STEM_A_BASS),
                        PaulaChannelState::SILENT,
                        PaulaChannelState::SILENT,
                    ]
                } else {
                    [
                        PaulaChannelState::new(0x0198, 48, STEM_B_KICK),
                        PaulaChannelState::new(0x0124, 52, STEM_B_LEAD),
                        PaulaChannelState::SILENT,
                        PaulaChannelState::SILENT,
                    ]
                }
            }
        };

        // Hardware channel 0 pin lock: preserves Track A rhythm kick stem.
        if self.pin_ch0 != 0 && ch[0].stem_id == STEM_B_KICK {
            ch[0] = PaulaChannelState::new(0x01ac, 46, STEM_A_KICK);
        }
        ch
    }

    pub fn copper_palette(&self) -> [u16; 4] {
        if self.playing == 0 || self.bar >= SET_BARS {
            PALETTE_IDLE
        } else {
            match self.bar {
                0 | 1 => PALETTE_TRACK_A,
                2 | 3 => PALETTE_STAGING,
                4 => {
                    if self.active_plan == PLAN_NONE_HOLD {
                        PALETTE_HANDOFF_HOLD
                    } else {
                        PALETTE_HANDOFF_COMMIT
                    }
                }
                5 | 6 => PALETTE_TRACK_B,
                _ => PALETTE_OUTRO,
            }
        }
    }

    pub fn buffer_low_water(&self) -> u16 {
        if self.late_count > 0 {
            PAULA_BUFFER_LATE_LOW_WATER
        } else {
            PAULA_BUFFER_NORMAL_LOW_WATER
        }
    }

    pub fn active_voices_and_dmacon(&self) -> (u8, u16) {
        let ch = self.paula_channels();
        let mut count = 0u8;
        let mut bits = 0u16;
        for (i, c) in ch.iter().enumerate() {
            if c.is_active() {
                count += 1;
                bits |= 1u16 << i;
            }
        }
        let dmacon = if bits != 0 { 0x8000 | bits } else { 0 };
        (count, dmacon)
    }

    pub fn sig_non_masking_ok(&self) -> u8 {
        let ch = self.paula_channels();
        if self.playing != 0
            && self.bar == INTENDED_HANDOFF_BAR
            && self.active_plan == PLAN_SIG_BRIDGE
            && ch[0].stem_id == STEM_A_KICK
            && ch[1].stem_id == STEM_B_LEAD
            && ch[1].volume > ch[0].volume
        {
            1
        } else {
            0
        }
    }

    pub fn arrangement_digest(&self) -> u16 {
        let ch = self.paula_channels();
        let (voices, _) = self.active_voices_and_dmacon();
        let bytes = [
            self.bar,
            self.playing,
            self.active_plan,
            self.pin_ch0,
            self.actual_handoff_bar,
            voices,
            ch[0].stem_id,
            ch[0].volume,
            ch[1].stem_id,
            ch[1].volume,
            ch[2].stem_id,
            ch[2].volume,
            ch[3].stem_id,
            ch[3].volume,
        ];
        let mut h: u16 = 0x5a3c;
        for b in bytes {
            h = h.rotate_left(3) ^ u16::from(b);
            h = h.wrapping_add(0x35);
        }
        h
    }

    /// Build the exact 48-byte Chip-RAM OCS/Copper/Paula shadow block matching
    /// `OCS_SHADOW(%a4)` in `asm/mixdown.s` byte-for-byte.
    pub fn ocs_shadow(&self) -> [u8; MIXDOWN_OCS_SHADOW_LEN] {
        let mut buf = [0u8; MIXDOWN_OCS_SHADOW_LEN];
        let ch = self.paula_channels();
        let (voices, dmacon) = self.active_voices_and_dmacon();
        let low_water = self.buffer_low_water();
        let digest = self.arrangement_digest();
        let pal = self.copper_palette();

        buf[0] = self.bar;
        buf[1] = self.playing;
        buf[2] = self.auto;
        buf[3] = self.mode;
        buf[4] = self.intent;
        buf[5] = self.seed;
        buf[6] = self.pin_ch0;
        buf[7] = self.active_plan;
        buf[8] = INTENDED_HANDOFF_BAR;
        buf[9] = self.actual_handoff_bar;
        buf[10] = self.late_count;
        buf[11] = self.underruns;
        buf[12] = self.session_id;
        buf[13] = self.rev_id;
        buf[14..16].copy_from_slice(&low_water.to_be_bytes());
        buf[16..18].copy_from_slice(&digest.to_be_bytes());
        buf[18..20].copy_from_slice(&dmacon.to_be_bytes());
        for (i, w) in pal.iter().enumerate() {
            buf[20 + i * 2..22 + i * 2].copy_from_slice(&w.to_be_bytes());
        }
        for (i, c) in ch.iter().enumerate() {
            let off = 28 + i * 4;
            buf[off..off + 2].copy_from_slice(&c.period.to_be_bytes());
            buf[off + 2] = c.volume;
            buf[off + 3] = c.stem_id;
        }
        buf[44] = voices;
        buf[45] = self.sig_non_masking_ok();
        buf[46] = self.cand_valid;
        buf[47] = self.cand_plan;
        buf
    }

    pub fn format_panel(&self) -> String {
        let hex = b"0123456789ABCDEF";
        let (voices, _) = self.active_voices_and_dmacon();
        let nm = self.sig_non_masking_ok();
        let lw = self.buffer_low_water();
        let tag = STATUS_TAGS[usize::from(self.status).min(STATUS_TAGS.len() - 1)];
        format!(
            "B{}/8 P{} A{} M{} I{} D{} N{} PL{} AH{} C{}:{} S{} R{} LW{:04} V{} NM{} L{} U{} {}\n",
            self.bar,
            self.playing,
            self.auto,
            self.mode,
            self.intent,
            self.seed,
            self.pin_ch0,
            self.active_plan,
            self.actual_handoff_bar,
            self.cand_valid,
            self.cand_plan,
            hex[usize::from(self.session_id & 0x0f)] as char,
            hex[usize::from(self.rev_id & 0x0f)] as char,
            lw,
            voices,
            nm,
            self.late_count,
            self.underruns,
            tag
        )
    }
}
