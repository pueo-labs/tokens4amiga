//! Stages for what a person meets first: an empty pattern and the keeper, the last song by name,
//! shelves that look alike, a damaged disk or none, and a mouse that reaches every word.
use super::check::*;
use super::desk::letter;
use super::songs::{OFF, Pattern, ROWS};
use super::{adf, build};
use crate::retro::key;
use std::path::{Path, PathBuf};

const DRAFT: usize = 27;
const BAND: u8 = 4;

fn hits(p: &Pattern, voice: usize) -> usize {
    (0..ROWS)
        .filter(|&r| (1..OFF).contains(&p.0[r][voice].note))
        .count()
}

impl Desk {
    fn status(&self) -> String {
        self.line("ui_text", 2, 1, 80)
    }
    fn wish(&self) -> u8 {
        self.byte("keeper_context")
    }
    /// TAB goes on until the cursor stands on the note of this voice.
    fn voice(&mut self, voice: u16) -> Step {
        for _ in 0..8 {
            if (self.word("edit_voice"), self.word("edit_field")) == (voice, 0) {
                return Ok(());
            }
            self.m.tap(key::TAB);
        }
        Err(Fault::Fail(format!(
            "the cursor never came to voice {voice}"
        )))
    }
    /// F3 and RETURN, as the screen says, and what comes of it.
    fn first_wish(&mut self) -> Step {
        self.f(3);
        self.m.run(6);
        ensure(
            self.word("panel_row") == 8 && self.byte("panel_focus") != 0,
            "F3 does not lead to the question",
        )?;
        self.m.tap(key::RETURN);
        self.m.run(30);
        self.until("an answer", 600, |d| d.byte("keeper_state") != 1)?;
        self.m.run(12);
        Ok(())
    }
}

