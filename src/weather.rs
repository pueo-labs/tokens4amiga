//! Stock PAL OCS A500 weather illustration budget, DMA contention model,
//! and deterministic integer forecast oracle + state machine.
//!
//! Hardware baseline: PAL OCS A500, Motorola 68000, 512 KiB Chip RAM only
//! (zero Fast RAM, zero AGA, zero Kickstart/Workbench media bundled).

use crate::{CHIP, Usage};

pub const SCREEN_WIDTH: u32 = 320;
pub const SCREEN_HEIGHT: u32 = 256;
pub const TOTAL_SCANLINES: u32 = 312;
pub const VBLANK_SCANLINES: u32 = TOTAL_SCANLINES - SCREEN_HEIGHT;
pub const SLOTS_PER_SCANLINE: u32 = 227;
pub const CPU_EVEN_SLOTS_PER_SCANLINE: u32 = 113;
pub const FRAME_DMA_SLOTS: u32 = SLOTS_PER_SCANLINE * TOTAL_SCANLINES;
pub const FRAME_CPU_EVEN_SLOTS: u32 = CPU_EVEN_SLOTS_PER_SCANLINE * TOTAL_SCANLINES;

pub const LINE_BYTES: u64 = 40;
pub const BITPLANE_BYTES: u64 = LINE_BYTES * SCREEN_HEIGHT as u64; // 10,240 B
pub const FINE_SCROLL_EXTRA_PER_PLANE: u64 = 2 * SCREEN_HEIGHT as u64; // 512 B

/// Shared non-display Chip RAM reserves held constant across all three OCS
/// visual modes so equal-budget and equal-audio comparisons stay apples-to-apples.
pub const DEFAULT_OS_LOADER_RESERVE: u64 = 131_072;
pub const DEFAULT_PAULA_SAMPLES: u64 = 16_384; // 4 channels: rain 6 KiB, surf 4 KiB, horn 4 KiB, chime 2 KiB
pub const DEFAULT_VISUAL_ASSETS: u64 = 16_384; // Equal visual asset budget across all 3 modes
pub const DEFAULT_FORECAST_STATE: u64 = 1_024;
pub const DEFAULT_STACK_BYTES: u64 = 4_096;
pub const DEFAULT_DISK_WORK_BUFFERS: u64 = 8_192;

/// Reference fallback code allocation used when `a500 weather` is run without
/// an assembled Hunk path. Replaced with exact `inspect()` bytes when given a Hunk.
pub const REFERENCE_CODE_HUNK_BYTES: u64 = 2_048;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum OcsVisualMode {
    /// Static / prepacked independent frames at equal total asset bytes (4 bpl, 16 colors).
    StaticPrepacked,
    /// 1-playfield planar dirty-rectangle / shared blocks + Copper sky/lamp gradient (4 bpl, 16 colors).
    OnePlayfieldDirtyRectCopper,
    /// Low-res dual-playfield parallax (3+3 bpl, 7 colors + transparent per playfield, fine scroll).
    DualPlayfieldParallax,
}

impl OcsVisualMode {
    pub const ALL: [Self; 3] = [
        Self::StaticPrepacked,
        Self::OnePlayfieldDirtyRectCopper,
        Self::DualPlayfieldParallax,
    ];

