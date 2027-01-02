//! The two songs on the disk, written as rows. Voices 1 and 4 come from the left speaker,
//! 2 and 3 from the right: drums, bass, harmony, tune.
use super::synth::*;

pub const ROWS: usize = 64;
pub const PATTERNS: usize = 26;
pub const FILE_BYTES: usize = 5 * super::adf::TRACK;
pub const OFF: u8 = 37;

#[derive(Clone, Copy, Default, PartialEq, Debug)]
pub struct Cell {
    pub note: u8,
    pub instrument: u8,
    pub effect: u8,
    pub param: u8,
}

#[derive(Clone, PartialEq, Debug)]
pub struct Pattern(pub [[Cell; 4]; ROWS]);

impl Default for Pattern {
    fn default() -> Self {
        Self([[Cell::default(); 4]; ROWS])
    }
}

#[derive(Debug)]
pub struct Song {
    pub title: String,
    pub tempo: u16,
    pub speed: u16,
    pub order: Vec<u8>,
    pub patterns: Vec<Pattern>,
}

/// "A-2" to 1..36. The middle character is - or #.
pub fn note(text: &str) -> Option<u8> {
    let b = text.as_bytes();
    if b.len() != 3 {
        return None;
    }
    let step = match b[0] {
        b'C' => 0,
        b'D' => 2,
        b'E' => 4,
        b'F' => 5,
        b'G' => 7,
        b'A' => 9,
        b'B' => 11,
        _ => return None,
    };
    let sharp = match b[1] {
        b'#' => 1,
        b'-' => 0,
        _ => return None,
    };
    let octave = b[2].checked_sub(b'1').filter(|o| *o < 3)?;
    Some(octave * 12 + step + sharp + 1).filter(|n| *n <= 36)
}

impl Pattern {
    /// Write a voice from text: "row:note" or "row:note.fxx", "row:===" to stop,
    /// "row:.fxx" for an effect alone. Rows count from `bar` times sixteen.
    fn line(&mut self, voice: usize, instrument: u8, bar: usize, text: &str) -> &mut Self {
        for token in text.split_whitespace() {
            let (row, rest) = token.split_once(':').expect("row:note");
            let (name, fx) = rest.split_once('.').unwrap_or((rest, ""));
            let cell = &mut self.0[bar * 16 + row.parse::<usize>().unwrap()][voice];
            if name == "===" {
                cell.note = OFF;
            } else if !name.is_empty() {
                cell.note = note(name).unwrap_or_else(|| panic!("bad note {token}"));
                cell.instrument = instrument;
            }
            if !fx.is_empty() {
                cell.effect = u8::from_str_radix(&fx[..1], 16).unwrap();
                cell.param = u8::from_str_radix(&fx[1..], 16).unwrap();
            }
        }
        self
    }
    fn hit(&mut self, row: usize, instrument: u8, name: &str, volume: u8) {
        let cell = &mut self.0[row][0];
        *cell = Cell {
            note: note(name).unwrap(),
            instrument,
            effect: 0,
            param: 0,
        };
        if volume > 0 {
            cell.effect = 0xc;
            cell.param = volume;
        }
    }
    /// Sixteen steps of drums: K kick, k soft kick, S snare, s ghost, h hat, H open hat, C clap.
    fn drums(&mut self, bar: usize, steps: &str) -> &mut Self {
        for (i, c) in steps.chars().enumerate() {
            let row = bar * 16 + i;
            match c {
                'K' => self.hit(row, KICK, "F-2", 0),
                'k' => self.hit(row, KICK, "F-2", 30),
                'S' => self.hit(row, SNARE, "C-3", 0),
                's' => self.hit(row, SNARE, "D-3", 14),
                'h' => self.hit(row, HAT, "C-3", 0),
                'i' => self.hit(row, HAT, "D-3", 12),
                'H' => self.hit(row, OPEN, "C-3", 0),
                'C' => self.hit(row, CLAP, "C-3", 0),
                't' => self.hit(row, KICK, "D-3", 44),
                _ => {}
            }
        }
        self
    }
    /// Repeat a voice later and quieter wherever it is resting.
    fn echo(&mut self, voice: usize, delay: usize, volume: u8) -> &mut Self {
        let source: Vec<Cell> = self.0.iter().map(|r| r[voice]).collect();
        for row in delay..ROWS {
            let from = source[row - delay];
            if from.note != 0 && from.note != OFF && source[row] == Cell::default() {
                // Leave room: an echo may not step on a note that follows at once.
                self.0[row][voice] = Cell {
                    effect: 0xc,
                    param: volume,
                    ..from
                };
            }
        }
        self
    }
    fn copy_voice(&mut self, from: &Pattern, voice: usize) -> &mut Self {
        for row in 0..ROWS {
            self.0[row][voice] = from.0[row][voice];
        }
        self
    }
}