/// What a beginner does: a few notes in a blank song, F3, RETURN.
pub(super) fn beginner() -> Step {
    let mut d = Desk::start("beginner")?;
    d.blank()?;
    let song = d.song();
    d.first_wish()?;
    d.says("THERE ARE NO NOTES HERE YET")?;
    ensure(
        d.byte("keeper_state") == 0 && d.song()[1024..] == song[1024..],
        "a blank song got a draft",
    )?;
    d.m.tap(key::ESCAPE);
    d.say("a blank song gets no draft, but is asked for a few notes");

    // C E G B G E C, a note every second row, in the voice the cursor stands in
    ensure(
        d.word("edit_voice") == 3,
        "the cursor does not wait in the tune",
    )?;
    for c in "qetutEQ".to_lowercase().chars() {
        d.m.tap(letter(c));
        d.press(key::DOWN, 1);
    }
    let a = d.here();
    d.first_wish()?;
    ensure(
        d.wish() == BAND,
        format!("for a tune alone the first wish was {}", d.wish()),
    )?;
    let mut kinds = Vec::new();
    for take in 0..12 {
        if take > 0 {
            d.m.tap(key::RETURN);
            d.finish_draft()?;
            d.m.run(12);
        }
        let p = d.pattern(DRAFT);
        for bar in 0..4 {
            for row in 0..16 {
                ensure(
                    p.0[bar * 16 + row][3] == a.0[row][3],
                    format!("take {}: the tune was changed in bar {}", take + 1, bar + 1),
                )?;
            }
        }
        ensure(
            hits(&p, 1) >= 4,
            format!(
                "take {}: {} bass notes under the tune",
                take + 1,
                hits(&p, 1)
            ),
        )?;
        ensure(
            !kinds.contains(&p),
            format!("take {} came before", take + 1),
        )?;
        kinds.push(p);
    }
    d.picture("band")?;
    d.say("a tune alone stays as it is in each of twelve takes, and gets a bass under every bar");
    // the song has one place, so there is no B to be between
    d.row(11)?;
    d.m.tap(key::RETURN);
    d.says("KEPT, AFTER A, AT THE END OF THE SONG")?;

    // a bass alone is answered
    d.m.tap(key::ESCAPE);
    d.blank()?;
    d.voice(1)?;
    for c in "zzcb".chars() {
        d.m.tap(letter(c));
        d.press(key::DOWN, 3);
    }
    d.first_wish()?;
    ensure(
        d.wish() == 0 && d.byte("keeper_state") == 2 && hits(&d.pattern(DRAFT), 3) >= 4,
        format!(
            "a bass alone was not answered with a tune: {} {:?}",
            d.wish(),
            &d.pattern(0).0[..14]
        ),
    )?;
    d.say("a bass alone is answered with a tune");

    // ask for what cannot be: say so, and change nothing
    d.m.tap(key::ESCAPE);
    d.blank()?;
    d.voice(3)?;
    for c in "qet".chars() {
        d.m.tap(letter(c));
    }
    let song = d.song();
    d.brief(0)?;
    d.first_wish()?;
    d.says("THERE IS NO BASS TO ANSWER YET")?;
    ensure(
        d.byte("keeper_state") == 0 && d.song()[1024..] == song[1024..],
        "it answered a bass that is not there",
    )?;
    d.say("without a bass the keeper says that there is none to answer");

    // F8 tells the place that sounds
    d.m.tap(key::ESCAPE);
    d.open(2)?;
    d.song_row(4)?;
    d.press(key::RIGHT, 2);
    d.ask()?;
    d.f(8);
    let mut seen: Vec<String> = Vec::new();
    for _ in 0..1400 {
        d.m.run(1);
        let status = d.status();
        ensure(
            !status.contains("NOT IN SONG"),
            format!("while A, the draft and B play it says {status}"),
        )?;
        let here = status.get(21..39).unwrap_or_default().trim().to_string();
        if d.byte("playing") == 3 && !seen.contains(&here) {
            seen.push(here);
        }
    }
    let places = seen.iter().filter(|s| s.starts_with("PLACE 0")).count();
    ensure(
        places >= 2 && seen.iter().any(|s| s == "DRAFT"),
        format!("F8 showed {seen:?}"),
    )?;
    d.say(&format!("F8 names what sounds: {}", seen.join(", ")));
    d.stop()?;

    // F3 again comes back to the question, and never to the pattern
    d.panel(3);
    d.row(6)?;
    d.f(3);
    ensure(
        d.byte("panel_focus") != 0 && d.word("panel_row") == 8,
        "F3 in the keeper's panel left it",
    )?;
    for (key, words) in [('2', "VOICE 2 IS LOCKED"), ('2', "VOICE 2 IS OPEN AGAIN")] {
        d.m.tap(letter(key));
        d.says(words)?;
    }
    d.m.run(8);
    let line = d.panel_line(4);
    ensure(
        line.contains("TAKE 1 SHOWN, 1 OF 1"),
        format!("the row of takes says {line}"),
    )?;
    d.say("F3 stays with the question; a lock and its end are told apart; the take is named");
    Ok(())
}

fn spoil(path: &Path, track: usize) -> Step {
    let text = |e: std::io::Error| Fault::Fail(e.to_string());
    let mut image = std::fs::read(path).map_err(text)?;
    image[track * adf::TRACK + 1500] ^= 0x40;
    std::fs::write(path, image).map_err(text)
}

