//! Stages of `patternb verify` that search for broken promises: notes lost without a way back,
//! words that are not true, wishes that give the same bridge, notes that never end.
use super::check::*;
use super::desk::{CTRL, cells_apart, letter, struck};
use super::songs::{self, Pattern, ROWS};
use super::{adf, build};
use crate::retro::key;
use std::path::Path;

const ALT: u32 = 308;
const OFFER: u8 = 2;
const WORKING: u8 = 1;

/// Everything somebody could miss: the song, the draft, and what belongs to the draft.
#[derive(Clone, PartialEq)]
struct Work {
    song: Vec<u8>,
    draft: Vec<u8>,
    card: Vec<u8>,
    learned: Vec<u8>,
}

impl Desk {
    fn work(&self) -> Work {
        let mut song = self.kept();
        song[92 - 12..100 - 12].fill(0); // the sound under the hand, and the stamp of a save
        Work {
            song,
            draft: self.bytes("patterns", DRAFT * 1024, 1024),
            card: self.bytes("draft_card", 0, self.at("card_end") - self.at("draft_card")),
            learned: [
                self.tastes(),
                self.bytes("memory_let_go", 0, 2),
                self.bytes("memory_kept", 0, 2),
            ]
            .concat(),
        }
    }
    fn offer(&self) -> bool {
        self.byte("keeper_state") == OFFER
    }
    fn go_to_pattern(&mut self) {
        if self.byte("panel_focus") != 0 {
            self.m.tap(key::ESCAPE);
        }
        if self.byte("panel_focus") != 0 {
            self.m.tap(key::ESCAPE); // from a page inside a panel it takes two
        }
    }
    fn shift(&mut self, code: u32) {
        self.m.chord(key::LSHIFT, code);
    }
}

type Move = fn(&mut Desk) -> Step;

fn on_song(d: &mut Desk, row: u16, press: u32) -> Step {
    d.song_row(row)?;
    d.m.tap(press);
    Ok(())
}
fn on_keeper(d: &mut Desk, row: u16, press: u32) -> Step {
    d.panel(3);
    d.row(row)?;
    d.m.tap(press);
    d.m.run(8);
    Ok(())
}
fn nothing(_: &mut Desk) -> Step {
    Ok(())
}
fn note_cell(d: &mut Desk) -> Step {
    d.go_to_pattern();
    while d.word("edit_field") != 0 {
        d.m.tap(key::LEFT);
    }
    Ok(())
}
fn effect_cell(d: &mut Desk) -> Step {
    note_cell(d)?;
    d.press(key::RIGHT, 2);
    Ok(())
}
fn a_draft(d: &mut Desk) -> Step {
    if !d.offer() {
        d.ask()?;
    }
    d.go_to_pattern();
    d.letters("zx");
    Ok(())
}

fn two_takes(d: &mut Desk) -> Step {
    a_draft(d)?;
    d.ask()?;
    d.go_to_pattern();
    d.letters("m");
    Ok(())
}

/// Every way to replace or discard notes. Each is undone exactly and done again exactly.
const WAYS: &[(&str, Move, Move)] = &[
    ("a note over a note", note_cell, |d| {
        d.letters("t");
        Ok(())
    }),
    ("a silence over a note", note_cell, |d| {
        d.letters("1");
        Ok(())
    }),
    ("a click on the piano", note_cell, |d| {
        d.click(8 * 20, 2 * (54 + 175 + 14))
    }),
    ("an effect digit", effect_cell, |d| {
        d.letters("c");
        Ok(())
    }),
    ("DEL on a note", note_cell, |d| {
        d.letters("qw");
        d.press(key::UP, 2);
        d.m.tap(key::DELETE);
        Ok(())
    }),
    ("BACKSPACE", note_cell, |d| {
        d.letters("q");
        d.m.tap(key::BACKSPACE);
        d.letters("e");
        Ok(())
    }),
    ("live writing", note_cell, |d| {
        d.m.tap(key::RETURN);
        d.f(2);
        d.m.run(20);
        d.letters("t");
        d.m.tap(key::SPACE);
        Ok(())
    }),
    ("DEL on a block", note_cell, |d| {
        d.ctrl('a');
        d.ctrl('a');
        d.m.tap(key::DELETE);
        Ok(())
    }),
    ("cut", note_cell, |d| {
        d.ctrl('a');
        d.ctrl('x');
        Ok(())
    }),
    (
        "putting a block down",
        |d| {
            d.go_to_pattern();
            d.ctrl('c');
            d.m.tap(key::TAB);
            Ok(())
        },
        |d| {
            d.ctrl('v');
            Ok(())
        },
    ),
    ("transposing", note_cell, |d| {
        d.ctrl('a');
        d.ctrl('a');
        d.m.chord(CTRL, key::UP);
        d.m.tap(key::ESCAPE);
        Ok(())
    }),
    ("a row in", note_cell, |d| {
        d.m.chord(CTRL, key::RETURN);
        Ok(())
    }),
    ("a row out", note_cell, |d| {
        d.m.chord(CTRL, key::DELETE);
        Ok(())
    }),
    ("CLEAR THIS PATTERN", nothing, |d| {
        on_song(d, 9, key::RETURN)
    }),
    ("REMOVE THIS PLACE", nothing, |d| on_song(d, 7, key::RETURN)),
    ("PATTERN HERE", nothing, |d| on_song(d, 5, key::RIGHT)),
    ("COPY INTO A NEW PATTERN", nothing, |d| {
        on_song(d, 8, key::RETURN)
    }),
    ("the tempo", nothing, |d| on_song(d, 2, key::RIGHT)),
    ("a new name", nothing, |d| d.rename("OTHER")),
    ("the shape of a sound", nothing, |d| {
        d.go_to_pattern();
        d.f(4);
        d.f(4);
        d.row(5)?;
        d.press(key::RIGHT, 1);
        Ok(())
    }),
    ("a first draft", nothing, Desk::ask),
    ("notes in a draft", a_draft, |d| {
        d.letters("c");
        Ok(())
    }),
    ("another take over an edited draft", a_draft, Desk::ask),
    ("another wish over an edited draft", a_draft, |d| {
        d.brief((d.byte("keeper_context") + 1) % 4)?;
        d.ask()
    }),
    ("an earlier take", two_takes, |d| on_keeper(d, 4, key::LEFT)),
    (
        "a later take",
        |d| {
            two_takes(d)?;
            on_keeper(d, 4, key::LEFT)
        },
        |d| on_keeper(d, 4, key::RIGHT),
    ),
    ("CLEAR while a draft is in view", a_draft, |d| {
        on_song(d, 9, key::RETURN)
    }),
    ("LET IT GO", a_draft, |d| on_keeper(d, 13, key::RETURN)),
    (
        "a take called back after letting go",
        |d| {
            a_draft(d)?;
            on_keeper(d, 13, key::RETURN)
        },
        |d| on_keeper(d, 4, key::RETURN),
    ),
    ("KEEP IT IN THE SONG", a_draft, |d| {
        on_keeper(d, 11, key::RETURN)
    }),
];