const GROOVE: [&str; 4] = [
    "K.h.S.hkh.K.S.H.",
    "K.h.S.h.hkK.S.hs",
    "K.h.S.hkh.K.S.H.",
    "K.h.S.h.KkhsS.Hs",
];

fn bassline(p: &mut Pattern, bar: usize, text: &str) {
    p.line(1, BASS, bar, text);
}

/// A late, warm one in A minor: the last ride of the evening.
pub fn last_tram() -> Song {
    // Harmony: Am7, F major 7, C major 7, E minor 7.
    let pads = |p: &mut Pattern| {
        p.line(2, MINOR, 0, "0:A-1")
            .line(2, MAJOR, 1, "0:F-1")
            .line(2, MAJOR, 2, "0:C-2")
            .line(2, MINOR, 3, "0:E-1");
    };
    let stabs = |p: &mut Pattern| {
        p.line(2, STAB_MINOR, 0, "0:A-1 3:A-1.C18 6:A-1 10:A-1.C1C 13:A-1")
            .line(2, MAJOR, 1, "0:F-1 5:.A06 6:F-1 11:.A06 13:F-1.C20 15:.A08")
            .line(2, MAJOR, 2, "0:C-2 5:.A06 6:C-2 11:.A06 13:C-2.C20 15:.A08")
            .line(2, STAB_MINOR, 3, "0:E-2 3:E-2.C18 6:E-2 10:E-2.C1C 13:E-2");
    };
    let walk = |p: &mut Pattern| {
        bassline(
            p,
            0,
            "0:A-1 3:A-1.C20 6:A-2 7:=== 10:A-1 11:=== 12:G-1 14:A-1",
        );
        bassline(
            p,
            1,
            "0:F-1 3:F-1.C20 6:F-2 7:=== 10:F-1 11:=== 12:G-1 14:A-1",
        );
        bassline(p, 2, "0:C-2 3:C-2.C20 6:C-2 7:=== 10:G-1 12:C-2 14:D-2");
        bassline(
            p,
            3,
            "0:E-1 3:E-1.C20 6:E-2 7:=== 10:E-1 11:=== 12:G-1 14:G#1",
        );
    };
    let tune = |p: &mut Pattern| {
        p.line(3, KEYS, 0, "0:E-3 3:D-3 6:C-3 8:A-2 14:G-2")
            .line(3, KEYS, 1, "0:A-2 6:C-3 8:D-3 12:C-3")
            .line(3, KEYS, 2, "0:E-3 3:G-3 6:E-3 8:D-3 14:C-3")
            .line(3, KEYS, 3, "0:B-2 4:D-3 8:B-2 12:.A01 14:G-2");
    };

    let mut intro = Pattern::default();
    pads(&mut intro);
    intro
        .drums(0, "h...i...h...i...")
        .drums(1, "h...i...h...i.i.")
        .drums(2, "h...i.i.h...i...")
        .drums(3, "h...i.i.h.i.iSss")
        .line(3, BELL, 0, "0:E-3.C18 6:A-2.C14 12:B-2.C10")
        .line(3, BELL, 1, "0:C-3.C18 6:A-2.C14")
        .line(3, BELL, 2, "0:G-3.C18 6:E-3.C14 12:D-3.C10")
        .line(3, BELL, 3, "0:B-2.C18 6:G-2.C14 12:D-3.C12");

    let mut ride = Pattern::default();
    pads(&mut ride);
    walk(&mut ride);
    for (bar, steps) in GROOVE.iter().enumerate() {
        ride.drums(bar, steps);
    }
    ride.line(3, PLUCK, 0, "2:E-2.C18 5:A-2.C14 8:C-3.C18 11:E-3.C14")
        .line(3, PLUCK, 1, "2:C-2.C18 5:F-2.C14 8:A-2.C18 11:C-3.C14")
        .line(3, PLUCK, 2, "2:G-2.C18 5:C-3.C14 8:E-3.C18 11:G-3.C14")
        .line(3, PLUCK, 3, "2:E-2.C18 5:G-2.C14 8:B-2.C18 11:D-3.C14");

    let mut verse = Pattern::default();
    pads(&mut verse);
    walk(&mut verse);
    for (bar, steps) in GROOVE.iter().enumerate() {
        verse.drums(bar, steps);
    }
    tune(&mut verse);
    verse.echo(3, 2, 10);

    // The tune answers itself a little higher, over stabs.
    let mut reply = Pattern::default();
    stabs(&mut reply);
    walk(&mut reply);
    for (bar, steps) in GROOVE.iter().enumerate() {
        reply.drums(bar, steps);
    }
    reply
        .line(3, KEYS, 0, "0:E-3 3:G-3 6:A-3 8:G-3 11:E-3 14:D-3")
        .line(3, KEYS, 1, "0:C-3 6:A-2 8:C-3 11:D-3 14:E-3")
        .line(3, KEYS, 2, "0:G-3 3:E-3 6:D-3 8:E-3 14:G-3")
        .line(3, KEYS, 3, "0:B-3 3:A-3 6:G-3 8:E-3 12:D-3 14:B-2")
        .echo(3, 1, 8);

    // Lift: D minor, E minor, F major, E minor.
    let mut lift = Pattern::default();
    lift.line(2, MINOR, 0, "0:D-2")
        .line(2, MINOR, 1, "0:E-2")
        .line(2, MAJOR, 2, "0:F-1")
        .line(2, MINOR, 3, "0:E-2");
    bassline(
        &mut lift,
        0,
        "0:D-2 2:D-2.C20 4:D-2 6:A-1 8:D-2 10:D-2.C20 12:F-2 14:D-2",
    );
    bassline(
        &mut lift,
        1,
        "0:E-2 2:E-2.C20 4:E-2 6:B-1 8:E-2 10:E-2.C20 12:G-2 14:E-2",
    );
    bassline(
        &mut lift,
        2,
        "0:F-2 2:F-2.C20 4:F-2 6:C-2 8:F-2 10:F-2.C20 12:A-2 14:F-2",
    );
    bassline(
        &mut lift,
        3,
        "0:E-2 2:E-2.C20 4:E-2 6:B-1 8:G#1 10:G#1.C20 12:B-1 14:G#1",
    );
    lift.drums(0, "K.h.C.h.K.h.C.H.")
        .drums(1, "K.h.C.h.K.k.C.H.")
        .drums(2, "K.h.C.h.K.h.C.H.")
        .drums(3, "K.h.C.h.K.S.SsSS")
        .line(3, STRINGS, 0, "0:F-2 8:A-2 12:D-3.308")
        .line(3, STRINGS, 1, "0:G-2 8:B-2 12:E-3.308")
        .line(3, STRINGS, 2, "0:A-2 8:C-3 12:F-3.308")
        .line(3, STRINGS, 3, "0:E-3 4:.446 8:.446 12:D-3");

    let mut still = Pattern::default();
    pads(&mut still);
    still
        .line(1, BASS, 0, "0:A-1 8:.A02")
        .line(1, BASS, 1, "0:F-1 8:.A02")
        .line(1, BASS, 2, "0:C-2 8:.A02")
        .line(1, BASS, 3, "0:E-1 8:.A02")
        .drums(0, "k.......i...i...")
        .drums(1, "k.......i...i.i.")
        .drums(2, "k.......i...i...")
        .drums(3, "k.......s.s.ssSS")
        .line(3, BELL, 0, "0:A-3 4:E-3.C1C 8:C-3.C18 12:E-3.C14")
        .line(3, BELL, 1, "0:A-3 4:F-3.C1C 8:C-3.C18 12:F-3.C14")
        .line(3, BELL, 2, "0:G-3 4:E-3.C1C 8:C-3.C18 12:E-3.C14")
        .line(3, SWELL, 3, "0:C-2");

    let mut full = Pattern::default();
    stabs(&mut full);
    walk(&mut full);
    full.drums(0, "K.hhS.hkh.K.S.Hh")
        .drums(1, "K.hhS.h.hkK.S.hs")
        .drums(2, "K.hhS.hkh.K.S.Hh")
        .drums(3, "K.hhS.h.KkhsSsSS")
        .line(3, LEAD, 0, "0:E-3 3:D-3 6:C-3 8:A-2 12:.446 14:G-2")
        .line(3, LEAD, 1, "0:A-2 4:.446 6:C-3 8:D-3 12:C-3")
        .line(3, LEAD, 2, "0:E-3 3:G-3 6:E-3 8:D-3 12:.446 14:C-3")
        .line(3, LEAD, 3, "0:B-2 4:D-3 8:E-3.306 12:.446 14:G-3");

    let mut high = full.clone();
    for row in &mut high.0 {
        row[3] = Cell::default();
    }
    high.line(3, LEAD, 0, "0:A-3 4:.446 6:G-3 8:E-3 11:G-3 14:E-3")
        .line(3, LEAD, 1, "0:C-3 3:D-3 6:E-3 8:A-3 12:.446 14:G-3")
        .line(3, LEAD, 2, "0:G-3 4:.446 6:E-3 8:D-3 11:E-3 14:G-3")
        .line(3, LEAD, 3, "0:B-3 4:.446 8:A-3 10:G-3 12:E-3 14:D-3");

    let mut home = Pattern::default();
    pads(&mut home);
    home.line(1, BASS, 0, "0:A-1 6:A-1.C18")
        .line(1, BASS, 1, "0:F-1 6:F-1.C18")
        .line(1, BASS, 2, "0:C-2 6:C-2.C18")
        .line(1, BASS, 3, "0:E-1 8:A-1 12:.A02")
        .drums(0, "K...i...k...i...")
        .drums(1, "K...i...k...i...")
        .drums(2, "K...i...k...i...")
        .drums(3, "K.......K.......")
        .line(3, KEYS, 0, "0:E-3 6:C-3 8:A-2")
        .line(3, KEYS, 1, "0:A-2 6:C-3 8:D-3")
        .line(3, KEYS, 2, "0:E-3 8:D-3 14:C-3")
        .line(3, KEYS, 3, "0:B-2 8:A-2")
        .echo(3, 3, 8);
    home.line(2, MINOR, 3, "8:A-1 11:.A01 12:.A01 13:.A02 14:.A02 15:.A03");

    Song {
        title: "LAST TRAM HOME".into(),
        tempo: 104,
        speed: 6,
        order: vec![0, 1, 2, 3, 4, 2, 3, 5, 6, 7, 4, 6, 7, 8],
        patterns: vec![intro, ride, verse, reply, lift, still, full, high, home],
    }
}

