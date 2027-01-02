//! Stages of `patternb verify` for what a hand does at the desk: notes, blocks, arranging,
//! the keeper's memory and variety, names on shelves. The words on the screen are read back
//! from the picture, because a refusal that says nothing is a fault too.
use super::check::*;
use super::songs::{self, Cell, OFF, Pattern, ROWS};
use super::{adf, build, font};
use crate::retro::key;
use std::path::Path;

pub(super) const CTRL: u32 = key::LCTRL;
const MESSAGE: usize = 147;

pub(super) fn letter(c: char) -> u32 {
    u32::from(c)
}

impl Desk {
    /// Cold boot to a desk at rest.
    pub(super) fn start(name: &'static str) -> Step<Self> {
        let path = shipped(name)?;
        Self::start_on(name, &path)
    }
    pub(super) fn start_on(name: &'static str, disk: &Path) -> Step<Self> {
        let mut d = Self::boot(name, disk, Power::Bench, &[])?;
        d.title()?;
        d.desk()?;
        d.stop()?;
        Ok(d)
    }
    /// A line of the picture as text, by matching every cell with the typeface.
    pub(super) fn line(&self, plane: &str, y: usize, from: usize, to: usize) -> String {
        let face = font::hires();
        let bits = self.bytes(plane, y * 80, 640);
        (from..to)
            .map(|x| {
                let cell: Vec<u8> = (0..7).map(|l| bits[l * 80 + x]).collect();
                face.chunks(8)
                    .position(|g| g[..7] == cell[..])
                    .map_or('~', |n| char::from(font::FIRST + n as u8))
            })
            .collect::<String>()
            .trim()
            .into()
    }
    pub(super) fn message(&self) -> String {
        self.line("ui_text", MESSAGE, 3, 80)
    }
    pub(super) fn panel_line(&self, row: usize) -> String {
        self.line("ui_mark", 14 + row * 8, 54, 80)
    }
    /// Large changes take a few frames before the words appear.
    pub(super) fn says(&mut self, words: &str) -> Step {
        for _ in 0..15 {
            if self.message().contains(words) {
                return Ok(());
            }
            self.m.run(1);
        }
        let seen = self.message();
        ensure(
            seen.contains(words),
            format!("the screen says \"{seen}\", not \"{words}\""),
        )
    }
    pub(super) fn ctrl(&mut self, c: char) {
        self.m.chord(CTRL, letter(c));
    }
    pub(super) fn letters(&mut self, text: &str) {
        for c in text.chars() {
            self.m.tap(letter(c));
        }
    }
    pub(super) fn press(&mut self, code: u32, times: usize) {
        for _ in 0..times {
            self.m.tap(code);
        }
    }
    pub(super) fn blank(&mut self) -> Step {
        self.open(4)?;
        self.m.tap(key::ESCAPE);
        ensure(
            self.byte("panel_focus") == 0,
            "ESC left the panel in charge",
        )
    }
    /// The pattern under the cursor.
    pub(super) fn here(&self) -> Pattern {
        self.pattern(usize::from(self.byte("play_pattern")))
    }
    /// Everything of the song that undo promises to bring back.
    pub(super) fn kept(&self) -> Vec<u8> {
        self.song()[12..1024 + songs::PATTERNS * 1024].to_vec()
    }
    pub(super) fn song_row(&mut self, row: u16) -> Step {
        self.panel(5);
        self.row(row)
    }
    pub(super) fn title_text(&self) -> String {
        String::from_utf8_lossy(&self.bytes("song_header", 20, 20))
            .trim_end()
            .into()
    }
    pub(super) fn rename(&mut self, name: &str) -> Step {
        self.song_row(10)?;
        self.m.tap(key::RETURN);
        self.letters(&name.to_lowercase());
        self.m.tap(key::RETURN);
        ensure(
            self.title_text() == name,
            format!("the name became {}", self.title_text()),
        )
    }
    pub(super) fn ask(&mut self) -> Step {
        self.panel(3);
        self.row(8)?;
        self.m.tap(key::RETURN);
        self.finish_draft()?;
        self.m.run(8); // the panel and the words follow the state within a few frames
        Ok(())
    }
    pub(super) fn brief(&mut self, brief: u8) -> Step {
        self.panel(3);
        self.row(5)?;
        for _ in 0..5 {
            if self.byte("keeper_context") == brief {
                return Ok(());
            }
            self.m.tap(key::RIGHT);
        }
        ensure(
            self.byte("keeper_context") == brief,
            "the brief does not change",
        )
    }
}

pub(super) fn note(name: &str) -> u8 {
    songs::note(name).expect("a note")
}

