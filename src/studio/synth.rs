//! Every sound on the disk, made from sines, saws and noise at build time.
//! The reference pitch is what Paula produces from a 32-byte wave at note C-2, so a cycle is
//! always a whole number of bytes and loops close without a click.
use super::art::Rng;
use std::f64::consts::TAU;

/// Bytes per second at note C-2 on a PAL machine.
pub const C2_RATE: f64 = 3_546_895.0 / 428.0;
pub const PERIODS: [u16; 36] = [
    856, 808, 762, 720, 678, 640, 604, 570, 538, 508, 480, 453, 428, 404, 381, 360, 339, 320, 302,
    285, 269, 254, 240, 226, 214, 202, 190, 180, 170, 160, 151, 143, 135, 127, 120, 113,
];

#[derive(Clone, Copy, PartialEq, Debug)]
#[repr(u8)]
pub enum Role {
    Drum = 1,
    Bass = 2,
    Chord = 3,
    Lead = 4,
}

pub struct Instrument {
    pub name: &'static str,
    pub role: Role,
    pub volume: u8,
    pub data: Vec<i8>,
    /// Start and length in bytes. None plays once.
    pub looped: Option<(usize, usize)>,
}

fn finish(mut wave: Vec<f64>, looped: Option<(usize, usize)>, drive: f64) -> Vec<i8> {
    let peak = wave.iter().fold(1e-9f64, |m, v| m.max(v.abs()));
    for v in &mut wave {
        *v = (*v / peak * drive).tanh() / drive.tanh();
    }
    if looped.is_none() {
        let n = wave.len();
        let fade = 160.min(n);
        for i in 0..fade {
            wave[n - 1 - i] *= i as f64 / fade as f64;
        }
        // Paula plays the first word of a one-shot again if nothing else is set.
        wave[0] = 0.0;
        wave[1] = 0.0;
    }
    // Triangular dither with the error pushed up in frequency: eight bits, less grit.
    let mut r = Rng(0x1357_9bdf);
    let mut error = 0.0;
    wave.iter()
        .map(|v| {
            let noise = (f64::from(r.below(256)) - f64::from(r.below(256))) / 512.0;
            let want = v * 124.0 - error * 0.5;
            let out = (want + noise * 0.6).round().clamp(-127.0, 127.0);
            error = out - want;
            out as i8
        })
        .collect()
}

struct Noise(Rng);
impl Noise {
    fn next(&mut self) -> f64 {
        f64::from(self.0.below(65536)) / 32768.0 - 1.0
    }
}

/// State-variable filter: returns low, band and high.
#[derive(Default)]
struct Filter {
    low: f64,
    band: f64,
}
impl Filter {
    fn run(&mut self, input: f64, cutoff: f64, q: f64) -> (f64, f64, f64) {
        let f = 2.0 * (std::f64::consts::PI * cutoff.min(0.16)).sin();
        let mut high = 0.0;
        for _ in 0..2 {
            high = input - self.low - q * self.band;
            self.band += f * 0.5 * high;
            self.low += f * 0.5 * self.band;
        }
        (self.low, self.band, high)
    }
}

fn kick() -> Vec<f64> {
    let rate = C2_RATE * 1.3348;
    let mut phase = 0.0;
    let mut n = Noise(Rng(77));
    (0..3800)
        .map(|i| {
            let t = i as f64 / rate;
            let hz = 47.0 + 120.0 * (-t * 34.0).exp() + 260.0 * (-t * 210.0).exp();
            phase += TAU * hz / rate;
            let body = phase.sin() * (-t * 9.5).exp();
            body * 1.25 + n.next() * 0.35 * (-t * 420.0).exp()
        })
        .collect()
}

fn snare() -> Vec<f64> {
    let rate = C2_RATE * 2.0;
    let (mut n, mut f) = (Noise(Rng(991)), Filter::default());
    let (mut a, mut b) = (0.0, 0.0);
    (0..4000)
        .map(|i| {
            let t = i as f64 / rate;
            a += TAU * (178.0 + 70.0 * (-t * 60.0).exp()) / rate;
            b += TAU * (331.0 + 60.0 * (-t * 60.0).exp()) / rate;
            let skin = (a.sin() + 0.5 * b.sin()) * (-t * 24.0).exp();
            let (_, band, high) = f.run(n.next(), 0.11, 0.9);
            let wires = (high * 0.6 + band * 0.7) * ((-t * 17.0).exp() + 0.5 * (-t * 90.0).exp());
            skin * 0.75 + wires * 0.85
        })
        .collect()
}