/// Every way to replace or discard notes either asks first or can be undone exactly.
pub(super) fn nothing_lost() -> Step {
    let mut d = Desk::start("nothing-lost")?;
    // the case that was found: notes typed into a draft, and another take asked for
    a_draft(&mut d)?;
    let mine = d.work();
    d.ask()?;
    ensure(d.work().draft != mine.draft, "the second take is the first")?;
    d.picture("another")?;
    d.ctrl('z');
    d.says("TAKE 1 IS ON OFFER, JUST AS YOU LEFT IT")?;
    ensure(
        d.work() == mine,
        "the notes typed into the draft did not come back",
    )?;
    d.picture("back")?;
    d.say("notes typed into a draft survive another take");

    for (name, before, act) in WAYS {
        before(&mut d)?;
        if d.byte("playing") != 0 {
            d.stop()?;
        }
        let was = d.work();
        let steps = d.word("hist_now");
        act(&mut d)?;
        d.m.run(5);
        let now = d.work();
        ensure(now != was, format!("{name}: nothing happened"))?;
        let made = {
            // how many steps that took
            let mut n = 0;
            while d.word("hist_now") != steps {
                d.ctrl('z');
                n += 1;
                ensure(n < 12, format!("{name}: undo never came back to the start"))?;
            }
            n
        };
        ensure(made > 0, format!("{name}: changed notes without a step"))?;
        ensure(d.work() == was, format!("{name}: undo is not exact"))?;
        for _ in 0..made {
            d.ctrl('y');
        }
        ensure(d.work() == now, format!("{name}: redo is not exact"))?;
        for _ in 0..made {
            d.ctrl('z'); // so that the next way finds the notes there
        }
        ensure(
            d.work() == was,
            format!("{name}: the second undo is not exact"),
        )?;
    }
    d.say(&format!(
        "{} ways to replace or discard notes, each undone and done again exactly",
        WAYS.len()
    ));

    // stopping the keeper half way gives back the draft it was replacing
    a_draft(&mut d)?;
    let mine = d.work();
    d.panel(3);
    d.row(8)?;
    d.m.tap(key::RETURN);
    d.m.run(40);
    ensure(
        d.byte("keeper_state") == WORKING,
        "the keeper was too quick",
    )?;
    d.m.tap(key::RETURN);
    d.says("THE DRAFT YOU HAD IS STILL HERE")?;
    ensure(d.work() == mine, "stopping the keeper lost the draft")?;
    // and so does a show in between
    d.f(10);
    d.until("the performance", 200, |d| {
        d.long("frame_hook") == d.at("ripple_water") as u32 && d.byte("playing") == 1
    })?;
    d.m.run(60);
    d.m.tap(key::ESCAPE);
    d.until("the desk again", 300, |d| {
        d.long("frame_hook") == d.at("desk_frame") as u32 && d.word("fade_level") == 16
    })?;
    ensure(d.work() == mine, "the show lost the draft")?;
    d.say("stopping the keeper, or the show, leaves the draft on offer");

    // what undo cannot reach must ask
    let asks = |d: &mut Desk, row: u16, words: &str| -> Step {
        let (was, opened, serial) = (d.work(), d.long("song_opened"), d.long("memory_serial"));
        d.panel(6);
        d.m.tap(key::DOWN);
        d.row(row)?;
        d.m.tap(key::RETURN);
        d.m.run(60);
        d.says(words)?;
        ensure(
            d.work() == was
                && d.long("song_opened") == opened
                && d.long("memory_serial") == serial
                && words.contains("RETURN AGAIN"),
            format!("row {row} of the disk panel did not wait for a yes"),
        )
    };
    for row in [2, 3, 4] {
        asks(
            &mut d,
            row,
            "NEITHER THE SONG NOR THE DRAFT IS SAVED. RETURN AGAIN",
        )?;
    }
    d.save(0)?;
    for row in [2, 3, 4, 5] {
        asks(
            &mut d,
            row,
            "THE KEEPER'S DRAFT IS NOT KEPT YET. RETURN AGAIN",
        )?;
    }
    on_keeper(&mut d, 13, key::RETURN)?;
    d.go_to_pattern();
    d.letters("t");
    for row in [2, 3, 4, 5] {
        asks(
            &mut d,
            row,
            "THE SONG ON THE DESK IS NOT SAVED. RETURN AGAIN",
        )?;
    }
    d.open(4)?;
    asks(&mut d, 10, "ANOTHER SONG LIVES ON THAT SHELF. RETURN AGAIN")?;
    d.say("opening over unsaved notes or a draft, and saving over another song, ask first");

    // eight earlier takes, each as it was left
    d.open(2)?;
    let mut left = Vec::new();
    for n in 0..9 {
        d.ask()?;
        d.go_to_pattern();
        d.letters(&"qwertyuio"[n..=n]);
        left.push(d.work().draft);
    }
    d.panel(3);
    ensure(
        d.panel_line(4).contains("TAKE 9 SHOWN, 9 OF 9"),
        format!("the panel says {}", d.panel_line(4)),
    )?;
    d.row(4)?;
    for n in (0..8).rev() {
        d.m.tap(key::LEFT);
        d.m.run(8);
        ensure(
            d.work().draft == left[n],
            format!("take {} came back different", n + 1),
        )?;
    }
    d.m.tap(key::LEFT);
    d.says("THERE IS NO EARLIER TAKE")?;
    for was in &left[1..] {
        d.m.tap(key::RIGHT);
        d.m.run(8);
        ensure(d.work().draft == *was, "a later take came back different")?;
    }
    d.say("nine takes in a row, each called back exactly as it was left");

    // the whole list of steps stays readable
    d.row(7)?;
    d.m.tap(key::RETURN);
    d.m.run(4);
    let count = usize::from(d.word("steps_count"));
    ensure(
        d.panel_line(0) == "WHAT IT DID IN TAKE 9" && (5..=15).contains(&count),
        format!("the list begins {} with {count} steps", d.panel_line(0)),
    )?;
    for n in 1..=count {
        let (row, full) = (d.panel_line(n), d.message());
        ensure(
            row.starts_with(&format!("{n:02} ")) && full.starts_with(&format!("{n:02}  ")),
            format!("step {n} reads \"{row}\" and \"{full}\""),
        )?;
        if n == 3 {
            d.picture("steps")?;
        }
        d.m.tap(key::DOWN);
    }
    // the longest counts behind every sentence: none may be cut off at the edge
    let (card, first) = (d.at("card_steps"), d.bytes("card_steps", 0, 4));
    for shape in 4..TOOLS as u8 * 4 {
        for more in [0x00, 0x40, 0x80] {
            d.m.poke(card, &[shape, more, 0x81, 0x00]); // eight settled, 256 cells
            if d.step_words(0).words.starts_with("LISTEN") {
                // it has one way, counts tries, and moves no note
                d.m.poke(card, &[shape / 4 * 4, 0, 0x01, 0x00]);
            }
            d.m.tap(key::DOWN);
            d.m.tap(key::UP);
            d.m.run(4);
            let (full, words) = (d.message(), d.step_words(0).words);
            let words = words.replace('\t', "  ");
            let rest = full.strip_prefix(&format!("01  {}", words.trim_end()));
            ensure(
                rest.is_some_and(|r| {
                    ["", "  CELLS: 256", " 256"].iter().any(|cells| {
                        r.strip_prefix(", OCTAVE DOWN")
                            .or(r.strip_prefix(", OCTAVE UP"))
                            .unwrap_or(r)
                            .strip_prefix(cells)
                            .is_some_and(|r| r.is_empty() || r == "  ON CHORD: 8")
                    })
                }),
                format!("a step is cut off: {full:?}"),
            )?;
        }
    }
    d.m.poke(card, &first);
    d.m.tap(key::ESCAPE);
    ensure(d.word("panel") == 0, "ESC did not go back to the keeper")?;
    d.say(&format!("all {count} steps of a take can be read again"));
    Ok(())
}

// ---- Words that must be true ----

/// What was so before the key that brought the words.
struct Was {
    work: Work,
    now: u16,
    note: u8,
    places: u16,
    /// The keeper was writing.
    pen: bool,
}
type Truth = fn(&Desk, &Was) -> bool;

fn head(d: &Desk, at: usize) -> u16 {
    d.word_at("song_header", at)
}
fn in_place(d: &Desk) -> bool {
    let order = d.bytes("song_header", 128, 64);
    d.byte("play_pattern") == order[usize::from(d.word("song_place"))]
}
fn stepped(d: &Desk, w: &Was) -> bool {
    d.word("hist_now") != w.now && d.word("hist_now") == d.word("hist_top")
}
fn rests(d: &Desk) -> bool {
    d.byte("playing") == 0
}
fn asked(d: &Desk, w: &Was) -> bool {
    d.byte("sure_of") != 0 && same(d, w)
}
/// Nothing changed. What the keeper writes meanwhile is not the doing of this key.
fn same(d: &Desk, w: &Was) -> bool {
    let now = d.work();
    now.song == w.work.song && (w.pen || now == w.work)
}

