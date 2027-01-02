//! A saved song as a four-channel M.K. module, for ProTracker and everything that reads its files.
//! Pattern B knows a few things a module does not. Each is written another way, or reported.
use super::songs::{Cell, OFF, Song};
use super::synth::{Instrument, PERIODS};
use super::{adf, build, songs};
use std::collections::BTreeMap;

/// What the song does to a sound: see H_VOLUMES and H_SHAPES in asm/studio/data.s.
#[derive(Clone, Copy, Default)]
struct Shape {
    loud: Option<u8>,
    tune: i32,
    rise: usize,
    fade: usize,
    wobble: i32,
    from: usize,
}
impl Shape {
    fn read(file: &[u8], sound: usize) -> Self {
        let part = |n: usize| usize::from(file[192 + sound * 8 + n]).min(9);
        Self {
            loud: file[72 + sound].checked_sub(1).filter(|v| *v <= 64),
            tune: i32::from(file[192 + sound * 8] as i8).clamp(-8, 8),
            rise: part(1),
            fade: part(2),
            wobble: part(3) as i32,
            from: part(4),
        }
    }
    fn bends(&self) -> bool {
        self.rise > 0 || self.fade > 0
    }
}

// The same numbers as rise_steps and fade_steps in asm/studio/play.s.
const RISE: [i32; 10] = [0, 8192, 4096, 2048, 1365, 820, 512, 328, 218, 149];
const FADE: [i32; 10] = [0, 82, 117, 164, 234, 341, 512, 819, 1365, 2730];
const FULL: i32 = 0x4000;
const SILENT: u8 = 16; // the slot of an empty sound
const LONGEST: usize = 131_070;

struct Sample {
    name: String,
    data: Vec<i8>,
    looped: Option<(usize, usize)>,
    volume: u8,
    tune: i32,
}

/// The sound with its front cut off and, when `tick` tells how many bytes one tick of time takes,
/// with its slow start and its fade written into it.
fn bake(i: &Instrument, shape: Shape, tick: Option<f64>) -> (Vec<i8>, Option<(usize, usize)>) {
    let words = i.data.len() / 2;
    let first = &i.data[words * shape.from / 16 * 2..words * 2];
    let (at, length) = i.looped.unwrap_or((0, 0));
    let again = &i.data[at..at + length];
    let Some(tick) = tick else {
        let mut data = first.to_vec();
        let end = i.data.len() & !1;
        if length == 0 {
            return (data, None);
        }
        if at + length != end || data.len() < length {
            data.extend(again);
        }
        let start = data.len() - length;
        return (data, Some((start, length)));
    };
    let mut data = Vec::new();
    let (mut level, mut open) = (0, false);
    for n in 0.. {
        // one tick of the player, as send_voice has it
        if !open && shape.rise > 0 {
            level += RISE[shape.rise];
        }
        if open {
            level -= FADE[shape.fade];
        } else if shape.rise == 0 || level >= FULL {
            (level, open) = (FULL, true);
        }
        if level <= 0 || (open && shape.fade == 0) {
            break;
        }
        let until = ((f64::from(n) + 1.0) * tick) as usize;
        while data.len() < until.min(LONGEST) {
            let p = data.len();
            let byte = match p.checked_sub(first.len()) {
                None => first[p],
                Some(_) if length == 0 => break,
                Some(over) => again[over % length],
            };
            data.push((i32::from(byte) * level / FULL) as i8);
        }
        if data.len() < until {
            break; // the sound is over, or as long as a module allows
        }
    }
    data.truncate(data.len() & !1);
    if shape.fade > 0 {
        return (data, None);
    }
    // open now: the rest of the sound as it is, then its loop
    if data.len() < first.len() {
        data.extend(&first[data.len()..]);
    }
    if length == 0 {
        return (data, None);
    }
    let over = (data.len() - first.len()) % length;
    data.extend(&again[over..]);
    data.extend(again);
    let start = data.len() - length;
    (data, Some((start, length)))
}

pub struct Export {
    pub module: Vec<u8>,
    /// What is not exactly as it was on the machine, in plain words.
    pub notes: Vec<String>,
}

/// What a voice holds while the song is walked through.
#[derive(Clone, Copy, Default)]
struct Voice {
    sound: u8,
    note: u8,
    sounds: bool,
    slot: u8,
    slid: bool,
}