/// A brighter, faster one in D minor: crossing the strait with the windows down.
pub fn salt_and_neon() -> Song {
    // Harmony: Dm7, B flat major 7, F major 7, Am7.
    let pads = |p: &mut Pattern| {
        p.line(2, MINOR, 0, "0:D-2 4:.A01 8:D-2.C1C 12:D-2")
            .line(2, MAJOR, 1, "0:A#1 4:.A01 8:A#1.C1C 12:A#1")
            .line(2, MAJOR, 2, "0:F-1 4:.A01 8:F-1.C1C 12:F-1")
            .line(2, MINOR, 3, "0:A-1 4:.A01 8:A-1.C1C 12:A-1");
    };
    let engine = |p: &mut Pattern| {
        for (bar, (low, high)) in [
            ("D-1", "D-2"),
            ("A#1", "A#1"),
            ("F-1", "F-2"),
            ("A-1", "A-2"),
        ]
        .iter()
        .enumerate()
        {
            let text = format!(
                "0:{low} 2:{high}.C28 3:{low}.C20 4:{low} 6:{high}.C28 7:{low}.C20 \
                 8:{low} 10:{high}.C28 11:{low}.C20 12:{low} 14:{high}.C30 15:{high}.C20"
            );
            bassline(p, bar, &text);
        }
    };
    let beat = |p: &mut Pattern| {
        p.drums(0, "K.H.C.H.K.H.C.Hh")
            .drums(1, "K.H.C.H.KkH.C.Hh")
            .drums(2, "K.H.C.H.K.H.C.Hh")
            .drums(3, "K.H.C.H.KkH.CsCC");
    };
    let arps = |p: &mut Pattern, volume: u8| {
        let chords = [
            ["D-2", "A-2", "D-3", "F-3"],
            ["D-2", "F-2", "A#2", "D-3"],
            ["F-2", "A-2", "C-3", "F-3"],
            ["E-2", "A-2", "C-3", "E-3"],
        ];
        for (bar, notes) in chords.iter().enumerate() {
            let shape = [0, 1, 2, 3, 2, 1, 3, 2];
            for (i, n) in shape.iter().enumerate() {
                let v = if i % 4 == 0 { volume } else { volume * 2 / 3 };
                p.line(3, PLUCK, bar, &format!("{}:{}.C{v:02X}", i * 2, notes[*n]));
            }
        }
    };

    let mut shore = Pattern::default();
    arps(&mut shore, 36);
    shore
        .line(2, MINOR, 0, "0:D-2")
        .line(2, MAJOR, 1, "0:A#1")
        .line(2, MAJOR, 2, "0:F-1")
        .line(2, MINOR, 3, "0:A-1")
        .drums(0, "k.......k.......")
        .drums(1, "k.......k.......")
        .drums(2, "k...i...k...i...")
        .drums(3, "k...i...k.ssSsSS");

    let mut drive = Pattern::default();
    arps(&mut drive, 34);
    engine(&mut drive);
    pads(&mut drive);
    beat(&mut drive);

    let mut sign = Pattern::default();
    engine(&mut sign);
    pads(&mut sign);
    beat(&mut sign);
    sign.line(3, LEAD, 0, "0:D-3 3:F-3 6:A-3 10:G-3 12:F-3 14:G-3")
        .line(3, LEAD, 1, "0:F-3 3:D-3 6:A#2 10:C-3 12:D-3")
        .line(3, LEAD, 2, "0:C-3 3:F-3 6:A-3 10:G-3 12:F-3 14:E-3")
        .line(3, LEAD, 3, "0:E-3 4:.446 6:C-3 8:A-2 12:C-3 14:E-3");

    let mut glow = Pattern::default();
    engine(&mut glow);
    pads(&mut glow);
    beat(&mut glow);
    glow.line(3, LEAD, 0, "0:A-3 4:.446 6:F-3 8:D-3 11:F-3 14:A-3")
        .line(3, LEAD, 1, "0:A#3 4:.446 6:A-3 8:F-3 11:D-3 14:F-3")
        .line(3, LEAD, 2, "0:A-3 4:.446 6:G-3 8:F-3 11:C-3 14:F-3")
        .line(3, LEAD, 3, "0:E-3 3:G-3 6:E-3 8:C-3 11:E-3 14:C-3");

    // Open water: no drums to lean on, strings over a walking bass.
    let mut open = Pattern::default();
    open.line(2, MAJOR, 0, "0:A#1")
        .line(2, MAJOR, 1, "0:F-1")
        .line(2, MINOR, 2, "0:G-1")
        .line(2, MINOR, 3, "0:A-1");
    bassline(&mut open, 0, "0:A#1 4:A#1.C20 8:D-2 12:F-2");
    bassline(&mut open, 1, "0:F-1 4:F-1.C20 8:A-1 12:C-2");
    bassline(&mut open, 2, "0:G-1 4:G-1.C20 8:A#1 12:D-2");
    bassline(&mut open, 3, "0:A-1 4:A-1.C20 8:C-2 12:E-2");
    open.drums(0, "k...i...k...i...")
        .drums(1, "k...i...k...i.i.")
        .drums(2, "k...i...k...i...")
        .drums(3, "k...i...KsKsSSSS")
        .line(3, STRINGS, 0, "0:D-3 8:F-3 12:.446")
        .line(3, STRINGS, 1, "0:C-3 8:A-2 12:.446")
        .line(3, STRINGS, 2, "0:D-3 8:A#2 12:.446")
        .line(3, STRINGS, 3, "0:C-3 6:D-3 8:E-3 12:.446");

    let mut neon = Pattern::default();
    engine(&mut neon);
    pads(&mut neon);
    neon.drums(0, "K.HhC.HhKkHhC.HK")
        .drums(1, "K.HhC.HhKkHhC.HK")
        .drums(2, "K.HhC.HhKkHhC.HK")
        .drums(3, "K.HhC.HhKkCsCCCC")
        .line(
            3,
            LEAD,
            0,
            "0:D-3.037 2:D-3.037 3:F-3 6:A-3 8:D-3.037 10:G-3 12:F-3 14:A-3",
        )
        .line(
            3,
            LEAD,
            1,
            "0:D-3.038 2:D-3.038 3:F-3 6:A#3 8:D-3.038 10:A-3 12:F-3 14:D-3",
        )
        .line(
            3,
            LEAD,
            2,
            "0:F-3.047 2:F-3.047 3:A-3 6:G-3 8:C-3.059 10:F-3 12:G-3 14:A-3",
        )
        .line(3, LEAD, 3, "0:E-3 3:G-3 6:A-3 8:.446 10:G-3 12:E-3 14:C-3");

    let mut quay = Pattern::default();
    arps(&mut quay, 30);
    quay.line(2, MINOR, 0, "0:D-2")
        .line(2, MAJOR, 1, "0:A#1")
        .line(2, MAJOR, 2, "0:F-1")
        .line(2, MINOR, 3, "0:D-2 8:.A01 10:.A01 12:.A02 14:.A03")
        .line(1, BASS, 0, "0:D-1 8:D-1.C20")
        .line(1, BASS, 1, "0:A#1 8:A#1.C20")
        .line(1, BASS, 2, "0:F-1 8:F-1.C20")
        .line(1, BASS, 3, "0:D-1 8:.A02")
        .drums(0, "K...i...k...i...")
        .drums(1, "K...i...k...i...")
        .drums(2, "K...i...k...i...")
        .drums(3, "K...............");
    for row in &mut quay.0[48..] {
        row[3] = Cell::default();
    }
    quay.line(3, BELL, 3, "0:D-3 6:A-2.C18 12:D-2.C10");

    let mut cross = drive.clone();
    cross.copy_voice(&sign, 3);
    cross.echo(3, 2, 9);
    Song {
        title: "SALT AND NEON".into(),
        tempo: 124,
        speed: 6,
        order: vec![0, 1, 2, 3, 7, 4, 1, 3, 5, 4, 5, 3, 5, 6],
        patterns: vec![shore, drive, sign, glow, open, neon, quay, cross],
    }
}

