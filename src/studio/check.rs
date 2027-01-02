//! Plays the finished disk in a full emulator, by key and mouse only, and judges the result
//! from outside: memory, pictures and the disk file itself. Each stage is its own process,
//! because the emulator core keeps its state in globals.
use super::{adf, build, desk, fresh, modplay, promises, songs, trust};
use crate::retro::{BENCH_512K, LoadError, Machine, PUAE, STOCK_A500, key};
use songs::{Cell, OFF, Pattern, ROWS, cells};
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode};

pub(super) const DIR: &str = "target/patternb/verify";
/// What a skipped stage returns. It is not success.
const SKIPPED: u8 = 77;
pub(super) const DRAFT: usize = 27;
const PATTERN: usize = 1024;
const TITLE_LIMIT: u64 = 2200;
const BUDGET: u8 = 20;
/// Tools in the keeper's catalog, each with four ways.
pub(super) const TOOLS: usize = 24;

/// Stages that may run at the same time, in threes. "morning" and "fallback" use disks that
/// earlier stages leave behind, so they come later.
const ROUNDS: &[&[&str]] = &[
    &["evening", "firmware", "keeper"],
    &["morning", "shelves", "rogue"],
    &["fallback", "protected", "bad-boot"],
    &["bad-kernel", "bad-song", "swap"],
    &["power-cut", "names", "edges"],
    &["after-cut", "blocks", "arranging"],
    &["old-disk", "live", "mouse"],
    &["taste", "variety-answer", "variety-down"],
    &["variety-lift", "variety-turn", "nothing-lost"],
    &["wishes-tram", "wishes-salt", "wishes-alike"],
    &["hands-1", "hands-2", "hands-3"],
    &["sounds", "quick", "lists"],
    &["lists-again", "lists-lost", "again"],
    &["beginner", "care", "pointing"],
    &["other-ways", "export"],
    &["sentences-1", "sentences-2", "sentences-3"],
];

pub(super) enum Fault {
    Skip(String),
    Fail(String),
}
impl From<String> for Fault {
    fn from(s: String) -> Self {
        Self::Fail(s)
    }
}
pub(super) type Step<T = ()> = Result<T, Fault>;

pub(super) fn ensure(good: bool, what: impl Into<String>) -> Step {
    if good {
        Ok(())
    } else {
        Err(Fault::Fail(what.into()))
    }
}

pub fn all() -> ExitCode {
    if let Err(e) = build::build().and_then(|_| build::bench_rom()) {
        eprintln!("build failed: {e}");
        return ExitCode::FAILURE;
    }
    let _ = std::fs::remove_dir_all(DIR);
    let me = std::env::current_exe().expect("own path");
    let (mut failed, mut skipped) = (0, 0);
    // On a busy machine: PATTERNB_JOBS=1 runs one emulator at a time.
    let jobs = std::env::var("PATTERNB_JOBS").map_or(3, |n| n.parse().unwrap_or(3).clamp(1, 3));
    for round in ROUNDS.iter().flat_map(|r| r.chunks(jobs)) {
        let children: Vec<_> = round
            .iter()
            .map(|name| {
                (
                    name,
                    Command::new(&me)
                        .args(["verify", name])
                        .spawn()
                        .expect("stage"),
                )
            })
            .collect();
        for (name, mut child) in children {
            match child.wait().ok().and_then(|s| s.code()) {
                Some(0) => {}
                Some(code) if code == i32::from(SKIPPED) => skipped += 1,
                _ => {
                    failed += 1;
                    println!("FAILED {name}");
                }
            }
        }
    }
    let count: usize = ROUNDS.iter().map(|r| r.len()).sum();
    println!(
        "{} passed, {failed} failed, {skipped} skipped",
        count - failed - skipped
    );
    if failed > 0 {
        ExitCode::FAILURE
    } else if skipped > 0 {
        ExitCode::from(SKIPPED)
    } else {
        ExitCode::SUCCESS
    }
}

pub fn stage(name: &str) -> ExitCode {
    let result = match name {
        "evening" => evening(),
        "morning" => morning(),
        "firmware" => firmware(),
        "keeper" => keeper(),
        "rogue" => rogue(),
        "shelves" => shelves(),
        "fallback" => fallback(),
        "protected" => protected(),
        "swap" => swap(),
        "power-cut" => power_cut(),
        "after-cut" => after_cut(),
        "bad-boot" => damaged(name, 200, [255, 0, 0]),
        "bad-kernel" => damaged(name, 1024 + 9000, [170, 0, 0]),
        "bad-song" => bad_song(),
        "names" => desk::names(),
        "old-disk" => desk::old_disk(),
        "edges" => desk::edges(),
        "blocks" => desk::blocks(),
        "arranging" => desk::arranging(),
        "live" => desk::live(),
        "mouse" => desk::mouse(),
        "taste" => desk::taste(),
        "variety-answer" => desk::variety("variety-answer", 0),
        "variety-down" => desk::variety("variety-down", 1),
        "variety-lift" => desk::variety("variety-lift", 2),
        "variety-turn" => desk::variety("variety-turn", 3),
        "nothing-lost" => trust::nothing_lost(),
        "wishes-tram" => trust::wishes("wishes-tram", 2, false),
        "wishes-salt" => trust::wishes("wishes-salt", 3, false),
        "wishes-alike" => trust::wishes("wishes-alike", 3, true),
        "hands-1" => trust::sessions("hands-1", hands(11), 700),
        "hands-2" => trust::sessions("hands-2", hands(2027), 700),
        "hands-3" => trust::sessions("hands-3", hands(68000), 700),
        "sounds" => trust::sounds(),
        "again" => trust::again(),
        "quick" => trust::quick(),
        "lists" => trust::lists(),
        "lists-again" => trust::lists_again(),
        "lists-lost" => trust::lists_lost(),
        "beginner" => fresh::beginner(),
        "care" => fresh::care(),
        "pointing" => fresh::pointing(),
        "other-ways" => fresh::other_ways(),
        "export" => modplay::side_by_side(),
        "sentences-1" => promises::sentences("sentences-1", hands(5), 700),
        "sentences-2" => promises::sentences("sentences-2", hands(1987), 700),
        "sentences-3" => promises::sentences("sentences-3", hands(500), 700),
        _ => Err(Fault::Fail("no such stage".into())),
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(Fault::Skip(why)) => {
            println!("skipped {name}: {why}");
            ExitCode::from(SKIPPED)
        }
        Err(Fault::Fail(why)) => {
            eprintln!("fail {name}: {why}");
            ExitCode::FAILURE
        }
    }
}