pub fn export(file: &[u8], bank: &[Instrument]) -> Result<Export, String> {
    let song = Song::unpack(file)?;
    let shapes: Vec<Shape> = (0..bank.len()).map(|n| Shape::read(file, n)).collect();
    let mut notes = Vec::new();
    let speed = usize::from(song.speed.clamp(1, 31));
    let tempo = song.tempo.clamp(32, 255) as u8;
    let mut odd: BTreeMap<&str, usize> = BTreeMap::new();

    // Patterns in the order they are heard, so that a voice carries over as it should.
    let count = usize::from(*song.order.iter().max().unwrap()) + 1;
    let mut heard = song.order.clone();
    heard.extend((0..count as u8).filter(|p| !song.order.contains(p)));

    // Which notes does each bent sound play, and is a sound also started part way in?
    let mut played = vec![Vec::new(); bank.len()];
    let mut entered = vec![false; bank.len()];
    walk(&song, &heard, |_, _, _, c, v| {
        if (1..OFF).contains(&c.note) && v.sound > 0 {
            let s = usize::from(v.sound) - 1;
            played[s].push(c.note);
            entered[s] |= c.effect == 9 && c.param > 0;
        }
    });
    let second = |period: u16| 3_546_895.0 / f64::from(period);
    let tick = |note: u8| second(PERIODS[usize::from(note) - 1]) / (f64::from(tempo) * 0.4);
    // slots[sound] = for notes up to this one, this slot
    let (mut samples, mut slots, mut whole);
    let mut width = 3;
    loop {
        samples = Vec::new();
        slots = vec![Vec::new(); bank.len()];
        whole = vec![0u8; bank.len()];
        let mut more = Vec::new();
        for (s, (i, shape)) in bank.iter().zip(&shapes).enumerate() {
            let sample = |tick: Option<f64>, shape: Shape, name: String| {
                let (data, looped) = bake(i, shape, tick);
                Sample {
                    name,
                    data,
                    looped,
                    volume: shape.loud.unwrap_or(i.volume),
                    tune: shape.tune,
                }
            };
            let mut used = played[s].clone();
            used.sort_unstable();
            used.dedup();
            if !shape.bends() || used.is_empty() {
                samples.push(sample(None, *shape, i.name.into()));
                slots[s].push((36, s as u8 + 1));
            } else {
                let mut from = 0;
                while from < used.len() {
                    let group = used[from..]
                        .iter()
                        .take_while(|n| **n < used[from] + width)
                        .count();
                    let last = used[from + group - 1];
                    let made = sample(
                        Some(tick((used[from] + last) / 2)),
                        *shape,
                        format!("{} {}", i.name, from + 1),
                    );
                    if from == 0 {
                        samples.push(made);
                        slots[s].push((last, s as u8 + 1));
                    } else {
                        more.push(made);
                        slots[s].push((last, SILENT + more.len() as u8));
                    }
                    from += group;
                }
            }
            if entered[s] && (shape.from > 0 || shape.bends()) {
                let plain = Shape {
                    from: 0,
                    rise: 0,
                    fade: 0,
                    ..*shape
                };
                more.push(sample(None, plain, format!("{} WHOLE", i.name)));
                whole[s] = SILENT + more.len() as u8;
            }
        }
        if more.len() <= 31 - usize::from(SILENT) {
            samples.push(Sample {
                name: String::new(),
                data: vec![0; 2],
                looped: None,
                volume: 0,
                tune: 0,
            });
            samples.extend(more);
            break;
        }
        width += 3;
    }
    for (s, shape) in shapes.iter().enumerate() {
        if shape.bends() && !played[s].is_empty() {
            notes.push(format!(
                "{}: its slow start or fade is written into {} sample(s). Each fits the speed of the song \
                 at its start, and notes up to {} half steps apart share one.",
                bank[s].name,
                slots[s].len(),
                width - 1
            ));
            if entered[s] {
                notes.push(format!(
                    "{}: notes with effect 9 play without their slow start or fade.",
                    bank[s].name
                ));
            }
        }
        if shape.wobble > 0 && !played[s].is_empty() {
            notes.push(format!(
                "{}: its wobble is written as effect 4.",
                bank[s].name
            ));
        }
    }

    // The cells.
    let mut out = vec![[[(0u16, 0u8, 0u8, 0u8); 4]; 64]; count];
    walk(&song, &heard, |p, row, voice, c, v| {
        let (mut fx, mut param) = (c.effect, c.param);
        let shape = v
            .sound
            .checked_sub(1)
            .and_then(|s| shapes.get(usize::from(s)))
            .copied()
            .unwrap_or_default();
        let s = usize::from(v.sound.max(1)) - 1;
        let size = bank.get(s).map_or(0, |i| i.data.len());
        let slides = matches!(fx, 3 | 5);
        let strikes = (1..OFF).contains(&c.note) && !slides;
        // what this machine ignores or does in its own way
        match (fx, param) {
            (7 | 8 | 0xb, _) | (9 | 0xf, 0) => (fx, param) = (0, 0),
            (9, _) if usize::from(param) * 256 >= size => (fx, param) = (0, 0),
            (0xe, _) if !matches!((param >> 4, param & 15), (9 | 0xc, 1..)) => (fx, param) = (0, 0),
            (0xe, 0x90..=0x9f) if !strikes => {
                *odd.entry("repeated strikes (E9) without a note get one more strike")
                    .or_default() += 1;
            }
            (0xc, 65..) => param = 64,
            (0xd, _) => param = 0,
            (0, 1..) => {
                if v.slid && !strikes {
                    *odd.entry("arpeggios (0xy) follow a slide and count from where it ended")
                        .or_default() += 1;
                }
                let top = 36 - v.note.min(36);
                param = (param >> 4).min(top) << 4 | (param & 15).min(top);
            }
            _ => {}
        }
        let mut slot = 0;
        if c.instrument > 0 {
            slot = if strikes && fx == 9 && whole[s] > 0 {
                whole[s]
            } else if strikes || v.slot == 0 {
                let map = &slots[s];
                map.iter()
                    .find(|(to, _)| c.note <= *to)
                    .or(map.last())
                    .unwrap()
                    .1
            } else {
                v.slot
            };
            v.slot = slot;
        } else if strikes && v.sound > 0 && slots[s].len() > 1 {
            *odd.entry(
                "notes without a sound number keep the start and fade of the note before",
            )
            .or_default() += 1;
        }
        let mut period = 0;
        // our slides aim at the last note; ProTracker wants to see it
        let aim = if slides && matches!(c.note, 0 | OFF) {
            v.note
        } else {
            c.note
        };
        if (1..OFF).contains(&aim) {
            // eight eighths are a half step, and a module can say seven
            let up = u8::from(shape.tune == 8 && aim < 36);
            period = PERIODS[usize::from(aim + up) - 1];
        }
        if c.note == OFF {
            if fx == 0 {
                (fx, param) = (0xc, 0);
            } else if fx != 0xc {
                slot = SILENT;
            }
            v.slot = 0;
        } else if v.sounds && shape.wobble > 0 && v.note > 0 {
            if (fx, param) == (0, 0) {
                let swing =
                    (127 * shape.wobble * i32::from(PERIODS[usize::from(v.note) - 1])) >> 16;
                let depth = ((swing + 1) / 2).clamp(1, 15) as u8;
                let quick = ((5 * speed + (speed - 1) / 2) / (speed - 1).max(1)).min(15) as u8;
                (fx, param) = (4, quick << 4 | depth);
            } else {
                *odd.entry("rows have an effect of their own where the wobble should go")
                    .or_default() += 1;
            }
        }
        out[p][row][voice] = (period, slot, fx, param);
    });
    notes.extend(odd.iter().map(|(what, n)| format!("{n} {what}.")));

    // Tempo and speed stand in the first row. A song that changes them later gets a first pattern
    // of its own, so that they are not set back whenever the pattern returns.
    let mut order = song.order.clone();
    let start = usize::from(order[0]);
    let mut wanted = Vec::new();
    if speed != 6 {
        wanted.push(speed as u8);
    }
    if tempo != 125 {
        wanted.push(tempo);
    }
    let changes = out.iter().flatten().flatten().any(|c| c.2 == 0xf);
    let free =
        |cells: &[(u16, u8, u8, u8); 4]| cells.iter().filter(|c| (c.2, c.3) == (0, 0)).count();
    if !wanted.is_empty() {
        let mut first = start;
        if free(&out[start][0]) < wanted.len() {
            // no room: one silent row before the song
            let mut lead = [[(0, 0, 0, 0); 4]; 64];
            lead[0][3] = (0, 0, 0xd, 0);
            first = out.len();
            out.push(lead);
            order.insert(0, first as u8);
            notes.push("One silent row before the song sets its tempo.".into());
        } else if changes && order.iter().filter(|p| usize::from(**p) == start).count() > 1 {
            first = out.len();
            out.push(out[start]);
            order[0] = first as u8;
        }
        let mut cells = out[first][0].iter_mut().filter(|c| (c.2, c.3) == (0, 0));
        for w in wanted {
            let c = cells.next().unwrap();
            (c.2, c.3) = (0xf, w);
        }
    }

    let mut m = vec![0u8; 20];
    for (to, from) in m.iter_mut().zip(song.title.bytes()) {
        *to = from;
    }
    for n in 0..31 {
        let mut head = [0u8; 30];
        head[28..30].copy_from_slice(&1u16.to_be_bytes());
        if let Some(s) = samples.get(n) {
            let word = |v: usize| ((v / 2) as u16).to_be_bytes();
            for (to, from) in head.iter_mut().zip(s.name.bytes().take(22)) {
                *to = from;
            }
            head[22..24].copy_from_slice(&word(s.data.len()));
            head[24] = (if s.tune == 8 { 0 } else { s.tune } & 15) as u8;
            head[25] = s.volume;
            if let Some((at, length)) = s.looped {
                head[26..28].copy_from_slice(&word(at));
                head[28..30].copy_from_slice(&word(length));
            }
            if s.data.len() > 65_534 {
                notes.push(format!(
                    "{}: longer than the oldest ProTrackers can hold.",
                    s.name
                ));
            }
        }
        m.extend(head);
    }
    m.push(order.len() as u8);
    m.push(127);
    order.resize(128, 0);
    m.extend(&order);
    m.extend(b"M.K.");
    for (period, slot, fx, param) in out.iter().flatten().flatten() {
        let [high, low] = period.to_be_bytes();
        m.extend([slot & 0xf0 | high, low, slot << 4 | fx, *param]);
    }
    for s in &samples {
        let mut data: Vec<u8> = s.data.iter().map(|&b| b as u8).collect();
        if s.looped.is_none() {
            // what rests on the first word must rest in silence
            data.iter_mut().take(2).for_each(|b| *b = 0);
        }
        m.extend(data);
    }
    Ok(Export { module: m, notes })
}

