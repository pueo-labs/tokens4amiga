//! Host-only PAL OCS Amiga monitor diorama around an unchanged 320x256
//! Weather Band radio-dial frame (#5).
//!
//! Pure Rust standard library. Native 68000 Hunks (`PatternB`, `WeatherBand`,
//! `HarborSurvey`), active display assets, Paula timing, and gameplay stay
//! untouched. Nothing here claims ECS/AGA features, WinUAE capture, Paula
//! audio playback, or physical A500 hardware verification; all outputs are
//! explicitly labeled "host showcase".

use crate::weather::{OcsShadowRegs, WeatherMachine};
use std::collections::BTreeMap;
use std::fmt::Write;

/// Stock PAL OCS low-resolution 4-bitplane active display (320x256).
pub const OCS_WIDTH: usize = 320;
pub const OCS_HEIGHT: usize = 256;

/// Shallow host monitor surround canvas (448x336) with fixed screen aperture at (64, 40).
pub const DIORAMA_WIDTH: usize = 448;
pub const DIORAMA_HEIGHT: usize = 336;
pub const SCREEN_ORIGIN_X: usize = 64;
pub const SCREEN_ORIGIN_Y: usize = 40;

/// Exact SHA-256 of the verified `target/WeatherBand` packed 68000 Hunk (2,104 B).
pub const WEATHER_BAND_HUNK_SHA256: &str =
    "a79b1abc46662bffdad83660fa273305bc1419b4c2108dc1aa09617dda126dda";

/// Expand a 12-bit PAL OCS `$0RGB` register value to exact 24-bit sRGB (`n * 0x11`).
pub fn ocs12_to_rgb(color: u16) -> [u8; 3] {
    let r = ((color >> 8) & 0x0f) as u8;
    let g = ((color >> 4) & 0x0f) as u8;
    let b = (color & 0x0f) as u8;
    [r * 0x11, g * 0x11, b * 0x11]
}

/// Check whether an RGB pixel is representable in stock 12-bit OCS (`$0RGB`).
pub fn is_ocs12_rgb(rgb: [u8; 3]) -> bool {
    rgb.iter().all(|&c| c.is_multiple_of(0x11))
}

/// Canonical `WeatherBand` radio-dial state matching the `m68000` replay script
/// `r, c, a, a, a` (`DIRT` 4bpl + Copper, committed `FOG` bulletin, `LAMP+HORN`
/// advisories, warm gold beacon beam at frame 3).
pub fn canonical_showcase_machine() -> WeatherMachine {
    let mut m = WeatherMachine::default();
    for cmd in [
        b"r".as_slice(),
        b"c".as_slice(),
        b"a".as_slice(),
        b"a".as_slice(),
        b"a".as_slice(),
    ] {
        m.command(cmd);
    }
    m
}