/// Six square waves at unrelated pitches, high-passed: the usual recipe for thin metal.
fn hat(length: usize, decay: f64, seed: u32) -> Vec<f64> {
    let rate = C2_RATE * 2.0;
    let (mut n, mut f, mut g) = (Noise(Rng(seed)), Filter::default(), Filter::default());
    (0..length)
        .map(|i| {
            let t = i as f64 / rate;
            let metal: f64 = [2051.0, 3077.0, 3691.0, 5233.0, 6199.0, 7411.0]
                .iter()
                .map(|hz| (TAU * hz * t).sin().signum())
                .sum::<f64>()
                / 6.0;
            let (_, _, h) = f.run(metal * 0.7 + n.next() * 0.8, 0.15, 0.8);
            let (_, _, h) = g.run(h, 0.12, 1.0);
            h * ((-t * decay).exp() + 0.3 * (-t * 300.0).exp())
        })
        .collect()
}

fn clap() -> Vec<f64> {
    let rate = C2_RATE * 2.0;
    let (mut n, mut f) = (Noise(Rng(4242)), Filter::default());
    (0..3000)
        .map(|i| {
            let t = i as f64 / rate;
            let mut e = 0.0;
            for start in [0.0, 0.011, 0.021] {
                if t >= start {
                    e += (-(t - start) * 260.0).exp();
                }
            }
            if t > 0.03 {
                e += 0.75 * (-(t - 0.03) * 26.0).exp();
            }
            f.run(n.next(), 0.075, 0.55).1 * e
        })
        .collect()
}

/// A round bass: a saw through a closing filter, over a sine an octave down the spectrum.
fn bass() -> (Vec<f64>, (usize, usize)) {
    let (cycle, attack, hold) = (128usize, 128 * 20, 128 * 2);
    let n = attack + hold;
    let wave = (0..n)
        .map(|i| {
            let p = (i % cycle) as f64 / cycle as f64;
            let t = (i.min(attack) as f64) / C2_RATE;
            let cut = 3.2 + 22.0 * (-t * 13.0).exp();
            let mut v = 0.0;
            for h in 1..=40 {
                let h = f64::from(h);
                let gain = 1.0 / (1.0 + (h / cut).powi(4)).sqrt();
                let bump = 1.0 + 1.1 * (-((h - cut) / 1.8).powi(2)).exp();
                v += (TAU * h * p).sin() / h * gain * bump;
            }
            let level = 0.72 + 0.5 * (-t * 7.0).exp();
            (v + 0.35 * (TAU * p).sin()) * level * (i as f64 / 24.0).min(1.0)
        })
        .collect();
    (wave, (attack, hold))
}

/// Electric piano: two-operator FM with a tine that dies early.
fn keys() -> (Vec<f64>, (usize, usize)) {
    let (cycle, attack, hold) = (32usize, 32 * 230, 32 * 4);
    let wave = (0..attack + hold)
        .map(|i| {
            let p = (i % (cycle * 4)) as f64 / cycle as f64;
            let t = i.min(attack) as f64 / C2_RATE;
            let index = 0.25 + 1.5 * (-t * 5.0).exp();
            let tine = 0.22 * (-t * 16.0).exp() * (TAU * 7.0 * p).sin();
            let body = (TAU * p + index * (TAU * p).sin()).sin();
            let warm = 0.3 * (TAU * 2.0 * p + 0.3).sin() * (-t * 3.0).exp();
            (body + warm + tine) * (0.10 + 0.9 * (-t * 3.3).exp()) * (i as f64 / 12.0).min(1.0)
        })
        .collect();
    (wave, (attack, hold))
}

/// A steady sound whose partials all fit the loop a whole number of times.
struct Choir {
    length: usize,
    partials: Vec<(f64, f64, f64)>,
}
impl Choir {
    fn new(length: usize) -> Self {
        Self {
            length,
            partials: Vec::new(),
        }
    }
    /// A detuned saw-like voice. `cycles` is its pitch in cycles per byte at the played rate.
    fn voice(
        &mut self,
        r: &mut Rng,
        pitch: f64,
        level: f64,
        bright: f64,
        spread: f64,
        copies: i32,
    ) {
        for c in 0..copies {
            let bend = 2f64.powf(spread * (f64::from(c) - f64::from(copies - 1) / 2.0) / 1200.0);
            let mut h = 1.0;
            while pitch * h < 0.42 && h < 40.0 {
                let turns = (pitch * h * bend * self.length as f64).round().max(1.0);
                let gain = level / h / (1.0 + (pitch * h / bright).powi(2));
                let phase = f64::from(r.below(4096)) / 4096.0;
                self.partials
                    .push((turns / self.length as f64, gain, phase));
                h += 1.0;
            }
        }
    }
    fn render(&self, attack: usize, rise: f64) -> (Vec<f64>, (usize, usize)) {
        let wave = (0..attack + self.length)
            .map(|i| {
                let v: f64 = self
                    .partials
                    .iter()
                    .map(|(f, g, p)| g * (TAU * (f * i as f64 + p)).sin())
                    .sum();
                v * (1.0 - (-(i as f64) / rise).exp())
            })
            .collect();
        (wave, (attack, self.length))
    }
}