/// Shelves with one name, an emptied shelf and its way back, the last song on the title, and
/// what is said when a copy, or the list, is damaged.
pub(super) fn care() -> Step {
    let mut d = Desk::start("care")?;
    let path = PathBuf::from(DIR).join("care.adf");
    d.blank()?;
    d.rename("SALT AND NEON")?;
    d.m.tap(key::ESCAPE);
    d.letters("q");
    d.save(0)?;
    d.m.tap(key::ESCAPE);
    d.letters("et");
    d.save(1)?;
    d.panel(6);
    d.m.run(8);
    let rows = [d.panel_line(5), d.panel_line(6)];
    ensure(
        rows[0] != rows[1].replace("OPEN 2", "OPEN 1") && rows.iter().all(|r| r.contains('#')),
        format!("two shelves look alike: {rows:?}"),
    )?;
    d.row(6)?;
    d.says("2: SALT AND NEON, 1 PLACE, 125 BPM, SAVE 2. DEL EMPTIES IT.")?;
    d.picture("alike")?;
    d.say(&format!(
        "shelves of one name are told apart: {} and {}",
        rows[0], rows[1]
    ));

    // emptying asks, and can be taken back after a cold boot
    let image = std::fs::read(&path).map_err(|e| Fault::Fail(e.to_string()))?;
    d.m.tap(key::DELETE);
    d.says("DEL AGAIN EMPTIES THIS SHELF")?;
    d.m.tap(key::UP);
    d.m.tap(key::DOWN);
    d.m.tap(key::DELETE);
    d.says("DEL AGAIN EMPTIES THIS SHELF")?;
    ensure(
        std::fs::read(&path).ok().as_ref() == Some(&image),
        "the disk was written before the second yes",
    )?;
    d.m.tap(key::DELETE);
    d.until("the drive to stop", 1500, |d| d.byte("drive_running") == 0)?;
    d.m.run(10);
    d.says("EMPTIED. RETURN BRINGS IT BACK")?;
    ensure(
        d.panel_line(6).contains("- EMPTIED -") && d.byte("unsaved") != 0,
        format!("the shelf says {}", d.panel_line(6)),
    )?;
    d.picture("emptied")?;
    let after = std::fs::read(&path).map_err(|e| Fault::Fail(e.to_string()))?;
    let songs = build::SAVE_TRACK * adf::TRACK..build::MEMORY_TRACK * adf::TRACK;
    ensure(
        after[songs.clone()] == image[songs],
        "emptying a shelf wrote over a song",
    )?;
    drop(d);
    let mut d = Desk::start_on("care", &path)?;
    d.panel(6);
    d.row(6)?;
    d.m.tap(key::RETURN);
    d.until("the drive to stop", 1500, |d| d.byte("drive_running") == 0)?;
    d.m.run(10);
    d.says("THE SONG IS ON ITS SHELF AGAIN")?;
    d.open(6)?;
    ensure(
        d.here().0.iter().flatten().filter(|c| c.note != 0).count() == 3,
        "another song came back",
    )?;
    d.say("DEL twice empties a shelf, no song is overwritten, and RETURN brings it back after a cold boot");
    drop(d);

    // the title offers it by name, and RETURN goes on with it
    let mut d = Desk::boot("care", &path, Power::Bench, &[])?;
    d.title()?;
    d.m.run(150);
    d.picture("title")?;
    d.m.tap(key::RETURN);
    d.until("the last song", 900, |d| {
        d.title_text() == "SALT AND NEON"
            && d.byte("home_last") == 2
            && d.byte("drive_running") == 0
    })?;
    d.m.run(20);
    ensure(
        d.here().0.iter().flatten().filter(|c| c.note != 0).count() == 3,
        "RETURN on the title opened another song",
    )?;
    d.say("the title offers the last song by name, and RETURN goes on with it");

    // the newest copy of shelf 2 goes bad
    d.m.tap(key::ESCAPE);
    let before = d.here();
    d.letters("u");
    let last = d.here();
    ensure(before != last, "no note was written")?;
    d.save(1)?;
    let newest = usize::from(d.bytes("memory_copy", 1, 1)[0] & 1);
    drop(d);
    let whole = std::fs::read(&path).map_err(|e| Fault::Fail(e.to_string()))?;
    spoil(&path, build::SAVE_TRACK + (2 + newest) * build::SONG_TRACKS)?;
    let mut d = Desk::start_on("care", &path)?;
    d.open(6)?;
    d.says("THE LAST SAVE ON THIS SHELF IS DAMAGED. THIS IS THE ONE BEFORE IT.")?;
    ensure(d.here() == before, "that is not the save before it")?;
    d.picture("older")?;
    d.say("a damaged last save is named when the one before it opens");
    drop(d);

    // the newest list goes bad: the other one knows less, the songs know better
    std::fs::write(&path, &whole).map_err(|e| Fault::Fail(e.to_string()))?;
    let long = |t: usize| {
        let at = t * adf::TRACK + 8;
        u32::from_be_bytes(whole[at..at + 4].try_into().unwrap())
    };
    let side = usize::from(long(build::MEMORY_TRACK + 1) > long(build::MEMORY_TRACK));
    spoil(&path, build::MEMORY_TRACK + side)?;
    let mut d = Desk::boot("care", &path, Power::Bench, &[])?;
    d.title()?;
    d.desk()?;
    let said = d.message();
    d.open(6)?;
    ensure(
        d.here() == last,
        "with the newest list damaged the last save is not found",
    )?;
    ensure(!said.is_empty(), "the damaged list was not mentioned")?;
    d.say(&format!(
        "with the newest list damaged the last save is found, and it says {said:?}"
    ));

    drop(d);

    // the same, wiped to zeros, on a disk that was saved to only twice
    let first = path;
    let path = shipped("care-wiped")?;
    {
        let mut d = Desk::start_on("care", &path)?;
        d.blank()?;
        d.letters("q");
        d.save(0)?;
        d.m.tap(key::ESCAPE);
        d.letters("u");
        d.save(0)?;
        ensure(d.long("memory_serial") == 2, "not the second list")?;
    }
    let mut wiped = std::fs::read(&path).map_err(|e| Fault::Fail(e.to_string()))?;
    let at = build::MEMORY_TRACK * adf::TRACK;
    wiped[at..at + adf::TRACK].fill(0);
    std::fs::write(&path, &wiped).map_err(|e| Fault::Fail(e.to_string()))?;
    let mut d = Desk::boot("care", &path, Power::Bench, &[])?;
    d.title()?;
    d.desk()?;
    d.says("THE LIST OF SHELVES WAS HURT. IT IS MADE AGAIN FROM THE SONGS THEMSELVES.")?;
    d.open(5)?;
    ensure(
        d.here().0.iter().flatten().filter(|c| c.note != 0).count() == 2,
        "behind a wiped list the last save is not found",
    )?;
    d.say("a list wiped to zeros does not hide the last save either");
    drop(d);
    let path = first;
    std::fs::write(&path, &whole).map_err(|e| Fault::Fail(e.to_string()))?;
    let mut d = Desk::start_on("care", &path)?;
    d.open(6)?;

    // a disk that comes out early or late is called no disk, and soon
    let mut waits = Vec::new();
    for after in [5u64, 60, 150, 240] {
        d.m.tap(key::ESCAPE);
        d.letters("u");
        let song = d.song();
        d.panel(6);
        d.row(11)?;
        d.m.tap(key::RETURN);
        d.m.run(after);
        let busy = d.byte("drive_running") != 0;
        ensure(d.m.eject(), "the core has no drive door")?;
        let from = d.m.frames;
        d.until("an end to the writing", 1500, |d| {
            d.byte("drive_running") == 0
        })?;
        println!(
            "  care: pulled out after {after} frames, {} more, {}",
            d.m.frames - from,
            d.message()
        );
        waits.push(d.m.frames - from);
        d.m.run(8);
        if busy {
            d.says("THERE IS NO DISK IN THE DRIVE")?;
        }
        ensure(d.song()[1024..] == song[1024..], "the song was harmed")?;
        ensure(d.m.insert(&path), "the disk did not go in")?;
        d.m.run(100);
    }
    d.save(1)?;
    d.say(&format!(
        "a disk pulled out while saving is called missing within {} frames, and a save after that works",
        waits.iter().max().unwrap()
    ));
    Ok(())
}