/// PATTERNB_SEED=N gives the random hands other keys than the usual ones.
fn hands(usual: u32) -> u32 {
    std::env::var("PATTERNB_SEED")
        .ok()
        .and_then(|n| n.parse().ok())
        .filter(|&n| n != 0)
        .unwrap_or(usual)
}

/// A running machine with the program's labels at hand.
pub(super) struct Desk {
    pub m: Machine,
    pub name: &'static str,
}

#[derive(Clone, Copy, PartialEq)]
pub(super) enum Power {
    /// 512 KiB in all, our own bench ROM.
    Bench,
    /// The AROS ROM inside the core, which needs 256 KiB of trapdoor memory to start.
    Aros,
}

impl Desk {
    pub fn boot(
        name: &'static str,
        disk: &Path,
        power: Power,
        more: &[(&str, &str)],
    ) -> Step<Self> {
        let mut options = more.to_vec();
        let rom = match power {
            Power::Bench => {
                options.extend(BENCH_512K);
                Some(Path::new(build::DIR).join("bench.rom"))
            }
            Power::Aros => None,
        };
        // first match wins
        options.extend(
            STOCK_A500
                .iter()
                .filter(|o| !options.iter().any(|p| p.0 == o.0))
                .copied()
                .collect::<Vec<_>>(),
        );
        match Machine::boot(PUAE, disk, &options, rom.as_deref()) {
            Ok(m) => {
                ensure(
                    m.ram().len() == 512 * 1024,
                    "the machine does not have 512 KiB of Chip RAM",
                )?;
                Ok(Self { m, name })
            }
            Err(LoadError::Missing(why)) => Err(Fault::Skip(why)),
            Err(LoadError::Failed(why)) => Err(Fault::Fail(why)),
        }
    }
    pub fn say(&self, text: &str) {
        println!("pass {}: {text}", self.name);
    }
    pub fn at(&self, label: &str) -> usize {
        build::symbol(label).unwrap_or_else(|e| panic!("{e}"))
    }
    pub fn bytes(&self, label: &str, offset: usize, size: usize) -> Vec<u8> {
        let at = self.at(label) + offset;
        self.m.ram()[at..at + size].to_vec()
    }
    pub fn byte(&self, label: &str) -> u8 {
        self.bytes(label, 0, 1)[0]
    }
    pub fn word(&self, label: &str) -> u16 {
        u16::from_be_bytes(self.bytes(label, 0, 2).try_into().unwrap())
    }
    pub fn long(&self, label: &str) -> u32 {
        u32::from_be_bytes(self.bytes(label, 0, 4).try_into().unwrap())
    }
    pub fn pattern(&self, number: usize) -> Pattern {
        cells(&self.bytes("patterns", number * PATTERN, PATTERN))
    }
    /// What letting go has taught, a byte for each way of each tool.
    pub fn tastes(&self) -> Vec<u8> {
        self.bytes("memory_tastes", 0, TOOLS * 4)
    }
    pub fn song(&self) -> Vec<u8> {
        self.bytes("song_file", 0, songs::FILE_BYTES)
    }
    pub fn until(&mut self, what: &str, limit: u64, test: impl Fn(&Self) -> bool) -> Step<u64> {
        for passed in 0..limit {
            if test(self) {
                return Ok(passed);
            }
            self.m.run(1);
        }
        self.picture("stuck")?;
        Err(Fault::Fail(format!(
            "{what} did not happen in {limit} frames"
        )))
    }
    pub fn picture(&self, shot: &str) -> Step {
        let path = Path::new(DIR).join(format!("{}-{shot}.ppm", self.name));
        self.m
            .frame()
            .save_ppm(&path)
            .map_err(|e| Fault::Fail(e.to_string()))
    }
    pub fn title(&mut self) -> Step<u64> {
        self.until("the title", TITLE_LIMIT, |d| {
            d.long("frame_hook") == d.at("ripple_water") as u32 && d.byte("in_title") == 0xff
        })
    }
    pub fn desk(&mut self) -> Step {
        self.m.tap(key::SPACE);
        self.until("the desk", 200, |d| {
            d.long("frame_hook") == d.at("desk_frame") as u32 && d.word("fade_level") == 16
        })?;
        self.m.run(10);
        Ok(())
    }
    pub fn stop(&mut self) -> Step {
        if self.byte("playing") != 0 {
            self.m.tap(key::SPACE);
        }
        ensure(self.byte("playing") == 0, "SPACE did not stop the music")
    }
    pub fn f(&mut self, n: u32) {
        self.m.tap(key::F1 + n - 1);
    }
    /// Open a panel by its function key. The same key again would close it.
    pub fn panel(&mut self, n: u32) {
        let index = [0, 0, 0, 0, 1, 2, 3][n as usize];
        if self.byte("panel_focus") == 0 || self.word("panel") != index {
            self.f(n);
        }
    }
    /// Walk the open panel to a row with the arrow keys.
    pub fn row(&mut self, row: u16) -> Step {
        for _ in 0..16 {
            if self.word("panel_row") == row {
                return Ok(());
            }
            self.m.tap(key::DOWN);
        }
        Err(Fault::Fail(format!("the arrows never reach row {row}")))
    }
    /// Move the pointer by mouse to a desk column and line and press the left button.
    pub fn click(&mut self, x: i32, y: i32) -> Step {
        self.point(x, y)?;
        self.m.button(0, true);
        self.m.run(4);
        self.m.button(0, false);
        self.m.run(4);
        Ok(())
    }
    pub fn point(&mut self, x: i32, y: i32) -> Step {
        for _ in 0..200 {
            let (dx, dy) = (
                x - i32::from(self.word("mouse_x")),
                y - i32::from(self.word("mouse_y")),
            );
            if dx.abs() < 4 && dy.abs() < 4 {
                return Ok(());
            }
            self.m.mouse(dx.clamp(-20, 20), dy.clamp(-20, 20));
            self.m.run(2);
        }
        Err(Fault::Fail(format!("the mouse never reached {x},{y}")))
    }
    pub fn open(&mut self, row: u16) -> Step {
        let was = self.long("song_opened");
        self.panel(6);
        self.row(row)?;
        self.m.tap(key::RETURN);
        if self.byte("unsaved") != 0 {
            ensure(
                self.long("song_opened") == was,
                "unsaved work was dropped without asking",
            )?;
            self.m.tap(key::RETURN);
        }
        self.until("the song to open", 600, |d| {
            d.long("song_opened") == was + 1
        })?;
        self.until("the drive to stop", 100, |d| d.byte("drive_running") == 0)?;
        self.m.run(20); // the desk is drawn and the cursor settles
        Ok(())
    }
    pub fn save(&mut self, shelf: u16) -> Step {
        let was = self.long("memory_serial");
        self.panel(6);
        self.row(10 + shelf)?;
        self.m.tap(key::RETURN);
        self.until("the save", 1500, |d| {
            d.long("memory_serial") == was + 1 && d.byte("drive_running") == 0
        })?;
        self.m.run(5);
        Ok(())
    }
    /// Nothing ran late: the program counted every frame, and its work ended inside each one.
    pub fn kept_up(&mut self, frames: u64) -> Step {
        let worst = self.at("worst_line");
        self.m.poke(worst, &[0, 0]);
        let (count, start) = (self.word("frame_count"), self.m.frames);
        self.m.run(frames);
        let counted = self.word("frame_count").wrapping_sub(count);
        ensure(
            u64::from(counted) == self.m.frames - start,
            format!("{counted} frames counted while {frames} went by"),
        )?;
        let line = self.word("worst_line");
        ensure(line < 312, format!("frame work ran to line {line}"))?;
        println!("  {}: frame work done by line {line} of 312", self.name);
        Ok(())
    }
}