/// A song is never replaced by another one on a single press, whatever they are called.
pub(super) fn names() -> Step {
    let path = shipped("names")?;
    let mut d = Desk::start_on("names", &path)?;
    let disk = || std::fs::read(&path).map_err(|e| Fault::Fail(e.to_string()));
    d.blank()?;
    let first = d.title_text();
    d.letters("qwerty");
    d.rename("SAME")?;
    d.save(0)?;
    d.says("SAVED, READ BACK AND CHECKED")?;
    let (before, serial) = (disk()?, d.long("memory_serial"));

    d.blank()?;
    let second = d.title_text();
    ensure(
        first != second && first.contains(' ') && second.contains(' '),
        format!("two new songs are called {first} and {second}"),
    )?;
    d.letters("zx");
    d.rename("SAME")?;
    d.panel(6);
    d.row(10)?;
    d.m.tap(key::RETURN);
    d.m.run(200);
    ensure(
        d.long("memory_serial") == serial && disk()? == before,
        "a different song of the same name was replaced on one press",
    )?;
    d.says("ANOTHER SONG LIVES ON THAT SHELF")?;
    d.picture("question")?;
    d.m.tap(key::DOWN);
    d.m.tap(key::UP);
    d.m.tap(key::RETURN);
    d.m.run(100);
    ensure(disk()? == before, "moving away did not withdraw the yes")?;
    d.say("a different song of the same name is not replaced without a second RETURN");

    // on a shelf of its own it is at home, and saves there without a question
    d.save(1)?;
    d.m.tap(key::ESCAPE);
    d.letters("c");
    let serial = d.long("memory_serial");
    d.ctrl('s');
    d.until("the quick save", 1500, |d| {
        d.long("memory_serial") == serial + 1 && d.byte("drive_running") == 0
    })?;
    ensure(d.byte("unsaved") == 0, "CTRL S left work unsaved")?;
    let mine = d.song();

    // the first song comes back, is changed, and goes home without a question
    d.open(5)?;
    d.m.tap(key::ESCAPE);
    d.letters("u");
    d.save(0)?;
    // but what is on shelf 2 is not its past
    let serial = d.long("memory_serial");
    d.panel(6);
    d.row(11)?;
    d.m.tap(key::RETURN);
    d.m.run(200);
    ensure(d.long("memory_serial") == serial, "shelf 2 was replaced")?;
    d.open(6)?;
    ensure(
        d.song()[1024..] == mine[1024..],
        "shelf 2 came back changed",
    )?;

    // an older state of one song, over a newer one
    d.m.tap(key::ESCAPE);
    d.save(2)?;
    d.m.tap(key::ESCAPE);
    d.letters("b");
    d.save(2)?;
    d.open(6)?;
    let serial = d.long("memory_serial");
    d.row(12)?;
    d.m.tap(key::RETURN);
    d.m.run(200);
    ensure(
        d.long("memory_serial") == serial,
        "an older version replaced a newer one on one press",
    )?;
    d.says("ANOTHER VERSION OF THIS SONG")?;
    d.say("CTRL S goes home at once; another version of the same song asks first");

    // first save of a new song: CTRL S, RETURN
    d.blank()?;
    d.letters("q");
    d.ctrl('s');
    ensure(
        d.byte("panel_focus") != 0 && d.word("panel_row") == 13,
        "CTRL S did not offer the empty shelf",
    )?;
    let serial = d.long("memory_serial");
    d.m.tap(key::RETURN);
    d.until("the first save", 1500, |d| {
        d.long("memory_serial") == serial + 1 && d.byte("drive_running") == 0
    })?;
    d.say("a new song is saved with CTRL S and RETURN");

    // no name is not a name
    d.song_row(10)?;
    d.m.tap(key::RETURN);
    let old = d.title_text();
    d.press(key::SPACE, 3);
    d.m.tap(key::RETURN);
    ensure(d.byte("renaming") != 0, "a name of spaces was taken")?;
    d.says("A SONG NEEDS A NAME")?;
    d.m.tap(key::ESCAPE);
    ensure(d.title_text() == old, "the old name is gone")?;
    d.say("an empty name is refused and the old one stays");

    // the shelf on screen tells the truth after a save that failed at the last step
    let shelf = d.bytes("memory_shelves", 0, 80);
    d.rename("NEVER")?;
    let (at, code) = (d.at("write_memory"), d.bytes("write_memory", 0, 4));
    d.m.poke(at, &[0x70, 1, 0x4e, 0x75]); // moveq #1,d0; rts
    d.ctrl('s');
    d.m.run(20);
    d.until("the failed save", 1500, |d| d.byte("drive_running") == 0)?;
    d.m.run(5);
    d.says("THE DISK WOULD NOT TAKE IT")?;
    ensure(
        d.bytes("memory_shelves", 0, 80) == shelf,
        "a failed save left its name on the shelf",
    )?;
    d.m.poke(at, &code);
    d.say("a save that fails at the end leaves the shelf as the disk has it");
    Ok(())
}

/// A disk written by the first version: no song numbers, and likings learned the wrong way.
pub(super) fn old_disk() -> Step {
    let path = shipped("old-disk")?;
    let mut image = std::fs::read(&path).map_err(|e| Fault::Fail(e.to_string()))?;
    let mut song = songs::salt_and_neon().pack();
    let seal = |data: &mut [u8]| {
        data[4..8].fill(0);
        let sum = 0u32.wrapping_sub(songs::long_sum(data));
        data[4..8].copy_from_slice(&sum.to_be_bytes());
    };
    song[88..96].fill(0);
    song[20..30].copy_from_slice(b"FROM 2026 ");
    seal(&mut song);
    let at = build::SAVE_TRACK * adf::TRACK;
    image[at..at + song.len()].copy_from_slice(&song);
    let mut memory = vec![0u8; adf::TRACK];
    memory[..4].copy_from_slice(b"PBM1");
    memory[11] = 3; // serial
    memory[13] = 7; // nights
    memory[18..34].fill(0xfc); // every tool liked -4
    memory[38..58].copy_from_slice(&song[20..40]);
    seal(&mut memory);
    let at = build::MEMORY_TRACK * adf::TRACK;
    image[at..at + adf::TRACK].copy_from_slice(&memory);
    std::fs::write(&path, image).map_err(|e| Fault::Fail(e.to_string()))?;

    let mut d = Desk::start_on("old-disk", &path)?;
    ensure(d.word("memory_nights") == 8, "the nights were not read")?;
    ensure(
        d.tastes().iter().all(|&b| b == 0),
        "old likings still count",
    )?;
    d.open(5)?;
    ensure(
        d.song()[1024..] == song[1024..] && d.long_at("song_header", 88) != 0,
        "the old song did not open, or got no number",
    )?;
    d.save(0)?;
    ensure(d.byte("sure_of") == 0, "going home raised a question")?;
    d.open(2)?;
    let serial = d.long("memory_serial");
    d.row(10)?;
    d.m.tap(key::RETURN);
    d.m.run(100);
    ensure(
        d.long("memory_serial") == serial,
        "the old song was replaced",
    )?;
    d.say("a disk of the first version opens, keeps its shelves, and its songs get numbers");
    Ok(())
}

