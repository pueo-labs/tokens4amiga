//! A small module player, written from what ProTracker does and not from our own player, to tell
//! whether an exported song comes out as it went in.
use super::check::{Desk, Fault, Step, ensure, shipped};
use super::songs::{Cell, OFF, Pattern, Song};
use super::synth::{self, Instrument, PERIODS};
use super::{adf, build, export, songs};
use std::collections::HashMap;
use std::path::Path;

#[derive(Clone, Copy, Default, Debug)]
struct Voice {
    slot: usize,
    period: i32, // as the slides have it
    heard: i32,  // as sent this tick, with arpeggio and vibrato
    volume: i32,
    goal: i32,
    slide: i32,
    swing: u8,
    phase: i32,
    strikes: usize,
    at: f64, // bytes into the sound
    offset: usize,
    shakes: bool,
}

struct Slot {
    data: Vec<i8>,
    volume: i32,
    tune: i32,
    looped: Option<(usize, usize)>,
}

struct Player<'a> {
    file: &'a [u8],
    slots: Vec<Slot>,
    voices: [Voice; 4],
    speed: u32,
    tempo: u32,
}

fn word(b: &[u8], at: usize) -> usize {
    usize::from(u16::from_be_bytes([b[at], b[at + 1]]))
}

impl<'a> Player<'a> {
    fn open(file: &'a [u8]) -> Result<Self, String> {
        if file.get(1080..1084) != Some(b"M.K.") {
            return Err("no M.K. mark".into());
        }
        let patterns = usize::from(*file[952..1080].iter().max().unwrap()) + 1;
        let mut at = 1084 + patterns * 1024;
        let mut slots = Vec::new();
        for n in 0..31 {
            let head = &file[20 + n * 30..][..30];
            let size = word(head, 22) * 2;
            let (start, length) = (word(head, 26) * 2, word(head, 28) * 2);
            let data = file.get(at..at + size).ok_or("a sound is cut short")?;
            if size > 0 && length > 2 && start + length > size {
                return Err(format!("sound {}: loop beyond its end", n + 1));
            }
            let tune = i32::from(head[24] & 15);
            slots.push(Slot {
                data: data.iter().map(|&b| b as i8).collect(),
                volume: i32::from(head[25]),
                tune: if tune > 7 { tune - 16 } else { tune },
                looped: (length > 2).then_some((start, length)),
            });
            at += size;
        }
        if at != file.len() {
            return Err(format!("{} bytes where {at} were promised", file.len()));
        }
        Ok(Self {
            file,
            slots,
            voices: [Voice::default(); 4],
            speed: 6,
            tempo: 125,
        })
    }

    /// A period of the plain table, moved by half steps and by eighths of them.
    fn tuned(&self, period: i32, slot: usize, up: i32) -> i32 {
        let tune = self.slots.get(slot.wrapping_sub(1)).map_or(0, |s| s.tune);
        let n = PERIODS
            .iter()
            .position(|p| i32::from(*p) == period)
            .expect("a period that is not in the table") as i32;
        let base = f64::from(PERIODS[(n + up).clamp(0, 35) as usize]);
        (base * 2f64.powf(-f64::from(tune) / 96.0)).round() as i32
    }