pub const MAGIC: &[u8; 4] = b"PBS1";

impl Song {
    /// The on-disk form: 128 bytes of header, 128 of order, patterns from byte 1024.
    /// The longword at 4 makes the whole file sum to zero.
    pub fn pack(&self) -> Vec<u8> {
        assert!(self.patterns.len() <= PATTERNS && self.order.len() <= 64);
        let mut out = vec![0u8; FILE_BYTES];
        out[..4].copy_from_slice(MAGIC);
        out[12..14].copy_from_slice(&self.tempo.to_be_bytes());
        out[14..16].copy_from_slice(&self.speed.to_be_bytes());
        out[16..18].copy_from_slice(&(self.order.len() as u16).to_be_bytes());
        out[18..20].copy_from_slice(&(self.patterns.len() as u16).to_be_bytes());
        out[20..40].fill(b' ');
        out[20..20 + self.title.len()].copy_from_slice(self.title.as_bytes());
        // A number that stays with the song, so a shelf can tell it from others of its name.
        let id = self
            .title
            .bytes()
            .fold(0x5042u32, |n, b| n.wrapping_mul(31).wrapping_add(b.into()));
        out[88..92].copy_from_slice(&id.to_be_bytes());
        out[128..128 + self.order.len()].copy_from_slice(&self.order);
        let mut at = 1024;
        for p in &self.patterns {
            for c in p.0.iter().flatten() {
                out[at..at + 4].copy_from_slice(&[c.note, c.instrument, c.effect, c.param]);
                at += 4;
            }
        }
        let sum = 0u32.wrapping_sub(long_sum(&out));
        out[4..8].copy_from_slice(&sum.to_be_bytes());
        out
    }