fn disk(name: &str, from: &Path) -> Step<PathBuf> {
    let fail = |e: std::io::Error| Fault::Fail(format!("{}: {e}", from.display()));
    std::fs::create_dir_all(DIR).map_err(fail)?;
    let path = Path::new(DIR).join(format!("{name}.adf"));
    std::fs::copy(from, &path).map_err(fail)?;
    Ok(path)
}
pub(super) fn shipped(name: &str) -> Step<PathBuf> {
    disk(name, Path::new(build::IMAGE))
}

// ---- An independent reading of the keeper's promises ----

/// Where the core's picture has the top left corner of the 640 by 256 screen.
pub(super) const FRAME_X: i32 = 40;
pub(super) const FRAME_Y: i32 = 18;

/// Everything a draft must satisfy, judged without using any of the disk's own code.
pub struct Claim<'a> {
    pub a: &'a Pattern,
    pub b: &'a Pattern,
    pub draft: &'a Pattern,
    pub held: u8,
    /// Pitch classes of the key it says it heard.
    pub key: [bool; 12],
    pub walked: bool,
}

fn drum(instrument: u8) -> bool {
    matches!(instrument, 1..=5 | 15)
}
fn pitched(c: &Cell) -> bool {
    c.instrument != 0 && c.note != 0 && c.note != OFF && !drum(c.instrument)
}
pub fn scale(tonic: u8, minor: bool) -> [bool; 12] {
    let steps: [u8; 7] = if minor {
        [0, 2, 3, 5, 7, 8, 10]
    } else {
        [0, 2, 4, 5, 7, 9, 11]
    };
    std::array::from_fn(|n| steps.iter().any(|s| (s + tonic) % 12 == n as u8))
}

pub fn judge(claim: &Claim) -> Result<(), String> {
    let mut changed = 0;
    for row in 0..ROWS {
        for voice in 0..4 {
            let (new, old) = (&claim.draft.0[row][voice], &claim.a.0[row][voice]);
            if new.note > OFF || new.instrument > 15 || new.effect > 15 {
                return Err(format!("row {row} voice {voice}: not a cell {new:?}"));
            }
            if claim.held & (1 << voice) != 0 {
                if new != old {
                    return Err(format!("row {row}: held voice {} was changed", voice + 1));
                }
                continue;
            }
            changed += usize::from(new != old);
            if pitched(new) && !claim.key[usize::from(new.note - 1) % 12] {
                return Err(format!(
                    "row {row} voice {voice}: note {} is outside the key",
                    new.note
                ));
            }
        }
    }
    if changed == 0 && claim.held != 15 {
        return Err("the draft is a copy of A".into());
    }
    if claim.walked {
        let first = |p: &Pattern| {
            p.0.iter()
                .flatten()
                .find(|c| c.instrument == 6 && c.note != 0 && c.note != OFF)
                .map(|c| c.note)
        };
        let last = claim.draft.0[48..]
            .iter()
            .rev()
            .flatten()
            .find(|c| c.instrument == 6 && c.note != 0 && c.note != OFF)
            .map(|c| c.note);
        let (Some(goal), Some(last)) = (first(claim.b), last) else {
            return Err("the bass did not walk".into());
        };
        // the nearest step of the key above or below the goal
        let near = (1..=3).any(|d| {
            [last.wrapping_add(d), last.wrapping_sub(d)]
                .iter()
                .any(|&n| {
                    n == goal || (!claim.key[usize::from(goal - 1) % 12] && n.abs_diff(goal) <= 1)
                })
        });
        if !near {
            return Err(format!("the bass walks to {last}, but B starts on {goal}"));
        }
    }
    Ok(())
}