/// Every message of the desk, by its label, and what must be so while it is on the screen.
/// A label that is missing here fails the unit test below.
const TRUTHS: &[(&str, Truth)] = &[
    ("m_ready", |d, _| rests(d) && d.byte("panel_focus") == 0),
    ("m_play_along", |d, _| !rests(d) && d.byte("armed") == 0),
    ("m_list_again", |d, _| {
        d.bytes("memory_shelves", 0, 80).iter().any(|&b| b != 0)
    }),
    ("m_list_lost", |d, _| {
        d.bytes("memory_shelves", 0, 80).iter().all(|&b| b == 0)
    }),
    ("m_over", |d, w| stepped(d, w) && (w.note != 0 || !rests(d))),
    ("m_full_free", |d, w| same(d, w) && head(d, 18) == 26),
    ("m_no_place", |d, _| !in_place(d)),
    ("m_first_pattern", |d, _| d.byte("play_pattern") == 0),
    ("m_last_pattern", |d, _| {
        u16::from(d.byte("play_pattern")) + 1 == head(d, 18)
    }),
    ("m_alt", same),
    ("m_fx_stop", |d, w| !rests(d) && same(d, w)),
    ("m_shape", |d, _| d.word("panel") == 6),
    ("m_reading", |d, _| d.byte("drive_running") != 0),
    ("m_writing", |d, _| d.byte("drive_running") != 0),
    ("m_saved", |d, _| d.byte("unsaved") == 0 && !d.offer()),
    ("m_protected", same),
    ("m_write_bad", same),
    ("m_read_bad", same),
    ("m_loaded", |d, _| rests(d) && d.byte("unsaved") == 0),
    ("m_nothing", same),
    ("m_undone", |d, _| d.word("hist_now") != d.word("hist_top")),
    ("m_redone", |d, w| d.word("hist_now") != w.now),
    ("m_no_redo", |d, w| {
        same(d, w) && d.word("hist_now") == d.word("hist_top")
    }),
    ("m_no_undo", |d, w| {
        same(d, w) && d.word("hist_now") == d.word("hist_tail")
    }),
    ("m_full", |d, w| same(d, w) && head(d, 18) == 26),
    ("m_long", |d, w| same(d, w) && head(d, 16) == 64),
    ("m_short", |d, w| same(d, w) && head(d, 16) == 1),
    ("m_copied", |d, w| same(d, w) && d.word("clip_rows") != 0),
    ("m_cut", |d, _| d.word("clip_rows") != 0),
    ("m_wiped", |d, _| d.byte("mark_kind") == 0),
    ("m_pasted", |d, _| d.word("clip_rows") != 0),
    ("m_pasted_cut", |d, _| d.word("clip_rows") != 0),
    ("m_no_clip", |d, w| same(d, w) && d.word("clip_rows") == 0),
    ("m_marking", |d, _| d.byte("mark_kind") == 1),
    ("m_unmarked", |d, _| d.byte("mark_kind") == 0),
    ("m_mark_voice", |d, _| d.byte("mark_kind") == 2),
    ("m_mark_all", |d, _| d.byte("mark_kind") == 3),
    ("m_stop_first", |d, w| !rests(d) && same(d, w)),
    ("m_too_far", same),
    ("m_no_notes", same),
    ("m_moved", stepped),
    ("m_row_in", |d, _| rests(d)),
    ("m_row_out", |d, _| rests(d)),
    ("m_step", |d, _| {
        d.message().ends_with(&format!(" {}.", d.word("edit_step")))
    }),
    ("m_armed", |d, _| rests(d) && d.byte("armed") != 0),
    ("m_armed_now", |d, _| !rests(d) && d.byte("armed") != 0),
    ("m_disarmed", |d, _| d.byte("armed") == 0),
    ("m_blank", |d, _| {
        d.byte("panel_focus") == 0 && head(d, 18) == 1 && d.byte("unsaved") == 0
    }),
    ("m_renamed", |d, w| {
        d.byte("renaming") == 0 && head(d, 16) == w.places
    }),
    ("m_other_disk", same),
    ("m_disk_gone", same),
    ("m_sure_open", |d, w| {
        asked(d, w) && d.byte("unsaved") != 0 && !d.offer()
    }),
    ("m_sure_both", |d, w| {
        asked(d, w) && d.byte("unsaved") != 0 && d.byte("keeper_state") != 0
    }),
    ("m_sure_save", asked),
    ("m_sure_version", asked),
    ("m_sure_draft", |d, w| {
        asked(d, w) && d.byte("unsaved") == 0 && d.byte("keeper_state") != 0
    }),
    ("m_saved_draft", |d, _| d.byte("unsaved") == 0 && d.offer()),
    ("m_no_disk", same),
    ("m_pick_shelf", |d, _| {
        d.word("panel") == 3 && d.byte("home_last") == 0
    }),
    ("m_pick_full", |d, _| {
        d.word("panel") == 3 && d.byte("home_last") == 0
    }),
    ("m_from_top", |d, _| d.byte("playing") == 1),
    ("m_from_here", |d, _| !rests(d)),
    ("m_from_place", |d, _| d.byte("playing") == 1),
    ("m_looping", |d, _| d.byte("playing") == 2),
    ("m_playing", |d, _| !rests(d)),
    ("m_stopped", |d, _| rests(d) && d.byte("panel_focus") == 0),
    ("m_stopped_panel", |d, _| {
        rests(d) && d.byte("panel_focus") != 0
    }),
    ("m_needle", |d, _| !rests(d)),
    ("m_heard", |d, w| {
        !rests(d) && d.byte("armed") == 0 && same(d, w)
    }),
    ("m_not_armed", |d, w| {
        !rests(d) && d.byte("armed") == 0 && same(d, w)
    }),
    ("m_too_high", |d, w| same(d, w) && d.word("octave") == 1),
    ("m_no_key", same),
    ("m_digits", |d, w| same(d, w) && d.word("edit_field") != 0),
    ("m_end", |d, w| same(d, w) && d.byte("past_end") != 0),
    ("m_top", |d, w| same(d, w) && d.word("edit_row") == 0),
    ("m_low_octave", |d, _| d.word("octave") == 0),
    ("m_high_octave", |d, _| d.word("octave") == 1),
    ("m_octave_1", |d, _| d.word("octave") == 0),
    ("m_octave_2", |d, _| d.word("octave") == 1),
    ("m_control", same),
    ("m_is_muted", |d, _| mute_said(d, true)),
    ("m_is_heard", |d, _| mute_said(d, false)),
    ("m_help", |d, _| d.word("panel") == 4),
    ("m_panel_note", |d, w| {
        same(d, w) && d.byte("panel_focus") != 0
    }),
    ("m_panel_key", |d, w| {
        same(d, w) && d.byte("panel_focus") != 0
    }),
    ("m_sides", same),
    ("m_no_sides", same),
    ("m_no_further", same),
    ("m_first_place", |d, _| d.word("song_place") == 0),
    ("m_last_place", |d, _| {
        d.word("song_place") + 1 == head(d, 16)
    }),
    ("m_one_pattern", |d, w| same(d, w) && head(d, 18) == 1),
    ("m_no_pattern", same),
    ("m_inserted", |d, w| {
        stepped(d, w) && head(d, 16) == w.places + 1
    }),
    ("m_removed", |d, w| {
        stepped(d, w) && head(d, 16) + 1 == w.places
    }),
    ("m_cloned", |d, w| stepped(d, w) && in_place(d)),
    ("m_cleared", |d, _| {
        d.pattern(usize::from(d.byte("play_pattern"))) == Pattern::default()
    }),
    ("m_rename", |d, _| d.byte("renaming") != 0),
    ("m_name_long", |d, _| d.byte("renaming") != 0),
    ("m_name_empty", |d, _| d.byte("renaming") != 0),
    ("m_name_stays", |d, w| d.byte("renaming") == 0 && same(d, w)),
    ("n_busy", |d, _| d.byte("keeper_state") == WORKING),
    ("n_is_locked", |d, _| d.word("panel") == 0 && lock_said(d)),
    ("n_is_open", |d, _| d.word("panel") == 0 && !lock_said(d)),
    ("n_blank", |d, w| {
        // an end of a note, or an effect alone, is nothing to work with
        let empty = |side: &str| {
            let p = d.pattern(usize::from(d.byte(side)));
            !p.0.iter().flatten().any(struck)
        };
        // the band goes under A, any other wish may borrow from B; with a draft on offer the
        // panel already shows the wish of that one again
        let band = d.byte("keeper_context") == 4 || d.byte("keeper_state") == OFFER;
        same(d, w) && empty("draft_source") && (band || empty("keeper_next"))
    }),
    ("n_no_bass", same),
    ("n_no_tune", same),
    ("n_no_lift", same),
    ("n_no_notes", same),
    ("n_no_room", same),
    ("n_band_here", same),
    ("n_none_good", |d, _| d.byte("keeper_state") != WORKING),
    ("n_kept_end", |d, w| {
        d.byte("keeper_state") == 0 && head(d, 16) == w.places + 1
    }),
    ("m_older", |d, _| rests(d) && d.byte("unsaved") == 0),
    ("m_sure_empty", asked),
    ("m_emptying", |d, _| d.byte("drive_running") != 0),
    ("m_bringing", |d, _| d.byte("drive_running") != 0),
    ("m_emptied", |d, w| {
        same(d, w) && d.bytes("memory_copy", 0, 4).iter().any(|b| b & 0x80 != 0)
    }),
    ("m_back_again", same),
    ("m_is_emptied", |d, _| {
        d.word("panel") == 3 && d.bytes("memory_copy", 0, 4).iter().any(|b| b & 0x80 != 0)
    }),
    ("m_which_shelf", |d, w| same(d, w) && d.word("panel") == 3),
    ("m_del_empties", |d, _| {
        // "2: NAME, 12 PLACES, 100 BPM, SAVE 3. DEL EMPTIES IT."
        let shelf = usize::from(d.message().as_bytes()[0] - b'1');
        d.word("panel") == 3 && d.bytes("memory_shelves", shelf * 20, 1)[0] != 0
    }),
    ("m_slow_start", |d, _| d.word("panel") == 6),
    ("m_chord_has", stepped),
    ("m_tempo_end", |d, _| {
        d.message().contains(&format!(" {}.", head(d, 12)))
    }),
    ("n_now_a", |d, _| {
        !rests(d) && d.byte("play_pattern") != DRAFT as u8
    }),
    ("n_now_draft", |d, _| {
        !rests(d) && d.byte("play_pattern") == DRAFT as u8
    }),
    ("k_next_bar", |d, _| {
        !rests(d) && d.byte("switch_wanted") != 0
    }),
    ("n_show_a", |d, _| {
        rests(d) && d.offer() && d.byte("play_pattern") == d.byte("draft_source")
    }),
    ("n_show_draft", |d, _| {
        rests(d) && d.offer() && d.byte("play_pattern") == DRAFT as u8
    }),
    ("n_forgot", |d, _| d.word("memory_let_go") == 0),
    ("n_no_tastes", |d, _| d.word("memory_let_go") == 0),
    ("n_unknown", same),
    ("n_heard", |d, _| d.byte("keeper_state") == WORKING),
    ("n_ready", |d, _| d.offer() && d.byte("new_take") != 0),
    ("n_no_more", |d, _| d.offer() && d.byte("new_take") == 0),
    ("n_empty", |d, _| d.byte("keeper_state") != WORKING),
    ("n_stopped", |d, _| d.byte("keeper_state") == 0),
    ("n_stopped_offer", |d, _| d.offer()),
    ("n_dropped", |d, _| d.byte("keeper_state") == 0),
    ("n_kept", |d, w| {
        d.byte("keeper_state") == 0 && head(d, 16) == w.places + 1
    }),
    ("n_unkept", |d, w| d.offer() && head(d, 16) + 1 == w.places),
    ("n_is_back", |d, _| {
        d.offer()
            && d.message()
                .starts_with(&format!("TAKE {} ", d.byte("card_take") + 1))
    }),
    ("n_put_away", |d, _| {
        d.byte("keeper_state") == 0 && d.word("hist_now") != d.word("hist_top")
    }),
    ("n_first_take", same),
    ("n_last_take", same),
    ("n_no_draft", |d, _| d.byte("keeper_state") == 0),
    ("n_context", |d, _| d.byte("playing") == 3 && d.offer()),
];

