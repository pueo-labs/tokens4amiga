//! The two-bank harbour. Everything is drawn here from arithmetic; no image is loaded.
//! Sixteen colours, four interleaved bitplanes, 352 pixels wide so the water can sway.
use std::f64::consts::TAU;

pub const WIDTH: usize = 352;
pub const HEIGHT: usize = 150;
pub const ROW_BYTES: usize = WIDTH / 8;
pub const PLANES: usize = 4;

/// Word columns and rows that the blitter swaps while the collaborator builds its bridge.
pub const SPAN: Region = Region {
    x: 112,
    y: 104,
    width: 144,
    height: 44,
};
/// The title lettering, swapped out for the performance.
pub const LOGO: Region = Region {
    x: 32,
    y: 22,
    width: 288,
    height: 46,
};

pub struct Region {
    pub x: usize,
    pub y: usize,
    pub width: usize,
    pub height: usize,
}

/// Scene colours 0 to 15. Colour 0 is only a placeholder: the Copper paints the sky.
pub const PALETTE: [u16; 16] = [
    0x012, 0x447, 0xccf, 0x875, 0xdb8, 0xfec, 0x113, 0x002, 0x225, 0xfb3, 0x7ad, 0x842, 0xf90,
    0xffd, 0x514, 0x103,
];

/// A colour seen in the strait at night: darker, and pulled toward violet.
pub fn under_water(c: u16) -> u16 {
    let [r, g, b] = [8, 4, 0].map(|s| f64::from(c >> s & 15));
    let red = (r * 0.5 + 0.6) as u16;
    let green = (g * 0.42 + 0.3) as u16;
    let blue = (b * 0.45 + r * 0.12 + 2.2) as u16;
    red.min(15) << 8 | green.min(15) << 4 | blue.min(15)
}

pub struct Canvas {
    pub dots: Vec<u8>,
}

impl Canvas {
    fn new() -> Self {
        Self {
            dots: vec![0; WIDTH * HEIGHT],
        }
    }
    fn set(&mut self, x: i32, y: i32, colour: u8) {
        if x >= 0 && y >= 0 && (x as usize) < WIDTH && (y as usize) < HEIGHT {
            self.dots[y as usize * WIDTH + x as usize] = colour;
        }
    }
    fn get(&self, x: i32, y: i32) -> u8 {
        if x < 0 || y < 0 || x as usize >= WIDTH || y as usize >= HEIGHT {
            return 0;
        }
        self.dots[y as usize * WIDTH + x as usize]
    }
    fn fill(&mut self, x: i32, y: i32, w: i32, h: i32, colour: u8) {
        for j in y..y + h {
            for i in x..x + w {
                self.set(i, j, colour);
            }
        }
    }
    /// Row by row, plane by plane, as the Copper's pointers expect it.
    pub fn planes(&self, region: &Region) -> Vec<u8> {
        let mut out = Vec::new();
        for y in region.y..region.y + region.height {
            for plane in 0..PLANES {
                for byte in 0..region.width / 8 {
                    out.push((0..8).fold(0, |b, bit| {
                        let dot = self.dots[y * WIDTH + region.x + byte * 8 + bit];
                        b << 1 | (dot >> plane & 1)
                    }));
                }
            }
        }
        out
    }
}

pub struct Rng(pub u32);
impl Rng {
    pub fn roll(&mut self) -> u32 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 17;
        self.0 ^= self.0 << 5;
        self.0
    }
    pub fn below(&mut self, n: u32) -> i32 {
        ((self.roll() >> 8) % n) as i32
    }
}

const BAYER: [[f64; 4]; 4] = [
    [0.0, 8.0, 2.0, 10.0],
    [12.0, 4.0, 14.0, 6.0],
    [3.0, 11.0, 1.0, 9.0],
    [15.0, 7.0, 13.0, 5.0],
];
fn dither(x: i32, y: i32) -> f64 {
    (BAYER[(y & 3) as usize][(x & 3) as usize] + 0.5) / 16.0
}