/// Render the `320 x 256` PAL OCS radio-dial and lighthouse scene strictly from
/// the 8-entry 12-bit `$0RGB` Copper color table in `shadow` (zero ECS/AGA
/// colors, zero proprietary ROM fonts).
pub fn render_radio_dial_frame(shadow: &OcsShadowRegs) -> Vec<[u8; 3]> {
    let pal: [[u8; 3]; 8] = shadow.copper_colors.map(ocs12_to_rgb);
    let mut pixels = vec![pal[0]; OCS_WIDTH * OCS_HEIGHT];

    // 1. Copper sky, horizon, and dark midnight water bands (rows 0..136).
    for y in 0..136usize {
        let color = if y < 44 {
            pal[0] // sky top
        } else if y < 86 {
            pal[1] // sky mid
        } else if y < 104 {
            pal[2] // horizon glow
        } else if y < 120 {
            pal[5] // fog veil over water
        } else {
            pal[4] // wet rock reflection
        };
        let row = y * OCS_WIDTH;
        pixels[row..row + OCS_WIDTH].fill(color);
    }

    // 2. Lighthouse tower silhouette + animated lamp beam sweep driven by `shadow.cel_id`.
    fill_rect(&mut pixels, 232, 34, 24, 72, pal[7]);
    fill_rect(&mut pixels, 236, 40, 16, 14, pal[3]); // beacon lantern
    fill_rect(&mut pixels, 224, 102, 42, 18, pal[7]); // rocky headland
    // Subtle diagonal beam wedge across the upper sky using lamp color pal[3].
    let beam_dir: i32 = if (shadow.cel_id & 4) == 0 { -1 } else { 1 };
    for step in 0..40i32 {
        let cx = 244 + beam_dir * (16 + step * 3);
        let cy = 47 - (step / 4);
        let half_h = 2 + step / 7;
        for dy in -half_h..=half_h {
            let py = cy + dy;
            if (6..96).contains(&py) && (8..312).contains(&cx) {
                for dx in 0..3 {
                    let px = cx + dx;
                    if (8..312).contains(&px) {
                        pixels[(py as usize) * OCS_WIDTH + (px as usize)] = pal[3];
                    }
                }
            }
        }
    }

    // 3. Lower radio-dial receiver panel (rows 136..256) with high-contrast labels.
    fill_rect(&mut pixels, 0, 136, OCS_WIDTH, 120, pal[7]);
    fill_rect(&mut pixels, 8, 140, 304, 2, pal[5]);
    fill_rect(&mut pixels, 8, 248, 304, 2, pal[5]);

    // Frequency tuning band frame (rows 164..204) with clear tick marks & needle.
    fill_rect(&mut pixels, 16, 164, 288, 38, pal[4]);
    fill_rect(&mut pixels, 18, 166, 284, 34, pal[7]);
    for i in 0..=16usize {
        let tx = 28 + i * 16;
        let th = if i.is_multiple_of(4) { 10 } else { 5 };
        fill_rect(&mut pixels, tx, 168, 2, th, pal[5]);
    }
    // Tuning needle position driven by `shadow.cel_id` (0..7).
    let needle_x = 56 + usize::from(shadow.cel_id & 7) * 28;
    fill_rect(&mut pixels, needle_x, 166, 3, 34, pal[3]);

    // Clear high-contrast dial labels (pal[6] #eeffdd on pal[7] #001111).
    draw_text(&mut pixels, 16, 148, "WEATHER BAND  AFTER MIDNIGHT", pal[6]);
    draw_text(&mut pixels, 22, 186, "540   640   780   920  1080", pal[6]);
    draw_text(&mut pixels, 16, 212, "OUT FOG   ADV LAMP HORN", pal[6]);
    draw_text(&mut pixels, 16, 228, "DIRT 4BPL  PAL OCS 320X256", pal[5]);

    // Top-left compact title inside sky margin.
    draw_text(&mut pixels, 14, 14, "A500 OCS  AM 640", pal[6]);

    pixels
}

fn fill_rect(pixels: &mut [[u8; 3]], x0: usize, y0: usize, w: usize, h: usize, color: [u8; 3]) {
    for y in y0..(y0 + h).min(OCS_HEIGHT) {
        let row = y * OCS_WIDTH;
        for x in x0..(x0 + w).min(OCS_WIDTH) {
            pixels[row + x] = color;
        }
    }
}

fn draw_text(pixels: &mut [[u8; 3]], x0: usize, y0: usize, text: &str, fg: [u8; 3]) {
    for (ci, ch) in text.bytes().enumerate() {
        let gx0 = x0 + ci * 8;
        let glyph = original_glyph_8x8(ch);
        for (ry, &bits) in glyph.iter().enumerate() {
            let py = y0 + ry;
            if py >= OCS_HEIGHT {
                continue;
            }
            for rx in 0..8usize {
                let px = gx0 + rx;
                if px < OCS_WIDTH && ((bits >> (7 - rx)) & 1) != 0 {
                    pixels[py * OCS_WIDTH + px] = fg;
                }
            }
        }
    }
}

/// Bounded host showcase camera view (`-1..=+1`).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DioramaView {
    Native,
    Left,
    Fixed,
    Right,
}

impl DioramaView {
    pub fn file_name(self) -> &'static str {
        match self {
            Self::Native => "native.svg",
            Self::Left => "left.svg",
            Self::Fixed => "fixed.svg",
            Self::Right => "right.svg",
        }
    }

    pub fn parallax_offset(self) -> Option<i32> {
        match self {
            Self::Native => None,
            Self::Left => Some(-1),
            Self::Fixed => Some(0),
            Self::Right => Some(1),
        }
    }
}

/// Bounded keyboard controller for stepping left/center/right without webcam or framework.
#[derive(Default, Clone, Copy, Debug, PartialEq, Eq)]
pub struct DioramaCamera {
    offset: i32,
}

