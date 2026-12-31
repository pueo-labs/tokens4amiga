//! Low Water Amiga: Chapter 1 illustrated journal, Paula village motif shadow,
//! bounded native 68000 look-back oracle, and stock 512 KiB PAL OCS budget (#4).
//!
//! Pure Rust standard library reference matching the position-independent 68000
//! companion `asm/lowwater.s` bit-for-bit.
//!
//! Tier disclosure: static stock PAL OCS A500 Chip RAM / DMA analysis and
//! `m68000 0.2.3` CPU replay only. No WinUAE capture, live Paula audio
//! playback, human playtest, or physical A500 hardware pass is claimed here.

use crate::{CHIP, Usage};

pub const HISTORY_COUNT: usize = 4;
pub const LOOKBACK_STEPS: u8 = 3;
pub const LOOKBACK_ABSTAIN_THRESHOLD: i16 = 4;
pub const LOWWATER_OCS_SHADOW_LEN: usize = 40;
pub const REFERENCE_CODE_HUNK_BYTES: u64 = 1_952;

/// Canonical chapter stages (0..=5).
pub const STAGE_ARRIVAL: u8 = 0;
pub const STAGE_CROSSING: u8 = 1;
pub const STAGE_GATE_CHOICE: u8 = 2;
pub const STAGE_AID_CHOICE: u8 = 3;
pub const STAGE_RETURN: u8 = 4;
pub const STAGE_ENDING: u8 = 5;

/// Three named Low Water chapter verbs recorded as witnessed event 1.
pub const EVENT1_NONE: u8 = 0;
pub const EVENT1_BRACE: u8 = 1;
pub const EVENT1_RELAY: u8 = 2;
pub const EVENT1_ANCHOR: u8 = 3;

/// Choice 1 (Gate) and earlier promise IDs.
pub const CHOICE1_NONE: u8 = 0;
pub const CHOICE1_FERRY: u8 = 1;
pub const CHOICE1_SEEDS: u8 = 2;

/// Choice 2 (Aid for the side that lost, with real cost or delay) IDs.
pub const CHOICE2_NONE: u8 = 0;
pub const CHOICE2_RESERVE: u8 = 1;
pub const CHOICE2_CONVOY: u8 = 2;

/// Ephemeral look-back status codes (never written to canonical state or saves).
pub const LB_STATUS_AUTH: u8 = 0;
pub const LB_STATUS_STEP: u8 = 1;
pub const LB_STATUS_MLOK: u8 = 2;
pub const LB_STATUS_LATE: u8 = 3;
pub const LB_STATUS_ABST: u8 = 4;

/// Journal bitmask flags (canonical).
pub const JOURNAL_GATE_BIT: u8 = 1 << 0;
pub const JOURNAL_AID_BIT: u8 = 1 << 1;
pub const JOURNAL_ENDING_BIT: u8 = 1 << 2;

/// Baseline overcast Copper scene-card palette before the return-village reveal.
pub const ARRIVAL_PALETTE: [u16; 4] = [0x0124, 0x0346, 0x0568, 0x09ac];

/// Pairwise-distinct 12-bit PAL OCS $0RGB scene-card palettes for the 4 histories
/// shown on return to the village before NPC explanation.
pub const HISTORY_PALETTES: [[u16; 4]; HISTORY_COUNT] = [
    [0x0134, 0x0468, 0x089a, 0x0ec6], // H0: Ferry + Reserve
    [0x0124, 0x0356, 0x0678, 0x0cb5], // H1: Ferry + Convoy
    [0x0132, 0x0364, 0x0685, 0x0bd6], // H2: Seeds + Reserve
    [0x0232, 0x0454, 0x0786, 0x0ca7], // H3: Seeds + Convoy
];

/// Spare 3-channel Paula village motif descriptor (period, volume, phrase_id).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PaulaVoice {
    pub period: u16,
    pub volume: u8,
    pub phrase_id: u8,
}