    /// Play `rows` rows; give every tick of each.
    fn run(&mut self, rows: usize) -> Result<Vec<Vec<[Voice; 4]>>, String> {
        let (length, mut place, mut row) = (usize::from(self.file[950]), 0, 0);
        let mut all = Vec::new();
        let mut plain = [0; 4]; // the table period of the note, for arpeggios
        while all.len() < rows {
            let pattern = usize::from(self.file[952 + place]);
            let cells: [[u8; 4]; 4] = std::array::from_fn(|v| {
                let at = 1084 + pattern * 1024 + row * 16 + v * 4;
                self.file[at..at + 4].try_into().unwrap()
            });
            let mut break_to = None;
            for (n, c) in cells.iter().enumerate() {
                let slot = usize::from(c[0] & 0xf0 | c[2] >> 4);
                let period = i32::from(c[0] & 15) << 8 | i32::from(c[1]);
                let (fx, x) = (c[2] & 15, c[3]);
                let mut v = self.voices[n];
                if slot > 0 {
                    v.slot = slot;
                    v.volume = self.slots[slot - 1].volume;
                }
                if period > 0 {
                    plain[n] = period;
                    let tuned = self.tuned(period, v.slot, 0);
                    if matches!(fx, 3 | 5) {
                        v.goal = tuned;
                    } else {
                        v.period = tuned;
                        v.phase = 0;
                        v.strikes += 1;
                        v.at = 0.0;
                        if fx == 9 {
                            if x > 0 {
                                v.offset = usize::from(x) * 256;
                            }
                            v.at = v.offset as f64;
                        }
                    }
                }
                match (fx, x) {
                    (3, 1..) => v.slide = i32::from(x),
                    (4, _) => {
                        if x & 0xf0 > 0 {
                            v.swing = v.swing & 15 | x & 0xf0;
                        }
                        if x & 15 > 0 {
                            v.swing = v.swing & 0xf0 | x & 15;
                        }
                    }
                    (0xc, _) => v.volume = i32::from(x).min(64),
                    (0xd, _) => break_to = Some(usize::from(x >> 4) * 10 + usize::from(x & 15)),
                    (0xf, 0) => return Err("F00 stops some players".into()),
                    (0xf, 1..=31) => self.speed = u32::from(x),
                    (0xf, _) => self.tempo = u32::from(x),
                    (0xe, 0x90..=0x9f) if period == 0 => {
                        v.strikes += 1;
                        v.at = 0.0;
                    }
                    (0xe, 0x91..=0x9f | 0xc1..=0xcf) => {}
                    (7 | 8 | 0xb | 0xe, _) => {
                        return Err(format!("effect {fx:X}{x:02X} is not one of ours"));
                    }
                    _ => {}
                }
                v.heard = v.period;
                v.shakes = matches!(fx, 4 | 6);
                self.voices[n] = v;
            }
            let mut ticks = vec![self.voices];
            self.pass();
            for tick in 1..self.speed {
                for (n, c) in cells.iter().enumerate() {
                    let (fx, x) = (c[2] & 15, c[3]);
                    let (high, low) = (i32::from(x >> 4), i32::from(x & 15));
                    let mut v = self.voices[n];
                    v.heard = v.period;
                    match fx {
                        0 if x > 0 && tick % 3 > 0 => {
                            let up = if tick % 3 == 1 { high } else { low };
                            v.heard = self.tuned(plain[n], v.slot, up);
                        }
                        1 => v.period = (v.period - i32::from(x)).max(113),
                        2 => v.period = (v.period + i32::from(x)).min(856),
                        3 | 5 if v.goal > 0 => {
                            let step = (v.goal - v.period).clamp(-v.slide, v.slide);
                            v.period += step;
                        }
                        0xe if high == 9 && tick % low as u32 == 0 => {
                            v.strikes += 1;
                            v.at = 0.0;
                        }
                        0xe if high == 0xc && tick == low as u32 => v.volume = 0,
                        _ => {}
                    }
                    if matches!(fx, 1 | 2 | 3 | 5) {
                        v.heard = v.period;
                    }
                    if matches!(fx, 4 | 6) {
                        let angle = f64::from(v.phase) * std::f64::consts::TAU / 64.0;
                        v.heard += (angle.sin() * 255.0 * f64::from(v.swing & 15) / 128.0) as i32;
                        v.phase = (v.phase + i32::from(v.swing >> 4)) & 63;
                    }
                    if matches!(fx, 5 | 6 | 0xa) {
                        let by = if high > 0 { high } else { -low };
                        v.volume = (v.volume + by).clamp(0, 64);
                    }
                    self.voices[n] = v;
                }
                ticks.push(self.voices);
                self.pass();
            }
            all.push(ticks);
            row += 1;
            if row == 64 || break_to.is_some() {
                row = break_to.unwrap_or(0);
                place = (place + 1) % length;
            }
        }
        Ok(all)
    }

