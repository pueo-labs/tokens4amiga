//! Baked-camera harbor survey experiment in Low Water Amiga (#6).
//!
//! Pure Rust standard library reference, PAL OCS A500 512 KiB Chip RAM budget
//! comparison (`BAKED` shared planar blocks vs `WIRE` sparse wireframe vs
//! `FIXED` static control vs `RAW8` full-screen comparator), and exact twin of
//! the position-independent 68000 companion `asm/harbor.s`.
//!
//! Tier disclosure: CPU-level 68000 replay and static Chip RAM / Blitter DMA
//! arithmetic only. No WinUAE capture, Paula audio playback, or physical A500
//! hardware pass is claimed here.

use crate::{CHIP, Usage};

pub const VIEW_COUNT: usize = 8;
pub const SHARED_BLOCKS: u64 = 16;
pub const BLOCK_BYTES_4BPL: u64 = 128; // 16x16 px * 4 bitplanes = 128 B
pub const VIEW_MAP_BYTES: u64 = 48; // 8x6 block grid (128x96 viewport)
pub const BAKED_ASSET_BYTES: u64 =
    SHARED_BLOCKS * BLOCK_BYTES_4BPL + (VIEW_COUNT as u64) * VIEW_MAP_BYTES; // 2,432 B
pub const WIRE_EDGE_BYTES: u64 = (VIEW_COUNT as u64) * 24 * 4; // 768 B (24 edges x 4 B)
pub const FIXED_ASSET_BYTES: u64 = SHARED_BLOCKS * BLOCK_BYTES_4BPL + VIEW_MAP_BYTES; // 2,096 B
pub const RAW8_FULL_BITMAP_BYTES: u64 = (VIEW_COUNT as u64) * 320 * 256 / 2; // 327,680 B

pub const CLUE_SLIP_MOORING: u8 = 1 << 0; // Visible ONLY at angle 3 (SE slip)
pub const CLUE_BREAKWATER_CHAIN: u8 = 1 << 1; // Visible ONLY at angle 6 (W breakwater)
pub const SLIP_ANGLE: u8 = 3;
pub const BREAKWATER_ANGLE: u8 = 6;

pub const REFERENCE_CODE_HUNK_BYTES: u64 = 1_124;
pub const HARBOR_OCS_SHADOW_LEN: usize = 32;

/// Compass headings for the 8 baked angles around the foggy harbor beacon.
pub const COMPASS_TAGS: [&[u8; 2]; VIEW_COUNT] =
    [b"N ", b"NE", b"E ", b"SE", b"S ", b"SW", b"W ", b"NW"];

/// Deterministic 8-view fog/beacon OCS $0RGB palette accent and viewport signature.
pub const VIEW_LAMP_COLORS: [u16; VIEW_COUNT] = [
    0x0dc6, 0x0ec7, 0x0fd8, 0x0fe9, 0x0dc6, 0x0ba5, 0x0984, 0x0ba5,
];

/// Distinct shared-block map digest byte per view (all 8 views pairwise distinct).
pub const VIEW_MAP_SIGNATURES: [u8; VIEW_COUNT] = [0x19, 0x2c, 0x3f, 0x4a, 0x5d, 0x6e, 0x71, 0x84];

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SurveyRenderMode {
    Baked = 0,
    Wire = 1,
    Fixed = 2,
}

impl SurveyRenderMode {
    pub fn from_u8(v: u8) -> Self {
        match v % 3 {
            0 => Self::Baked,
            1 => Self::Wire,
            _ => Self::Fixed,
        }
    }

    pub fn next(self) -> Self {
        Self::from_u8((self as u8) + 1)
    }

    pub fn tag(self) -> &'static [u8; 5] {
        match self {
            Self::Baked => b"BAKED",
            Self::Wire => b"WIRE ",
            Self::Fixed => b"FIXED",
        }
    }
}

/// Stock PAL OCS A500 (524,288 B Chip RAM, 0 Fast RAM) allocation breakdown.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct HarborChipBudget {
    pub mode_name: &'static str,
    pub os_and_loader: u64,
    pub code_hunk: u64,
    pub stack_and_work: u64,
    pub main_bitplanes_4bpl: u64,
    pub viewport_double_buf: u64,
    pub scene_assets: u64,
    pub copper_list: u64,
    pub paula_audio_buffers: u64,
    pub journal_and_disk_buf: u64,
    pub turn_blitter_slots: u32,
    pub slip_clue_reachable: bool,
}

impl HarborChipBudget {
    pub fn external_reserve(&self) -> u64 {
        self.os_and_loader
            + self.stack_and_work
            + self.main_bitplanes_4bpl
            + self.viewport_double_buf
            + self.scene_assets
            + self.copper_list
            + self.paula_audio_buffers
            + self.journal_and_disk_buf
    }

    pub fn total_chip_bytes(&self) -> u64 {
        self.code_hunk + self.external_reserve()
    }