/// Notes at the top of the scale, the end of a pattern, and keys that cannot do anything.
pub(super) fn edges() -> Step {
    let mut d = Desk::start("edges")?;
    d.blank()?;
    // the first octave: every key of both rows has its own note
    d.letters("qwertyuiop");
    let want = [
        "C-2", "D-2", "E-2", "F-2", "G-2", "A-2", "B-2", "C-3", "D-3", "E-3",
    ];
    for (row, name) in want.iter().enumerate() {
        let got = d.here().0[row][3].note;
        ensure(
            got == note(name),
            format!("row {row} holds {got}, not {name}"),
        )?;
    }
    d.m.tap(letter(']'));
    let (before, row) = (d.song(), d.word("edit_row"));
    for c in "i9o0p".chars() {
        d.letters(&c.to_string());
        d.says("B-3 IS THE HIGHEST NOTE")?;
    }
    ensure(
        d.song() == before && d.word("edit_row") == row,
        "a key above B-3 wrote something",
    )?;
    d.picture("too-high")?;
    d.letters("u");
    ensure(
        d.here().0[usize::from(row)][3].note == note("B-3"),
        "U is not B-3",
    )?;
    d.m.tap(letter('['));
    d.say("every key writes its own note, or says why it cannot");

    // the last row
    d.m.tap(key::DOWN);
    while d.word("edit_row") != 63 {
        d.m.tap(if d.word("edit_row") < 32 {
            key::UP
        } else {
            key::DOWN
        });
    }
    d.letters("q");
    let full = d.song();
    d.letters("we");
    ensure(d.song() == full, "notes ran on past the last row")?;
    d.says("THE PATTERN ENDS HERE")?;
    d.m.tap(key::DELETE);
    d.letters("e");
    ensure(
        d.here().0[63][3].note == note("E-2"),
        "the last row could not be corrected",
    )?;
    d.m.tap(key::DOWN);
    ensure(d.word("edit_row") == 0, "down did not go to the top")?;
    d.say("the end of a pattern stops the hand instead of writing over its start");

    // one field to the right: an effect column
    d.m.tap(key::RIGHT);
    let before = d.song();
    d.letters("y");
    d.says("THIS COLUMN TAKES 0 TO 9 AND A TO F")?;
    ensure(d.song() == before, "a letter became an effect")?;
    d.m.tap(key::LEFT);
    d.letters("/");
    d.says("NO NOTE ON THAT KEY")?;
    d.ctrl('v');
    d.says("NOTHING TO PUT DOWN YET")?;
    d.ctrl('g');
    d.says("CTRL GOES WITH")?;
    d.m.tap(key::UP);
    d.m.tap(key::DOWN);
    d.m.tap(key::BACKSPACE);
    d.says("THIS IS THE FIRST ROW")?;
    d.song_row(5)?;
    d.m.tap(key::RIGHT);
    d.says("THIS SONG HAS ONE PATTERN")?;
    d.m.tap(key::RETURN);
    d.says("LEFT AND RIGHT CHANGE THIS ONE")?;
    d.row(4)?;
    d.m.tap(key::RIGHT);
    d.says("THIS IS THE LAST PLACE")?;
    d.letters("x");
    d.says("HEARD, NOT WRITTEN")?;
    ensure(d.song() == before, "a refused key changed the song")?;
    d.say("keys that cannot do anything say so");

    // each voice keeps its sound
    d.m.tap(key::ESCAPE);
    d.letters("==");
    let tune = d.word("sound");
    d.m.tap(key::TAB);
    let drums = d.word("sound");
    ensure(
        drums == 1,
        format!("the drums would be written with {drums}"),
    )?;
    d.letters("q");
    d.m.run(4);
    ensure(d.here().0[0][0].instrument == 1, "the drum cell is no drum")?;
    d.m.chord(key::LSHIFT, key::TAB);
    ensure(
        d.word("sound") == tune && tune != drums,
        "the tune forgot its sound",
    )?;
    let heads = d.line("ui_text", 14, 2, 52);
    ensure(
        heads == format!("+1  DRUMS   1   BASS    6   HARMONY 8   TUNE    {tune:X}"),
        format!("the headings read {heads}"),
    )?;
    d.say("each voice remembers its sound, and the headings show it");
    Ok(())
}