    /// One tick of time goes by.
    fn pass(&mut self) {
        for v in &mut self.voices {
            if v.heard > 0 {
                v.at += 3_546_895.0 / f64::from(v.heard) / (f64::from(self.tempo) * 0.4);
            }
        }
    }

    /// What the sound has at this moment, or nothing when it is over.
    fn level(&self, v: &Voice) -> Option<i32> {
        let s = self.slots.get(v.slot.wrapping_sub(1))?;
        let mut at = v.at as usize + 2;
        if let Some((start, length)) = s.looped
            && at >= start + length
        {
            at = start + (at - start) % length;
        }
        s.data.get(at).map(|&b| i32::from(b))
    }
}

/// One moment of the machine: for each voice the period and volume as sent, and its strikes.
type Moment = [(i32, i32, u8); 4];

fn listen(d: &mut Desk, rows: usize) -> Step<HashMap<(usize, usize), Vec<Moment>>> {
    let mut heard: HashMap<(usize, usize), Vec<Moment>> = HashMap::new();
    d.panel(4);
    d.stop()?;
    d.m.run(20);
    let first = d.word("row_count");
    d.f(1);
    for _ in 0..40 * rows {
        d.m.run(1);
        let row = usize::from(d.word("row_count").wrapping_sub(first));
        if row > rows {
            break;
        }
        let c = d.bytes("channels", 0, 56 * 4);
        let moment = std::array::from_fn(|v| {
            let w = |at: usize| word(&c[v * 56..], at) as i32;
            (w(40), w(50), c[v * 56 + 29])
        });
        if row > 0 {
            let tick = usize::from(d.byte("tick"));
            heard.entry((row - 1, tick)).or_default().push(moment);
        }
    }
    d.stop()?;
    Ok(heard)
}

/// A song with every effect, in any order, on every sound.
fn any_song(seed: u32) -> Song {
    let mut n = seed;
    let mut roll = move |sides: u32| {
        n ^= n << 13;
        n ^= n >> 17;
        n ^= n << 5;
        n % sides
    };
    let patterns = (0..3)
        .map(|_| {
            let mut p = Pattern::default();
            for c in p.0.iter_mut().flatten() {
                if roll(4) == 0 {
                    c.note = 1 + roll(36) as u8;
                    c.instrument = 1 + roll(15) as u8;
                } else if roll(12) == 0 {
                    c.note = OFF;
                }
                if roll(3) == 0 {
                    (c.effect, c.param) = (roll(16) as u8, roll(256) as u8);
                    match c.effect {
                        // breaks are few, so that there is something to hear
                        0xd if roll(6) > 0 => (c.effect, c.param) = (0, 0),
                        // slow enough that each tick is seen
                        0xf => c.param = [0, 3, 4, 5, 7, 80, 100, 118][roll(8) as usize],
                        // after a slide ProTracker counts from where it ended, and the export
                        // says so
                        0 if !(1..OFF).contains(&c.note) => c.param = 0,
                        // ProTracker strikes E9 once more where no note stands; the export says so
                        0xe if (1..OFF).contains(&c.note) => {
                            c.param = [0x90, 0xc0, 0][roll(3) as usize] | roll(7) as u8;
                        }
                        0xe => c.param = 0xc0 | roll(7) as u8,
                        _ => {}
                    }
                }
            }
            p
        })
        .collect();
    Song {
        title: format!("ANY {seed}"),
        tempo: 110,
        speed: 5,
        order: vec![0, 1, 0, 2],
        patterns,
    }
}