impl DioramaCamera {
    pub fn step_left(&mut self) {
        self.offset = (self.offset - 1).clamp(-1, 1);
    }

    pub fn step_right(&mut self) {
        self.offset = (self.offset + 1).clamp(-1, 1);
    }

    pub fn center(&mut self) {
        self.offset = 0;
    }

    pub fn view(self) -> DioramaView {
        match self.offset {
            -1 => DioramaView::Left,
            1 => DioramaView::Right,
            _ => DioramaView::Fixed,
        }
    }
}

fn pack_rgb(px: [u8; 3]) -> u32 {
    (u32::from(px[0]) << 16) | (u32::from(px[1]) << 8) | u32::from(px[2])
}

/// Encode each PAL OCS scanline as integer crisp-edge pixel runs.
/// All four views share this literal block, painted last outside every surround layer.
pub fn encode_screen_block(pixels: &[[u8; 3]]) -> String {
    assert_eq!(pixels.len(), OCS_WIDTH * OCS_HEIGHT);
    let mut paths = BTreeMap::<u32, String>::new();
    for (y, row) in pixels.as_chunks::<OCS_WIDTH>().0.iter().enumerate() {
        let mut x = 0usize;
        let mut i = 0usize;
        while i < row.len() {
            let color = row[i];
            let mut j = i + 1;
            while j < row.len() && row[j] == color {
                j += 1;
            }
            let n = j - i;
            write!(
                paths.entry(pack_rgb(color)).or_default(),
                "M{x} {y}h{n}v1H{x}Z"
            )
            .unwrap();
            x += n;
            i = j;
        }
    }
    let mut text = String::from("<g shape-rendering=\"crispEdges\">\n");
    for (color, path) in paths {
        writeln!(text, "<path fill=\"#{color:06x}\" d=\"{path}\"/>").unwrap();
    }
    text.push_str("</g>");
    text
}

fn monitor_surround(view: i32) -> String {
    // Shallow monitor surround keeping dial labels unobstructed and sharp.
    let rear = 5 * view;
    let chassis = -2 * view;
    let shine = 8 * view;
    format!(
        r##"<defs>
<linearGradient id="studio" x2="0" y2="1"><stop stop-color="#101822"/><stop offset="1" stop-color="#1d2b3a"/></linearGradient>
<linearGradient id="desk" x2="0" y2="1"><stop stop-color="#2c241d"/><stop offset="1" stop-color="#1b1612"/></linearGradient>
<linearGradient id="case" x2="0" y2="1"><stop stop-color="#d8d4c8"/><stop offset=".14" stop-color="#c6c2b6"/><stop offset="1" stop-color="#9e9a8e"/></linearGradient>
<linearGradient id="recess" x2="0" y2="1"><stop stop-color="#31353e"/><stop offset="1" stop-color="#1c1f25"/></linearGradient>
</defs>
<rect width="448" height="336" fill="url(#studio)"/>
<rect y="308" width="448" height="28" fill="url(#desk)"/>
<g transform="translate({rear} 0)" fill="none" stroke="#667788" stroke-opacity=".22">
<path d="M-12 36H460M-12 298H460"/>
<path d="M22 20v278M426 20v278" stroke-width="1.5"/>
</g>
<g transform="translate({chassis} 0)">
<rect x="26" y="14" width="396" height="304" rx="12" fill="#0b1016"/>
<rect x="26" y="10" width="396" height="302" rx="12" fill="url(#case)" stroke="#ebe7dc" stroke-width="1.5"/>
<rect x="42" y="24" width="364" height="276" rx="8" fill="url(#recess)" stroke="#23262e" stroke-width="2"/>
<rect x="58" y="34" width="332" height="268" rx="4" fill="#0f1318" stroke="#080a0d" stroke-width="2"/>
<rect x="42" y="304" width="52" height="4" rx="1.5" fill="#777368"/>
<circle cx="394" cy="306" r="3" fill="#18301a"/>
<circle cx="394" cy="306" r="1.8" fill="#46d460"/>
<rect x="176" y="304" width="96" height="4" rx="1.5" fill="#888478"/>
</g>
<g transform="translate({shine} 0)" opacity=".22" fill="#eeffdd">
<path d="M68 26h42l-6 6H62ZM334 300h42l-5 4h-42Z"/>
</g>
"##
    )
}