/// Every word of the top and bottom lines answers a click, also while a panel is open, and
/// sounds that would fail you say so.
pub(super) fn pointing() -> Step {
    let mut d = Desk::start("pointing")?;
    d.blank()?;
    let top = 2 * (54 + 5);
    let at = |column: i32| 8 * column + 2;
    let tempo = d.word("song_tempo");
    d.click(at(57), top)?;
    ensure(
        d.word("song_tempo") == tempo + 1,
        "a click right of the tempo",
    )?;
    d.says(&format!("TEMPO {}. LEFT HALF SLOWER", tempo + 1))?;
    d.click(at(52), top)?;
    d.click(at(52), top)?;
    ensure(d.word("song_tempo") == tempo - 1, "a click on the tempo")?;
    d.m.chord(key::LCTRL, letter('z'));
    ensure(d.word("song_tempo") != tempo - 1, "undo forgot the tempo")?;
    let octave = d.word("octave");
    d.click(at(63), top)?;
    ensure(d.word("octave") == 1 - octave, "a click on OCT")?;
    d.picture("top")?;
    d.say("place, tempo and octave at the top answer a click, and undo knows it");

    // the first click outside a panel does what it says
    d.panel(5);
    ensure(d.byte("panel_focus") != 0, "F5 has no focus")?;
    d.point(8 * 20, 2 * (54 + 100))?;
    let before = (d.word("edit_voice"), d.word("edit_row"));
    d.click(8 * 20, 2 * (54 + 100))?;
    ensure(
        d.byte("panel_focus") == 0 && (d.word("edit_voice"), d.word("edit_row")) != before,
        "the first click beside a panel only left it",
    )?;
    d.panel(5);
    let playing = d.byte("playing");
    d.click(8 * 65, 2 * (54 + 195))?;
    ensure(
        d.byte("playing") != playing,
        "SPACE PLAYS OR STOPS is dead to the mouse",
    )?;
    d.stop()?;
    d.click(8 * 48, 2 * (54 + 195))?;
    ensure(
        d.byte("panel_focus") == 0,
        "ESC PATTERN is dead to the mouse",
    )?;
    d.say("the first click beside a panel already acts, and the line below it can be clicked");

    // a chord with a note outside the key
    d.blank()?;
    for c in "qwert".chars() {
        d.m.tap(letter(c)); // C D E F G
    }
    d.voice(2)?;
    for _ in 0..16 {
        if d.word("sound") == 9 {
            break;
        }
        d.m.tap(letter('='));
    }
    ensure(d.word("sound") == 9, "PAD MAJOR is not to be had")?;
    d.letters("t");
    d.says("THIS SOUND IS A CHORD, AND HERE IT HAS F# IN IT. THE REST IS IN C MAJOR.")?;
    d.picture("chord")?;
    d.letters("q");
    d.m.run(6);
    ensure(
        !d.message().contains("THIS SOUND IS A CHORD"),
        "a chord that fits is called wrong",
    )?;
    d.say("PAD MAJOR on G is said to bring an F# into C major, and on C nothing is said");

    // a slow start on a drum
    d.voice(0)?;
    d.f(4);
    d.f(4);
    ensure(
        d.word("panel") == 6,
        "F4 twice does not open the shape of a sound",
    )?;
    for _ in 0..16 {
        if d.panel_line(d.word("panel_row").into())
            .contains("SLOW START")
        {
            break;
        }
        d.m.tap(key::DOWN);
    }
    let mut warned = 0;
    for n in 1..=9 {
        d.m.tap(key::RIGHT);
        d.m.run(8);
        if d.message().contains("IT STAYS NEARLY SILENT") && warned == 0 {
            warned = n;
            d.picture("slow")?;
        }
    }
    ensure(
        (2..=8).contains(&warned),
        format!("a slow kick is mentioned at {warned}"),
    )?;
    d.say(&format!(
        "a slow start longer than the sound is mentioned, for the kick from {warned} on"
    ));
    Ok(())
}

/// Likings of this very session count before any save: the take after a draft that was let go
/// takes other ways.
pub(super) fn other_ways() -> Step {
    let mut d = Desk::start("other-ways")?;
    d.open(3)?;
    d.song_row(4)?;
    d.press(key::RIGHT, 2);
    let mut same = 0;
    for brief in 0..4 {
        d.brief(brief)?;
        d.ask()?;
        let asked = d.bytes("used_shapes", 0, TOOLS);
        d.row(13)?;
        d.m.tap(key::RETURN);
        d.says("NEXT TIME I TRY OTHER WAYS FIRST")?;
        d.ask()?;
        let next = d.bytes("used_shapes", 0, TOOLS);
        same += usize::from(asked == next);
        let (old, new): (Vec<u8>, Vec<u8>) = asked
            .iter()
            .zip(&next)
            .filter(|(a, b)| **a != 0 && **b != 0)
            .unzip();
        ensure(
            old != new,
            format!("wish {brief}: the next take went the same ways, {asked:?}"),
        )?;
        d.row(13)?;
        d.m.tap(key::RETURN);
    }
    ensure(same == 0, "letting go changed nothing")?;
    d.say("after LET IT GO the next take goes other ways at once, for each of four wishes");
    Ok(())
}