    pub fn headroom(&self) -> Result<u64, &'static str> {
        CHIP.checked_sub(self.total_chip_bytes())
            .ok_or("harbor survey exceeds 512 KiB stock A500 Chip RAM")
    }

    pub fn check_with_hunk(&self, usage: &Usage) -> Result<u64, &'static str> {
        usage.remaining(self.external_reserve())
    }
}

/// Compare `BAKED` (8 shared planar block views + Blitter), `WIRE` (sparse
/// precomputed wireframe), `FIXED` (static single-view control), and `RAW8`
/// (8 full raw 4bpl bitmaps, negative size comparator) on stock 512 KiB PAL OCS.
pub fn compare_survey_modes(code_hunk: u64) -> [HarborChipBudget; 4] {
    // Common stock PAL OCS A500 reserves (zero Fast RAM):
    // - OS/loader/Exec/DOS Shell: 131,072 B
    // - 320x256x4bpl base display (16-color fog/beacon palette): 40,960 B
    // - 4-channel Paula harbor foghorn/bell motif buffers: 16,384 B
    // - Copper fog/horizon gradient list: 1,024 B
    // - Stack (4,096 B) + illustrated journal/disk I/O buffer (8,192 B)
    let base = |mode_name: &'static str,
                viewport_double_buf: u64,
                scene_assets: u64,
                turn_blitter_slots: u32,
                slip_clue_reachable: bool|
     -> HarborChipBudget {
        HarborChipBudget {
            mode_name,
            os_and_loader: 131_072,
            code_hunk,
            stack_and_work: 4_096,
            main_bitplanes_4bpl: 40_960,
            viewport_double_buf,
            scene_assets,
            copper_list: 1_024,
            paula_audio_buffers: 16_384,
            journal_and_disk_buf: 8_192,
            turn_blitter_slots,
            slip_clue_reachable,
        }
    };
    [
        // 48 block blits * 32 DMA slots/block = 1,536 slots (~4.3% of PAL frame)
        base("BAKED", 12_288, BAKED_ASSET_BYTES, 1_536, true),
        // 24 wireframe edges * 40 line-draw slots = 960 slots (no fog shading)
        base("WIRE", 12_288, WIRE_EDGE_BYTES, 960, true),
        // Static control: 0 turn blits, no second buffer, but occluded slip unreachable
        base("FIXED", 0, FIXED_ASSET_BYTES, 0, false),
        // Equal-view raw bitmap comparator: 8 x 40,960 B = 327,680 B (over 512 KiB!)
        base("RAW8", 40_960, RAW8_FULL_BITMAP_BYTES, 20_480, true),
    ]
}

/// Deterministic 32-byte Chip-RAM OCS/Blitter/Paula hardware shadow matching `asm/harbor.s`.
pub fn build_ocs_shadow(
    mode: SurveyRenderMode,
    angle: u8,
    journal_mask: u8,
    journal_count: u8,
    report_filed: bool,
    visits: u8,
) -> [u8; HARBOR_OCS_SHADOW_LEN] {
    let idx = usize::from(angle & 7);
    let mut out = [0u8; HARBOR_OCS_SHADOW_LEN];
    out[0] = mode as u8;
    out[1] = angle & 7;
    out[2] = VIEW_MAP_SIGNATURES[idx];
    out[3] = visible_clue_at(mode, angle);
    out[4] = journal_mask;
    out[5] = journal_count;
    out[6] = u8::from(report_filed);
    out[7] = visits;
    // Blitter copy count (u16 BE) at +8: 48 blocks (BAKED), 24 edges (WIRE), 0 (FIXED)
    let blits: u16 = match mode {
        SurveyRenderMode::Baked => 48,
        SurveyRenderMode::Wire => 24,
        SurveyRenderMode::Fixed => 0,
    };
    out[8..10].copy_from_slice(&blits.to_be_bytes());
    // 4-color fog/beacon Copper table (4 x u16 BE) at +10..+18
    let colors: [u16; 4] = [
        0x0123, // night fog sky
        0x0235, // outer harbor water
        0x0567, // slip pier timber
        VIEW_LAMP_COLORS[idx],
    ];
    for (i, c) in colors.iter().enumerate() {
        out[10 + i * 2..12 + i * 2].copy_from_slice(&c.to_be_bytes());
    }
    // 2 Paula harbor audio channels (period u16 BE, vol u8, flags u8) at +18..+26
    let foghorn_period: u16 = 0x01a0 + u16::from(idx as u8) * 8;
    let bell_period: u16 = if visible_clue_at(mode, angle) != 0 {
        0x0110
    } else {
        0x0140
    };
    out[18..20].copy_from_slice(&foghorn_period.to_be_bytes());
    out[20] = 36;
    out[21] = 1;
    out[22..24].copy_from_slice(&bell_period.to_be_bytes());
    out[24] = 28;
    out[25] = 1;
    // Reserved tail [26..32] stays 0
    out
}