    pub fn unpack(file: &[u8]) -> Result<Self, String> {
        if file.len() != FILE_BYTES || &file[..4] != MAGIC {
            return Err("not a Pattern B song".into());
        }
        if long_sum(file) != 0 {
            return Err("song checksum is wrong".into());
        }
        let word = |at: usize| u16::from_be_bytes([file[at], file[at + 1]]);
        let (length, count) = (usize::from(word(16)), usize::from(word(18)));
        if !(1..=64).contains(&length) || !(1..=PATTERNS).contains(&count) {
            return Err("song length or pattern count is out of range".into());
        }
        let order = file[128..128 + length].to_vec();
        if order.iter().any(|&p| usize::from(p) >= count) {
            return Err("the order names a pattern that is not there".into());
        }
        let patterns: Vec<Pattern> = (0..count)
            .map(|p| cells(&file[1024 + p * 1024..1024 + (p + 1) * 1024]))
            .collect();
        for c in patterns.iter().flat_map(|p| p.0.iter().flatten()) {
            if c.note > OFF || c.instrument > 15 || c.effect > 15 {
                return Err(format!("cell out of range: {c:?}"));
            }
        }
        Ok(Self {
            title: String::from_utf8_lossy(&file[20..40]).trim_end().into(),
            tempo: word(12),
            speed: word(14),
            order,
            patterns,
        })
    }