    pub fn code_tag(self) -> &'static str {
        match self {
            Self::StaticPrepacked => "STAT",
            Self::OnePlayfieldDirtyRectCopper => "DIRT",
            Self::DualPlayfieldParallax => "DUAL",
        }
    }

    pub fn label(self) -> &'static str {
        match self {
            Self::StaticPrepacked => "Static / prepacked frames (4 bpl, 1 PF)",
            Self::OnePlayfieldDirtyRectCopper => "1-PF dirty-rect + Copper gradient (4 bpl)",
            Self::DualPlayfieldParallax => "Dual-playfield parallax (3+3 bpl, fine scroll)",
        }
    }

    pub fn from_u8(v: u8) -> Self {
        match v % 3 {
            0 => Self::StaticPrepacked,
            1 => Self::OnePlayfieldDirtyRectCopper,
            _ => Self::DualPlayfieldParallax,
        }
    }

    pub fn as_u8(self) -> u8 {
        match self {
            Self::StaticPrepacked => 0,
            Self::OnePlayfieldDirtyRectCopper => 1,
            Self::DualPlayfieldParallax => 2,
        }
    }

    pub fn bitplanes(self) -> u8 {
        match self {
            Self::StaticPrepacked | Self::OnePlayfieldDirtyRectCopper => 4,
            Self::DualPlayfieldParallax => 6,
        }
    }

    pub fn scrolled_planes(self) -> u8 {
        match self {
            Self::StaticPrepacked | Self::OnePlayfieldDirtyRectCopper => 0,
            Self::DualPlayfieldParallax => 3,
        }
    }

    pub fn palette_summary(self) -> &'static str {
        match self {
            Self::StaticPrepacked => "16 shared colors (no dynamic sky gradient)",
            Self::OnePlayfieldDirtyRectCopper => "16 shared colors + Copper sky/lamp splits",
            Self::DualPlayfieldParallax => {
                "7+7 split (7 colors + transparent per PF; no free alpha)"
            }
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ChipRamBreakdown {
    pub os_loader_reserve: u64,
    pub code_hunk: u64,
    pub bitplanes: u64,
    pub fine_scroll_extra: u64,
    pub copper_list: u64,
    pub paula_samples: u64,
    pub visual_assets: u64,
    pub forecast_model_state: u64,
    pub stack: u64,
    pub disk_work_buffers: u64,
}

impl ChipRamBreakdown {
    pub fn for_mode(mode: OcsVisualMode, code_hunk: u64) -> Self {
        let bitplanes = u64::from(mode.bitplanes()) * BITPLANE_BYTES;
        let fine_scroll_extra = u64::from(mode.scrolled_planes()) * FINE_SCROLL_EXTRA_PER_PLANE;
        let copper_list = match mode {
            OcsVisualMode::StaticPrepacked => 128,
            OcsVisualMode::OnePlayfieldDirtyRectCopper | OcsVisualMode::DualPlayfieldParallax => {
                512
            }
        };
        Self {
            os_loader_reserve: DEFAULT_OS_LOADER_RESERVE,
            code_hunk,
            bitplanes,
            fine_scroll_extra,
            copper_list,
            paula_samples: DEFAULT_PAULA_SAMPLES,
            visual_assets: DEFAULT_VISUAL_ASSETS,
            forecast_model_state: DEFAULT_FORECAST_STATE,
            stack: DEFAULT_STACK_BYTES,
            disk_work_buffers: DEFAULT_DISK_WORK_BUFFERS,
        }
    }

    /// Everything in Chip RAM outside the executable Hunk allocations.
    pub fn external_reserve(&self) -> u64 {
        self.os_loader_reserve
            + self.bitplanes
            + self.fine_scroll_extra
            + self.copper_list
            + self.paula_samples
            + self.visual_assets
            + self.forecast_model_state
            + self.stack
            + self.disk_work_buffers
    }

    pub fn total_allocated(&self) -> u64 {
        self.external_reserve().saturating_add(self.code_hunk)
    }

    pub fn headroom(&self) -> Result<u64, &'static str> {
        CHIP.checked_sub(self.total_allocated())
            .ok_or("over 512 KiB Chip RAM budget")
    }

    /// Validate a real inspected Hunk against the stock 512 KiB Chip RAM budget
    /// using the exact `Usage::remaining` checker from `a500::inspect`.
    pub fn check_with_hunk(&self, usage: &Usage) -> Result<u64, &'static str> {
        usage.remaining(self.external_reserve())
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct DmaContention {
    pub bitplanes: u8,
    pub fetch_groups_per_line: u32,
    pub refresh_slots_per_line: u32,
    pub paula_slots_per_line: u32,
    pub bitplane_odd_slots_per_line: u32,
    pub bitplane_even_slots_per_line: u32,
    pub copper_peak_even_slots_per_line: u32,
    pub copper_frame_slots: u32,
    pub blitter_words_per_frame: u32,
    pub blitter_cycles_per_word: u32,
    pub blitter_frame_slots: u32,
    pub total_dma_slots_per_frame: u32,
    pub cpu_free_even_slots_active_line: u32,
    pub cpu_free_even_slots_peak_copper_line: u32,
    pub cpu_free_even_slots_per_frame: u32,
    pub blitter_fits_vblank: bool,
    pub forecast_step_cpu_slots: u32,
    pub max_forecast_steps_per_frame: u32,
}

impl DmaContention {
    /// Compute PAL OCS per-scanline and per-frame Chip-RAM DMA contention at
    /// worst visible scene with 4 Paula audio channels active and BLTPRI=0.
    pub fn for_mode(mode: OcsVisualMode) -> Self {
        let bitplanes = mode.bitplanes();
        let fetch_groups_per_line = if mode.scrolled_planes() > 0 { 21 } else { 20 };
        let refresh_slots_per_line = 4;
        let paula_slots_per_line = 4; // 4 active Paula channels, max 1 word each per line
        let bitplane_odd_slots_per_line = u32::from(bitplanes.min(4)) * fetch_groups_per_line;
        let bitplane_even_slots_per_line =
            u32::from(bitplanes.saturating_sub(4)) * fetch_groups_per_line;

        let (copper_peak_even_slots_per_line, copper_frame_slots) = match mode {
            OcsVisualMode::StaticPrepacked => (2, 32),
            OcsVisualMode::OnePlayfieldDirtyRectCopper | OcsVisualMode::DualPlayfieldParallax => {
                (6, 192)
            }
        };

        // Worst-case changing-region blit per animation frame:
        // - Static: 0 steady-state blit words (full inset swap only on rare scene switch).
        // - 1-PF dirty rect: 64x48 px (4 words x 48 lines x 4 planes = 768 words),
        //   cookie-cut masked blit (A+B+C->D = 4 DMA cycles/word = 3,072 slots).
        // - Dual-PF: PF2 scrolls via BPLCON1/pointers; PF1 lighthouse lamp window
        //   32x32 px (2 words x 32 lines x 3 planes = 192 words) x 4 cycles = 768 slots.
        let (blitter_words_per_frame, blitter_cycles_per_word) = match mode {
            OcsVisualMode::StaticPrepacked => (0, 2),
            OcsVisualMode::OnePlayfieldDirtyRectCopper => (768, 4),
            OcsVisualMode::DualPlayfieldParallax => (192, 4),
        };
        let blitter_frame_slots = blitter_words_per_frame * blitter_cycles_per_word;

        let refresh_frame = refresh_slots_per_line * TOTAL_SCANLINES;
        let paula_frame = paula_slots_per_line * TOTAL_SCANLINES;
        let bpl_odd_frame = bitplane_odd_slots_per_line * SCREEN_HEIGHT;
        let bpl_even_frame = bitplane_even_slots_per_line * SCREEN_HEIGHT;

        let total_dma_slots_per_frame = refresh_frame
            + paula_frame
            + bpl_odd_frame
            + bpl_even_frame
            + copper_frame_slots
            + blitter_frame_slots;

        let cpu_free_even_slots_active_line =
            CPU_EVEN_SLOTS_PER_SCANLINE.saturating_sub(bitplane_even_slots_per_line);
        let cpu_free_even_slots_peak_copper_line =
            cpu_free_even_slots_active_line.saturating_sub(copper_peak_even_slots_per_line);

        // Worst-case active-display even-cycle sharing with BLTPRI=0: half of Blitter
        // slots contend with even CPU cycles.
        let blitter_even_contention = blitter_frame_slots / 2;
        let cpu_free_even_slots_per_frame = FRAME_CPU_EVEN_SLOTS
            .saturating_sub(bpl_even_frame)
            .saturating_sub(copper_frame_slots)
            .saturating_sub(blitter_even_contention);

        // VBlank has 56 scanlines; excluding refresh (4) and Paula (4), 219 slots/line remain.
        let vblank_free_slots =
            VBLANK_SCANLINES * (SLOTS_PER_SCANLINE - refresh_slots_per_line - paula_slots_per_line);
        let blitter_fits_vblank = blitter_frame_slots <= vblank_free_slots;

        // One bounded 68000 forecast step (4x muls.w + loop + table lookup + state update)
        // costs ~140 68000 bus cycles (~70 Chip-RAM DMA even slots) including instruction fetch.
        let forecast_step_cpu_slots = 70;
        // Reserve 2,000 even slots per frame for shell/input polling, Copper/Paula update, and margin.
        let max_forecast_steps_per_frame =
            cpu_free_even_slots_per_frame.saturating_sub(2_000) / forecast_step_cpu_slots;

        Self {
            bitplanes,
            fetch_groups_per_line,
            refresh_slots_per_line,
            paula_slots_per_line,
            bitplane_odd_slots_per_line,
            bitplane_even_slots_per_line,
            copper_peak_even_slots_per_line,
            copper_frame_slots,
            blitter_words_per_frame,
            blitter_cycles_per_word,
            blitter_frame_slots,
            total_dma_slots_per_frame,
            cpu_free_even_slots_active_line,
            cpu_free_even_slots_peak_copper_line,
            cpu_free_even_slots_per_frame,
            blitter_fits_vblank,
            forecast_step_cpu_slots,
            max_forecast_steps_per_frame,
        }
    }

    /// DMA bus utilization in tenths of a percent (e.g. 370 => 37.0%).
    pub fn dma_bus_permille(&self) -> u32 {
        (self.total_dma_slots_per_frame * 1000) / FRAME_DMA_SLOTS
    }

    /// Free 68000 Chip-RAM even-cycle availability in tenths of a percent (e.g. 951 => 95.1%).
    pub fn cpu_free_permille(&self) -> u32 {
        (self.cpu_free_even_slots_per_frame * 1000) / FRAME_CPU_EVEN_SLOTS
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ModeComparison {
    pub mode: OcsVisualMode,
    pub ram: ChipRamBreakdown,
    pub dma: DmaContention,
    pub equal_asset_frames_or_cels: u32,
    pub equal_asset_note: &'static str,
}

pub fn compare_all_modes(code_hunk_bytes: u64) -> [ModeComparison; 3] {
    OcsVisualMode::ALL.map(|mode| {
        let ram = ChipRamBreakdown::for_mode(mode, code_hunk_bytes);
        let dma = DmaContention::for_mode(mode);
        let (equal_asset_frames_or_cels, equal_asset_note) = match mode {
            OcsVisualMode::StaticPrepacked => (
                (ram.visual_assets / 8_192) as u32,
                "2 independent 128x128 4-bpl inset frames (0 full 320x256 extra frames fit)",
            ),
            OcsVisualMode::OnePlayfieldDirtyRectCopper => (
                ((ram.visual_assets - 4_096) / 1_536) as u32,
                "8 changing-region 64x48 4-bpl cels (12,288 B) + 4,096 B shared rock/fog blocks",
            ),
            OcsVisualMode::DualPlayfieldParallax => (
                8,
                "8,192 B PF1 lighthouse strips + 8,192 B PF2 3-bpl scrolling fog/rain silhouettes",
            ),
        };
        ModeComparison {
            mode,
            ram,
            dma,
            equal_asset_frames_or_cels,
            equal_asset_note,
        }
    })
}

pub fn format_comparison_report(rows: &[ModeComparison; 3]) -> String {
    let mut out = String::new();
    out.push_str(
        "PAL OCS A500 Weather Illustration Budget & DMA Comparison (524,288 B Chip RAM, 0 Fast RAM)\n",
    );
    out.push_str(
        "Tier: static Chip RAM / DMA analysis + m68000 CPU replay (no WinUAE or physical A500 capture)\n\n",
    );
    for row in rows {
        let headroom = row.ram.headroom().unwrap_or(0);
        let bus_pct = row.dma.dma_bus_permille();
        let cpu_pct = row.dma.cpu_free_permille();
        out.push_str(&format!("[{}] {}\n", row.mode.code_tag(), row.mode.label()));
        out.push_str(&format!("  Palette : {}\n", row.mode.palette_summary()));
        out.push_str(&format!(
            "  Chip RAM: total {} B | external reserve {} B | code hunk {} B | headroom {} B\n",
            row.ram.total_allocated(),
            row.ram.external_reserve(),
            row.ram.code_hunk,
            headroom
        ));
        out.push_str(&format!(
            "            OS/loader {} | bitplanes {} | fine-scroll {} | Copper {} | Paula {} | assets {} | model {} | stack {} | disk/work {}\n",
            row.ram.os_loader_reserve,
            row.ram.bitplanes,
            row.ram.fine_scroll_extra,
            row.ram.copper_list,
            row.ram.paula_samples,
            row.ram.visual_assets,
            row.ram.forecast_model_state,
            row.ram.stack,
            row.ram.disk_work_buffers
        ));
        out.push_str(&format!(
            "  Assets  : {} units ({})\n",
            row.equal_asset_frames_or_cels, row.equal_asset_note
        ));
        out.push_str(&format!(
            "  DMA/CPU : {} bpl ({} fetch grp/line) | bpl even-slot CPU stall {}/line | Blitter {} slots/frame (VBlank fit: {}) | bus {}.{}% | 68000 free slots {}/{} ({}.{}%)\n\n",
            row.dma.bitplanes,
            row.dma.fetch_groups_per_line,
            row.dma.bitplane_even_slots_per_line,
            row.dma.blitter_frame_slots,
            row.dma.blitter_fits_vblank,
            bus_pct / 10,
            bus_pct % 10,
            row.dma.cpu_free_even_slots_per_frame,
            FRAME_CPU_EVEN_SLOTS,
            cpu_pct / 10,
            cpu_pct % 10
        ));
    }
    let dirty = &rows[1];
    let dual = &rows[2];
    let ram_delta = dual.ram.total_allocated() - dirty.ram.total_allocated();
    let cpu_drop = dirty.dma.cpu_free_even_slots_per_frame - dual.dma.cpu_free_even_slots_per_frame;
    out.push_str(&format!(
        "Tradeoff summary: Dual-playfield costs +{ram_delta} B Chip RAM (+{} B bitplanes, +{} B fine-scroll fetch) and -{cpu_drop} 68000 free even slots/frame vs 1-PF dirty-rect + Copper.\n",
        dual.ram.bitplanes - dirty.ram.bitplanes,
        dual.ram.fine_scroll_extra - dirty.ram.fine_scroll_extra
    ));
    out
}

// ---------------------------------------------------------------------------
// Deterministic Integer Forecast Oracle + Weather Bulletin State Machine
// Must match asm/weather.s bit-for-bit on the 68000 CPU!
// ---------------------------------------------------------------------------

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct WeatherFacts {
    pub pressure: u8,
    pub wind: u8,
    pub visibility: u8,
    pub tide: u8,
}

impl WeatherFacts {
    pub const fn new(pressure: u8, wind: u8, visibility: u8, tide: u8) -> Self {
        Self {
            pressure: pressure & 0x0f,
            wind: wind & 0x0f,
            visibility: visibility & 0x0f,
            tide: tide & 0x0f,
        }
    }

    pub const fn as_array(self) -> [u8; 4] {
        [self.pressure, self.wind, self.visibility, self.tide]
    }
}

/// 8 authored coastal weather presets cycled by the `T` command.
pub const WEATHER_PRESETS: [WeatherFacts; 8] = [
    WeatherFacts::new(8, 4, 6, 5),
    WeatherFacts::new(13, 2, 14, 3),
    WeatherFacts::new(10, 2, 2, 6),
    WeatherFacts::new(4, 7, 5, 9),
    WeatherFacts::new(1, 14, 3, 13),
    WeatherFacts::new(11, 3, 3, 4),
    WeatherFacts::new(5, 9, 7, 10),
    WeatherFacts::new(14, 1, 15, 2),
];

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ForecastClass {
    Calm = 0,
    Fog = 1,
    Rain = 2,
    Gale = 3,
}

impl ForecastClass {
    pub fn from_u8(v: u8) -> Self {
        match v & 3 {
            0 => Self::Calm,
            1 => Self::Fog,
            2 => Self::Rain,
            _ => Self::Gale,
        }
    }

    pub fn tag(self) -> &'static str {
        match self {
            Self::Calm => "CALM",
            Self::Fog => "FOG ",
            Self::Rain => "RAIN",
            Self::Gale => "GALE",
        }
    }
}

/// Compact signed int8 weights + signed int16 biases for the 4 authorized
/// weather bulletin classes. Matches `weather_weights` in `asm/weather.s`.
pub const FORECAST_WEIGHTS: [([i8; 4], i16); 4] = [
    ([5, -6, 6, -2], -20), // CALM
    ([3, -5, -9, 1], 70),  // FOG
    ([-4, 4, -3, 5], 28),  // RAIN
    ([-6, 9, -4, 4], -15), // GALE
];

/// Compute one bounded forecast step for class index `class_idx` (0..4).
/// Pure 16-bit integer arithmetic matching 68000 `muls.w` + `add.w`.
pub fn forecast_step_score(facts: WeatherFacts, seed: u8, class_idx: usize) -> i16 {
    let (weights, bias) = FORECAST_WEIGHTS[class_idx];
    let inputs = facts.as_array();
    let mut acc: i16 = 0;
    for (&weight, &input) in weights.iter().zip(inputs.iter()) {
        let prod = i16::from(weight) * i16::from(input);
        acc = acc.wrapping_add(prod);
    }
    acc = acc.wrapping_add(bias);
    let seed_nibble = i16::from((seed & 0x0f) >> (class_idx * 2)) & 3;
    acc.wrapping_add(seed_nibble - 1)
}

/// Deterministic integer forecast oracle over all 4 classes.
/// Ties strictly favor the lower class index (0 < 1 < 2 < 3).
pub fn forecast_oracle(facts: WeatherFacts, seed: u8) -> (ForecastClass, i16, [i16; 4]) {
    let mut scores = [0i16; 4];
    let mut best_cls = 0usize;
    let mut best_scr = i16::MIN;
    for (c, slot) in scores.iter_mut().enumerate() {
        let s = forecast_step_score(facts, seed, c);
        *slot = s;
        if c == 0 || s > best_scr {
            best_scr = s;
            best_cls = c;
        }
    }
    (ForecastClass::from_u8(best_cls as u8), best_scr, scores)
}

/// Authorized advisory flags strictly derived from weather facts (zero invented facts):
/// - bit 0 (1): LAMP ON  when visibility <= 6
/// - bit 1 (2): HORN ON  when visibility <= 4 or wind >= 10
/// - bit 2 (4): PORT SHUT when wind >= 12
pub fn advisory_mask(facts: WeatherFacts) -> u8 {
    let mut adv = 0u8;
    if facts.visibility <= 6 {
        adv |= 1;
    }
    if facts.visibility <= 4 || facts.wind >= 10 {
        adv |= 2;
    }
    if facts.wind >= 12 {
        adv |= 4;
    }
    adv
}

/// Lighthouse beacon 12-bit OCS `$0RGB` lamp beam colors across 8 animation frames.
pub const LAMP_BEAM_COLORS: [u16; 8] = [
    0x0431, 0x0752, 0x0B83, 0x0FD5, 0x0FF7, 0x0FD5, 0x0B83, 0x0752,
];

/// Exact 40-byte Chip-RAM OCS hardware shadow block written by `asm/weather.s`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct OcsShadowRegs {
    pub cel_id: u8,
    pub bplcon0_planes: u8,
    pub dpf_flag: u8,
    pub scroll_px: u8,
    pub rect_w_words: u8,
    pub rect_h_lines: u8,
    pub blit_words: u16,
    pub copper_colors: [u16; 8],
    pub paula_channels: [(u16, u8, u8); 4], // (period, volume, active_flag)
}

impl OcsShadowRegs {
    /// Serialize into the exact 40 big-endian bytes written into the 68000 A4 frame.
    pub fn to_be_bytes(&self) -> [u8; 40] {
        let mut out = [0u8; 40];
        out[0] = self.cel_id;
        out[1] = self.bplcon0_planes;
        out[2] = self.dpf_flag;
        out[3] = self.scroll_px;
        out[4] = self.rect_w_words;
        out[5] = self.rect_h_lines;
        out[6..8].copy_from_slice(&self.blit_words.to_be_bytes());
        for (i, color) in self.copper_colors.iter().enumerate() {
            out[8 + i * 2..10 + i * 2].copy_from_slice(&color.to_be_bytes());
        }
        for (i, (period, vol, flags)) in self.paula_channels.iter().enumerate() {
            let base = 24 + i * 4;
            out[base..base + 2].copy_from_slice(&period.to_be_bytes());
            out[base + 2] = *vol;
            out[base + 3] = *flags;
        }
        out
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct CommittedBulletin {
    pub class: ForecastClass,
    pub score: i16,
    pub facts: WeatherFacts,
    pub advisory: u8,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WeatherMachine {
    pub mode: OcsVisualMode,
    pub frame: u8,
    pub audio_on: bool,
    pub seed: u8,
    pub preset: u8,
    pub facts: WeatherFacts,
    pub draft_active: bool,
    pub draft_step: u8,
    pub draft_best_cls: ForecastClass,
    pub draft_best_scr: i16,
    pub draft_scores: [i16; 4],
    pub draft_facts: WeatherFacts,
    pub draft_seed: u8,
    pub committed: Option<CommittedBulletin>,
}

impl Default for WeatherMachine {
    fn default() -> Self {
        Self {
            mode: OcsVisualMode::OnePlayfieldDirtyRectCopper,
            frame: 0,
            audio_on: true,
            seed: 0,
            preset: 0,
            facts: WEATHER_PRESETS[0],
            draft_active: false,
            draft_step: 0,
            draft_best_cls: ForecastClass::Calm,
            draft_best_scr: 0,
            draft_scores: [0; 4],
            draft_facts: WEATHER_PRESETS[0],
            draft_seed: 0,
            committed: None,
        }
    }
}

impl WeatherMachine {
    fn clear_draft(&mut self) {
        self.draft_active = false;
        self.draft_step = 0;
        self.draft_best_cls = ForecastClass::Calm;
        self.draft_best_scr = 0;
        self.draft_scores = [0; 4];
    }

    fn step_one(&mut self) {
        if !self.draft_active || self.draft_step >= 4 {
            return;
        }
        let c = usize::from(self.draft_step);
        let score = forecast_step_score(self.draft_facts, self.draft_seed, c);
        self.draft_scores[c] = score;
        if c == 0 || score > self.draft_best_scr {
            self.draft_best_scr = score;
            self.draft_best_cls = ForecastClass::from_u8(c as u8);
        }
        self.draft_step += 1;
    }

    /// Execute one command line matching `asm/weather.s`.
    pub fn command(&mut self, line: &[u8]) {
        let [key] = line else { return };
        match key.to_ascii_uppercase() {
            b'M' => self.mode = OcsVisualMode::from_u8(self.mode.as_u8() + 1),
            b'A' => self.frame = (self.frame + 1) & 7,
            b'P' => self.audio_on = !self.audio_on,
            b'T' => {
                self.preset = (self.preset + 1) & 7;
                self.facts = WEATHER_PRESETS[usize::from(self.preset)];
                self.clear_draft();
            }
            b'1' => {
                self.facts.pressure = (self.facts.pressure + 1) & 0x0f;
                self.clear_draft();
            }
            b'2' => {
                self.facts.wind = (self.facts.wind + 1) & 0x0f;
                self.clear_draft();
            }
            b'3' => {
                self.facts.visibility = (self.facts.visibility + 1) & 0x0f;
                self.clear_draft();
            }
            b'4' => {
                self.facts.tide = (self.facts.tide + 1) & 0x0f;
                self.clear_draft();
            }
            b'E' => {
                self.seed = (self.seed + 1) & 0x0f;
                self.clear_draft();
            }
            b'F' => {
                if !self.draft_active {
                    self.draft_active = true;
                    self.draft_step = 0;
                    self.draft_facts = self.facts;
                    self.draft_seed = self.seed;
                }
                self.step_one();
            }
            b'S' => self.step_one(),
            b'R' => {
                if !self.draft_active {
                    self.draft_active = true;
                    self.draft_step = 0;
                    self.draft_facts = self.facts;
                    self.draft_seed = self.seed;
                }
                while self.draft_step < 4 {
                    self.step_one();
                }
            }
            b'X' | b'B' => self.clear_draft(),
            b'C' if self.draft_active && self.draft_step == 4 => {
                self.committed = Some(CommittedBulletin {
                    class: self.draft_best_cls,
                    score: self.draft_best_scr,
                    facts: self.draft_facts,
                    advisory: advisory_mask(self.draft_facts),
                });
                self.clear_draft();
            }
            _ => (),
        }
    }

    /// Compute the exact 40-byte OCS Chip-RAM hardware shadow block for the
    /// current visual mode, animation frame, weather facts, and Paula state.
    pub fn ocs_shadow(&self) -> OcsShadowRegs {
        let (cel_id, bplcon0_planes, dpf_flag, scroll_px, rect_w_words, rect_h_lines, blit_words) =
            match self.mode {
                OcsVisualMode::StaticPrepacked => (self.frame & 1, 4, 0, 0, 0, 0, 0),
                OcsVisualMode::OnePlayfieldDirtyRectCopper => (self.frame, 4, 0, 0, 4, 48, 768),
                OcsVisualMode::DualPlayfieldParallax => {
                    (self.frame, 6, 1, (self.frame * 2) & 0x0f, 2, 32, 192)
                }
            };

        let lamp_beam = match self.mode {
            OcsVisualMode::StaticPrepacked => LAMP_BEAM_COLORS[2],
            OcsVisualMode::OnePlayfieldDirtyRectCopper | OcsVisualMode::DualPlayfieldParallax => {
                LAMP_BEAM_COLORS[usize::from(self.frame & 7)]
            }
        };
        let (sky_mid, fog_veil) = if self.facts.visibility <= 4 {
            (0x0345, 0x0678)
        } else {
            (0x0124, 0x0346)
        };
        let copper_colors = [
            0x0012,    // sky top
            sky_mid,   // sky mid
            0x0235,    // horizon glow
            lamp_beam, // lighthouse lamp beam
            0x0223,    // wet rock reflection
            fog_veil,  // fog veil
            0x0EFD,    // reserved high-contrast text ink
            0x0011,    // reserved dark text background
        ];

        let paula_channels = if !self.audio_on {
            [(0, 0, 0); 4]
        } else {
            let rain_period = 340u16 - u16::from(self.facts.wind) * 4;
            let rain_vol = 16u8 + self.facts.wind * 2;
            let surf_period = 420u16 - u16::from(self.facts.tide) * 4;
            let surf_vol = 12u8 + self.facts.tide * 2;
            let (horn_vol, horn_flag) = if self.facts.visibility <= 4 || self.facts.wind >= 10 {
                (44u8, 1u8)
            } else {
                (0u8, 0u8)
            };
            let chime_vol = if self.frame == 4 || (self.draft_active && self.draft_step == 4) {
                36u8
            } else {
                8u8
            };
            [
                (rain_period, rain_vol, 1),
                (surf_period, surf_vol, 1),
                (640, horn_vol, horn_flag),
                (280, chime_vol, 1),
            ]
        };

        OcsShadowRegs {
            cel_id,
            bplcon0_planes,
            dpf_flag,
            scroll_px,
            rect_w_words,
            rect_h_lines,
            blit_words,
            copper_colors,
            paula_channels,
        }
    }

    /// Format the exact two-line Shell status panel printed by `asm/weather.s`.
    pub fn panel(&self) -> String {
        let ocs = self.ocs_shadow();
        let dft = if !self.draft_active {
            "----"
        } else if self.draft_step == 4 {
            self.draft_best_cls.tag()
        } else {
            "RUN."
        };
        let (out_tag, adv, scr_str) = match self.committed {
            None => ("----", 0u8, "+000".to_string()),
            Some(c) => {
                let sign = if c.score < 0 { '-' } else { '+' };
                let mag = c.score.unsigned_abs();
                (c.class.tag(), c.advisory, format!("{sign}{mag:03X}"))
            }
        };
        format!(
            "MD {} FRM {} CEL {} PL {} SCR {:02X} COP {:04X} AUD {:02X}/{:02X}/{:02X}/{:02X}\nWX P{:X}W{:X}V{:X}T{:X} SD {:X} DFT {} STEP {}/4 OUT {} ADV {:X} SCR {}",
            self.mode.code_tag(),
            self.frame,
            ocs.cel_id,
            ocs.bplcon0_planes,
            ocs.scroll_px,
            ocs.copper_colors[3],
            ocs.paula_channels[0].1,
            ocs.paula_channels[1].1,
            ocs.paula_channels[2].1,
            ocs.paula_channels[3].1,
            self.facts.pressure,
            self.facts.wind,
            self.facts.visibility,
            self.facts.tide,
            self.seed,
            dft,
            self.draft_step,
            out_tag,
            adv,
            scr_str
        )
    }
}