/// "VOICE 2 IS LOCKED": is it?
fn lock_said(d: &Desk) -> bool {
    let voice = d.message().as_bytes()[6] - b'1';
    d.bytes("keeper_context", 2, 1)[0] >> voice & 1 != 0
}
/// "VOICE 2 IS SILENT": is it?
fn mute_said(d: &Desk, silent: bool) -> bool {
    let voice = usize::from(d.message().as_bytes()[6] - b'1');
    let size = (d.at("instruments") - d.at("channels")) / 4;
    (d.bytes("channels", voice * size + 25, 1)[0] != 0) == silent
}

/// Labels and texts of the desk's words, as the program has them. A sign of the typeface is '~'.
fn phrases() -> Vec<(String, String)> {
    ["words", "keeper_words"]
        .iter()
        .flat_map(|f| {
            std::fs::read_to_string(format!("asm/studio/{f}.s"))
                .unwrap_or_default()
                .lines()
                .filter_map(|l| {
                    let (label, rest) = l.split_once(": .asciz \"")?;
                    let mut text = rest.trim_end().trim_end_matches('"').to_string();
                    while let Some(at) = text.find("\\1") {
                        text.replace_range(at..at + 4, "~");
                    }
                    Some((label.to_string(), text))
                })
                .collect::<Vec<_>>()
        })
        .collect()
}
/// Parts of a longer line; the first part of that line carries the condition.
#[cfg(test)]
const PARTS: &[&str] = &[
    "m_full_free2",
    "m_copied_rows",
    "m_copied_end",
    "m_pasted_end",
    "m_moved_up",
    "m_moved_down",
    "m_step_end",
    "n_cells",
    "n_needless",
    "n_held",
    "n_borrowed",
    "n_brief",
    "n_lower",
    "n_higher",
    "n_settled",
    "n_no_walk",
    "m_chord_in",
    "m_chord_end",
];

struct Words(Vec<(String, String)>);
impl Words {
    fn read() -> Self {
        Self(
            phrases()
                .into_iter()
                .filter(|(l, _)| TRUTHS.iter().any(|t| t.0 == l))
                .collect(),
        )
    }
    /// The condition of what is on the message line, or None for a line without a claim.
    fn judge(&self, d: &Desk, was: &Was) -> Step<Option<&str>> {
        let seen = d.message();
        // the name of a sound, a step of the keeper, or nothing at all
        let plain = seen.is_empty()
            || (seen.starts_with("VOICE ") && seen.contains("  SOUND "))
            || (seen.as_bytes()[0].is_ascii_digit() && d.word("panel") == 5);
        if plain {
            return Ok(None);
        }
        let found = self
            .0
            .iter()
            .filter(|(_, text)| {
                // what the picture shows has no space at either end
                let text = text.trim();
                text.chars().count() > 3
                    && (0..seen.len()).any(|at| {
                        seen.is_char_boundary(at)
                            && seen[at..].chars().count() >= text.chars().count()
                            && seen[at..]
                                .chars()
                                .zip(text.chars())
                                .all(|(a, b)| a == b || b == '~')
                    })
            })
            .max_by_key(|(_, text)| text.len());
        let Some((label, _)) = found else {
            return Err(Fault::Fail(format!("nobody knows the words \"{seen}\"")));
        };
        let truth = TRUTHS.iter().find(|t| t.0 == label).expect("filtered").1;
        ensure(
            truth(d, was),
            format!("{label} is shown but not so: \"{seen}\""),
        )?;
        Ok(Some(label))
    }
}

struct Dice(u32);
impl Dice {
    fn roll(&mut self, sides: usize) -> usize {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 17;
        self.0 ^= self.0 << 5;
        self.0 as usize % sides
    }
}