/// Blocks, transposing, rows in and out, the row step, and a long walk back through history.
pub(super) fn blocks() -> Step {
    let mut d = Desk::start("blocks")?;
    d.blank()?;
    let mut past = vec![d.kept()];
    let mut did = |d: &Desk, what: &str| -> Step {
        let now = d.kept();
        ensure(now != *past.last().unwrap(), format!("{what} did nothing"))?;
        past.push(now);
        Ok(())
    };
    for c in "qwer".chars() {
        d.letters(&c.to_string());
        did(&d, "a note")?;
    }
    let tune = |d: &Desk| -> Vec<u8> { d.here().0.iter().map(|r| r[3].note).collect() };
    let base = tune(&d)[..4].to_vec();

    // one note
    d.m.tap(key::UP);
    d.m.chord(CTRL, key::UP);
    did(&d, "transposing a note")?;
    ensure(
        tune(&d)[..4] == [base[0], base[1], base[2], base[3] + 1],
        "one note up changed something else",
    )?;
    d.says("NOTES MOVED: 1, UP.")?;

    // mark rows 0 to 3, copy, put down below
    d.ctrl('b');
    d.press(key::UP, 3);
    d.m.run(2);
    d.picture("marked")?;
    d.ctrl('c');
    d.says("COPIED: ROWS 4, VOICES 1")?;
    d.press(key::DOWN, 8);
    d.ctrl('v');
    did(&d, "paste")?;
    ensure(
        tune(&d)[8..12] == tune(&d)[..4] && d.word("edit_row") == 12,
        "the block did not land on row 8",
    )?;

    // an octave up by block; then one more must be refused whole
    d.ctrl('b');
    d.press(key::UP, 4);
    d.m.key(key::LSHIFT, true);
    d.m.chord(CTRL, key::UP);
    d.m.key(key::LSHIFT, false);
    d.m.run(3);
    did(&d, "an octave")?;
    ensure(
        (8..12).all(|r| tune(&d)[r] == tune(&d)[r - 8] + 12) && tune(&d)[0] == base[0],
        "the octave went wrong",
    )?;
    let before = d.kept();
    d.m.key(key::LSHIFT, true);
    d.m.chord(CTRL, key::UP);
    d.m.key(key::LSHIFT, false);
    d.m.run(3);
    ensure(d.kept() == before, "notes left the three octaves")?;
    d.says("THAT WOULD LEAVE THE THREE OCTAVES")?;

    // cut that block, then the whole voice down a step
    d.ctrl('x');
    did(&d, "cut")?;
    ensure(
        tune(&d)[8..13].iter().all(|&n| n == 0),
        "cut left something behind",
    )?;
    d.ctrl('a');
    d.m.chord(CTRL, key::DOWN);
    did(&d, "transposing a voice")?;
    d.m.tap(key::ESCAPE);
    ensure(tune(&d)[0] == base[0] - 1, "the voice did not move")?;

    // a row in, in this voice; a row out, in all
    while d.word("edit_row") != 1 {
        d.m.tap(key::UP);
    }
    d.m.chord(key::LSHIFT, key::RETURN);
    did(&d, "a row in")?;
    ensure(
        tune(&d)[1] == 0 && tune(&d)[2] == base[1] - 1,
        "no row came in",
    )?;
    d.m.chord(CTRL, key::DELETE);
    did(&d, "a row out")?;
    ensure(tune(&d)[1] == base[1] - 1, "no row went out")?;

    // the row step
    d.m.chord(CTRL, letter('='));
    d.m.chord(CTRL, letter('='));
    d.says("ROWS DOWN AFTER EACH CELL: 3.")?;
    d.press(key::DOWN, 19);
    for c in "zx".chars() {
        d.letters(&c.to_string());
        did(&d, "a stepped note")?;
    }
    ensure(
        tune(&d)[20] != 0 && tune(&d)[23] != 0 && tune(&d)[21] == 0,
        "the row step is not three",
    )?;

    // all four voices: drums stay, the rest moves; then clear
    d.m.tap(key::TAB);
    d.letters("q");
    did(&d, "a drum")?;
    let drum = d.here();
    d.ctrl('a');
    d.ctrl('a');
    d.says("ALL FOUR VOICES ARE MARKED")?;
    d.m.chord(CTRL, key::UP);
    did(&d, "transposing everything")?;
    ensure(
        (0..ROWS).all(|r| d.here().0[r][0] == drum.0[r][0]) && tune(&d)[0] == drum.0[0][3].note + 1,
        "a drum was transposed along with the tune",
    )?;
    d.m.tap(key::DELETE);
    did(&d, "clearing the block")?;
    ensure(d.here() == Pattern::default(), "the block was not cleared")?;
    d.say("mark, copy, cut, paste, transpose, rows in and out, and the row step");

    // all the way back, and all the way forward again
    for (n, was) in past.iter().enumerate().rev().skip(1) {
        d.ctrl('z');
        ensure(d.kept() == *was, format!("undo went wrong at step {n}"))?;
    }
    d.ctrl('z');
    d.says("NOTHING LEFT TO UNDO")?;
    for (n, was) in past.iter().enumerate().skip(1) {
        d.ctrl('y');
        ensure(d.kept() == *was, format!("redo went wrong at step {n}"))?;
    }
    d.ctrl('y');
    d.says("NOTHING TO DO AGAIN")?;
    d.say(&format!(
        "{} steps undone and redone exactly",
        past.len() - 1
    ));

    // more changes than history can hold: the oldest go, whole, and the rest stays exact
    d.open(3)?;
    d.m.tap(key::ESCAPE);
    d.song_row(4)?;
    d.press(key::RIGHT, 3);
    d.m.tap(key::ESCAPE);
    d.ctrl('a');
    d.ctrl('a');
    let mut past = vec![d.kept()];
    for n in 0..64 {
        d.m.chord(CTRL, if n % 2 == 0 { key::UP } else { key::DOWN });
        past.push(d.kept());
    }
    let notes = d.word("moved");
    d.letters("q");
    past.push(d.kept());
    let mut steps = 0;
    while !d.message().contains("NOTHING LEFT") {
        d.ctrl('z');
        steps += usize::from(!d.message().contains("NOTHING LEFT"));
        ensure(
            d.kept() == past[past.len() - 1 - steps],
            format!("a full history broke {steps} steps back"),
        )?;
    }
    ensure(
        steps >= 20 && steps < past.len() - 1,
        format!("history held {steps} steps of {notes} notes"),
    )?;
    d.say(&format!(
        "when history is full the oldest steps go whole: {steps} steps of {notes} notes remain"
    ));
    Ok(())
}