fn sky(c: &mut Canvas) {
    let mut r = Rng(0x5eed_1987);
    for _ in 0..150 {
        let (x, y) = (r.below(WIDTH as u32), r.below(104));
        // Fewer stars near the glow of the horizon.
        if r.below(104) > y {
            c.set(x, y, if r.below(4) == 0 { 2 } else { 1 });
        }
    }
    for (x, y) in [(40, 84), (82, 12), (214, 88), (300, 90), (146, 14)] {
        c.set(x, y, 2);
        for d in [-1, 1] {
            c.set(x + d, y, 1);
            c.set(x, y + d, 1);
        }
    }
    // The moon: a lit sphere with a few seas.
    let (cx, cy, radius) = (272.0, 84.0, 17.0);
    for y in 60..104 {
        for x in 250..295 {
            let (dx, dy) = ((x as f64 - cx) / radius, (y as f64 - cy) / radius);
            let d = dx * dx + dy * dy;
            if d <= 1.0 {
                let z = (1.0 - d).sqrt();
                let mut light = (0.25 * dx - 0.45 * dy + 0.86 * z).clamp(0.0, 1.0);
                for (sx, sy, sr, dark) in [
                    (-0.35, -0.3, 0.34, 0.26),
                    (0.2, -0.45, 0.22, 0.2),
                    (0.3, 0.2, 0.3, 0.22),
                    (-0.25, 0.45, 0.2, 0.18),
                    (-0.6, 0.12, 0.16, 0.16),
                ] {
                    let q = (dx - sx).hypot(dy - sy) / sr;
                    if q < 1.0 {
                        light -= dark * (1.0 - q * q);
                    }
                }
                let level = light * 3.1 - 0.45 + (dither(x, y) - 0.5) * 0.9;
                c.set(x, y, 3 + (level.clamp(0.0, 2.0) as u8));
            }
        }
    }
}

fn hills(c: &mut Canvas) {
    for x in 0..WIDTH as i32 {
        let t = x as f64 / WIDTH as f64;
        let h = 15.0
            + 7.0 * (TAU * (t * 1.3 + 0.1)).sin()
            + 4.0 * (TAU * (t * 3.1 + 0.4)).sin()
            + 1.6 * (TAU * (t * 9.0)).sin();
        for y in 0..HEIGHT as i32 {
            if y as f64 > 146.0 - h {
                c.set(x, y, 6);
            }
        }
    }
    // A radio mast on the left ridge, lamp at the top.
    for y in 98..132 {
        let half = (y - 98) / 9;
        c.set(44 - half, y, 6);
        c.set(44 + half, y, 6);
        if y % 4 == 0 {
            c.fill(44 - half, y, half * 2 + 1, 1, 6);
        }
    }
    c.set(44, 97, 9);
}

fn tower(c: &mut Canvas, r: &mut Rng, x: i32, w: i32, h: i32) {
    let top = 147 - h;
    c.fill(x, top, w, h, 7);
    c.fill(x, top, 1, h, 8);
    c.fill(x, top, w, 1, 8);
    if h > 26 && w > 9 {
        match r.below(3) {
            0 => {
                c.fill(x + w / 2, top - 7, 1, 7, 8);
                c.set(x + w / 2, top - 8, 9);
            }
            1 => c.fill(x + 2, top - 3, w - 4, 3, 7),
            _ => {
                c.fill(x + w / 2 - 2, top - 5, 5, 4, 7);
                c.fill(x + w / 2 - 2, top - 5, 5, 1, 8);
            }
        }
    }
    let mut y = top + 3;
    while y < 144 {
        let mut i = x + 2;
        while i < x + w - 2 {
            let pick = r.below(10);
            let colour = match pick {
                0..=2 => 9,
                3 => 10,
                4..=5 => 11,
                _ => 0,
            };
            if colour != 0 {
                c.fill(i, y, 2, 1, colour);
            }
            i += 3;
        }
        y += 3;
    }
}

fn banks(c: &mut Canvas) {
    let mut r = Rng(0x0a50_0b15);
    // Left bank is side A, right bank is side B. The gap between is the bridge's job.
    let mut x = 0;
    while x < 112 {
        let w = 8 + r.below(9);
        let near = 1.0 - (x as f64 - 50.0).abs() / 90.0;
        let h = 10 + (near * 20.0) as i32 + r.below(9);
        tower(c, &mut r, x, w.min(114 - x), h);
        x += w - 1 + r.below(3);
    }
    let mut x = 254;
    while x < WIDTH as i32 {
        let w = 8 + r.below(9);
        let near = 1.0 - (x as f64 - 306.0).abs() / 80.0;
        let h = 10 + (near * 21.0) as i32 + r.below(9);
        tower(c, &mut r, x, w, h);
        x += w - 1 + r.below(3);
    }
    // Quays.
    c.fill(0, 146, 116, 4, 7);
    c.fill(252, 146, 100, 4, 7);
    for x in (4..114).step_by(11).chain((256..350).step_by(11)) {
        c.set(x, 146, 9);
    }
}