/// Random hands. After every key: the words are true, the disk panel is right about what is
/// saved, and no note has gone without a step in the journal. At the end all of it is undone
/// and done again.
pub(super) fn sessions(name: &'static str, seed: u32, keys: usize) -> Step {
    let mut d = Desk::start(name)?;
    let words = Words::read();
    let mut dice = Dice(seed);
    let mut heard: Vec<String> = Vec::new();
    let mut trail: Vec<String> = Vec::new();
    let (mut edits, mut opened) = (0, d.long("song_opened"));
    let mut saved = d.work().song;
    let mut start = Some(d.work());
    for n in 0..keys {
        let was = Was {
            work: d.work(),
            now: d.word("hist_now"),
            note: {
                let at = usize::from(d.byte("play_pattern")) * 1024
                    + usize::from(d.word("edit_row")) * 16
                    + usize::from(d.word("edit_voice")) * 4;
                d.bytes("patterns", at, 1)[0]
            },
            places: head(&d, 16),
            pen: d.byte("keeper_state") == WORKING,
        };
        let (serial, busy) = (d.long("memory_serial"), was.pen);
        let what = press_something(&mut d, &mut dice);
        trail.push(what);
        d.until("the drive to rest", 2500, |d| d.byte("drive_running") == 0)?;
        d.m.run(6);
        // a line is drawn over several frames when the pattern is redrawn with it
        for _ in 0..12 {
            let seen = d.message();
            d.m.run(3);
            if d.message() == seen {
                break;
            }
        }
        let fail = |d: &Desk, why: &str| -> Fault {
            let _ = d.picture("fault");
            let last = trail[trail.len().saturating_sub(30)..].join(", ");
            Fault::Fail(format!("key {n}: {why} (after {last})"))
        };
        // the words may follow what the music does by a moment, not by more
        if matches!(words.judge(&d, &was), Err(Fault::Fail(_))) {
            d.m.run(12);
        }
        match words.judge(&d, &was) {
            Ok(Some(label)) => {
                if !heard.iter().any(|h| h == label) {
                    heard.push(label.to_string());
                }
            }
            Ok(None) => {}
            Err(Fault::Fail(why)) => {
                return Err(fail(&d, &why));
            }
            Err(other) => return Err(other),
        }
        let now = d.work();
        if d.long("song_opened") != opened {
            opened = d.long("song_opened");
            saved = now.song.clone();
            start = Some(now.clone());
        } else if d.long("memory_serial") != serial {
            saved = now.song.clone();
        } else {
            // the draft changes under the keeper's pen; that becomes a step when it is done
            let pen = busy || d.byte("keeper_state") == WORKING;
            let moved = d.word("hist_now") != was.now;
            let gone = now.song != was.work.song || (!pen && now.draft != was.work.draft);
            if gone && !moved {
                return Err(fail(&d, "notes changed without a step to undo"));
            }
            edits += usize::from(gone);
        }
        if d.byte("unsaved") == 0 && now.song != saved {
            return Err(fail(&d, "the song counts as saved and is not"));
        }
        if d.word("panel") == 3 {
            let line = d.panel_line(1);
            let good = match line.as_str() {
                "THIS SONG IS NOT SAVED" => d.byte("unsaved") != 0,
                "THE DRAFT IS NOT SAVED" => d.byte("unsaved") == 0 && d.offer(),
                "EVERY NOTE IS SAVED" => now.song == saved && !d.offer(),
                "" => d.byte("unsaved") == 0 && d.byte("home_last") == 0,
                _ => false,
            };
            if !good {
                return Err(fail(&d, &format!("the disk panel says \"{line}\"")));
            }
        }
    }
    // to rest, then all the way back and forward
    d.until("the keeper to rest", 900, |d| {
        d.byte("keeper_state") != WORKING
    })?;
    if d.byte("renaming") != 0 {
        d.m.tap(key::ESCAPE);
    }
    d.stop()?;
    d.go_to_pattern();
    let end = d.work();
    let mut back = 0;
    loop {
        d.ctrl('z');
        if d.message().contains("NOTHING LEFT TO UNDO") {
            break;
        }
        back += 1;
        ensure(back < 2000, "undo never ends")?;
    }
    let all = d.word("hist_tail") == 0;
    if let (true, Some(start)) = (all, &start) {
        ensure(
            d.work().song == start.song && d.byte("keeper_state") == 0,
            "undoing everything did not lead back to the song as it was opened",
        )?;
    }
    for _ in 0..back {
        d.ctrl('y'); // not to the top: the last keys may have been an undo
    }
    let again = d.work();
    ensure(
        again.song == end.song && again.draft == end.draft && again.card == end.card,
        "doing everything again did not lead to the same song and draft",
    )?;
    heard.sort();
    d.say(&format!(
        "{keys} random keys, {edits} edits, {} different messages, none false; {back} steps undone and done again{}",
        heard.len(),
        if all { ", back to the very start" } else { "" }
    ));
    println!("  {name}: {}", heard.join(" "));
    Ok(())
}

fn press_something(d: &mut Desk, dice: &mut Dice) -> String {
    let pick = |dice: &mut Dice, from: &[u32]| from[dice.roll(from.len())];
    let code = |k: u32| {
        u8::try_from(k)
            .ok()
            .filter(u8::is_ascii_graphic)
            .map_or_else(|| k.to_string(), |c| char::from(c).to_string())
    };
    match dice.roll(100) {
        0..=29 => {
            let k = letter(char::from(
                b"zxcvbnmasdfghjqwertyuiop0123456789"[dice.roll(34)],
            ));
            d.m.tap(k);
            code(k)
        }
        30..=49 => {
            let k = pick(dice, &[key::UP, key::DOWN, key::LEFT, key::RIGHT, key::TAB]);
            d.m.tap(k);
            code(k)
        }
        50..=59 => {
            let k = pick(
                dice,
                &[key::RETURN, key::DELETE, key::BACKSPACE, key::ESCAPE],
            );
            d.m.tap(k);
            code(k)
        }
        60..=64 => {
            let k = letter(char::from(b"[]-=/"[dice.roll(5)]));
            d.m.tap(k);
            code(k)
        }
        65..=69 => {
            d.m.tap(key::SPACE);
            "SPACE".into()
        }
        70..=83 => {
            let mut keys: Vec<u32> = b"zzyyxcvvab12s-=g".iter().map(|&c| u32::from(c)).collect();
            keys.extend([key::UP, key::DOWN, key::LEFT, key::RIGHT]);
            keys.extend([key::RETURN, key::DELETE]);
            let k = pick(dice, &keys);
            d.m.chord(CTRL, k);
            format!("CTRL {}", code(k))
        }
        84..=87 => {
            let k = pick(
                dice,
                &[
                    key::UP,
                    key::DOWN,
                    key::LEFT,
                    key::RIGHT,
                    key::RETURN,
                    key::DELETE,
                    key::TAB,
                ],
            );
            d.shift(k);
            format!("SHIFT {}", code(k))
        }
        88 => {
            let k = letter(char::from(b"0123456789q"[dice.roll(11)]));
            d.m.chord(ALT, k);
            format!("ALT {}", code(k))
        }
        89 => {
            d.m.tap(key::HELP);
            "HELP".into()
        }
        90..=93 => {
            // walk straight to something in a panel
            let (panel, row) = [
                (3, 8),
                (3, 8),
                (3, 11),
                (3, 13),
                (3, 4),
                (3, 7),
                (3, 14),
                (5, 6),
                (5, 7),
                (5, 8),
                (5, 9),
                (5, 10),
                (6, 2),
                (6, 4),
                (6, 11),
                (6, 5),
            ][dice.roll(16)];
            d.go_to_pattern();
            if d.byte("renaming") == 0 {
                d.panel(panel);
                let _ = d.row(row);
                d.m.tap(key::RETURN);
                if row == 8 && panel == 3 && dice.roll(4) > 0 {
                    d.m.run(450);
                }
            }
            format!("F{panel} row {row}")
        }
        _ => {
            let n = [1, 2, 3, 4, 5, 6, 7, 7, 8, 8, 9][dice.roll(11)];
            d.f(n);
            format!("F{n}")
        }
    }
}

// ---- Wishes ----

/// The same take of two wishes must not be the same bridge, also when A and B are alike.
pub(super) fn wishes(name: &'static str, song: u16, alike: bool) -> Step {
    const EACH: usize = 8;
    let wish = ["ANSWER", "BREAK", "LIFT", "TURN"];
    let mut d = Desk::start(name)?;
    d.open(song)?;
    d.song_row(4)?;
    d.press(key::RIGHT, 2);
    if alike {
        on_song(&mut d, 6, key::RETURN)?; // the same pattern once more
        d.row(4)?;
        d.m.tap(key::LEFT);
    }
    let mut takes: Vec<Vec<Pattern>> = Vec::new();
    for brief in 0..4 {
        // leave and come back, so that each wish begins with its first take
        d.brief((brief + 1) % 4)?;
        d.brief(brief)?;
        let mut mine = Vec::new();
        for n in 0..EACH {
            d.ask()?;
            ensure(
                usize::from(d.byte("card_take")) == n,
                "the takes are not counted from one",
            )?;
            mine.push(d.pattern(DRAFT));
        }
        let (a, b) = (d.byte("draft_source"), d.byte("keeper_next"));
        ensure((a == b) == alike, format!("A is {a} and B is {b}"))?;
        takes.push(mine);
    }
    // of the cells that are not empty in both
    let share = |p: &Pattern, q: &Pattern, voices: std::ops::Range<usize>| {
        let full = (0..ROWS)
            .flat_map(|r| voices.clone().map(move |v| (r, v)))
            .filter(|&(r, v)| {
                p.0[r][v] != songs::Cell::default() || q.0[r][v] != songs::Cell::default()
            })
            .count();
        let apart = cells_apart(p, q, voices.clone());
        100 * (full - apart) / full.max(1)
    };
    let (mut worst, mut worst_tune) = ((0, String::new()), (0, String::new()));
    for i in 0..4 {
        for j in 0..i {
            for n in 0..EACH {
                let (p, q) = (&takes[i][n], &takes[j][n]);
                let at = format!("{} and {} take {}", wish[j], wish[i], n + 1);
                worst = worst.max((share(p, q, 0..4), at.clone()));
                worst_tune = worst_tune.max((share(p, q, 3..4), at));
            }
        }
    }
    println!(
        "  {name}: at most {}% alike ({}), tune {}% ({})",
        worst.0, worst.1, worst_tune.0, worst_tune.1
    );
    ensure(
        worst.0 <= 60,
        format!("{}: {}% of the cells are the same", worst.1, worst.0),
    )?;
    ensure(
        worst_tune.0 <= 50,
        format!(
            "{}: {}% of the tune is the same",
            worst_tune.1, worst_tune.0
        ),
    )?;
    let all: Vec<&Pattern> = takes.iter().flatten().collect();
    for (n, p) in all.iter().enumerate() {
        ensure(
            !all[..n].contains(p),
            format!("bridge {} of {} came twice", n + 1, all.len()),
        )?;
    }
    // each sounds like its name
    let count = |p: &Pattern, v: usize, rows: std::ops::Range<usize>| {
        rows.filter(|&r| struck(&p.0[r][v])).count()
    };
    let sum = |w: usize, v: usize| -> usize { takes[w].iter().map(|p| count(p, v, 0..ROWS)).sum() };
    let answers = takes[0].iter().all(|p| {
        // the notes of the bass line, or other notes in its rhythm or wherever it is silent
        let bass: Vec<usize> = (0..ROWS).filter(|&r| struck(&p.0[r][1])).collect();
        let tune: Vec<usize> = (0..ROWS)
            .filter(|&r| struck(&p.0[r][3]) && p.0[r][3].instrument != 15)
            .collect();
        let class = |r: usize, v: usize| (p.0[r][v].note - 1) % 12;
        let share = |made: &dyn Fn(usize) -> bool| {
            10 * tune.iter().filter(|&&r| made(r)).count() / tune.len().max(1)
        };
        let notes = share(&|r| bass.iter().any(|&b| class(b, 1) == class(r, 3)));
        let rhythm = share(&|r| bass.contains(&r));
        !tune.is_empty() && (notes >= 6 || rhythm >= 9 || rhythm == 0)
    });
    ensure(
        answers,
        "ANSWER THE BASS: a tune that is not made from the bass",
    )?;
    ensure(
        sum(1, 0) < sum(0, 0) && sum(1, 0) < sum(2, 0),
        "BREAK IT DOWN has as many drums as the others",
    )?;
    d.say(&format!(
        "four wishes, {EACH} takes each: the same take of two wishes shares at most {}% of its cells and {}% of its tune",
        worst.0, worst_tune.0
    ));
    Ok(())
}