impl Desk {
    pub fn judge_draft(&self, song_before: &[u8]) -> Step {
        let order = self.bytes("song_header", 128, 64);
        let place = usize::from(self.word("keeper_place"));
        let length = usize::from(self.word_at("song_header", 16));
        let a = self.pattern(usize::from(order[place]));
        let b = self.pattern(usize::from(order[(place + 1) % length]));
        let context = self.bytes("keeper_context", 0, 16);
        ensure(
            context[7] <= BUDGET,
            format!("{} tools is over the budget", context[7]),
        )?;
        ensure(
            self.song() == song_before,
            "the song changed while only a draft was asked for",
        )?;
        let used = self.long("tools_used");
        judge(&Claim {
            a: &a,
            b: &b,
            draft: &self.pattern(DRAFT),
            held: context[2],
            key: scale(self.byte("key_tonic"), self.byte("key_minor") != 0),
            walked: used & (1 << 9) != 0,
        })?;
        Ok(())
    }
    pub fn long_at(&self, label: &str, offset: usize) -> u32 {
        u32::from_be_bytes(self.bytes(label, offset, 4).try_into().unwrap())
    }
    pub fn word_at(&self, label: &str, offset: usize) -> u16 {
        u16::from_be_bytes(self.bytes(label, offset, 2).try_into().unwrap())
    }
    pub fn finish_draft(&mut self) -> Step {
        self.until("the keeper to start", 20, |d| d.byte("keeper_state") == 1)?;
        self.until("the keeper to finish", 900, |d| d.byte("keeper_state") != 1)?;
        self.m.run(8); // the view, the panel and the words follow within a few frames
        ensure(self.byte("keeper_state") == 2, "the keeper gave up")
    }
}

/// Where the first factory song begins on the shipped disk.
fn first_song() -> usize {
    let image = std::fs::read(build::IMAGE).unwrap_or_default();
    (0..adf::TRACKS)
        .map(|t| t * adf::TRACK)
        .find(|&at| image.get(at..at + 4) == Some(songs::MAGIC))
        .unwrap_or(0)
}

// ---- Stages ----

/// Cold boot on 512 KiB, title, desk, writing, mouse, the keeper, a save, and the ending.
fn evening() -> Step {
    let path = shipped("evening")?;
    let mut d = Desk::boot("evening", &path, Power::Bench, &[])?;
    let wait = d.title()?;
    d.m.run(60);
    d.picture("title")?;
    d.say(&format!(
        "title and music {:.1} s after power on, 512 KiB",
        wait as f64 / 50.0
    ));
    d.m.take_audio();
    d.kept_up(200)?;
    let sound = d.m.take_audio();
    let peak = sound.iter().map(|s| s.unsigned_abs()).max().unwrap_or(0);
    ensure(peak > 2000, "the title is silent")?;
    ensure(peak < 32700, "the title clips")?;

    d.desk()?;
    d.kept_up(200)?;
    d.picture("desk")?;
    d.stop()?;
    let started = d.song();

    // write two notes, take both back, write them again
    let base = usize::from(d.byte("play_pattern")) * PATTERN;
    let cell = |d: &Desk, row: u16| {
        let at = base + usize::from(row) * 16 + usize::from(d.word("edit_voice")) * 4;
        d.bytes("patterns", at, 4)
    };
    for _ in 0..2 {
        let row = d.word("edit_row");
        d.m.tap(u32::from(b'q'));
        d.m.tap(u32::from(b'e'));
        let (one, two) = (cell(&d, row), cell(&d, (row + 1) % 64));
        ensure(one[..2] == [13, 7], format!("Q wrote {one:?}"))?;
        ensure(two[..2] == [17, 7], format!("E wrote {two:?}"))?;
        d.m.chord(key::LCTRL, u32::from(b'z'));
        d.m.chord(key::LCTRL, u32::from(b'z'));
        ensure(d.song() == started, "two undos did not bring the song back")?;
    }
    d.m.tap(u32::from(b'q'));
    ensure(
        d.byte("unsaved") != 0,
        "an edit does not count as unsaved work",
    )?;
    d.say("notes land in the cell under the cursor and undo exactly");

    // the mouse: put the cursor on voice 2, then press ASK in the keeper's panel
    d.click(8 * 18, 2 * (54 + 14 + 40 + 20))?;
    ensure(
        d.word("edit_voice") == 1,
        "a click on voice 2 did not select it",
    )?;
    d.panel(3);
    d.m.tap(u32::from(b'1')); // hold the drums
    let before = d.song();
    d.click(8 * 60, 2 * (54 + 14 + 8 * 8 + 3))?;
    d.finish_draft()?;
    d.judge_draft(&before)?;
    ensure(
        d.byte("play_pattern") == DRAFT as u8,
        "the draft is not in view",
    )?;
    d.m.run(8); // the panel follows within a few frames
    d.picture("draft")?;
    d.say("mouse asks, the keeper drafts in the scratch slot, the song is untouched");

    // audition: A and the draft change places only on a bar line
    d.m.tap(key::SPACE);
    for _ in 0..3 {
        let now = d.byte("play_pattern");
        d.m.run(23);
        d.f(7);
        d.until("the switch", 200, |d| d.byte("play_pattern") != now)?;
        let row = d.word("play_row");
        ensure(row % 16 == 0, format!("switched on row {row}"))?;
    }
    d.say("F7 switches A and draft on the bar");
    d.f(8);
    for want in [d.byte("draft_source"), DRAFT as u8, d.byte("keeper_next")] {
        d.until("the next part", 700, |d| d.byte("play_pattern") == want)?;
    }
    d.say("F8 plays A, the draft, then B");

    d.panel(3);
    d.row(11)?;
    d.m.tap(key::RETURN);
    let after = d.song();
    ensure(
        after[17] == before[17] + 1 && after[19] == before[19] + 1,
        "keep added no place",
    )?;
    d.m.chord(key::LCTRL, u32::from(b'z'));
    ensure(
        d.song()[..1024] == before[..1024],
        "undo after keep did not restore the order and title",
    )?;
    d.row(11)?;
    d.m.tap(key::RETURN);
    ensure(d.song() == after, "keeping again gave something else")?;
    d.say("accept, undo and accept again");

    d.stop()?;
    d.save(0)?;
    let held = d.song();
    let file = std::fs::read(&path).map_err(|e| Fault::Fail(e.to_string()))?;
    let found = (0..2).any(|copy| {
        let at = (build::SAVE_TRACK + copy * build::SONG_TRACKS) * adf::TRACK;
        file[at..at + songs::FILE_BYTES] == held[..]
    });
    ensure(found, "the saved song is not on the disk")?;
    std::fs::write(Path::new(DIR).join("evening.song"), &held)
        .map_err(|e| Fault::Fail(e.to_string()))?;
    d.say("saved to the floppy and found there byte for byte");

    d.f(10);
    d.until("the performance", 200, |d| {
        d.long("frame_hook") == d.at("ripple_water") as u32 && d.byte("playing") == 1
    })?;
    d.m.run(400);
    d.picture("perform")?;
    d.kept_up(500)?;
    let nights = d.long("memory_serial");
    d.until("the last bar", 9000, |d| d.byte("song_ended") != 0)?;
    d.until("the night to be written", 1500, |d| {
        d.long("memory_serial") == nights + 1 && d.byte("drive_running") == 0
    })?;
    d.m.run(30);
    d.picture("ending")?;
    d.m.tap(key::SPACE);
    d.until("the desk again", 300, |d| {
        d.long("frame_hook") == d.at("desk_frame") as u32 && d.word("fade_level") == 16
    })?;
    d.say("performed to the ending, and back to the desk");
    Ok(())
}