pub const ARRIVAL_PAULA: [PaulaVoice; 3] = [
    PaulaVoice {
        period: 0x01c0,
        volume: 32,
        phrase_id: 0,
    },
    PaulaVoice {
        period: 0x0140,
        volume: 24,
        phrase_id: 0,
    },
    PaulaVoice {
        period: 0x0180,
        volume: 20,
        phrase_id: 0,
    },
];

/// Distinct spare Paula town-theme phrases for each of the 4 canonical histories.
pub const HISTORY_PAULA: [[PaulaVoice; 3]; HISTORY_COUNT] = [
    [
        PaulaVoice {
            period: 0x01a0,
            volume: 36,
            phrase_id: 1,
        },
        PaulaVoice {
            period: 0x0118,
            volume: 28,
            phrase_id: 1,
        },
        PaulaVoice {
            period: 0x0160,
            volume: 22,
            phrase_id: 1,
        },
    ],
    [
        PaulaVoice {
            period: 0x01b0,
            volume: 34,
            phrase_id: 2,
        },
        PaulaVoice {
            period: 0x0128,
            volume: 26,
            phrase_id: 2,
        },
        PaulaVoice {
            period: 0x0170,
            volume: 24,
            phrase_id: 2,
        },
    ],
    [
        PaulaVoice {
            period: 0x0190,
            volume: 36,
            phrase_id: 3,
        },
        PaulaVoice {
            period: 0x0108,
            volume: 30,
            phrase_id: 3,
        },
        PaulaVoice {
            period: 0x0150,
            volume: 20,
            phrase_id: 3,
        },
    ],
    [
        PaulaVoice {
            period: 0x01c8,
            volume: 32,
            phrase_id: 4,
        },
        PaulaVoice {
            period: 0x0138,
            volume: 24,
            phrase_id: 4,
        },
        PaulaVoice {
            period: 0x0188,
            volume: 22,
            phrase_id: 4,
        },
    ],
];

/// Signed 16-bit integer weights for the 3-step native 68000 look-back kernel.
/// Layout per class: [w_history, w_event1, w_event2, w_promise, bias, w_seed].
/// Exact match with `lb_weights` in `asm/lowwater.s`.
pub const LOOKBACK_WEIGHTS: [[i16; 6]; 3] = [
    [-3, -4, -2, -3, 6, 0], // Class 0: ferry-landing / brace recollection
    [3, 4, -1, 3, 6, 0],    // Class 1: seed-terrace / anchor recollection
    [0, 1, 6, 0, 7, 1],     // Class 2: convoy / relay recollection
];

/// Stock PAL OCS A500 (524,288 B Chip RAM) allocation profile for Low Water Amiga.
/// Expanded profiles keep Chip RAM separate from non-DMA expansion memory.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct LowWaterChipBudget {
    pub profile_name: &'static str,
    pub is_stock_512k: bool,
    pub os_and_loader: u64,
    pub code_hunk: u64,
    pub stack_and_work: u64,
    pub village_bitplanes_4bpl: u64,
    pub journal_and_scene_cards: u64,
    pub copper_list: u64,
    pub paula_audio_buffers: u64,
    pub disk_and_save_buf: u64,
    pub lookback_weights_chip: u64,
    pub non_dma_expansion_bytes: u64,
    pub bitplane_cpu_stall_per_line: u32,
}

impl LowWaterChipBudget {
    pub fn external_reserve(&self) -> u64 {
        self.os_and_loader
            + self.stack_and_work
            + self.village_bitplanes_4bpl
            + self.journal_and_scene_cards
            + self.copper_list
            + self.paula_audio_buffers
            + self.disk_and_save_buf
            + self.lookback_weights_chip
    }

    pub fn total_chip_bytes(&self) -> u64 {
        self.code_hunk + self.external_reserve()
    }