    /// A four-channel M.K. module other trackers can open.
    pub fn module(&self, bank: &[Instrument]) -> Vec<u8> {
        let mut out = vec![0u8; 20];
        out[..self.title.len().min(20)]
            .copy_from_slice(&self.title.as_bytes()[..self.title.len().min(20)]);
        for slot in 0..31 {
            let mut head = [0u8; 30];
            if let Some(i) = bank.get(slot) {
                head[..i.name.len()].copy_from_slice(i.name.as_bytes());
                head[22..24].copy_from_slice(&((i.data.len() / 2) as u16).to_be_bytes());
                head[25] = i.volume;
                let (at, length) = i.looped.unwrap_or((0, 2));
                head[26..28].copy_from_slice(&((at / 2) as u16).to_be_bytes());
                head[28..30].copy_from_slice(&((length / 2) as u16).to_be_bytes());
            }
            out.extend(head);
        }
        out.push(self.order.len() as u8);
        out.push(127);
        let mut order = self.order.clone();
        order.resize(128, 0);
        out.extend(&order);
        out.extend(b"M.K.");
        let used = usize::from(*self.order.iter().max().unwrap_or(&0)) + 1;
        for (p, pattern) in self.patterns[..used].iter().enumerate() {
            for (row, cells) in pattern.0.iter().enumerate() {
                for (voice, c) in cells.iter().enumerate() {
                    let period = match c.note {
                        1..=36 => PERIODS[usize::from(c.note) - 1],
                        _ => 0,
                    };
                    let (mut fx, mut param) = (c.effect, c.param);
                    if c.note == OFF {
                        (fx, param) = (0xc, 0);
                    }
                    // Modules keep the tempo in the first row, not in a header.
                    if p == usize::from(self.order[0]) && row == 0 && voice == 1 && fx == 0 {
                        (fx, param) = (0xf, self.tempo as u8);
                    }
                    let i = c.instrument;
                    out.extend([
                        i & 0xf0 | (period >> 8) as u8,
                        period as u8,
                        i << 4 | fx,
                        param,
                    ]);
                }
            }
        }
        for i in bank {
            out.extend(i.data[..i.data.len() & !1].iter().map(|&b| b as u8));
        }
        out
    }
}

pub fn cells(bytes: &[u8]) -> Pattern {
    let mut p = Pattern::default();
    for (i, c) in bytes.as_chunks::<4>().0.iter().take(256).enumerate() {
        p.0[i / 4][i % 4] = Cell {
            note: c[0],
            instrument: c[1],
            effect: c[2],
            param: c[3],
        };
    }
    p
}

pub fn long_sum(bytes: &[u8]) -> u32 {
    bytes
        .as_chunks::<4>()
        .0
        .iter()
        .fold(0, |sum, w| sum.wrapping_add(u32::from_be_bytes(*w)))
}