// ---- Notes that end, sounds that can be shaped ----

/// How far the output moves in each tenth of a second. Not the peak: the core holds a level.
fn swings(d: &mut Desk, tenths: usize) -> Vec<i32> {
    (0..tenths)
        .map(|_| {
            d.m.take_audio();
            d.m.run(5);
            let sound = d.m.take_audio();
            (0..2)
                .map(|side| {
                    let one = sound.iter().skip(side).step_by(2).map(|&s| i32::from(s));
                    one.clone().max().unwrap_or(0) - one.min().unwrap_or(0)
                })
                .max()
                .unwrap_or(0)
        })
        .collect()
}
const QUIET: i32 = 200;

pub(super) fn sounds() -> Step {
    let mut d = Desk::start("sounds")?;
    d.blank()?;
    let choose = |d: &mut Desk, sound: u16| -> Step {
        d.go_to_pattern();
        while d.word("sound") != sound {
            d.m.tap(letter('='));
        }
        Ok(())
    };
    let calm = |v: &[i32]| v.iter().all(|&n| n < QUIET);
    // held for three seconds it sounds for three seconds, and then it ends
    choose(&mut d, 11)?;
    d.m.key(letter('q'), true);
    let held = swings(&mut d, 30);
    d.m.key(letter('q'), false);
    d.m.run(20);
    let after = swings(&mut d, 20);
    ensure(
        held[2..].iter().all(|&n| n > 1000) && calm(&after),
        format!("held {held:?}, let go {after:?}"),
    )?;
    d.say("a held note lasts as long as its key, and ends with it");
    // every sound, tapped
    for sound in 1..=15 {
        choose(&mut d, sound)?;
        d.m.key(letter('q'), true);
        d.m.run(1);
        d.m.key(letter('q'), false);
        let first = swings(&mut d, 12); // one of them swells slowly
        d.m.run(130);
        let after = swings(&mut d, 10);
        ensure(
            first.iter().any(|&n| n > 300) && calm(&after),
            format!("sound {sound}, tapped: {first:?}, then {after:?}"),
        )?;
    }
    d.say("all fifteen sounds end after a tap");
    // the drawn piano, a try from the list, and a moved note
    choose(&mut d, 11)?;
    d.point(8 * 20, 2 * (54 + 175 + 14))?;
    d.m.button(0, true);
    let held = swings(&mut d, 15);
    d.m.button(0, false);
    d.m.run(20);
    ensure(
        held[3..].iter().all(|&n| n > 1000) && calm(&swings(&mut d, 10)),
        "a note from the drawn piano does not follow the button",
    )?;
    d.f(4);
    d.row(11)?;
    d.m.tap(key::RETURN);
    ensure(swings(&mut d, 2)[1] > 1000, "RETURN does not play a sound")?;
    d.m.run(60);
    ensure(calm(&swings(&mut d, 10)), "a tried sound never ends")?;
    d.say("so do the drawn piano and a sound that is tried out");

    // shaping: slow start, fading, tuning, back to as built
    let plain = {
        d.m.key(key::ESCAPE, true);
        d.m.run(3);
        d.m.key(key::ESCAPE, false);
        d.m.run(3);
        d.word_at("channels", 0);
        d.work()
    };
    d.f(4);
    d.f(4);
    ensure(d.word("panel") == 6, "F4 twice does not open the shape")?;
    let hold = |d: &mut Desk| -> (Vec<i32>, u16) {
        d.go_to_pattern();
        d.m.key(letter('q'), true);
        let v = swings(d, 25);
        let size = (d.at("instruments") - d.at("channels")) / 4;
        let period = d.word_at("channels", usize::from(d.word("edit_voice")) * size + 40);
        d.m.key(letter('q'), false);
        d.m.run(30);
        (v, period)
    };
    let shape = |d: &mut Desk, row: u16, press: u32, times: usize| -> Step {
        d.go_to_pattern();
        d.f(4);
        d.f(4);
        d.row(row)?;
        d.press(press, times);
        Ok(())
    };
    let (_, period) = hold(&mut d);
    shape(&mut d, 4, key::RIGHT, 8)?;
    d.picture("shape")?;
    let (rise, _) = hold(&mut d);
    ensure(
        rise[1] * 3 < rise[20] && rise[20] > 800,
        format!("a slow start gives {rise:?}"),
    )?;
    shape(&mut d, 4, key::LEFT, 8)?;
    shape(&mut d, 5, key::RIGHT, 5)?;
    let (fade, _) = hold(&mut d);
    ensure(
        fade[1] > 800 && calm(&fade[20..]),
        format!("fading away gives {fade:?}"),
    )?;
    shape(&mut d, 3, key::RIGHT, 8)?;
    let (_, higher) = hold(&mut d);
    let want = f64::from(period) / 2f64.powf(1.0 / 12.0);
    ensure(
        (f64::from(higher) - want).abs() < 4.0,
        format!("tuned up eight eighths, period {period} became {higher}, not {want:.0}"),
    )?;
    d.m.tap(key::RIGHT);
    // it is part of the song, and comes back from the disk
    let shaped = d.bytes("sound_shapes", 0, 120);
    ensure(
        shaped[80..84] == [8, 0, 5, 0],
        format!("the shape is {:?}", &shaped[80..88]),
    )?;
    d.save(0)?;
    d.open(2)?;
    ensure(
        d.bytes("sound_shapes", 0, 120).iter().all(|&b| b == 0),
        "another song took over the shape",
    )?;
    d.open(5)?;
    ensure(
        d.bytes("sound_shapes", 0, 120) == shaped,
        "the shape did not come back from the disk",
    )?;
    d.go_to_pattern();
    choose(&mut d, 11)?;
    shape(&mut d, 10, key::RETURN, 1)?;
    ensure(
        d.bytes("sound_shapes", 0, 120).iter().all(|&b| b == 0),
        "AS IT WAS BUILT is not",
    )?;
    d.ctrl('z');
    ensure(
        d.bytes("sound_shapes", 0, 120) == shaped,
        "undo did not bring the shape back to the player",
    )?;
    ensure(
        plain.song[180..300].iter().all(|&b| b == 0),
        "a song from before has a shape",
    )?;
    d.say("slow start, fade and tuning are heard, undone, saved with the song and opened again");
    Ok(())
}