    pub fn headroom(&self) -> Result<u64, &'static str> {
        CHIP.checked_sub(self.total_chip_bytes())
            .ok_or("Low Water profile exceeds 512 KiB stock A500 Chip RAM")
    }

    pub fn check_with_hunk(&self, usage: &Usage) -> Result<u64, &'static str> {
        usage.remaining(self.external_reserve())
    }
}

/// Compare stock 512 KiB PAL OCS model-off, stock 512 KiB PAL OCS with optional
/// native 68000 look-back, a separately labeled 1 MiB trapdoor Slow RAM profile,
/// and a negative over-budget comparator (8 uncompressed full-screen scene cards).
pub fn compare_lowwater_profiles(code_hunk: u64) -> [LowWaterChipBudget; 4] {
    [
        // Stock A500 PAL OCS, model OFF (canonical authored baseline)
        LowWaterChipBudget {
            profile_name: "STOCK_OFF",
            is_stock_512k: true,
            os_and_loader: 131_072,
            code_hunk,
            stack_and_work: 4_096,
            village_bitplanes_4bpl: 40_960,
            journal_and_scene_cards: 24_576,
            copper_list: 1_024,
            paula_audio_buffers: 20_480,
            disk_and_save_buf: 8_192,
            lookback_weights_chip: 0,
            non_dma_expansion_bytes: 0,
            bitplane_cpu_stall_per_line: 0,
        },
        // Stock A500 PAL OCS, optional native 68000 look-back ON (+2,048 B weights/card)
        LowWaterChipBudget {
            profile_name: "STOCK_ML",
            is_stock_512k: true,
            os_and_loader: 131_072,
            code_hunk,
            stack_and_work: 4_096,
            village_bitplanes_4bpl: 40_960,
            journal_and_scene_cards: 24_576,
            copper_list: 1_024,
            paula_audio_buffers: 20_480,
            disk_and_save_buf: 8_192,
            lookback_weights_chip: 2_048,
            non_dma_expansion_bytes: 0,
            bitplane_cpu_stall_per_line: 0,
        },
        // Separate A500 + 512 KiB Trapdoor Slow RAM ($C00000): non-DMA expansion
        // never counts as Chip RAM for bitplanes or Paula buffers.
        LowWaterChipBudget {
            profile_name: "TRAPDOOR_1M",
            is_stock_512k: false,
            os_and_loader: 131_072,
            code_hunk,
            stack_and_work: 4_096,
            village_bitplanes_4bpl: 40_960,
            journal_and_scene_cards: 24_576,
            copper_list: 1_024,
            paula_audio_buffers: 20_480,
            disk_and_save_buf: 8_192,
            lookback_weights_chip: 0,
            non_dma_expansion_bytes: 524_288,
            bitplane_cpu_stall_per_line: 0,
        },
        // Negative size comparator: 8 uncompressed 320x256 4-bpl scene cards (327,680 B)
        LowWaterChipBudget {
            profile_name: "OVERSIZED_CARDS",
            is_stock_512k: true,
            os_and_loader: 131_072,
            code_hunk,
            stack_and_work: 4_096,
            village_bitplanes_4bpl: 40_960,
            journal_and_scene_cards: 327_680,
            copper_list: 1_024,
            paula_audio_buffers: 20_480,
            disk_and_save_buf: 8_192,
            lookback_weights_chip: 2_048,
            non_dma_expansion_bytes: 0,
            bitplane_cpu_stall_per_line: 0,
        },
    ]
}

/// Deterministic 16-bit canonical state digest over the 12 authoritative bytes
/// (`ocs[0..12]`), matching `update_ocs` in `asm/lowwater.s`.
/// Independent of `model_enabled`, `seed`, and all ephemeral look-back fields.
pub fn canonical_digest(canonical_bytes: &[u8; 12]) -> u16 {
    let mut h: u16 = 0x5a3c;
    for &b in canonical_bytes {
        h = h.rotate_left(3) ^ u16::from(b);
        h = h.wrapping_add(0x0101);
    }
    h
}