/// Render either the unadorned canonical PAL OCS capture (`Native`) or one of
/// the three framed monitor diorama views (`Left`, `Fixed`, `Right`).
pub fn render_svg(pixels: &[[u8; 3]], view: DioramaView, hunk_sha256: &str) -> String {
    let screen = encode_screen_block(pixels);
    let (w, h, x, y, title, frame) = match view.parallax_offset() {
        Some(dir) => {
            let tag = match dir {
                -1 => "left",
                1 => "right",
                _ => "fixed",
            };
            (
                DIORAMA_WIDTH,
                DIORAMA_HEIGHT,
                SCREEN_ORIGIN_X,
                SCREEN_ORIGIN_Y,
                format!(
                    "Weather Band After Midnight, PAL OCS monitor diorama ({tag}, host showcase)"
                ),
                monitor_surround(dir),
            )
        }
        None => (
            OCS_WIDTH,
            OCS_HEIGHT,
            0,
            0,
            "Weather Band After Midnight, PAL OCS host replay (host showcase)".to_string(),
            String::new(),
        ),
    };
    format!(
        r#"<svg xmlns="http://www.w3.org/2000/svg" width="{}" height="{}" viewBox="0 0 {w} {h}" data-profile="pal-ocs-a500-320x256" data-tier="host-showcase" data-hunk-sha256="{hunk_sha256}">
<title>{title}</title>
{frame}<g transform="translate({x} {y})">
{screen}
</g>
</svg>
"#,
        w * 2,
        h * 2
    )
}

/// Independently decode every crisp-edge run from an SVG and verify exact Hunk
/// digest binding, `"host showcase"` label, aperture lock, paint-last ordering,
/// zero gaps/overlaps, and 100% pixel parity with `expected_pixels`.
pub fn verify_svg_readback(
    svg: &str,
    expected_pixels: &[[u8; 3]],
    view: DioramaView,
    expected_hunk_sha256: &str,
) -> Result<(), String> {
    if expected_pixels.len() != OCS_WIDTH * OCS_HEIGHT {
        return Err("expected pixel buffer is not 320x256".into());
    }
    let sha_attr = format!("data-hunk-sha256=\"{expected_hunk_sha256}\"");
    if !svg.contains(&sha_attr) {
        return Err(format!(
            "SVG missing expected Hunk digest binding {sha_attr}"
        ));
    }
    if !svg.contains("data-tier=\"host-showcase\"") || !svg.contains("host showcase)</title>") {
        return Err("SVG missing explicit host showcase labeling".into());
    }
    let (ox, oy) = match view.parallax_offset() {
        Some(_) => (SCREEN_ORIGIN_X, SCREEN_ORIGIN_Y),
        None => (0, 0),
    };
    let marker = format!("<g transform=\"translate({ox} {oy})\">\n");
    let parts: Vec<&str> = svg.split(&marker).collect();
    if parts.len() != 2 {
        return Err(format!(
            "expected exactly one screen aperture at ({ox}, {oy}), found {}",
            parts.len().saturating_sub(1)
        ));
    }
    let tail = parts[1];
    let screen = tail
        .strip_suffix("\n</g>\n</svg>\n")
        .ok_or("screen payload is not painted last before </svg> (occluded by trailing layer)")?;
    if !screen.starts_with("<g shape-rendering=\"crispEdges\">\n") || !screen.ends_with("</g>") {
        return Err("malformed crispEdges screen block".into());
    }

    let decoded = decode_screen_block(screen)?;
    if decoded != expected_pixels {
        for (idx, (got, want)) in decoded.iter().zip(expected_pixels.iter()).enumerate() {
            if got != want {
                let x = idx % OCS_WIDTH;
                let y = idx / OCS_WIDTH;
                return Err(format!(
                    "SVG pixel mismatch at ({x},{y}): got {got:02x?} want {want:02x?}"
                ));
            }
        }
    }
    Ok(())
}