/// Every cell of the patterns, where the song first comes by, with what its voice holds once the
/// cell is read.
fn walk(song: &Song, heard: &[u8], mut see: impl FnMut(usize, usize, usize, Cell, &mut Voice)) {
    let mut voices = [Voice::default(); 4];
    for (place, &p) in heard.iter().enumerate() {
        let again = heard[..place].contains(&p);
        let mut left = None; // what a break carries into the next pattern
        for (row, cells) in song.patterns[usize::from(p)].0.iter().enumerate() {
            for (n, (c, v)) in cells.iter().zip(&mut voices).enumerate() {
                if c.instrument > 0 {
                    if v.sound != c.instrument {
                        v.slot = 0;
                    }
                    v.sound = c.instrument;
                }
                match c.note {
                    0 => {}
                    OFF => v.sounds = false,
                    note => (v.note, v.sounds) = (note, true),
                }
                if (1..OFF).contains(&c.note) {
                    v.slid = false;
                }
                v.slid |= matches!(c.effect, 1 | 2 | 3 | 5) && c.param > 0;
                if again {
                    v.slot = 0;
                } else {
                    see(usize::from(p), row, n, *c, v);
                }
            }
            if left.is_none() && cells.iter().any(|c| c.effect == 0xd) {
                left = Some(voices);
            }
        }
        voices = left.unwrap_or(voices);
    }
}