/// Compute one signed 16-bit integer look-back class score (`class` in `0..3`),
/// matching `compute_lb_step` (`muls.w` + `add.w`) in `asm/lowwater.s`.
pub fn lookback_class_score(
    class_idx: usize,
    history_id: u8,
    event1_id: u8,
    event2_id: u8,
    promise_id: u8,
    seed: u8,
) -> i16 {
    let w = LOOKBACK_WEIGHTS[class_idx];
    let x0 = i16::from(history_id & 3).wrapping_mul(2).wrapping_sub(3);
    let x1 = i16::from(event1_id).wrapping_sub(2);
    let x2 = i16::from(event2_id).wrapping_mul(2).wrapping_sub(3);
    let x3 = i16::from(promise_id).wrapping_mul(2).wrapping_sub(3);
    let s = i16::from(seed & 7);

    w[4].wrapping_add(w[0].wrapping_mul(x0))
        .wrapping_add(w[1].wrapping_mul(x1))
        .wrapping_add(w[2].wrapping_mul(x2))
        .wrapping_add(w[3].wrapping_mul(x3))
        .wrapping_add(w[5].wrapping_mul(s))
}

/// Authored history summary and villager disagreement lines (host documentation/eval).
pub fn history_summary(history_id: u8) -> (&'static str, &'static str, &'static str) {
    match history_id & 3 {
        0 => (
            "H0: Ferry kept + Reserve spent",
            "Ferryman: The landing holds and crossing boats are running.",
            "Seed Keeper: Our reserve timber is nearly gone before autumn.",
        ),
        1 => (
            "H1: Ferry kept + Convoy delayed",
            "Ferryman: The slip stayed clear when the surge peaked.",
            "Seed Keeper: The lower beds sit wet while we wait two cycles for the convoy.",
        ),
        2 => (
            "H2: Seed beds kept + Reserve spent",
            "Seed Keeper: Every terrace stayed dry and ready for sowing.",
            "Ferryman: Patching the slip drained the reserve shed down to one crate.",
        ),
        _ => (
            "H3: Seed beds kept + Convoy delayed",
            "Seed Keeper: The winter grain is safe above the high-water mark.",
            "Ferryman: The crossing stands silent until the delayed convoy arrives.",
        ),
    }
}

/// Authored recombination control line bound to two witnessed events and promise.
/// Always available at zero wait cycles (model-off default and late fallback).
pub fn authored_recollection(event1_id: u8, event2_id: u8, promise_id: u8) -> String {
    let ev1 = match event1_id {
        EVENT1_BRACE => "braced the sluice",
        EVENT1_RELAY => "relayed the lantern line",
        EVENT1_ANCHOR => "anchored the weir chain",
        _ => "watched the basin rise",
    };
    let ev2 = match event2_id {
        CHOICE2_RESERVE => "opened the reserve store",
        CHOICE2_CONVOY => "waited on the coastal convoy",
        _ => "left the ledger open",
    };
    let pr = match promise_id {
        CHOICE1_FERRY => "keep the ferry crossing open",
        CHOICE1_SEEDS => "keep the seed beds dry",
        _ => "return before low water",
    };
    format!("Authored: You {ev1}, kept your word to {pr}, and {ev2}.")
}

/// Noncanonical ML look-back phrase formatter for validated class IDs (`1..=3`).
pub fn ml_recollection_line(
    line_id: u8,
    event1_id: u8,
    event2_id: u8,
    promise_id: u8,
) -> Option<String> {
    if event1_id == 0 || event2_id == 0 || promise_id == 0 {
        return None;
    }
    let tag = match line_id {
        1 => "Landing-watch cadence",
        2 => "Terrace-ledger cadence",
        3 => "Convoy-tide cadence",
        _ => return None,
    };
    Some(format!(
        "ML[{tag}] (ev1={event1_id}, ev2={event2_id}, pr={promise_id}): {}",
        authored_recollection(event1_id, event2_id, promise_id)
    ))
}