/// The next day: the same floppy, a cold machine.
fn morning() -> Step {
    let path = disk("morning", &Path::new(DIR).join("evening.adf"))?;
    let mut d = Desk::boot("morning", &path, Power::Bench, &[])?;
    d.title()?;
    d.desk()?;
    d.stop()?;
    ensure(d.word("memory_nights") == 2, "the nights are not counted")?;
    ensure(d.word("memory_kept") == 1, "the kept bridge was forgotten")?;
    ensure(
        d.tastes().iter().all(|&b| b == 0),
        "the keeper learned something though nothing was let go",
    )?;
    d.open(5)?;
    let held = std::fs::read(Path::new(DIR).join("evening.song"))
        .map_err(|e| Fault::Fail(e.to_string()))?;
    ensure(d.song() == held, "the song came back different")?;
    d.say("after power off: night 2, same song byte for byte, and the kept bridge is counted");
    Ok(())
}

/// The same image under a real boot ROM written by other people.
fn firmware() -> Step {
    let path = shipped("firmware")?;
    let mut d = Desk::boot("firmware", &path, Power::Aros, &[])?;
    d.title()?;
    d.desk()?;
    d.kept_up(100)?;
    d.say("AROS ROM starts the disk (512 KiB Chip plus the 256 KiB that ROM needs)");
    Ok(())
}

/// Both songs, all four briefs, three takes each, with different voices held.
fn keeper() -> Step {
    let path = shipped("keeper")?;
    let mut d = Desk::boot("keeper", &path, Power::Bench, &[])?;
    d.title()?;
    d.desk()?;
    d.stop()?;
    let mut drafts: Vec<Pattern> = Vec::new();
    for (song, tonic) in [(2u16, 9), (3, 2)] {
        d.open(song)?;
        for brief in 0..4u8 {
            d.panel(3);
            while d.byte("keeper_context") != brief {
                d.row(5)?;
                d.m.tap(key::RIGHT);
            }
            // move on one place for each brief
            let hold = [0u8, 1, 2, 8][usize::from(brief)];
            for v in 0..4u8 {
                if (d.bytes("keeper_context", 2, 1)[0] ^ hold) & (1 << v) != 0 {
                    d.m.tap(u32::from(b'1' + v));
                }
            }
            let before = d.song();
            for _ in 0..3 {
                d.row(8)?;
                d.m.tap(key::RETURN);
                d.finish_draft()?;
                // a minor key and its relative major are the same seven notes
                ensure(
                    scale(d.byte("key_tonic"), d.byte("key_minor") != 0) == scale(tonic, true),
                    format!("song {song}: heard tonic {}", d.byte("key_tonic")),
                )?;
                d.judge_draft(&before)?;
                drafts.push(d.pattern(DRAFT));
                if std::env::var_os("PATTERNB_TAKES").is_some() {
                    let p = drafts.last().expect("pushed");
                    let notes: Vec<usize> = (0..4)
                        .map(|v| (0..ROWS).filter(|&r| p.0[r][v].note != 0).count())
                        .collect();
                    println!(
                        "  {}: from {} to {}, ways {:?}, notes {notes:?}",
                        drafts.len() - 1,
                        d.byte("draft_source"),
                        d.byte("keeper_next"),
                        d.bytes("used_shapes", 0, TOOLS)
                    );
                }
            }
            d.row(13)?;
            d.m.tap(key::RETURN);
            ensure(
                d.byte("keeper_state") == 0,
                "letting go did not end the offer",
            )?;
            ensure(d.song() == before, "letting go changed the song")?;
            d.panel(5);
            d.row(4)?;
            d.m.tap(key::RIGHT);
        }
    }
    let total = drafts.len();
    let twins: Vec<(usize, usize)> = (0..total)
        .filter_map(|i| Some((drafts[..i].iter().position(|p| *p == drafts[i])?, i)))
        .collect();
    let different = total - twins.len();
    ensure(
        twins.is_empty(),
        format!("only {different} of {total} drafts differ: {twins:?}"),
    )?;
    d.say(&format!(
        "{total} drafts judged from outside: in key, held voices intact, {different} different"
    ));

    // stop half way
    d.panel(3);
    d.row(8)?;
    let before = d.song();
    d.m.tap(key::RETURN);
    d.m.run(30);
    ensure(
        d.byte("keeper_state") == 1,
        "the keeper was too quick to stop",
    )?;
    d.m.tap(key::RETURN);
    ensure(d.byte("keeper_state") == 0, "the keeper did not stop")?;
    ensure(d.song() == before, "stopping changed the song")?;
    d.say("stopped half way with the song unchanged");
    Ok(())
}