/// Places, patterns, names, tempo and the kept bridge, all through the same undo.
pub(super) fn arranging() -> Step {
    let mut d = Desk::start("arranging")?;
    d.song_row(4)?;
    d.press(key::RIGHT, 2);
    let mut past = vec![d.kept()];
    let steps: [(u16, u32, &str); 9] = [
        (7, key::RETURN, "REMOVED"),
        (6, key::RETURN, "ADDED"),
        (5, key::RIGHT, ""),
        (8, key::RETURN, "ITS OWN COPY"),
        (9, key::RETURN, "CLEARED"),
        (2, key::RIGHT, ""),
        (3, key::LEFT, ""),
        (7, key::RETURN, "REMOVED"),
        (9, key::RETURN, "CLEARED"),
    ];
    for (row, press, words) in steps {
        d.song_row(row)?;
        d.m.tap(press);
        let now = d.kept();
        ensure(
            now != *past.last().unwrap(),
            format!("row {row} of the song desk did nothing"),
        )?;
        d.says(words)?;
        past.push(now);
    }
    d.rename("ANOTHER NAME")?;
    past.push(d.kept());

    // a kept bridge in the middle, with an edit after it
    d.ask()?;
    d.row(11)?;
    d.m.tap(key::RETURN);
    d.says("KEPT")?;
    past.push(d.kept());
    d.m.tap(key::ESCAPE);
    d.letters("q");
    past.push(d.kept());
    d.say("places, patterns, tempo, speed, clearing, a name and a kept bridge: eleven steps");

    let asked = past.len() - 3; // here the draft came, a step that leaves the song alone
    for (n, was) in past.iter().enumerate().rev().skip(1) {
        d.ctrl('z');
        if n == asked - 1 {
            ensure(
                d.kept() == past[asked] && d.byte("keeper_state") == 0,
                "undoing the question did not only put the draft away",
            )?;
            d.says("THE DRAFT IS PUT AWAY")?;
            d.ctrl('z');
        }
        ensure(d.kept() == *was, format!("undo went wrong at step {n}"))?;
        if n == asked {
            ensure(
                d.byte("keeper_state") == 2 && d.word("memory_kept") == 0,
                "taking a bridge out did not offer the draft again",
            )?;
            d.says("TAKEN OUT AGAIN")?;
        }
        let order = d.bytes("song_header", 128, 64);
        ensure(
            d.byte("play_pattern")
                == if n == asked {
                    DRAFT as u8
                } else {
                    order[usize::from(d.word("song_place"))]
                },
            "the pattern in view is not the one of this place, or the draft on offer",
        )?;
    }
    for (n, was) in past.iter().enumerate().skip(1) {
        d.ctrl('y');
        if n == asked + 1 {
            ensure(
                d.kept() == past[asked] && d.byte("keeper_state") == 2,
                "redoing the question did not only bring the draft",
            )?;
            d.ctrl('y');
        }
        ensure(d.kept() == *was, format!("redo went wrong at step {n}"))?;
    }
    ensure(
        d.byte("keeper_state") == 0 && d.word("memory_kept") == 1,
        "doing a bridge again left its draft on offer",
    )?;
    ensure(
        d.word("song_tempo") == d.word_at("song_header", 12),
        "the player and the song disagree about the tempo",
    )?;
    d.say("all of it undone and redone exactly, the bridge with its draft");

    // an edit of a draft that is gone must not touch the next one
    d.ask()?;
    d.m.tap(key::ESCAPE);
    ensure(
        d.byte("play_pattern") == DRAFT as u8,
        "the draft is not in view",
    )?;
    let unsaved = d.byte("unsaved");
    d.letters("z");
    ensure(d.byte("unsaved") == unsaved, "a draft counts as the song")?;
    let (draft, song) = (d.pattern(DRAFT), d.kept());
    d.ask()?;
    let next = d.pattern(DRAFT);
    d.ctrl('z');
    ensure(
        d.pattern(DRAFT) == draft && d.kept() == song,
        "undo did not bring back the draft before this one, as it was",
    )?;
    d.ctrl('y');
    ensure(
        d.pattern(DRAFT) == next && d.kept() == song,
        "redo after that is not exact",
    )?;

    // while the keeper reads and writes, the hand waits
    d.panel(3);
    d.row(8)?;
    d.m.tap(key::RETURN);
    ensure(d.byte("keeper_state") == 1, "the keeper did not start")?;
    d.ctrl('z');
    d.says("THE KEEPER HAS THE PEN")?;
    d.song_row(9)?;
    d.m.tap(key::RETURN);
    ensure(
        d.kept() == song && d.byte("keeper_state") == 1,
        "the song changed under the keeper",
    )?;
    d.say("undo, redo and clear wait while the keeper works");

    // twenty-six patterns: refused before the work, not after it
    d.m.tap(key::ESCAPE);
    d.m.tap(key::ESCAPE);
    d.until("the keeper to stop", 400, |d| d.byte("keeper_state") != 1)?;
    d.blank()?;
    d.letters("q");
    d.song_row(8)?;
    let mut made = 1;
    while d.word_at("song_header", 18) < 26 {
        d.m.tap(key::RETURN);
        made += 1;
        d.until("a new pattern", 30, |d| {
            d.word_at("song_header", 18) == made
        })?;
        d.m.run(8);
    }
    d.m.tap(key::RETURN);
    d.says("ALL 26 ARE IN USE, BUT PATTERN 00 HAS NO PLACE")?;
    d.panel(3);
    d.row(8)?;
    d.m.tap(key::RETURN);
    d.m.run(20);
    ensure(
        d.byte("keeper_state") == 0,
        "the keeper drafts what it cannot keep",
    )?;
    d.says("HAS NO PLACE")?;
    // and the two ways out work: clear the pattern it names, or undo one copy
    d.m.tap(key::ESCAPE);
    while d.byte("play_pattern") != 0 {
        d.m.chord(CTRL, key::LEFT);
    }
    d.song_row(9)?;
    d.m.tap(key::RETURN);
    d.says("PATTERN CLEARED")?;
    d.ask()?;
    d.ctrl('z'); // the question
    d.ctrl('z'); // the clearing
    d.ctrl('z'); // the last copy
    d.ask()?;
    d.say("with all 26 patterns used the keeper says so first; clearing the one it names, or an undo, makes room");
    Ok(())
}