/// Exact pure-Rust twin of `asm/lowwater.s` (#4).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LowWaterMachine {
    // Authoritative canonical chapter state (preserved identically model-off and model-on)
    pub stage: u8,
    pub choice1: u8,
    pub choice2: u8,
    pub history_id: u8,
    pub supply: u8,
    pub delay_cycles: u8,
    pub journal_mask: u8,
    pub ending_reached: bool,
    pub event1_id: u8,
    pub event2_id: u8,
    pub promise_id: u8,
    pub visits: u8,
    pub cursor: u8,
    pub retries: u8,
    // Ephemeral UI / optional ML look-back state (never mutates canonical fields)
    pub model_enabled: bool,
    pub seed: u8,
    pub lookback_step: u8,
    pub lookback_status: u8,
    pub lookback_line: u8,
    pub lookback_scores: [i16; 3],
    pub status: u8,
}

impl Default for LowWaterMachine {
    fn default() -> Self {
        Self {
            stage: STAGE_ARRIVAL,
            choice1: CHOICE1_NONE,
            choice2: CHOICE2_NONE,
            history_id: 0,
            supply: 3,
            delay_cycles: 0,
            journal_mask: 0,
            ending_reached: false,
            event1_id: EVENT1_NONE,
            event2_id: CHOICE2_NONE,
            promise_id: CHOICE1_NONE,
            visits: 1,
            cursor: 0,
            retries: 0,
            model_enabled: false,
            seed: 0,
            lookback_step: 0,
            lookback_status: LB_STATUS_AUTH,
            lookback_line: 0,
            lookback_scores: [0; 3],
            status: 0,
        }
    }
}

impl LowWaterMachine {
    fn clear_lookback(&mut self) {
        self.lookback_step = 0;
        self.lookback_status = LB_STATUS_AUTH;
        self.lookback_line = 0;
        self.lookback_scores = [0; 3];
    }

    fn run_one_lookback_step(&mut self) {
        if !self.model_enabled {
            self.clear_lookback();
            self.status = 9; // LB
            return;
        }
        if self.lookback_step >= LOOKBACK_STEPS {
            self.clear_lookback();
        }
        let s = usize::from(self.lookback_step);
        self.lookback_scores[s] = lookback_class_score(
            s,
            self.history_id,
            self.event1_id,
            self.event2_id,
            self.promise_id,
            self.seed,
        );
        self.lookback_step += 1;
        if self.lookback_step < LOOKBACK_STEPS {
            self.lookback_status = LB_STATUS_STEP;
            self.lookback_line = 0;
            self.status = 9;
            return;
        }
        // Finalize on step 3: strict grounding guard + threshold check.
        if self.stage < STAGE_RETURN
            || self.event1_id == 0
            || self.event2_id == 0
            || self.promise_id == 0
        {
            self.lookback_status = LB_STATUS_ABST;
            self.lookback_line = 0;
            self.status = 9;
            return;
        }
        let mut best_idx: u8 = 0;
        let mut best_val: i16 = self.lookback_scores[0];
        for (i, &score) in self.lookback_scores.iter().enumerate().skip(1) {
            if score > best_val {
                best_val = score;
                best_idx = i as u8;
            }
        }
        if best_val < LOOKBACK_ABSTAIN_THRESHOLD {
            self.lookback_status = LB_STATUS_ABST;
            self.lookback_line = 0;
        } else {
            self.lookback_status = LB_STATUS_MLOK;
            self.lookback_line = best_idx + 1;
        }
        self.status = 9;
    }