/// A song on a disk image: where it is, its name, and its file.
pub struct Found<'a> {
    pub place: String,
    pub title: String,
    pub file: &'a [u8],
    pub warning: Option<&'static str>,
}

/// The songs one can open on the machine: what is on the shelves, then the two that came with it.
pub fn songs_on(image: &[u8]) -> Result<Vec<Found<'_>>, String> {
    adf::check(image)?;
    let track = |t: usize| &image[t * adf::TRACK..];
    let file = |t: usize| &track(t)[..songs::FILE_BYTES];
    let long = |b: &[u8], at: usize| u32::from_be_bytes(b[at..at + 4].try_into().unwrap());
    // the newer good copy of the list says which copy of each song is the newest
    let list = (0..2)
        .map(|n| &track(build::MEMORY_TRACK + n)[..adf::TRACK])
        .filter(|t| long(t, 8) > 0 && songs::long_sum(t) == 0)
        .max_by_key(|t| long(t, 8));
    let mut found = Vec::new();
    for shelf in 0..build::SAVE_SLOTS {
        let copies = [0, 1].map(|n| file(build::SAVE_TRACK + (shelf * 2 + n) * build::SONG_TRACKS));
        let good = copies.map(|f| Song::unpack(f).ok());
        let newest = usize::from(long(copies[1], 96) > long(copies[0], 96));
        let (mut pick, mut warning) = (newest, None);
        if let Some(list) = list {
            let (flags, named) = (list[34 + shelf], list[38 + shelf * 20] != 0);
            if flags & 0x80 != 0 || !named {
                continue;
            }
            pick = usize::from(flags & 1);
        }
        if good[pick].is_none() {
            pick ^= 1;
            warning = Some("the newest save is damaged, this is the one before it");
        }
        if let Some(song) = &good[pick] {
            found.push(Found {
                place: (shelf + 1).to_string(),
                title: song.title.clone(),
                file: copies[pick],
                warning,
            });
        }
    }
    for t in 0..build::SAVE_TRACK - build::SONG_TRACKS {
        if track(t).starts_with(songs::MAGIC)
            && let Ok(song) = Song::unpack(file(t))
        {
            found.push(Found {
                place: "came with the disk".into(),
                title: song.title,
                file: file(t),
                warning: None,
            });
        }
    }
    Ok(found)
}