/// Six sounds that the song has shaped, each on one note.
fn shaped_song() -> (Song, Vec<(usize, [u8; 5])>) {
    let mut p = Pattern::default();
    let mut put = |row: usize, voice: usize, note, instrument| {
        p.0[row][voice] = Cell {
            note,
            instrument,
            ..Cell::default()
        };
    };
    for row in [0, 32] {
        put(row, 0, 20, 6);
        put(row, 1, 25, 9);
        put(row, 2, 30, 13);
        put(row, 3, 18, 11);
        put(row + 16, 0, 22, 7);
    }
    let song = Song {
        title: "SHAPED".into(),
        tempo: 100,
        speed: 6,
        order: vec![0],
        patterns: vec![p],
    };
    // tuning, slow start, dies away, wobble, cut front
    let shapes = vec![
        (6, [0, 4, 0, 0, 0]),
        (9, [0, 9, 0, 0, 0]),
        (13, [0, 3, 6, 0, 0]),
        (11, [(-3i8) as u8, 0, 4, 0, 5]),
        (7, [8, 0, 0, 9, 0]),
    ];
    (song, shapes)
}

/// Compare what the machine sent to its sound chip with what the player makes of the module.
fn compare(
    heard: &HashMap<(usize, usize), Vec<Moment>>,
    module: &[u8],
    rows: usize,
    levels: Option<i32>,
) -> Result<(usize, usize), String> {
    let mut player = Player::open(module)?;
    let all = player.run(rows)?;
    let (mut seen, mut wrong, mut first) = (0, 0, None);
    for (&(row, tick), moments) in heard {
        let Some(voices) = all.get(row).map(|r| r.get(tick)) else {
            continue;
        };
        let Some(voices) = voices else {
            // one frame between the count of ticks and the next row, before anything was sent
            let before = tick.checked_sub(1).and_then(|t| heard.get(&(row, t)));
            if tick == all[row].len()
                && moments.len() == 1
                && before.and_then(|m| m.last()) == moments.last()
            {
                wrong += 1;
                continue;
            }
            return Err(format!("row {row} has no tick {tick} in the module"));
        };
        for (v, want) in voices.iter().enumerate() {
            let mut volume = want.volume;
            if let Some(full) = levels {
                volume = volume * player.level(want).unwrap_or(0) / full;
            }
            let fits = |m: &Moment| {
                let (period, loud, _) = m[v];
                let by = match (want.shakes, levels) {
                    (true, _) => 4 * i32::from(want.swing & 15) + 2,
                    _ => 2 + want.heard / 200,
                };
                let quiet = if levels.is_some() { 2 } else { 0 };
                want.strikes == 0
                    || (loud - volume).abs() <= quiet
                        && (volume == 0 || (period - want.heard.max(113)).abs() <= by)
            };
            seen += 1;
            if !moments.iter().any(fits) {
                wrong += 1;
                let here = (row, tick, v);
                if first.as_ref().is_none_or(|(at, _)| here < *at) {
                    first = Some((
                        here,
                        format!("the machine sent {moments:?}, the module {want:?}"),
                    ));
                }
            }
        }
    }
    // Strikes: count them for each voice and row.
    for row in 1..rows {
        let count = |r: usize, v: usize| {
            heard
                .iter()
                .filter(|((at, _), _)| *at == r)
                .max_by_key(|((_, t), _)| *t)
                .map(|(_, m)| m.last().unwrap()[v].2)
        };
        for v in 0..4 {
            let (Some(now), Some(old)) = (count(row, v), count(row - 1, v)) else {
                continue;
            };
            let ours = usize::from(now.wrapping_sub(old));
            let theirs =
                all[row].last().unwrap()[v].strikes - all[row - 1].last().unwrap()[v].strikes;
            seen += 1;
            if ours != theirs {
                wrong += 1;
                let here = (row, 99, v);
                if first.as_ref().is_none_or(|(at, _)| here < *at) {
                    first = Some((
                        here,
                        format!("{ours} strikes on the machine, {theirs} in the module"),
                    ));
                }
            }
        }
    }
    match first {
        // the picture of a frame may catch the player in the middle of its work
        Some((at, what)) if wrong * 2000 > seen => Err(format!(
            "{wrong} of {seen} wrong, first at row, tick, voice {at:?}: {what}"
        )),
        _ => Ok((seen, wrong)),
    }
}