/// Which clue is visible from the current camera angle and mode.
/// In `FIXED` control mode, the camera stays locked on N (angle 0) so occluded clues are hidden.
pub fn visible_clue_at(mode: SurveyRenderMode, angle: u8) -> u8 {
    if mode == SurveyRenderMode::Fixed {
        return 0;
    }
    match angle & 7 {
        SLIP_ANGLE => CLUE_SLIP_MOORING,
        BREAKWATER_ANGLE => CLUE_BREAKWATER_CHAIN,
        _ => 0,
    }
}

/// Exact Rust reference twin of `asm/harbor.s` (#6).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HarborSurveyMachine {
    pub mode: SurveyRenderMode,
    pub angle: u8,
    pub journal_mask: u8,
    pub journal_count: u8,
    pub report_filed: bool,
    pub visits: u8,
    pub status: u8, // 0=OK, 1=ADDED, 2=KNOWN, 3=NONE, 4=FILED, 5=NEED_SLIP, 6=REOPEN
}

impl Default for HarborSurveyMachine {
    fn default() -> Self {
        Self {
            mode: SurveyRenderMode::Baked,
            angle: 0,
            journal_mask: 0,
            journal_count: 0,
            report_filed: false,
            visits: 1,
            status: 0,
        }
    }
}

impl HarborSurveyMachine {
    pub fn apply(&mut self, ch: u8) -> bool {
        let up = ch.to_ascii_uppercase();
        match up {
            b'Q' => return false,
            b'A' | b'L' => {
                if self.mode != SurveyRenderMode::Fixed {
                    self.angle = (self.angle + 7) & 7;
                }
                self.status = 0;
            }
            b'D' | b'R' => {
                if self.mode != SurveyRenderMode::Fixed {
                    self.angle = (self.angle + 1) & 7;
                }
                self.status = 0;
            }
            b'V' => {
                self.mode = self.mode.next();
                if self.mode == SurveyRenderMode::Fixed {
                    self.angle = 0;
                }
                self.status = 0;
            }
            b'I' | b' ' => {
                let clue = visible_clue_at(self.mode, self.angle);
                if clue == 0 {
                    self.status = 3; // NONE visible here
                } else if self.journal_mask & clue != 0 {
                    self.status = 2; // KNOWN (idempotent, never duplicates)
                } else {
                    self.journal_mask |= clue;
                    self.journal_count += 1;
                    self.status = 1; // ADDED
                }
            }
            b'G' => {
                if self.journal_mask & CLUE_SLIP_MOORING != 0 {
                    self.report_filed = true;
                    self.status = 4; // FILED
                } else {
                    self.status = 5; // NEED_SLIP
                }
            }
            b'E' => {
                // Leave and reopen harbor: preserve journal & filed report, reset angle to N (0).
                self.angle = 0;
                self.visits = self.visits.wrapping_add(1);
                if self.visits > 9 {
                    self.visits = 9;
                }
                self.status = 6; // REOPEN
            }
            _ => {}
        }
        true
    }

    pub fn ocs_shadow(&self) -> [u8; HARBOR_OCS_SHADOW_LEN] {
        build_ocs_shadow(
            self.mode,
            self.angle,
            self.journal_mask,
            self.journal_count,
            self.report_filed,
            self.visits,
        )
    }

    pub fn format_panel(&self) -> String {
        let mode = std::str::from_utf8(self.mode.tag()).unwrap_or("BAKED");
        let dir = std::str::from_utf8(COMPASS_TAGS[usize::from(self.angle & 7)]).unwrap_or("N ");
        let vis = match visible_clue_at(self.mode, self.angle) {
            CLUE_SLIP_MOORING => "SLIP",
            CLUE_BREAKWATER_CHAIN => "CHIN",
            _ => "FOG ",
        };
        let status = match self.status {
            1 => "ADD ",
            2 => "DUP ",
            3 => "NONE",
            4 => "FILE",
            5 => "LOCK",
            6 => "OPEN",
            _ => "OK  ",
        };
        format!(
            "H {mode} ANG {0} {dir} VIS {vis} J {1} M {2} F {3} V {4} {status}\n",
            self.angle & 7,
            self.journal_count,
            self.journal_mask,
            u8::from(self.report_filed),
            self.visits
        )
    }
}

pub fn format_survey_report(rows: &[HarborChipBudget]) -> String {
    let mut out = String::from("PAL A500 OCS Harbor Survey (#6) | 524288 B Chip RAM, 0 Fast RAM\n");
    for r in rows {
        let status = match r.headroom() {
            Ok(free) => format!("fits ({free} B free)"),
            Err(_) => format!("OVER BUDGET (+{} B)", r.total_chip_bytes() - CHIP),
        };
        out.push_str(&format!(
            "- {:<5} | assets {:>6} B | dblbuf {:>5} B | blits {:>5} slots | total {:>6} B | slip_clue={} | {}\n",
            r.mode_name,
            r.scene_assets,
            r.viewport_double_buf,
            r.turn_blitter_slots,
            r.total_chip_bytes(),
            r.slip_clue_reachable,
            status
        ));
    }
    out
}