// ---- Quick hands ----

pub(super) fn quick() -> Step {
    let mut d = Desk::start("quick")?;
    d.open(2)?;
    d.go_to_pattern();
    // places and patterns
    d.shift(key::RIGHT);
    d.shift(key::RIGHT);
    ensure(
        d.word("song_place") == 2,
        "SHIFT RIGHT is not the next place",
    )?;
    d.shift(key::LEFT);
    ensure(
        d.word("song_place") == 1 && in_place(&d),
        "SHIFT LEFT is not the place before",
    )?;
    let order = d.bytes("song_header", 128, 64);
    for n in 0..head(&d, 18) {
        while d.byte("play_pattern") as u16 != n {
            let (to, was) = (
                if u16::from(d.byte("play_pattern")) > n {
                    key::LEFT
                } else {
                    key::RIGHT
                },
                d.byte("play_pattern"),
            );
            d.m.chord(CTRL, to);
            ensure(
                d.byte("play_pattern") != was,
                "CTRL and an arrow does nothing",
            )?;
        }
        ensure(
            in_place(&d) == order[..usize::from(head(&d, 16))].contains(&(n as u8)),
            format!("pattern {n} is shown at the wrong place"),
        )?;
    }
    d.say("SHIFT and an arrow goes by place, CTRL and an arrow by pattern");
    // a pattern without a place can be reached, edited, undone, and given a place
    d.song_row(8)?;
    d.m.tap(key::RETURN);
    d.m.run(8);
    d.go_to_pattern();
    d.song_row(7)?;
    d.m.tap(key::RETURN);
    d.go_to_pattern();
    while d.byte("play_pattern") as u16 + 1 != head(&d, 18) {
        d.m.chord(CTRL, key::RIGHT);
    }
    d.says("THIS PATTERN HAS NO PLACE IN THE SONG")?;
    ensure(!in_place(&d), "it has a place")?;
    d.m.run(3);
    let bar = d.line("ui_text", 2, 20, 60);
    ensure(
        bar.contains("NOT IN SONG  PAT"),
        format!("the status line says {bar}"),
    )?;
    d.picture("no-place")?;
    let (alone, was) = (d.byte("play_pattern"), d.work());
    d.letters("q");
    d.m.tap(key::SPACE);
    d.m.run(20);
    ensure(
        d.byte("playing") == 2 && d.byte("play_pattern") == alone,
        "SPACE does not play the pattern in view",
    )?;
    d.stop()?;
    d.ctrl('z');
    ensure(
        d.work() == was && d.byte("play_pattern") == alone,
        "undo left the pattern without a place",
    )?;
    d.song_row(6)?;
    d.m.tap(key::RETURN);
    ensure(
        d.byte("play_pattern") == alone && in_place(&d),
        "ADD A PLACE did not give it one",
    )?;
    d.say("a pattern without a place is reached, edited, played and given one");

    // the row step at once, and an effect in three keys
    d.blank()?;
    d.m.chord(ALT, letter('8'));
    ensure(d.word("edit_step") == 8, "ALT 8 is not a step of eight")?;
    d.says("ROWS DOWN AFTER EACH CELL: 8.")?;
    let mut stops = Vec::new();
    d.m.chord(ALT, letter('0'));
    for _ in 0..9 {
        stops.push(d.word("edit_step"));
        d.m.chord(CTRL, letter('='));
    }
    ensure(
        stops == [0, 1, 2, 3, 4, 6, 8, 12, 16],
        format!("CTRL = steps through {stops:?}"),
    )?;
    d.m.chord(ALT, letter('4'));
    d.letters("q");
    ensure(d.word("edit_row") == 4, "the cursor did not move four rows")?;
    d.press(key::UP, 4);
    d.press(key::RIGHT, 2);
    d.letters("c20a0f");
    let p = d.here();
    let fx = |r: usize| (p.0[r][3].effect, p.0[r][3].param);
    ensure(
        fx(0) == (0xc, 0x20) && fx(4) == (0xa, 0x0f) && d.word("edit_row") == 8,
        format!("C20A0F became {:?} and {:?}", fx(0), fx(4)),
    )?;
    ensure(p.0[0][3].note != 0, "the effect took the note away")?;
    d.picture("effects")?;
    d.press(key::LEFT, 2);
    d.say("ALT sets the row step, and C20 is typed as C 2 0");

    // the keys that play say from where
    d.open(2)?;
    d.go_to_pattern();
    d.shift(key::RIGHT);
    for (press, words) in [
        (key::SPACE, "FROM THE START OF THIS PLACE"),
        (key::F1, "FROM THE TOP OF THE SONG"),
        (key::F1 + 8, "FROM THIS ROW"),
        (key::F1 + 1, "THIS PATTERN, ROUND AND ROUND"),
    ] {
        d.m.tap(press);
        d.says(words)?;
        d.stop()?;
    }
    d.say("every key that plays says from where");

    // the pointer gives way to the keys, and live writing shows while the music is stopped
    d.point(300, 200)?;
    d.m.run(3);
    ensure(d.long("pointer_sprite") != 0, "the pointer is not there")?;
    d.letters("q");
    d.m.run(3);
    ensure(
        d.long("pointer_sprite") == 0,
        "the pointer stays in front of the keys",
    )?;
    d.m.mouse(6, 6);
    d.m.run(4);
    ensure(
        d.long("pointer_sprite") != 0,
        "the pointer did not come back",
    )?;
    d.m.tap(key::RETURN);
    d.m.run(3);
    let bar = d.line("ui_text", 2, 40, 80);
    ensure(
        bar.ends_with("LIVE IS ON"),
        format!("with live writing on the status line says {bar}"),
    )?;
    d.picture("live")?;
    d.say("the pointer hides from the keys, and the status line says when live writing is on");
    Ok(())
}

// ---- The same song, the same sound ----

/// What the player sends to Paula in every tick of the first `frames` after F1.
type Trace = std::collections::BTreeMap<(u8, u16, u8), Vec<Option<Vec<u8>>>>;
fn trace(d: &mut Desk, take: &str, frames: u64) -> Step<(Trace, Vec<i16>)> {
    d.stop()?;
    d.m.run(40);
    d.m.take_audio();
    d.m.key(key::F1, true);
    let size = (d.at("instruments") - d.at("channels")) / 4;
    let hits: Vec<u8> = (0..4)
        .map(|v| d.bytes("channels", v * size + 29, 1)[0])
        .collect();
    let mut struck = [false; 4];
    let mut seen = Trace::new();
    for n in 0..frames {
        d.m.run(1);
        if n == 4 {
            d.m.key(key::F1, false);
        }
        if d.byte("playing") == 0 {
            continue;
        }
        let at = (
            d.word("song_place") as u8,
            d.word("play_row"),
            d.byte("tick"),
        );
        let state = (0..4)
            .map(|v| {
                let c = d.bytes("channels", v * size, size);
                struck[v] |= c[29] != hits[v];
                // sample, length, loop, period, volume, note and sound: what the song decides.
                // A voice that had no note yet since F1 is silent, whatever its record says.
                struck[v].then(|| [&c[0..20], &c[40..42]].concat())
            })
            .collect();
        seen.entry(at).or_insert(state);
    }
    let sound = d.m.take_audio();
    let path = Path::new(DIR).join(format!("again-{take}.wav"));
    std::fs::write(path, crate::retro::wav(&sound, d.m.sample_rate as u32))
        .map_err(|e| Fault::Fail(e.to_string()))?;
    Ok((seen, sound))
}

/// How many samples later each tenth of a second of `b` sounds than in `a`, where the two match.
fn shifts(a: &[i16], b: &[i16], rate: usize) -> Vec<i32> {
    const REACH: usize = 1200;
    let piece = rate / 10;
    let mut found = Vec::new();
    for side in 0..2 {
        let one = |x: &[i16]| -> Vec<f32> {
            x.iter()
                .skip(side)
                .step_by(2)
                .map(|&s| f32::from(s))
                .collect()
        };
        let (a, b) = (one(a), one(b));
        let end = a.len().min(b.len()) - piece - REACH;
        for at in (rate..end).step_by(piece) {
            let level = |x: &[f32]| -> Vec<f32> {
                let mean = x.iter().sum::<f32>() / x.len() as f32;
                x.iter().map(|s| s - mean).collect()
            };
            let wave = level(&a[at..at + piece]);
            let power = wave.iter().map(|s| s * s).sum::<f32>();
            if power < 3600.0 * piece as f32 {
                continue;
            }
            let match_at = |lag: usize| -> f32 {
                let other = level(&b[at + lag - REACH..at + lag - REACH + piece]);
                let (mut both, mut theirs) = (0.0, 0.0);
                for (x, y) in wave.iter().zip(&other) {
                    both += x * y;
                    theirs += y * y;
                }
                both / (power * theirs).sqrt().max(1.0)
            };
            let best = (0..=2 * REACH)
                .step_by(2)
                .map(|lag| (match_at(lag), lag))
                .max_by(|x, y| x.0.total_cmp(&y.0))
                .expect("a range");
            if best.0 > 0.97 {
                found.push(best.1 as i32 - REACH as i32);
            }
        }
    }
    found
}