/// A chord in one sample, so one voice can carry the harmony. Root C-2 sounds C3.
fn pad(semitones: &[f64]) -> (Vec<f64>, (usize, usize)) {
    let mut r = Rng(0x00c0_ffee);
    let mut c = Choir::new(14336);
    for (i, s) in semitones.iter().enumerate() {
        let level = if i == 0 { 0.8 } else { 1.0 };
        c.voice(&mut r, 2f64.powf(s / 12.0) / 64.0, level, 0.05, 11.0, 2);
    }
    c.render(1024, 900.0)
}

fn stab(semitones: &[f64]) -> Vec<f64> {
    let mut f = Filter::default();
    (0..5200)
        .map(|i| {
            let t = i as f64 / (C2_RATE * 1.5);
            let v: f64 = semitones
                .iter()
                .map(|s| {
                    let p = i as f64 * 2f64.powf(s / 12.0) / 64.0;
                    let q = p * 1.006;
                    (1..14)
                        .map(|h| {
                            let h = f64::from(h);
                            ((TAU * h * p).sin() + (TAU * h * q + h).sin()) / h
                        })
                        .sum::<f64>()
                })
                .sum();
            let cut = 0.025 + 0.13 * (-t * 16.0).exp();
            f.run(v, cut, 0.7).0 * (-t * 6.5).exp() * (i as f64 / 16.0).min(1.0)
        })
        .collect()
}

fn lead() -> (Vec<f64>, (usize, usize)) {
    // Two narrow pulses drifting against each other, closed into a 4096-byte loop.
    let length = 4096;
    let turns = length as f64 / 32.0;
    let pulse = |p: f64, width: f64| {
        (1..15)
            .map(|h| {
                let h = f64::from(h);
                (TAU * h * p).cos() * (std::f64::consts::PI * h * width).sin()
                    / h
                    / (1.0 + (h / 9.0).powi(2))
            })
            .sum::<f64>()
    };
    let attack = 768;
    let wave = (0..attack + length)
        .map(|i| {
            let x = i as f64 / length as f64;
            let width = 0.32 + 0.14 * (TAU * x).sin();
            let v = pulse(x * turns, width)
                + 0.8 * pulse(x * (turns + 1.0), 0.5)
                + 0.35 * (TAU * x * turns / 2.0).sin();
            let t = i as f64 / C2_RATE;
            v * (i as f64 / 40.0).min(1.0) * (1.0 + 0.5 * (-t * 22.0).exp())
        })
        .collect();
    (wave, (attack, length))
}

fn pluck() -> (Vec<f64>, (usize, usize)) {
    let (cycle, attack, hold) = (32usize, 32 * 110, 64);
    let wave = (0..attack + hold)
        .map(|i| {
            let p = (i % (cycle * 2)) as f64 / cycle as f64;
            let t = i.min(attack) as f64 / C2_RATE;
            let v: f64 = (1..13)
                .map(|h| {
                    let h = f64::from(h);
                    (TAU * h * p).sin() / h * (-t * (4.0 + h * 5.0)).exp()
                })
                .sum();
            (v + 0.02 * (TAU * p).sin()) * (i as f64 / 6.0).min(1.0)
        })
        .collect();
    (wave, (attack, hold))
}

fn strings() -> (Vec<f64>, (usize, usize)) {
    let mut r = Rng(0x0bad_cafe);
    let mut c = Choir::new(8192);
    c.voice(&mut r, 1.0 / 32.0, 1.0, 0.16, 9.0, 3);
    c.voice(&mut r, 1.0 / 64.0, 0.35, 0.1, 7.0, 2);
    c.render(1024, 620.0)
}