fn decode_screen_block(screen: &str) -> Result<Vec<[u8; 3]>, String> {
    let mut pixels: Vec<Option<[u8; 3]>> = vec![None; OCS_WIDTH * OCS_HEIGHT];
    for path in screen.lines().filter(|s| s.starts_with("<path ")) {
        let (fill, data) = path
            .strip_prefix("<path fill=\"#")
            .and_then(|s| s.split_once("\" d=\""))
            .ok_or("malformed path element in screen block")?;
        let color = u32::from_str_radix(fill, 16).map_err(|e| e.to_string())?;
        let rgb = [
            ((color >> 16) & 0xff) as u8,
            ((color >> 8) & 0xff) as u8,
            (color & 0xff) as u8,
        ];
        let body = data
            .strip_suffix("\"/>")
            .ok_or("path missing closing attribute")?;
        for rect in body.split_terminator('Z') {
            let (x_str, rest) = rect
                .strip_prefix('M')
                .and_then(|s| s.split_once(' '))
                .ok_or("malformed M command")?;
            let (y_str, rest) = rest.split_once('h').ok_or("malformed h command")?;
            let (n_str, back) = rest.split_once("v1H").ok_or("malformed v1H command")?;
            let x: usize = x_str.parse().map_err(|_| "bad x")?;
            let y: usize = y_str.parse().map_err(|_| "bad y")?;
            let n: usize = n_str.parse().map_err(|_| "bad width")?;
            let back_x: usize = back.parse().map_err(|_| "bad return H")?;
            if back_x != x || y >= OCS_HEIGHT || x + n > OCS_WIDTH || n == 0 {
                return Err(format!("out-of-bounds run M{x} {y}h{n}v1H{back_x}Z"));
            }
            for col in x..x + n {
                let slot = &mut pixels[y * OCS_WIDTH + col];
                if slot.replace(rgb).is_some() {
                    return Err(format!("overlapping pixel run at ({col},{y})"));
                }
            }
        }
    }
    let mut out = Vec::with_capacity(OCS_WIDTH * OCS_HEIGHT);
    for (idx, px) in pixels.into_iter().enumerate() {
        match px {
            Some(rgb) => out.push(rgb),
            None => {
                return Err(format!(
                    "uncovered pixel gap at ({},{})",
                    idx % OCS_WIDTH,
                    idx / OCS_WIDTH
                ));
            }
        }
    }
    Ok(out)
}

/// Pure-Rust stdlib SHA-256 (FIPS 180-4) for binding showcase captures to exact Hunk bytes.
pub fn sha256_hex(data: &[u8]) -> String {
    const K: [u32; 64] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4,
        0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe,
        0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f,
        0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
        0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc,
        0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
        0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116,
        0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7,
        0xc67178f2,
    ];
    let mut h: [u32; 8] = [
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab,
        0x5be0cd19,
    ];
    let bit_len = (data.len() as u64) * 8;
    let mut msg = data.to_vec();
    msg.push(0x80);
    while (msg.len() % 64) != 56 {
        msg.push(0);
    }
    msg.extend_from_slice(&bit_len.to_be_bytes());

    for block in msg.as_chunks::<64>().0 {
        let mut w = [0u32; 64];
        for i in 0..16 {
            w[i] = u32::from_be_bytes(block[i * 4..i * 4 + 4].try_into().unwrap());
        }
        for i in 16..64 {
            let s0 = w[i - 15].rotate_right(7) ^ w[i - 15].rotate_right(18) ^ (w[i - 15] >> 3);
            let s1 = w[i - 2].rotate_right(17) ^ w[i - 2].rotate_right(19) ^ (w[i - 2] >> 10);
            w[i] = w[i - 16]
                .wrapping_add(s0)
                .wrapping_add(w[i - 7])
                .wrapping_add(s1);
        }
        let [mut a, mut b, mut c, mut d, mut e, mut f, mut g, mut hh] = h;
        for i in 0..64 {
            let s1 = e.rotate_right(6) ^ e.rotate_right(11) ^ e.rotate_right(25);
            let ch = (e & f) ^ ((!e) & g);
            let t1 = hh
                .wrapping_add(s1)
                .wrapping_add(ch)
                .wrapping_add(K[i])
                .wrapping_add(w[i]);
            let s0 = a.rotate_right(2) ^ a.rotate_right(13) ^ a.rotate_right(22);
            let maj = (a & b) ^ (a & c) ^ (b & c);
            let t2 = s0.wrapping_add(maj);
            hh = g;
            g = f;
            f = e;
            e = d.wrapping_add(t1);
            d = c;
            c = b;
            b = a;
            a = t1.wrapping_add(t2);
        }
        for (dst, add) in h.iter_mut().zip([a, b, c, d, e, f, g, hh]) {
            *dst = dst.wrapping_add(add);
        }
    }
    let mut out = String::with_capacity(64);
    for word in h {
        write!(out, "{word:08x}").unwrap();
    }
    out
}