/// Replace the policy with bad ones. The gate around it must hold.
fn rogue() -> Step {
    let path = shipped("rogue")?;
    let mut d = Desk::boot("rogue", &path, Power::Bench, &[])?;
    d.title()?;
    d.desk()?;
    d.stop()?;
    d.panel(3);
    d.m.tap(u32::from(b'1'));
    let spare = 0x200; // unused vectors
    let entry = d.at("policy_entry");
    let good = d.bytes("policy_entry", 0, 4);
    let plug = |d: &mut Desk, tool: u8| {
        d.m.poke(spare, &[0x70, tool, 0x4e, 0x75]); // moveq #tool,d0; rts
        d.m.poke(entry, &(spare as u32).to_be_bytes());
    };
    let before = d.song();
    plug(&mut d, 99);
    d.row(8)?;
    d.m.tap(key::RETURN);
    d.until("the refusal", 200, |d| d.byte("keeper_state") == 0)?;
    ensure(d.song() == before, "an unknown tool changed the song")?;
    d.say("a policy that names an unknown tool is stopped");

    plug(&mut d, 8); // only ever drum fills, while the drums are held
    d.m.tap(key::RETURN);
    d.until("the keeper to start", 20, |d| d.byte("keeper_state") == 1)?;
    let a = d.pattern(usize::from(d.byte("draft_source")));
    let mut looks = 0;
    while d.byte("keeper_state") == 1 {
        let draft = d.pattern(DRAFT);
        ensure(
            (0..ROWS).all(|r| a.0[r][0] == draft.0[r][0]),
            "a held voice was written",
        )?;
        looks += 1;
        ensure(looks < 300, "the budget never ended")?;
        d.m.run(5);
    }
    ensure(looks > 10, "the keeper was not seen at work")?;
    ensure(
        d.bytes("keeper_context", 7, 1)[0] == BUDGET,
        "the budget was not the limit",
    )?;
    ensure(d.song() == before, "the song changed")?;
    d.say("a policy that never finishes runs out of budget and cannot touch a held voice");
    d.m.poke(entry, &good);
    Ok(())
}

/// Two saves to one shelf, then harm to the newest copy.
fn shelves() -> Step {
    let path = shipped("shelves")?;
    let mut d = Desk::boot("shelves", &path, Power::Bench, &[])?;
    d.title()?;
    d.desk()?;
    d.stop()?;
    d.save(1)?;
    let first = d.song();
    if d.byte("panel_focus") != 0 {
        d.m.tap(key::ESCAPE);
    }
    d.m.tap(u32::from(b'q'));
    d.save(1)?;
    ensure(d.song() != first, "the second save is the same")?;
    std::fs::write(Path::new(DIR).join("shelves.song"), &first)
        .map_err(|e| Fault::Fail(e.to_string()))?;
    let copy = usize::from(d.bytes("memory_copy", 1, 1)[0]);
    let mut image = std::fs::read(&path).map_err(|e| Fault::Fail(e.to_string()))?;
    let at = (build::SAVE_TRACK + (2 + copy) * build::SONG_TRACKS) * adf::TRACK;
    image[at + 3000] ^= 0x40;
    std::fs::write(Path::new(DIR).join("hurt.adf"), image)
        .map_err(|e| Fault::Fail(e.to_string()))?;
    d.say("two saves alternate between two copies");
    Ok(())
}

fn fallback() -> Step {
    let path = disk("fallback", &Path::new(DIR).join("hurt.adf"))?;
    let mut d = Desk::boot("fallback", &path, Power::Bench, &[])?;
    d.title()?;
    d.desk()?;
    d.open(6)?;
    let first = std::fs::read(Path::new(DIR).join("shelves.song"))
        .map_err(|e| Fault::Fail(e.to_string()))?;
    ensure(d.song() == first, "the older copy did not come back")?;
    d.says("THE LAST SAVE ON THIS SHELF IS DAMAGED. THIS IS THE ONE BEFORE IT.")?;
    d.say("with the newest copy damaged, the save before it opens, and is called that");
    Ok(())
}

fn protected() -> Step {
    let path = shipped("protected")?;
    let more = [("puae_floppy_write_protection", "enabled")];
    let mut d = Desk::boot("protected", &path, Power::Bench, &more)?;
    d.title()?;
    d.desk()?;
    d.stop()?;
    d.m.tap(u32::from(b'q'));
    let song = d.song();
    d.panel(6);
    d.row(10)?;
    d.m.tap(key::RETURN);
    d.m.run(300);
    d.picture("message")?;
    ensure(
        d.byte("drive_running") == 0 && d.long("memory_serial") == 0,
        "it claims to have saved",
    )?;
    ensure(
        d.byte("unsaved") != 0,
        "the work no longer counts as unsaved",
    )?;
    ensure(d.song()[1024..] == song[1024..], "the song was harmed")?;
    let (now, was) = (std::fs::read(&path), std::fs::read(build::IMAGE));
    ensure(now.ok() == was.ok(), "a protected disk was written")?;
    d.say("a write protected disk is refused with the song intact");
    Ok(())
}