/// Live writing, muting, and the three ways to start the music.
pub(super) fn live() -> Step {
    let mut d = Desk::start("live")?;
    d.blank()?;
    d.letters("qwe");
    d.m.tap(key::SPACE);
    d.m.run(3);
    ensure(
        d.byte("playing") == 1 && d.word("play_row") < 2,
        format!("SPACE began on row {}", d.word("play_row")),
    )?;
    d.stop()?;
    d.press(key::DOWN, 5);
    let row = d.word("edit_row");
    d.f(9);
    ensure(
        d.word("play_row").abs_diff(row) < 2,
        "F9 did not begin under the cursor",
    )?;
    d.stop()?;
    d.open(2)?;
    d.song_row(4)?;
    d.press(key::RIGHT, 3);
    d.m.tap(key::ESCAPE);
    d.m.tap(key::SPACE);
    ensure(d.word("song_place") == 3, "SPACE left this place")?;
    d.m.tap(key::SPACE);
    d.f(1);
    ensure(
        d.word("song_place") == 0 && d.word("play_row") < 2,
        "F1 is not the top",
    )?;
    d.stop()?;
    d.say("F1 from the top, SPACE from this place, F9 from the cursor");

    d.blank()?;
    d.f(2);
    d.m.run(30);
    d.letters("t");
    ensure(d.here() == Pattern::default(), "a note was written unasked")?;
    d.says("HEARD, NOT WRITTEN")?;
    d.m.tap(key::RETURN);
    let mut landed = Vec::new();
    for c in "qet".chars() {
        d.m.run(25);
        d.m.key(letter(c), true);
        d.m.run(2);
        landed.push(usize::from(d.word("play_row")));
        d.m.run(3);
        d.m.key(letter(c), false);
        d.m.run(3);
    }
    let p = d.here();
    let written: Vec<(usize, u8)> = (0..ROWS)
        .filter(|&r| p.0[r][3].note != 0)
        .map(|r| (r, p.0[r][3].note))
        .collect();
    ensure(
        written.len() == 3
            && landed
                .iter()
                .zip(&written)
                .all(|(l, w)| l.abs_diff(w.0) <= 1)
            && written.iter().map(|w| w.1).collect::<Vec<_>>()
                == [note("C-2"), note("E-2"), note("G-2")],
        format!("played on {landed:?}, written {written:?}"),
    )?;
    d.stop()?;
    ensure(d.byte("armed") == 0, "live writing went on after the music")?;
    d.say("live notes land on the needle, and only when asked for");

    // mute: silence when all four are out, music again when they come back
    d.open(3)?;
    d.m.tap(key::ESCAPE);
    d.f(1);
    d.m.run(150);
    // the swing in each fifth of a second; not the peak, because the core holds a constant
    // level when nothing plays
    let loud = |d: &mut Desk| -> Vec<i32> {
        d.m.run(20);
        (0..10)
            .map(|_| {
                d.m.take_audio();
                d.m.run(10);
                let sound = d.m.take_audio();
                let left = sound.iter().step_by(2).map(|&s| i32::from(s));
                let right = sound.iter().skip(1).step_by(2).map(|&s| i32::from(s));
                (left.clone().max().unwrap_or(0) - left.min().unwrap_or(0))
                    .max(right.clone().max().unwrap_or(0) - right.min().unwrap_or(0))
            })
            .collect()
    };
    let before = loud(&mut d);
    for v in 1..=4u8 {
        d.m.chord(CTRL, u32::from(b'0' + v));
        d.says(&format!("VOICE {v} IS SILENT"))?;
    }
    let heads = d.line("ui_text", 14, 2, 52);
    ensure(
        heads.matches("MUTED").count() == 4,
        format!("the headings read {heads}"),
    )?;
    let muted = loud(&mut d);
    for v in 1..=4u8 {
        d.m.chord(CTRL, u32::from(b'0' + v));
    }
    let after = loud(&mut d);
    // A voice that still plays moves the output in every window. The core itself now and then
    // steps from one constant level to another, so one window may hold a step.
    let music = |v: &[i32]| v.iter().all(|&n| n > 1000);
    ensure(
        music(&before) && muted.iter().filter(|&&n| n > 0).count() <= 1 && music(&after),
        format!("swings {before:?}, muted {muted:?}, back {after:?}"),
    )?;
    d.say("four muted voices are silent, and come back");
    Ok(())
}

/// The pointer can be seen, and the mouse reaches what it points at. Keys work beside the list.
pub(super) fn mouse() -> Step {
    let mut d = Desk::start("mouse")?;
    d.blank()?;
    for (n, (x, y)) in [(300, 260), (120, 430), (500, 330)].into_iter().enumerate() {
        d.point(x, y)?;
        d.m.run(3);
        let (px, py) = (
            i32::from(d.word("mouse_x")),
            i32::from(d.word("mouse_y")) / 2,
        );
        let (left, top) = ((px + FRAME_X) as usize, (py + FRAME_Y) as usize);
        let seen = d.m.frame();
        // the left edge of the arrow is eight white dots, one under the other
        let white = (0..8)
            .filter(|l| seen.pixel(left, top + l).iter().all(|&c| c > 0xe0))
            .count();
        if n == 0 {
            d.picture("pointer")?;
        }
        ensure(white >= 7, format!("no pointer at {px},{py}: {white} dots"))?;
    }
    d.say("the pointer shows where the mouse is");

    // the bottom line: F5 SONG, then HELP
    d.click(8 * 51, 2 * (54 + 195))?;
    ensure(
        d.byte("panel_focus") != 0 && d.word("panel") == 2,
        "the word SONG does not open the song desk",
    )?;
    d.m.tap(key::ESCAPE);
    d.click(8 * 77, 2 * (54 + 195))?;
    ensure(
        d.word("panel") == 4 && d.byte("panel_focus") == 0,
        "the word HELP does not open the list",
    )?;
    ensure(
        d.panel_line(1).starts_with("Z TO M"),
        format!("the list begins {}", d.panel_line(1)),
    )?;
    let row = d.word("edit_row");
    d.letters("q");
    ensure(
        d.here().0[usize::from(row)][d.word("edit_voice") as usize].note != 0,
        "the piano is dead beside the key list",
    )?;
    d.picture("help")?;
    d.m.tap(key::HELP);
    ensure(
        d.panel_line(1).contains("MARK A BLOCK"),
        "there is no second page",
    )?;
    d.picture("help-2")?;
    d.m.tap(key::HELP);
    ensure(
        (1..14).any(|n| d.panel_line(n).contains("PATTERNB EXPORT")),
        "the third page does not say how a song leaves the disk",
    )?;
    d.picture("help-3")?;
    d.m.tap(key::HELP);
    ensure(d.word("panel") == 2, "the list does not close")?;
    d.say("the key list opens with a click, and the piano plays beside it");
    Ok(())
}