fn bridge(c: &mut Canvas) {
    let deck = 136;
    let (left, right) = (148, 219);
    let cable = |x: i32| -> f64 {
        let (x, l, r) = (x as f64, left as f64, right as f64);
        if x < l {
            let t = (l - x) / 36.0;
            110.0 + 24.0 * t
        } else if x > r {
            let t = (x - r) / 36.0;
            110.0 + 24.0 * t
        } else {
            let t = (x - (l + r) / 2.0) / ((r - l) / 2.0);
            131.0 - 21.0 * t * t
        }
    };
    for x in 112..256 {
        let y = cable(x).round() as i32;
        if y < deck {
            c.set(x, y, 8);
            if x % 5 == 0 {
                for j in y + 1..deck {
                    c.set(x, j, 6);
                }
                c.set(x, y, 9);
            }
        }
        c.set(x, deck, 8);
        c.fill(x, deck + 1, 1, 2, 7);
        if x % 6 == 2 {
            c.set(x, deck - 1, 9);
        }
    }
    for x in [left, right] {
        c.fill(x - 3, 106, 2, 42, 8);
        c.fill(x + 2, 106, 2, 42, 7);
        c.fill(x - 1, 106, 3, 42, 0);
        for y in [106, 114, 124, 136] {
            c.fill(x - 3, y, 7, 2, 8);
        }
        c.fill(x - 5, 144, 11, 4, 7);
        c.set(x, 105, 9);
    }
}

/// Distance to a letter's strokes, in a box 20 wide and 32 high.
fn letter(which: char, x: f64, y: f64) -> f64 {
    let seg = |ax: f64, ay: f64, bx: f64, by: f64| {
        let (px, py, dx, dy) = (x - ax, y - ay, bx - ax, by - ay);
        let t = ((px * dx + py * dy) / (dx * dx + dy * dy)).clamp(0.0, 1.0);
        (px - dx * t).hypot(py - dy * t)
    };
    // The right-hand half of an ellipse-like bowl between two heights.
    let bowl = |top: f64, bottom: f64| {
        let (r, mid) = ((bottom - top) / 2.0, (top + bottom) / 2.0);
        let straight = 20.0 - r;
        if x > straight {
            ((x - straight).hypot(y - mid) - r).abs()
        } else {
            seg(0.0, top, straight, top).min(seg(0.0, bottom, straight, bottom))
        }
    };
    let stem = seg(0.0, 0.0, 0.0, 32.0);
    match which {
        'P' => stem.min(bowl(0.0, 18.0)),
        'A' => seg(0.0, 32.0, 10.0, 0.0)
            .min(seg(10.0, 0.0, 20.0, 32.0))
            .min(seg(4.0, 21.0, 16.0, 21.0)),
        'T' => seg(0.0, 0.0, 20.0, 0.0).min(seg(10.0, 0.0, 10.0, 32.0)),
        'E' => stem
            .min(seg(0.0, 0.0, 18.0, 0.0))
            .min(seg(0.0, 16.0, 14.0, 16.0))
            .min(seg(0.0, 32.0, 18.0, 32.0)),
        'R' => stem.min(bowl(0.0, 17.0)).min(seg(8.0, 17.0, 20.0, 32.0)),
        'N' => stem
            .min(seg(20.0, 0.0, 20.0, 32.0))
            .min(seg(0.0, 0.0, 20.0, 32.0)),
        'B' => stem.min(bowl(0.0, 15.0)).min(bowl(15.0, 32.0)),
        _ => 99.0,
    }
}