/// The plug is pulled while a second save is half written: keep the floppy as it was just then.
fn power_cut() -> Step {
    let path = shipped("power-cut")?;
    let read = || std::fs::read(&path).map_err(|e| Fault::Fail(e.to_string()));
    let keep = |name: &str, data: &[u8]| {
        std::fs::write(Path::new(DIR).join(name), data).map_err(|e| Fault::Fail(e.to_string()))
    };
    let mut d = Desk::boot("power-cut", &path, Power::Bench, &[])?;
    d.title()?;
    d.desk()?;
    d.stop()?;
    // twice, so that the half written copy is one that held a good song
    d.save(2)?;
    d.save(2)?;
    keep("power-cut.song", &d.song())?;
    d.m.tap(key::ESCAPE);
    d.m.tap(u32::from(b'q'));
    // copies fill every pattern, so that each track of the next save is a change
    d.panel(5);
    d.row(8)?;
    for made in d.word_at("song_header", 18) + 1..=26 {
        d.m.tap(key::RETURN);
        d.until("a new pattern", 30, |d| {
            d.word_at("song_header", 18) == made
        })?;
        d.m.run(8);
    }
    let (before, serial) = (read()?, d.long("memory_serial"));
    d.panel(6);
    d.row(12)?;
    d.m.tap(key::RETURN);
    let copy = usize::from(d.bytes("memory_copy", 2, 1)[0]);
    let target = (build::SAVE_TRACK + (4 + 1 - copy) * build::SONG_TRACKS) * adf::TRACK;
    // Whatever moment the power goes, the disk must lead to one whole song: the old or the new.
    let block = d.at("memory_end") - d.at("memory_block");
    let pointer = d.at("memory_copy") - d.at("memory_block") + 2;
    let whole = |image: &[u8]| -> Step<Vec<u8>> {
        let newest = (0..2)
            .map(|side| &image[(build::MEMORY_TRACK + side) * adf::TRACK..][..block])
            .filter(|m| m.starts_with(b"PBM1") && songs::long_sum(m) == 0)
            .max_by_key(|m| m[8..12].to_vec())
            .ok_or_else(|| Fault::Fail("no memory block is whole".into()))?;
        let at = (build::SAVE_TRACK + (4 + usize::from(newest[pointer])) * build::SONG_TRACKS)
            * adf::TRACK;
        let song = image[at..at + songs::FILE_BYTES].to_vec();
        ensure(
            songs::long_sum(&song) == 0,
            "the shelf points at half a song",
        )?;
        Ok(song)
    };
    let old = whole(&before)?;
    let (mut last, mut states, mut end) = (before.clone(), 0, None);
    for _ in 0..1500 {
        d.m.run(1);
        let now = read()?;
        if now != last {
            states += 1;
            let changed: Vec<usize> = (0..adf::TRACKS)
                .filter(|t| {
                    now[t * adf::TRACK..][..adf::TRACK] != before[t * adf::TRACK..][..adf::TRACK]
                })
                .collect();
            if states == 1 {
                ensure(
                    changed == [target / adf::TRACK] && d.long("memory_serial") == serial,
                    format!("a save began by changing tracks {changed:?}"),
                )?;
                keep("cut.adf", &now)?;
            }
            let song = whole(&now)
                .map_err(|_| Fault::Fail(format!("half a save after tracks {changed:?}")))?;
            ensure(
                song == old || song == d.song(),
                format!("a third song after tracks {changed:?}"),
            )?;
            end = Some(song);
            last = now;
        }
        if d.long("memory_serial") == serial + 1 && d.byte("drive_running") == 0 {
            ensure(
                end.as_ref() == Some(&d.song()) && old != d.song(),
                "the finished save is not what the shelf points at",
            )?;
            ensure(
                states >= 6,
                format!("only {states} states of the disk seen"),
            )?;
            d.say(&format!(
                "switched off at any of {states} moments of a save, the shelf leads to a whole song"
            ));
            return Ok(());
        }
    }
    Err(Fault::Fail("the save never finished".into()))
}

fn after_cut() -> Step {
    let path = disk("after-cut", &Path::new(DIR).join("cut.adf"))?;
    let mut d = Desk::boot("after-cut", &path, Power::Bench, &[])?;
    d.title()?;
    d.desk()?;
    d.stop()?;
    d.open(7)?;
    let held = std::fs::read(Path::new(DIR).join("power-cut.song"))
        .map_err(|e| Fault::Fail(e.to_string()))?;
    ensure(d.song() == held, "the last whole save did not come back")?;
    d.save(2)?;
    d.say("after a cut in mid save the last whole save opens, and saving works again");
    Ok(())
}

/// Disks change places in the drive while the desk is open. Two owners' floppies must not mix.
fn swap() -> Step {
    let first = shipped("swap")?;
    let second = disk("swap-other", &Path::new(DIR).join("evening.adf"))?;
    let foreign = Path::new(DIR).join("swap-foreign.adf");
    let read = |p: &Path| std::fs::read(p).map_err(|e| Fault::Fail(e.to_string()));
    std::fs::write(&foreign, vec![0x5a; adf::DISK]).map_err(|e| Fault::Fail(e.to_string()))?;
    let mut d = Desk::boot("swap", &first, Power::Bench, &[])?;
    d.title()?;
    d.desk()?;
    d.stop()?;
    d.save(0)?;
    let change = |d: &mut Desk, to: &Path| -> Step {
        ensure(d.m.eject(), "the core has no drive door")?;
        d.m.run(50);
        ensure(d.m.insert(to), "the disk did not go in")?;
        d.m.run(100);
        Ok(())
    };
    let refused = |d: &mut Desk, shot: &str| -> Step {
        d.panel(6);
        d.row(10)?;
        d.m.tap(key::RETURN);
        d.until("the drive to stop", 1500, |d| d.byte("drive_running") == 0)?;
        d.m.run(30);
        d.picture(shot)
    };

    // no disk at all: saving and opening both say so, in those words, and harm nothing
    let song = d.song();
    ensure(d.m.eject(), "the core has no drive door")?;
    d.m.run(50);
    for (row, shot) in [(10, "no-disk"), (2, "no-disk-open")] {
        d.panel(6);
        d.row(row)?;
        d.m.tap(key::RETURN);
        d.until("the drive to stop", 1500, |d| d.byte("drive_running") == 0)?;
        d.m.run(5);
        d.picture(shot)?;
        let words = d.message();
        ensure(
            words.contains("THERE IS NO DISK IN THE DRIVE"),
            format!("with the drive empty it says {words}"),
        )?;
        ensure(d.song() == song, "the song was harmed")?;
    }
    ensure(d.m.insert(&first), "the disk did not go in")?;
    d.m.run(100);
    d.save(0)?;
    d.say("an empty drive is called empty, and putting the disk back is enough");

    change(&mut d, &foreign)?;
    refused(&mut d, "foreign")?;
    ensure(
        read(&foreign)?.iter().all(|&b| b == 0x5a),
        "somebody else's disk was written",
    )?;
    change(&mut d, &first)?;
    d.save(0)?;
    d.say("a foreign disk is left alone, and the right one is known again at once");

    let before = read(&second)?;
    let theirs = d.bytes("memory_shelves", 0, 20);
    change(&mut d, &second)?;
    refused(&mut d, "other")?;
    ensure(
        read(&second)? == before,
        "the other disk was written with the first one's shelves in mind",
    )?;
    ensure(
        d.word("memory_kept") == 1 && d.bytes("memory_shelves", 0, 20) == theirs,
        "the other disk's memory was not read",
    )?;
    // their shelf holds their own version of this song, so the next RETURN only asks
    d.m.tap(key::RETURN);
    d.m.run(100);
    ensure(
        read(&second)? == before && d.message().contains("ANOTHER VERSION OF THIS SONG"),
        format!("replacing theirs was met with {}", d.message()),
    )?;
    let newest = usize::from(d.bytes("memory_copy", 0, 1)[0]);
    d.save(0)?;
    let after = read(&second)?;
    let at = (build::SAVE_TRACK + newest * build::SONG_TRACKS) * adf::TRACK;
    let copy = at..at + songs::FILE_BYTES;
    ensure(
        after[copy.clone()] == before[copy],
        "the other disk's last save was overwritten",
    )?;
    d.say("another Pattern B disk shows its own shelves before anything is written to it");
    Ok(())
}