pub(super) fn again() -> Step {
    const FRAMES: u64 = 1000;
    // A frame can end in the middle of a tick, with a voice half updated, but the next frame
    // cannot. So a difference counts when it is still there in the tick after.
    let apart = |a: &Trace, b: &Trace| -> (usize, usize) {
        let (mut bad, mut all, mut before) = (0, 0, [false; 4]);
        for (at, was) in a {
            let Some(now) = b.get(at) else { continue };
            let differs: [bool; 4] = std::array::from_fn(|v| now[v] != was[v]);
            all += 1;
            bad += usize::from((0..4).any(|v| differs[v] && before[v]));
            before = differs;
        }
        (bad, all)
    };
    let path = shipped("again")?;
    let (first, rest) = {
        let mut d = Desk::start_on("again", &path)?;
        d.open(3)?;
        d.go_to_pattern();
        d.letters("q"); // so that it is a song of one's own
        d.save(0)?;
        d.open(5)?;
        let first = trace(&mut d, "first", FRAMES)?;
        let second = trace(&mut d, "second", FRAMES)?;
        // stopped in the middle of anything, started elsewhere, played by hand
        d.stop()?;
        for place in 0..4 {
            d.shift(key::RIGHT);
            d.f(9);
            d.m.run(97 + place * 31);
            d.stop()?;
            d.go_to_pattern();
            d.letters("t");
            d.ctrl('z');
        }
        (first, [second, trace(&mut d, "third", FRAMES)?])
    };
    let mut d = Desk::start_on("again", &path)?;
    d.open(5)?;
    let cold = trace(&mut d, "cold", FRAMES)?;
    let mut worst = Vec::new();
    for (name, other) in [
        ("a second time", &rest[0]),
        ("after other playing", &rest[1]),
        ("after a cold start", &cold),
    ] {
        let (bad, all) = apart(&first.0, &other.0);
        println!("  again: {name}: {bad} of {all} ticks differ");
        ensure(all > 600, format!("only {all} ticks were compared"))?;
        if bad > 0 {
            worst.push(name);
        }
    }
    ensure(
        worst.is_empty(),
        format!("the same song is played differently {}", worst.join(", ")),
    )?;
    // and the notes start at the same moment of the tick, whatever the beam was drawing
    let rate = d.m.sample_rate as usize;
    for (name, other) in [("other playing", &rest[1]), ("a cold start", &cold)] {
        let mut late = shifts(&first.1, &other.1, rate);
        late.sort_unstable();
        ensure(
            late.len() > 150,
            format!("only {} pieces match", late.len()),
        )?;
        let (low, mid, high) = (
            late[late.len() / 10],
            late[late.len() / 2],
            late[late.len() * 9 / 10],
        );
        println!(
            "  again: after {name}, 8 of 10 pieces lie {} to {} samples from the middle",
            low - mid,
            high - mid
        );
        ensure(
            high - low <= 24,
            format!("after {name} the notes wander by {} samples", high - low),
        )?;
    }
    d.say("the same song gives Paula the same notes, periods and volumes, also after a cold start");
    Ok(())
}

// ---- The list of shelves, gone ----

pub(super) fn lists() -> Step {
    let path = shipped("lists")?;
    let io = |e: std::io::Error| Fault::Fail(e.to_string());
    let hurt = |side: usize| -> Step {
        let mut image = std::fs::read(&path).map_err(io)?;
        let at = (build::MEMORY_TRACK + side) * adf::TRACK;
        image[at..at + adf::TRACK].fill(0x6b);
        std::fs::write(&path, image).map_err(io)
    };
    let mut names = Vec::new();
    let songs = {
        let mut d = Desk::start_on("lists", &path)?;
        ensure(d.byte("shelves_hurt") == 0, "a new disk counts as hurt")?;
        // two songs, one of them saved three times, and a shelf that changed hands
        d.blank()?;
        let mut songs = Vec::new();
        for (shelf, text) in [(0, "q"), (0, "w"), (2, "e"), (0, "r")] {
            d.go_to_pattern();
            d.letters(text);
            if shelf == 2 {
                names.push(d.title_text());
                songs.push(d.song());
            }
            d.save(shelf)?;
            if shelf == 2 {
                songs[0] = d.song();
            }
        }
        d.blank()?;
        d.letters("t");
        d.panel(6);
        d.row(10)?;
        d.m.tap(key::RETURN); // the question
        d.save(0)?;
        names.insert(0, d.title_text());
        songs.insert(0, d.song());
        songs
    };
    // one copy hurt: nothing to say
    hurt(0)?;
    hurt(1)?;
    std::fs::write(Path::new(DIR).join("lists.names"), names.join("\n")).map_err(io)?;
    std::fs::write(Path::new(DIR).join("lists.songs"), songs.concat()).map_err(io)?;
    println!("pass lists: both copies of the list of shelves are destroyed");
    Ok(())
}

pub(super) fn lists_again() -> Step {
    let path = Path::new(DIR).join("lists-again.adf");
    let io = |e: std::io::Error| Fault::Fail(e.to_string());
    std::fs::copy(Path::new(DIR).join("lists.adf"), &path).map_err(io)?;
    let names = std::fs::read_to_string(Path::new(DIR).join("lists.names")).map_err(io)?;
    let songs = std::fs::read(Path::new(DIR).join("lists.songs")).map_err(io)?;
    let names: Vec<&str> = names.lines().collect();
    let mut d = Desk::boot("lists-again", &path, Power::Bench, &[])?;
    d.title()?;
    d.desk()?;
    d.says("THE LIST OF SHELVES WAS HURT. IT IS MADE AGAIN FROM THE SONGS THEMSELVES")?;
    d.picture("message")?;
    d.stop()?;
    d.panel(6);
    d.m.run(4);
    let shelves: Vec<String> = (5..9).map(|r| d.panel_line(r)).collect();
    ensure(
        shelves[0].contains(names[0])
            && shelves[2].contains(names[1])
            && shelves[1].contains("EMPTY")
            && shelves[3].contains("EMPTY"),
        format!("the shelves are {shelves:?}, not {names:?}"),
    )?;
    d.open(5)?;
    ensure(
        d.song() == songs[..songs::FILE_BYTES],
        "shelf 1 did not lead to its newest song",
    )?;
    d.open(7)?;
    ensure(
        d.song() == songs[songs::FILE_BYTES..],
        "shelf 3 did not lead to its song",
    )?;
    d.say("the shelves are found again from the songs, each with its newest copy");
    Ok(())
}

/// The same, on a disk where no song was ever saved.
pub(super) fn lists_lost() -> Step {
    let path = shipped("lists-lost")?;
    let mut image = std::fs::read(&path).map_err(|e| Fault::Fail(e.to_string()))?;
    let at = build::MEMORY_TRACK * adf::TRACK;
    image[at..at + 2 * adf::TRACK].fill(0x6b);
    std::fs::write(&path, image).map_err(|e| Fault::Fail(e.to_string()))?;
    let mut d = Desk::boot("lists-lost", &path, Power::Bench, &[])?;
    d.title()?;
    d.desk()?;
    d.says("THE LIST OF SHELVES ON THIS DISK IS HURT, AND NO SAVED SONG WAS FOUND")?;
    d.stop()?;
    d.save(1)?;
    d.say("a hurt list with nothing behind it is called that, and a save makes a new one");
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// No message may be added without saying when it is true.
    #[test]
    fn every_message_has_a_condition() {
        let all = phrases();
        assert!(all.len() > 200, "only {} phrases found", all.len());
        for (label, _) in &all {
            let message = label.starts_with("m_") || label.starts_with("n_");
            assert!(
                !message || TRUTHS.iter().any(|t| t.0 == label) || PARTS.contains(&label.as_str()),
                "{label} has no condition in TRUTHS"
            );
        }
        for (label, _) in TRUTHS {
            assert!(all.iter().any(|(l, _)| l == label), "{label} is no message");
        }
    }
}