/// 100% original 8x8 uppercase ASCII host bitmap font (zero Kickstart/Topaz ROM bytes).
fn original_glyph_8x8(ch: u8) -> [u8; 8] {
    match ch {
        b' ' => [0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00],
        b'0' => [0x3c, 0x66, 0x6e, 0x76, 0x66, 0x66, 0x3c, 0x00],
        b'1' => [0x18, 0x38, 0x18, 0x18, 0x18, 0x18, 0x7e, 0x00],
        b'2' => [0x3c, 0x66, 0x06, 0x1c, 0x30, 0x60, 0x7e, 0x00],
        b'3' => [0x3c, 0x66, 0x06, 0x1c, 0x06, 0x66, 0x3c, 0x00],
        b'4' => [0x0c, 0x1c, 0x3c, 0x6c, 0x7e, 0x0c, 0x0c, 0x00],
        b'5' => [0x7e, 0x60, 0x7c, 0x06, 0x06, 0x66, 0x3c, 0x00],
        b'6' => [0x3c, 0x60, 0x7c, 0x66, 0x66, 0x66, 0x3c, 0x00],
        b'7' => [0x7e, 0x06, 0x0c, 0x18, 0x30, 0x30, 0x30, 0x00],
        b'8' => [0x3c, 0x66, 0x66, 0x3c, 0x66, 0x66, 0x3c, 0x00],
        b'9' => [0x3c, 0x66, 0x66, 0x3e, 0x06, 0x0c, 0x38, 0x00],
        b'A' => [0x18, 0x3c, 0x66, 0x7e, 0x66, 0x66, 0x66, 0x00],
        b'B' => [0x7c, 0x66, 0x66, 0x7c, 0x66, 0x66, 0x7c, 0x00],
        b'C' => [0x3c, 0x66, 0x60, 0x60, 0x60, 0x66, 0x3c, 0x00],
        b'D' => [0x78, 0x6c, 0x66, 0x66, 0x66, 0x6c, 0x78, 0x00],
        b'E' => [0x7e, 0x60, 0x60, 0x78, 0x60, 0x60, 0x7e, 0x00],
        b'F' => [0x7e, 0x60, 0x60, 0x78, 0x60, 0x60, 0x60, 0x00],
        b'G' => [0x3c, 0x66, 0x60, 0x6e, 0x66, 0x66, 0x3e, 0x00],
        b'H' => [0x66, 0x66, 0x66, 0x7e, 0x66, 0x66, 0x66, 0x00],
        b'I' => [0x3c, 0x18, 0x18, 0x18, 0x18, 0x18, 0x3c, 0x00],
        b'L' => [0x60, 0x60, 0x60, 0x60, 0x60, 0x60, 0x7e, 0x00],
        b'M' => [0x63, 0x77, 0x7f, 0x6b, 0x63, 0x63, 0x63, 0x00],
        b'N' => [0x66, 0x76, 0x7e, 0x7e, 0x6e, 0x66, 0x66, 0x00],
        b'O' => [0x3c, 0x66, 0x66, 0x66, 0x66, 0x66, 0x3c, 0x00],
        b'P' => [0x7c, 0x66, 0x66, 0x7c, 0x60, 0x60, 0x60, 0x00],
        b'R' => [0x7c, 0x66, 0x66, 0x7c, 0x6c, 0x66, 0x66, 0x00],
        b'S' => [0x3c, 0x66, 0x60, 0x3c, 0x06, 0x66, 0x3c, 0x00],
        b'T' => [0x7e, 0x18, 0x18, 0x18, 0x18, 0x18, 0x18, 0x00],
        b'U' => [0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x3c, 0x00],
        b'V' => [0x66, 0x66, 0x66, 0x66, 0x66, 0x3c, 0x18, 0x00],
        b'W' => [0x63, 0x63, 0x63, 0x6b, 0x7f, 0x77, 0x63, 0x00],
        b'X' => [0x66, 0x66, 0x3c, 0x18, 0x3c, 0x66, 0x66, 0x00],
        _ => [0x00, 0x3c, 0x24, 0x24, 0x24, 0x3c, 0x00, 0x00],
    }
}