    pub fn apply(&mut self, ch: u8) -> bool {
        let up = ch.to_ascii_uppercase();
        match up {
            b'Q' => return false,
            b'B' | b'R' | b'A' => {
                if self.stage <= STAGE_CROSSING {
                    self.event1_id = match up {
                        b'B' => EVENT1_BRACE,
                        b'R' => EVENT1_RELAY,
                        _ => EVENT1_ANCHOR,
                    };
                    self.stage = STAGE_GATE_CHOICE;
                    self.status = 1; // VERB
                } else {
                    self.status = 4; // LOCK
                }
            }
            b'H' => {
                if self.stage <= STAGE_CROSSING {
                    self.stage = STAGE_CROSSING;
                    if self.retries < 9 {
                        self.retries += 1;
                    }
                    self.status = 2; // RTRY
                } else {
                    self.status = 4; // LOCK
                }
            }
            b'1' | b'2' => {
                let pick = if up == b'1' { 1 } else { 2 };
                if self.stage == STAGE_GATE_CHOICE {
                    self.choice1 = pick;
                    self.promise_id = pick;
                    self.journal_mask |= JOURNAL_GATE_BIT;
                    self.stage = STAGE_AID_CHOICE;
                    self.status = 3; // CHOC
                } else if self.stage == STAGE_AID_CHOICE {
                    self.choice2 = pick;
                    self.event2_id = pick;
                    if pick == CHOICE2_RESERVE {
                        self.supply = 1;
                        self.delay_cycles = 0;
                    } else {
                        self.supply = 3;
                        self.delay_cycles = 2;
                    }
                    self.history_id = ((self.choice1 - 1) << 1) | (pick - 1);
                    self.journal_mask |= JOURNAL_AID_BIT;
                    self.stage = STAGE_RETURN;
                    self.clear_lookback();
                    self.status = 3; // CHOC
                } else {
                    self.status = 4; // LOCK
                }
            }
            b'E' => {
                if self.stage == STAGE_RETURN {
                    self.stage = STAGE_ENDING;
                    self.ending_reached = true;
                    self.journal_mask |= JOURNAL_ENDING_BIT;
                    self.status = 5; // END
                } else {
                    self.status = 4; // LOCK
                }
            }
            b'S' => {
                if self.visits < 9 {
                    self.visits += 1;
                }
                // Ephemeral generated prose is never persisted to saves.
                self.clear_lookback();
                self.status = 6; // SAVE
            }
            b'N' => {
                // Start a fresh chapter run; invalidate any cached look-back so
                // stale prose never leaks across history branches.
                self.stage = STAGE_ARRIVAL;
                self.choice1 = CHOICE1_NONE;
                self.choice2 = CHOICE2_NONE;
                self.history_id = 0;
                self.supply = 3;
                self.delay_cycles = 0;
                self.journal_mask = 0;
                self.ending_reached = false;
                self.event1_id = EVENT1_NONE;
                self.event2_id = CHOICE2_NONE;
                self.promise_id = CHOICE1_NONE;
                self.retries = 0;
                self.clear_lookback();
                self.status = 7; // NEW
            }
            b'M' => {
                self.model_enabled = !self.model_enabled;
                self.clear_lookback();
                self.status = 8; // ML
            }
            b'T' => {
                self.seed = (self.seed + 1) & 7;
                self.clear_lookback();
                self.status = 8; // ML
            }
            b'J' => {
                self.cursor = (self.cursor + 1) & 3;
                self.status = 0; // OK
            }
            b'L' => {
                self.run_one_lookback_step();
            }
            b'K' => {
                if !self.model_enabled {
                    self.clear_lookback();
                    self.status = 9;
                } else {
                    if self.lookback_step >= LOOKBACK_STEPS {
                        self.clear_lookback();
                    }
                    while self.lookback_step < LOOKBACK_STEPS {
                        self.run_one_lookback_step();
                    }
                }
            }
            b'U' => {
                // Late / budget-exceeded fallback to authored recombination.
                self.clear_lookback();
                self.lookback_status = LB_STATUS_LATE;
                self.status = 11; // LATE
            }
            b'X' => {
                self.clear_lookback();
                self.status = 10; // CANC
            }
            _ => {}
        }
        true
    }