// ---- The keeper's memory and its variety ----

/// What one draft holds, counted without the disk's own code.
#[derive(Debug, Clone, Copy)]
pub struct Measure {
    /// Struck notes in each voice.
    pub notes: [usize; 4],
    /// Bars in which something plays.
    pub bars: usize,
    /// Tune notes on the two strong beats of a bar, and how many belong to the chord there.
    pub strong: usize,
    pub at_home: usize,
    /// Tune a half step from the bass on a beat.
    pub rubs: usize,
    /// Bass struck on a beat of the last bar, a half step from the root, third or fifth there.
    pub low: usize,
}

pub(super) fn struck(c: &Cell) -> bool {
    c.instrument != 0 && c.note != 0 && c.note != OFF
}

pub fn measure(p: &Pattern, key: [bool; 12]) -> Measure {
    let notes = std::array::from_fn(|v| p.0.iter().filter(|r| struck(&r[v])).count());
    let bars =
        p.0.chunks(16)
            .filter(|b| b.iter().flatten().any(struck))
            .count();
    let steps: Vec<u8> = (0..12).filter(|&n| key[usize::from(n)]).collect();
    let degree = |note: u8| {
        let pitch = (note - 1) % 12;
        steps.iter().rposition(|&s| s <= pitch).unwrap_or(6)
    };
    let mut m = Measure {
        notes,
        bars,
        strong: 0,
        at_home: 0,
        rubs: 0,
        low: 0,
    };
    let (mut chord, mut third, mut bass, mut lead) = (0u8, 3u8, 0u8, 0u8);
    for (row, cells) in p.0.iter().enumerate() {
        if struck(&cells[2]) {
            chord = cells[2].note;
            third = if cells[2].instrument == 9 { 4 } else { 3 };
        }
        if struck(&cells[1]) {
            bass = cells[1].note;
            let above = (bass + 48 - chord) % 12;
            let tones = [0, third, 7];
            m.low += usize::from(
                row >= 48
                    && row % 4 == 0
                    && chord != 0
                    && !tones.contains(&above)
                    && tones
                        .iter()
                        .any(|t| [1, 11].contains(&((above + 12 - t) % 12))),
            );
        }
        let tune = struck(&cells[3]) && cells[3].instrument != 15;
        if tune {
            lead = cells[3].note;
        }
        if row % 8 == 0 && tune && chord != 0 {
            m.strong += 1;
            m.at_home += usize::from((degree(lead) + 7 - degree(chord)).is_multiple_of(7))
                + usize::from(
                    !(degree(lead) + 7 - degree(chord)).is_multiple_of(7)
                        && ((degree(lead) + 7 - degree(chord)) % 7).is_multiple_of(2),
                );
        }
        if row % 4 == 0 && tune && bass != 0 {
            let apart = (lead + 24 - bass) % 12;
            m.rubs += usize::from(apart == 1 || apart == 11);
        }
    }
    m
}

pub(super) fn cells_apart(a: &Pattern, b: &Pattern, voices: std::ops::Range<usize>) -> usize {
    (0..ROWS)
        .flat_map(|r| voices.clone().map(move |v| (r, v)))
        .filter(|&(r, v)| a.0[r][v] != b.0[r][v])
        .count()
}

/// Asking again teaches nothing. Letting go does, without making the next take thinner, and
/// one press forgets it all.
pub(super) fn taste() -> Step {
    let mut d = Desk::start("taste")?;
    let tastes = Desk::tastes;
    d.ask()?;
    let first = d.pattern(DRAFT);
    for _ in 0..19 {
        d.ask()?;
        ensure(
            d.byte("keeper_state") == 2,
            "there is no draft after asking again",
        )?;
    }
    ensure(
        tastes(&d).iter().all(|&b| b == 0) && d.word("memory_let_go") == 0,
        "asking for another take taught the keeper something",
    )?;
    d.say("twenty takes in a row teach nothing");

    let key = scale(d.byte("key_tonic"), d.byte("key_minor") != 0);
    let full = measure(&first, key);
    let mut used = Vec::new();
    for round in 0..12 {
        let ways = d.bytes("used_shapes", 0, TOOLS);
        d.row(13)?;
        d.m.tap(key::RETURN);
        ensure(d.byte("keeper_state") == 0, "letting go kept the draft")?;
        if round == 0 {
            for (tool, way) in ways.iter().enumerate().filter(|w| *w.1 != 0) {
                ensure(
                    tastes(&d)[tool * 4 + usize::from(*way) - 1] == 0xff,
                    format!("letting go did not mark tool {tool}"),
                )?;
            }
        }
        used.push(ways);
        d.ask()?;
        let now = measure(&d.pattern(DRAFT), key);
        ensure(
            now.bars == 4 && (0..4).all(|v| now.notes[v] * 3 >= full.notes[v]),
            format!("after {} let go a take thinned to {now:?}", round + 1),
        )?;
    }
    // the tune idea just let go does not come straight back
    let tune = |w: &[u8]| [5, 6, 15, 16, 20, 21].map(|t| w[t]);
    ensure(
        used.windows(2).all(|w| tune(&w[0]) != tune(&w[1])),
        "an idea came back right after it was let go",
    )?;
    let least = tastes(&d).iter().map(|&b| b as i8).min().unwrap_or(0);
    ensure((-4..0).contains(&least), format!("liking sank to {least}"))?;
    d.say("letting go steers the next takes, and they stay full");

    d.panel(3);
    d.row(14)?;
    d.picture("forget")?;
    d.m.tap(key::RETURN);
    d.says("FORGOTTEN, ALL OF IT")?;
    ensure(
        tastes(&d).iter().all(|&b| b == 0) && d.word("memory_let_go") == 0,
        "something learned is still there",
    )?;
    ensure(
        d.panel_line(15).contains("LET GO 0"),
        "the panel still counts",
    )?;
    d.m.tap(key::RETURN);
    d.says("NOTHING TO FORGET")?;
    d.save(0)?;
    d.says("WITHOUT THE KEEPER'S DRAFT")?;
    let file =
        std::fs::read(Path::new(DIR).join("taste.adf")).map_err(|e| Fault::Fail(e.to_string()))?;
    let side = usize::from(d.byte("memory_side"));
    let at =
        (build::MEMORY_TRACK + side) * adf::TRACK + d.at("memory_tastes") - d.at("memory_block");
    ensure(
        file[at..at + TOOLS * 4].iter().all(|&b| b == 0),
        "the disk still remembers",
    )?;
    d.say("FORGET clears every trace, here and on the disk, and a save names the unkept draft");
    Ok(())
}