/// One flipped bit. The disk must stop on a plain coloured screen, never reach the title.
fn damaged(name: &str, at: usize, colour: [u8; 3]) -> Step {
    let path = shipped(name)?;
    let mut image = std::fs::read(&path).map_err(|e| Fault::Fail(e.to_string()))?;
    image[at] ^= 1;
    std::fs::write(&path, image).map_err(|e| Fault::Fail(e.to_string()))?;
    let mut d = Desk::boot("damaged", &path, Power::Bench, &[])?;
    d.m.run(TITLE_LIMIT);
    let seen = d.m.frame().pixel(8, 20);
    ensure(
        seen == colour,
        format!("{name}: expected the stop colour {colour:?}, saw {seen:?}"),
    )?;
    println!("pass {name}: one flipped bit is caught");
    Ok(())
}

/// The same for a song: this one is caught late enough to explain itself in words.
fn bad_song() -> Step {
    let path = shipped("bad-song")?;
    let mut image = std::fs::read(&path).map_err(|e| Fault::Fail(e.to_string()))?;
    image[first_song() + 2000] ^= 1;
    std::fs::write(&path, image).map_err(|e| Fault::Fail(e.to_string()))?;
    let mut d = Desk::boot("bad-song", &path, Power::Bench, &[])?;
    // memory is dirty until the program clears it, so one byte alone proves nothing
    d.until("the message", TITLE_LIMIT, |d| {
        d.long("frame_hook") == d.at("ripple_water") as u32 && d.byte("trouble") == 0xff
    })?;
    d.m.run(20);
    ensure(d.byte("in_title") == 0, "it went on to the title")?;
    d.picture("message")?;
    d.say("one flipped bit is caught and the screen says so");
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fixture() -> (Pattern, Pattern, Pattern) {
        let song = songs::last_tram();
        let mut draft = song.patterns[1].clone();
        draft.0[62][1] = Cell {
            note: songs::note("A-1").unwrap(),
            instrument: 6,
            effect: 0,
            param: 0,
        };
        (song.patterns[1].clone(), song.patterns[2].clone(), draft)
    }
    fn claim<'a>(a: &'a Pattern, b: &'a Pattern, draft: &'a Pattern, held: u8) -> Claim<'a> {
        Claim {
            a,
            b,
            draft,
            held,
            key: scale(9, true),
            walked: false,
        }
    }

    /// The line under the pattern holds 77 characters; the title lines hold 80.
    #[test]
    fn every_message_fits_its_line() {
        let source = ["words", "keeper_words", "title"]
            .map(|f| std::fs::read_to_string(format!("asm/studio/{f}.s")).unwrap())
            .concat();
        let mut seen = 0;
        for line in source.lines() {
            let Some((label, rest)) = line.split_once(": .asciz \"") else {
                continue;
            };
            let text = rest.trim_end().trim_end_matches('"');
            // a sign of the typeface is written as a backslash and three digits
            let length = text.len() - 3 * text.matches("\\1").count();
            let limit = match &label[..2] {
                // these follow "VOICE 1"
                "m_" if label.starts_with("m_is_") => 77 - 7,
                "m_" | "n_" => 77,
                "w_" | "h_" => 80,
                "tw" => 77 + 1 - 4 - 1 - 11,
                _ => continue,
            };
            seen += 1;
            assert!(length <= limit, "{label} is {length} characters");
        }
        assert!(seen > 40, "only {seen} messages found");
    }
    #[test]
    fn a_sound_draft_passes() {
        let (a, b, draft) = fixture();
        judge(&claim(&a, &b, &draft, 0)).unwrap();
    }
    #[test]
    fn a_changed_held_voice_is_refused() {
        let (a, b, draft) = fixture();
        assert!(
            judge(&claim(&a, &b, &draft, 2))
                .unwrap_err()
                .contains("held")
        );
    }
    #[test]
    fn a_note_outside_the_key_is_refused() {
        let (a, b, mut draft) = fixture();
        draft.0[5][3] = Cell {
            note: songs::note("C#2").unwrap(),
            instrument: 7,
            effect: 0,
            param: 0,
        };
        assert!(
            judge(&claim(&a, &b, &draft, 0))
                .unwrap_err()
                .contains("outside")
        );
    }
    #[test]
    fn a_copy_of_a_is_refused() {
        let (a, b, _) = fixture();
        assert!(judge(&claim(&a, &b, &a, 0)).is_err());
    }
    #[test]
    fn a_walk_to_the_wrong_place_is_refused() {
        let (a, b, mut draft) = fixture();
        draft.0[62][1] = Cell {
            note: 36,
            instrument: 6,
            effect: 0,
            param: 0,
        };
        let mut c = claim(&a, &b, &draft, 0);
        c.walked = true;
        assert!(judge(&c).unwrap_err().contains("walks"));
    }
}