fn logo(c: &mut Canvas) {
    let origin = [
        (0, 'P'),
        (31, 'A'),
        (62, 'T'),
        (92, 'T'),
        (122, 'E'),
        (151, 'R'),
        (182, 'N'),
        (232, 'B'),
    ];
    let (left, top) = (54.0, 29.0);
    let thick = 4.1;
    let distance = |x: f64, y: f64| {
        origin
            .iter()
            .map(|&(at, ch)| {
                let extra = if ch == 'B' { 0.9 } else { 0.0 };
                letter(ch, x - left - f64::from(at), y - top) - extra
            })
            .fold(99.0, f64::min)
    };
    let r = &LOGO;
    for y in r.y as i32..(r.y + r.height) as i32 {
        for x in r.x as i32..(r.x + r.width) as i32 {
            let (fx, fy) = (f64::from(x), f64::from(y));
            let d = distance(fx, fy);
            if d < thick {
                // Bevel from the slope of the distance field.
                let gx = distance(fx + 1.0, fy) - distance(fx - 1.0, fy);
                let gy = distance(fx, fy + 1.0) - distance(fx, fy - 1.0);
                let edge = d > thick - 1.5;
                let tone = if !edge {
                    12
                } else if gx + gy * 1.4 < -0.2 {
                    13
                } else {
                    14
                };
                c.set(x, y, tone);
            } else if distance(fx - 2.0, fy - 2.0) < thick || d < thick + 1.0 {
                c.set(x, y, 15);
            }
        }
    }
}

pub struct Scene {
    /// Both banks, no bridge, no lettering.
    pub plain: Canvas,
    pub bridged: Canvas,
    pub titled: Canvas,
}

pub fn scene() -> Scene {
    let mut plain = Canvas::new();
    sky(&mut plain);
    hills(&mut plain);
    banks(&mut plain);
    let mut bridged = Canvas {
        dots: plain.dots.clone(),
    };
    bridge(&mut bridged);
    let mut titled = Canvas {
        dots: plain.dots.clone(),
    };
    logo(&mut titled);
    debug_assert!(bridged.get(148, 105) == 9);
    Scene {
        plain,
        bridged,
        titled,
    }
}

fn mix(a: u16, b: u16, t: f64) -> [f64; 3] {
    [8, 4, 0].map(|s| {
        let (a, b) = (f64::from(a >> s & 15), f64::from(b >> s & 15));
        a + (b - a) * t
    })
}

/// A vertical blend through colour stops. Rounding error is carried to the next line, which
/// hides most of the banding a twelve-bit palette would show.
pub fn gradient(stops: &[(usize, u16)], lines: usize) -> Vec<u16> {
    let mut carry = [0.0; 3];
    (0..lines)
        .map(|y| {
            let i = stops.iter().rposition(|s| s.0 <= y).unwrap_or(0);
            let (a, b) = (stops[i], *stops.get(i + 1).unwrap_or(&stops[i]));
            let t = if b.0 > a.0 {
                (y - a.0) as f64 / (b.0 - a.0) as f64
            } else {
                0.0
            };
            let want = mix(a.1, b.1, t);
            let mut out = 0;
            for k in 0..3 {
                let v = (want[k] + carry[k]).round().clamp(0.0, 15.0);
                carry[k] = (want[k] + carry[k] - v).clamp(-0.5, 0.5);
                out = out << 4 | v as u16;
            }
            out
        })
        .collect()
}

pub const WATER_LINES: usize = 84;
pub fn sky_gradient() -> Vec<u16> {
    gradient(
        &[
            (0, 0x001),
            (40, 0x013),
            (80, 0x126),
            (112, 0x347),
            (132, 0x857),
            (146, 0xd75),
            (149, 0xe96),
        ],
        HEIGHT,
    )
}
pub fn water_gradient() -> Vec<u16> {
    gradient(
        &[
            (0, 0x946),
            (8, 0x536),
            (24, 0x225),
            (50, 0x013),
            (83, 0x001),
        ],
        WATER_LINES,
    )
}
/// The lettering's face, top to bottom: sunset metal with a hard horizon in the middle.
pub fn logo_gradient() -> Vec<u16> {
    let mut g = gradient(&[(0, 0xfe8), (12, 0xfb3), (22, 0xe52)], 23);
    g.extend(gradient(&[(0, 0x714), (8, 0xa26), (22, 0xfa6)], 23));
    g
}

/// A flat preview for people working on the art. The disk never uses this.
pub fn preview(canvas: &Canvas) -> Vec<u8> {
    let sky = sky_gradient();
    let face = logo_gradient();
    let mut out = format!("P6\n{WIDTH} {HEIGHT}\n255\n").into_bytes();
    for y in 0..HEIGHT {
        for x in 0..WIDTH {
            let c = match canvas.dots[y * WIDTH + x] {
                0 => sky[y],
                12 if (LOGO.y..LOGO.y + 46).contains(&y) => face[y - LOGO.y],
                i => PALETTE[i as usize],
            };
            out.extend([c >> 8 & 15, c >> 4 & 15, c & 15].map(|v| (v * 17) as u8));
        }
    }
    out
}