    pub fn canonical_bytes(&self) -> [u8; 12] {
        [
            self.stage,
            self.choice1,
            self.choice2,
            self.history_id & 3,
            self.supply,
            self.delay_cycles,
            self.journal_mask,
            u8::from(self.ending_reached),
            self.event1_id,
            self.event2_id,
            self.promise_id,
            self.visits,
        ]
    }

    pub fn canonical_digest(&self) -> u16 {
        canonical_digest(&self.canonical_bytes())
    }

    pub fn ocs_shadow(&self) -> [u8; LOWWATER_OCS_SHADOW_LEN] {
        let mut out = [0u8; LOWWATER_OCS_SHADOW_LEN];
        let canon = self.canonical_bytes();
        out[0..12].copy_from_slice(&canon);
        out[12] = u8::from(self.model_enabled);
        out[13] = self.lookback_step;
        out[14] = self.lookback_status;
        out[15] = self.lookback_line;

        let digest = canonical_digest(&canon);
        out[16..18].copy_from_slice(&digest.to_be_bytes());

        let (pal, paula) = if self.stage >= STAGE_RETURN {
            let idx = usize::from(self.history_id & 3);
            (HISTORY_PALETTES[idx], HISTORY_PAULA[idx])
        } else {
            (ARRIVAL_PALETTE, ARRIVAL_PAULA)
        };
        for (i, c) in pal.iter().enumerate() {
            out[18 + i * 2..20 + i * 2].copy_from_slice(&c.to_be_bytes());
        }
        for (i, v) in paula.iter().enumerate() {
            let base = 26 + i * 4;
            out[base..base + 2].copy_from_slice(&v.period.to_be_bytes());
            out[base + 2] = v.volume;
            out[base + 3] = v.phrase_id;
        }
        out[38] = self.cursor & 3;
        out[39] = self.retries;
        out
    }

    pub fn format_panel(&self) -> String {
        let st = match self.status {
            1 => "VERB",
            2 => "RTRY",
            3 => "CHOC",
            4 => "LOCK",
            5 => "END ",
            6 => "SAVE",
            7 => "NEW ",
            8 => "ML  ",
            9 => "LB  ",
            10 => "CANC",
            11 => "LATE",
            _ => "OK  ",
        };
        format!(
            "LW ST {} H {} C {}/{} SP {} DL {} J {} EV {}/{} PR {} EN {} V {} ML {} LB {}:{}:{} CR {} {st}\n",
            self.stage,
            self.history_id & 3,
            self.choice1,
            self.choice2,
            self.supply,
            self.delay_cycles,
            self.journal_mask,
            self.event1_id,
            self.event2_id,
            self.promise_id,
            u8::from(self.ending_reached),
            self.visits,
            u8::from(self.model_enabled),
            self.lookback_step,
            self.lookback_status,
            self.lookback_line,
            self.cursor & 3
        )
    }
}

pub fn format_lowwater_report(rows: &[LowWaterChipBudget]) -> String {
    let mut out = String::from(
        "PAL A500 OCS Low Water Amiga (#4) | 524288 B Chip RAM (stock vs separate expansion)\n",
    );
    for r in rows {
        let status = match r.headroom() {
            Ok(free) => format!("fits ({free} B Chip free)"),
            Err(_) => format!("OVER BUDGET (+{} B Chip)", r.total_chip_bytes() - CHIP),
        };
        let tier = if r.is_stock_512k {
            "stock-512k"
        } else {
            "exp-nonDMA"
        };
        out.push_str(&format!(
            "- {:<15} [{}] | cards {:>6} B | paula {:>5} B | ml {:>4} B | total {:>6} B | {}\n",
            r.profile_name,
            tier,
            r.journal_and_scene_cards,
            r.paula_audio_buffers,
            r.lookback_weights_chip,
            r.total_chip_bytes(),
            status
        ));
    }
    out
}