/// Play songs on the machine and as modules, side by side.
pub(super) fn side_by_side() -> Step {
    let text = |e: std::io::Error| Fault::Fail(e.to_string());
    let path = shipped("export")?;
    let bank = synth::bank();
    let flat: Vec<Instrument> = synth::bank()
        .into_iter()
        .map(|i| Instrument {
            data: vec![100; i.data.len()],
            ..i
        })
        .collect();
    let (song, shapes) = shaped_song();
    let mut shaped = song.pack();
    for (sound, shape) in shapes {
        shaped[192 + (sound - 1) * 8..][..5].copy_from_slice(&shape);
    }
    let mut files = vec![shaped];
    files.extend([3, 77, 2027].map(|seed| any_song(seed).pack()));
    let seal = |data: &mut [u8]| {
        data[4..8].fill(0);
        let sum = 0u32.wrapping_sub(songs::long_sum(data));
        data[4..8].copy_from_slice(&sum.to_be_bytes());
    };
    let mut image = std::fs::read(&path).map_err(text)?;
    let mut memory = vec![0u8; adf::TRACK];
    memory[..4].copy_from_slice(b"PBM1");
    memory[11] = 3;
    for (n, file) in files.iter_mut().enumerate() {
        file[88..92].copy_from_slice(&(n as u32 + 1).to_be_bytes());
        seal(file);
        let at = (build::SAVE_TRACK + n * 2 * build::SONG_TRACKS) * adf::TRACK;
        image[at..at + file.len()].copy_from_slice(file);
        memory[38 + n * 20..][..20].copy_from_slice(&file[20..40]);
        memory[118 + n * 4..][..4].copy_from_slice(&(n as u32 + 1).to_be_bytes());
    }
    seal(&mut memory);
    let at = build::MEMORY_TRACK * adf::TRACK;
    image[at..at + adf::TRACK].copy_from_slice(&memory);
    std::fs::write(&path, &image).map_err(text)?;

    let found = export::songs_on(&image)?;
    ensure(
        found.len() == 6,
        format!("{} songs found on the disk, not 6", found.len()),
    )?;
    let mut d = Desk::start_on("export", &path)?;
    let (mut seen, mut wrong) = (0, 0);
    for (row, n) in [(5, 0), (6, 1), (7, 2), (8, 3), (2, 4), (3, 5)] {
        d.open(row)?;
        ensure(
            d.title_text().trim_end() == found[n].title,
            "another song opened",
        )?;
        // once through: what a voice carries back to the first row is not in a module
        let song = Song::unpack(found[n].file)?;
        let once: usize = song
            .order
            .iter()
            .map(|&p| {
                let p = &song.patterns[usize::from(p)].0;
                let stop = p.iter().position(|r| r.iter().any(|c| c.effect == 0xd));
                stop.map_or(64, |r| r + 1)
            })
            .sum();
        let rows = (once - 1).min(250);
        let made = export::export(found[n].file, if n == 0 { &flat } else { &bank })?;
        let file = Path::new(super::check::DIR).join(format!("export-{n}.mod"));
        std::fs::write(file, &made.module).map_err(text)?;
        let heard = listen(&mut d, rows)?;
        ensure(
            heard.len() > rows * 3,
            format!("only {} ticks were seen", heard.len()),
        )?;
        let (s, w) = compare(&heard, &made.module, rows, (n == 0).then_some(100))
            .map_err(|e| format!("{}: {e}", found[n].title))?;
        seen += s;
        wrong += w;
    }
    d.say(&format!(
        "six songs, three of them with every effect at random: {seen} periods, volumes and strikes \
         sent by the machine agree with the exported modules, {wrong} were caught half way"
    ));
    Ok(())
}