pub const TAKES: usize = 24;

/// Many takes of one brief: none alike, none thin, none that strays further from its chords
/// than the songs' own tunes do.
pub(super) fn variety(name: &'static str, brief: u8) -> Step {
    let mut d = Desk::start(name)?;
    d.open(if brief.is_multiple_of(2) { 2 } else { 3 })?;
    d.song_row(4)?;
    d.press(key::RIGHT, 2);
    d.brief(brief)?;
    let song = d.song();
    let mut takes: Vec<Pattern> = Vec::new();
    let mut heard = [false; 12];
    for n in 0..TAKES {
        d.ask()?;
        d.judge_draft(&song)?;
        let busy = d.panel_line(8);
        ensure(
            busy == "ASK FOR ANOTHER TAKE",
            format!("with a draft ready the panel says {busy}"),
        )?;
        ensure(
            d.panel_line(1) == format!("TAKE {}  SHOWING THE DRAFT", n + 1),
            format!("the panel says {}", d.panel_line(1)),
        )?;
        heard = scale(d.byte("key_tonic"), d.byte("key_minor") != 0);
        takes.push(d.pattern(DRAFT));
    }
    let all: Vec<Measure> = takes.iter().map(|p| measure(p, heard)).collect();
    if std::env::var_os("PATTERNB_TAKES").is_some() {
        for (n, m) in all.iter().enumerate() {
            println!("  take {}: {m:?}", n + 1);
        }
    }
    for (n, m) in all.iter().enumerate() {
        ensure(
            m.bars == 4 && m.notes[0] >= 8 && m.notes[1] >= 4 && m.notes[2] >= 4 && m.notes[3] >= 8,
            format!("take {} is thin: {m:?}", n + 1),
        )?;
        ensure(m.rubs <= 2, format!("take {} rubs: {m:?}", n + 1))?;
        ensure(
            m.low == 0,
            format!("take {}: the bass walks against the chord: {m:?}", n + 1),
        )?;
    }
    for (n, p) in takes.iter().enumerate() {
        if let Some(twin) = takes[..n].iter().position(|q| q == p) {
            return Err(Fault::Fail(format!(
                "takes {} and {} are the same",
                twin + 1,
                n + 1
            )));
        }
    }
    let next: Vec<usize> = takes
        .windows(2)
        .map(|w| cells_apart(&w[0], &w[1], 0..4))
        .collect();
    let tune: Vec<usize> = takes
        .windows(2)
        .map(|w| cells_apart(&w[0], &w[1], 3..4))
        .collect();
    if std::env::var_os("PATTERNB_TAKES").is_some() {
        println!("  apart: {next:?}, tune {tune:?}");
    }
    let (least, least_tune) = (*next.iter().min().unwrap(), *tune.iter().min().unwrap());
    let mean = next.iter().sum::<usize>() / next.len();
    let strong: usize = all.iter().map(|m| m.strong).sum();
    let home: usize = all.iter().map(|m| m.at_home).sum();
    let rubs: usize = all.iter().map(|m| m.rubs).sum();
    ensure(
        least >= 30 && least_tune >= 8,
        format!("two takes in a row differ in {least} cells, {least_tune} of the tune"),
    )?;
    ensure(
        home * 100 >= strong * 85,
        format!("{home} of {strong} strong tune notes belong to their chord"),
    )?;
    d.say(&format!(
        "{TAKES} takes, all different; neighbours differ in {least} to {} of 256 cells, mean {mean}, tune at least {least_tune}; {}% of strong tune notes in the chord, {rubs} rubs",
        next.iter().max().unwrap(),
        home * 100 / strong.max(1)
    ));
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The measure the drafts are held to, tried on the songs written by hand.
    #[test]
    fn the_written_tunes_sit_on_their_chords() {
        let mut total = (0, 0);
        for (song, tonic) in [(songs::last_tram(), 9), (songs::salt_and_neon(), 2)] {
            for p in &song.patterns {
                let m = measure(p, scale(tonic, true));
                total = (total.0 + m.strong, total.1 + m.at_home);
            }
        }
        assert!(total.0 > 60, "{total:?}");
        assert!(total.1 * 100 >= total.0 * 80, "{total:?}");
    }
    #[test]
    fn a_wrong_note_on_the_first_beat_is_counted() {
        let mut p = songs::last_tram().patterns[2].clone();
        let key = scale(9, true);
        let before = measure(&p, key);
        p.0[0][3].note = note("B-2"); // over A minor
        let after = measure(&p, key);
        assert_eq!(after.strong, before.strong);
        assert_eq!(after.at_home + 1, before.at_home);
        p.0[0][3].note = note("G#2");
        assert!(measure(&p, key).rubs > before.rubs);
    }
}