fn bell() -> Vec<f64> {
    (0..7000)
        .map(|i| {
            let p = i as f64 / 32.0;
            let t = i as f64 / C2_RATE;
            let strike = (TAU * p + 2.2 * (-t * 5.0).exp() * (TAU * 3.5 * p).sin()).sin();
            let hum = 0.5 * (TAU * 2.0 * p + 0.8 * (-t * 3.0).exp() * (TAU * 5.19 * p).sin()).sin();
            (strike + hum) * (-t * 4.2).exp() * (i as f64 / 5.0).min(1.0)
        })
        .collect()
}

/// Wind across the strait: noise through a slow resonant sweep, for lifts.
fn swell() -> Vec<f64> {
    let (mut n, mut f) = (Noise(Rng(31337)), Filter::default());
    let length = 13000;
    (0..length)
        .map(|i| {
            let x = i as f64 / length as f64;
            let (low, band, _) = f.run(n.next(), 0.012 + 0.11 * x * x, 0.28);
            (band + low * 0.3) * (0.05 + x.powf(1.6))
        })
        .collect()
}

pub const KICK: u8 = 1;
pub const SNARE: u8 = 2;
pub const HAT: u8 = 3;
pub const OPEN: u8 = 4;
pub const CLAP: u8 = 5;
pub const BASS: u8 = 6;
pub const KEYS: u8 = 7;
pub const MINOR: u8 = 8;
pub const MAJOR: u8 = 9;
pub const STAB_MINOR: u8 = 10;
pub const LEAD: u8 = 11;
pub const PLUCK: u8 = 12;
pub const STRINGS: u8 = 13;
pub const BELL: u8 = 14;
pub const SWELL: u8 = 15;

pub fn bank() -> Vec<Instrument> {
    let once = |name, role, volume, wave: Vec<f64>, drive| Instrument {
        name,
        role,
        volume,
        data: finish(wave, None, drive),
        looped: None,
    };
    let held = |name, role, volume, (wave, looped): (Vec<f64>, (usize, usize)), drive| Instrument {
        name,
        role,
        volume,
        data: finish(wave, Some(looped), drive),
        looped: Some(looped),
    };
    vec![
        once("KICK", Role::Drum, 64, kick(), 1.6),
        once("SNARE", Role::Drum, 50, snare(), 1.5),
        once("HAT SHUT", Role::Drum, 26, hat(1100, 85.0, 5), 1.0),
        once("HAT OPEN", Role::Drum, 24, hat(4600, 15.0, 9), 1.0),
        once("CLAP", Role::Drum, 44, clap(), 1.4),
        held("ROUND BASS", Role::Bass, 58, bass(), 1.3),
        held("TINE KEYS", Role::Lead, 46, keys(), 1.0),
        held(
            "PAD MINOR",
            Role::Chord,
            40,
            pad(&[0.0, 7.0, 10.0, 15.0, 19.0]),
            1.1,
        ),
        held(
            "PAD MAJOR",
            Role::Chord,
            40,
            pad(&[0.0, 7.0, 11.0, 14.0, 16.0]),
            1.1,
        ),
        once(
            "STAB MINOR",
            Role::Chord,
            44,
            stab(&[0.0, 7.0, 10.0, 15.0]),
            1.2,
        ),
        held("GLOW LEAD", Role::Lead, 38, lead(), 1.0),
        held("PLUCK", Role::Lead, 44, pluck(), 1.0),
        held("STRINGS", Role::Lead, 40, strings(), 1.0),
        once("GLASS BELL", Role::Lead, 40, bell(), 1.0),
        once("SEA SWELL", Role::Drum, 34, swell(), 1.0),
    ]
}

/// Twenty-four bytes an instrument, sixteen records, then the sound itself.
pub fn pack_bank(bank: &[Instrument]) -> Vec<u8> {
    let mut head = Vec::new();
    let mut body = Vec::new();
    let base = 16 * 24;
    for i in bank {
        let mut data: Vec<u8> = i.data.iter().map(|&b| b as u8).collect();
        if !data.len().is_multiple_of(2) {
            data.push(0);
        }
        head.extend(((base + body.len()) as u32).to_be_bytes());
        head.extend(((data.len() / 2) as u16).to_be_bytes());
        let (at, length) = i.looped.unwrap_or((0, 2));
        assert!(at % 2 == 0 && length % 2 == 0);
        head.extend(((at / 2) as u16).to_be_bytes());
        head.extend(((length / 2) as u16).to_be_bytes());
        head.push(i.volume);
        head.push(i.role as u8);
        let mut name = [b' '; 12];
        name[..i.name.len()].copy_from_slice(i.name.as_bytes());
        head.extend(name);
        body.extend(data);
    }
    head.resize(base, 0);
    head.extend(body);
    head
}
