//! Every sentence the keeper writes about a step, held against the notes of that step, over
//! thousands of random songs: sparse ones, blank ones, songs at the edges of the piano, songs
//! whose voices sit in other places. Nothing here uses the disk's own code. The words are read
//! from the machine, and words that nobody here knows are a failure.
use super::check::*;
use super::desk::struck;
use super::songs::{Cell, OFF, Pattern, ROWS};
use super::synth::{self, Role};
use crate::retro::key;

const DRUM: usize = 1;
const BASS: usize = 2;
const CHORD: usize = 3;
const TUNE: usize = 4;
pub(super) const WISHES: [&str; 5] = [
    "ANSWER THE BASS",
    "BREAK IT DOWN",
    "LIFT INTO B",
    "TURN THE TUNE OVER",
    "PUT A BAND UNDER IT",
];

type Bar = [Cell; 16];

/// What a sound is for, from the bank the host built.
fn roles() -> Vec<usize> {
    let mut all = vec![0];
    all.extend(synth::bank().iter().map(|i| match i.role {
        Role::Drum => DRUM,
        Role::Bass => BASS,
        Role::Chord => CHORD,
        Role::Lead => TUNE,
    }));
    all
}

/// One song as the keeper meets it, and what it said it heard.
pub(super) struct Scene {
    pub a: Pattern,
    pub b: Pattern,
    roles: Vec<usize>,
    /// The voice of each role in A, in B and in the draft.
    in_a: [Option<usize>; 5],
    in_b: [Option<usize>; 5],
    voice: [Option<usize>; 5],
    scale: [bool; 12],
    form: [usize; 4],
    held: u8,
}

impl Scene {
    /// The job of a voice: that of the first note struck in it.
    fn job(&self, p: &Pattern, v: usize) -> usize {
        p.0.iter()
            .find(|r| struck(&r[v]))
            .map_or(0, |r| self.roles[usize::from(r[v].instrument)])
    }
    fn places(&self, p: &Pattern) -> [Option<usize>; 5] {
        std::array::from_fn(|job| {
            (job > 0)
                .then(|| (0..4).find(|&v| self.job(p, v) == job))
                .flatten()
        })
    }
    fn pitched(&self, c: &Cell) -> bool {
        struck(c) && self.roles[usize::from(c.instrument)] != DRUM
    }
    /// The step of the key a note stands on, counted from the bottom of the piano.
    fn step(&self, note: u8) -> i32 {
        (1..=note)
            .filter(|n| self.scale[usize::from(n - 1) % 12])
            .count() as i32
    }
    /// A bar of the song: 0 to 3 of A, 4 to 7 of B.
    fn bar(&self, job: usize, n: usize) -> Bar {
        let (p, v) = if n < 4 {
            (&self.a, self.in_a[job])
        } else {
            (&self.b, self.in_b[job])
        };
        v.map_or([Cell::default(); 16], |v| bar(p, v, n % 4))
    }
    fn chord_at(&self, draft: &Pattern, row: usize) -> Option<u8> {
        let v = self.voice[CHORD]?;
        draft.0[..=row]
            .iter()
            .rev()
            .find(|r| self.pitched(&r[v]))
            .map(|r| r[v].note)
    }
    /// The step the harmony stands on, in the lowest octave.
    fn root(&self, draft: &Pattern, row: usize, home: i32) -> i32 {
        let low = |s: i32| (s.max(1) - 1) % 7;
        if let Some(n) = self.chord_at(draft, row) {
            return low(self.step(n));
        }
        let bass = self.voice[BASS].and_then(|v| {
            draft.0[..=row]
                .iter()
                .rev()
                .find(|r| self.pitched(&r[v]))
                .map(|r| r[v].note)
        });
        bass.map_or(home, |n| low(self.step(n)))
    }

    /// Is `new` the bar `old` with its rows taken by `from` and its steps changed by `change`?
    /// Gives each row with a note, and by how many steps it lies elsewhere.
    fn moved(
        &self,
        old: &Bar,
        new: &Bar,
        from: impl Fn(usize) -> usize,
        change: impl Fn(usize, i32) -> i32,
    ) -> Result<Vec<(usize, i32)>, String> {
        let mut by: Vec<(usize, i32)> = Vec::new();
        for row in 0..16 {
            let (o, n) = (&old[from(row)], &new[row]);
            if self.pitched(o) != self.pitched(n) {
                return Err(format!("row {row}: {o:?} became {n:?}"));
            }
            if self.pitched(o) {
                by.push((row, self.step(n.note) - change(row, self.step(o.note))));
            }
        }
        Ok(by)
    }
}

/// Were all of these notes moved by `octaves` and no more, but for strong ones that stand one
/// step aside? Gives how many of those there are.
fn aside(by: &[(usize, i32)], octaves: i32) -> Option<usize> {
    by.iter().try_fold(0, |n, &(row, s)| match s - octaves * 7 {
        0 => Some(n),
        1 | -1 if row % 8 == 0 => Some(n + 1),
        _ => None,
    })
}

fn bar(p: &Pattern, v: usize, n: usize) -> Bar {
    std::array::from_fn(|r| p.0[n * 16 + r][v])
}
fn hits(p: &Pattern, v: usize, rows: std::ops::Range<usize>) -> Vec<usize> {
    rows.filter(|&r| struck(&p.0[r][v])).collect()
}

/// A line of the keeper's list.
pub(super) struct Line {
    pub words: String,
    reason: u8,
    cells: usize,
    settled: usize,
    octave: i32,
}

const FORMS: [[usize; 4]; 5] = [
    [0, 1, 4, 5],
    [2, 3, 4, 5],
    [0, 4, 2, 6],
    [0, 1, 6, 7],
    [0, 1, 2, 3],
];

/// One step: what it says, against the draft before it and after it.
fn judge_line(
    s: &Scene,
    line: &Line,
    was: &Pattern,
    now: &Pattern,
    home: i32,
) -> Result<(), String> {
    let good = |ok: bool, why: &str| if ok { Ok(()) } else { Err(why.to_string()) };
    let apart = (0..ROWS)
        .flat_map(|r| (0..4).map(move |v| (r, v)))
        .filter(|&(r, v)| was.0[r][v] != now.0[r][v])
        .count();
    if line.words.starts_with("LISTEN") {
        return good(apart == 0, "listening changed the draft");
    }
    if line.reason == 1 || line.reason == 2 || line.reason == 5 {
        return good(
            apart == 0 && line.cells == 0,
            "it was left alone, and is not the same",
        );
    }
    good(apart > 0, "nothing changed, and that was not said")?;
    good(
        line.cells >= apart,
        &format!("{} cells counted, {apart} changed", line.cells),
    )?;
    if line.reason == 3 {
        return Ok(()); // "partly borrowed" makes no other claim
    }
    let voice = |job: usize| s.voice[job].ok_or_else(|| "there is no such voice".to_string());
    // nothing but this voice has changed
    let only = |job: usize| -> Result<usize, String> {
        let v = voice(job)?;
        let other = (0..ROWS).any(|r| (0..4).any(|w| w != v && was.0[r][w] != now.0[r][w]));
        good(!other, "another voice changed too")?;
        Ok(v)
    };
    let bars = |job: usize, from: [usize; 4]| -> Result<(), String> {
        let v = only(job)?;
        for (n, f) in from.iter().enumerate() {
            good(
                bar(now, v, n) == s.bar(job, *f),
                &format!("bar {} is not the one it names", n + 1),
            )?;
        }
        Ok(())
    };
    // four bars of tune: from which, rows, steps, and whether softly
    type Source<'a> = (
        usize,
        &'a dyn Fn(usize) -> usize,
        &'a dyn Fn(usize, i32) -> i32,
        &'a dyn Fn(usize) -> bool,
    );
    let tune = |four: [Source; 4], free: bool| -> Result<(), String> {
        let v = only(TUNE)?;
        let mut all = Vec::new();
        for (n, (from, rows, steps, soft)) in four.into_iter().enumerate() {
            let (old, new) = (s.bar(TUNE, from), bar(now, v, n));
            all.push(
                s.moved(&old, &new, rows, steps)
                    .map_err(|e| format!("bar {}: {e}", n + 1))?,
            );
            for (r, c) in new.iter().enumerate() {
                if s.pitched(c) && soft(r) {
                    good(c.effect == 0xc && c.param <= 24, "it is not soft")?;
                }
            }
        }
        let stepped = if free {
            // each bar may find an octave of its own
            all.iter()
                .map(|by| (-3..=3).find_map(|o| aside(by, o)))
                .sum::<Option<usize>>()
        } else {
            let octaves = match line.octave {
                0 => 0..=0,
                1 => 1..=3,
                _ => -3..=-1,
            };
            octaves
                .into_iter()
                .find_map(|o| all.iter().map(|by| aside(by, o)).sum::<Option<usize>>())
        };
        good(
            stepped == Some(line.settled),
            &format!(
                "says octave {} and {} notes stepped, and the steps are {all:?}",
                line.octave, line.settled
            ),
        )
    };
    let same = |r: usize| r;
    let back = |r: usize| (16 - r) % 16;
    let half = |r: usize| r % 8;
    let still = |_: usize, d: i32| d;
    let loud = |_: usize| false;
    let soft = |_: usize| true;
    let late = |r: usize| r >= 8;
    let first = |n: usize, back: bool| {
        // the step a mirror turns on: the first note as it is read
        let b = s.bar(TUNE, n);
        (0..16)
            .map(|r| if back { b[(16 - r) % 16] } else { b[r] })
            .find(|c| s.pitched(c))
            .map_or(0, |c| s.step(c.note))
    };
    let over = |n: usize, back: bool| {
        let p = first(n, back);
        move |_: usize, d: i32| 2 * p - d
    };
    let up = |by: i32| move |_: usize, d: i32| d + by;
    let climb = |by: i32| move |r: usize, d: i32| d + by + i32::from(r >= 8);
    let chord_bar = |n: usize| s.form[n];
    let long_bars = |rows: [usize; 2]| -> Result<(), String> {
        let v = only(BASS)?;
        for n in rows {
            good(
                hits(now, v, n * 16..n * 16 + 16).iter().all(|r| r % 8 == 0),
                "there are short notes",
            )?;
        }
        Ok(())
    };
    let leaps = |rows: [usize; 2]| -> Result<(), String> {
        let v = only(BASS)?;
        for n in rows {
            let old = s.bar(BASS, chord_bar(n));
            for (r, o) in old.iter().enumerate().filter(|(_, c)| s.pitched(c)) {
                let new = now.0[n * 16 + r][v];
                let by = (i32::from(new.note) - i32::from(o.note)).abs();
                good(
                    if r < 8 { by == 0 } else { by == 12 },
                    &format!("row {r} went from {} to {}", o.note, new.note),
                )?;
            }
        }
        Ok(())
    };
    let rhythm = |rows: [usize; 2]| -> Result<(), String> {
        let v = only(BASS)?;
        for n in rows {
            let (beat, notes) = (s.bar(BASS, n), s.bar(BASS, chord_bar(n)));
            for r in 0..16 {
                let c = &now.0[n * 16 + r][v];
                good(
                    s.pitched(c) == s.pitched(&beat[r]),
                    "that is not A's rhythm",
                )?;
                good(
                    !s.pitched(c) || notes.iter().any(|o| o.note == c.note),
                    "a note that is not in the bar of this chord",
                )?;
            }
        }
        Ok(())
    };
    let written = |rows: [usize; 2]| -> Result<(), String> {
        let v = only(BASS)?;
        for n in rows {
            good(
                bar(now, v, n) == s.bar(BASS, chord_bar(n)),
                "the bass is not as written",
            )?;
        }
        Ok(())
    };
    let last_rows = |job: usize, from: usize, want: &[usize], sound: u8| -> Result<(), String> {
        let v = only(job)?;
        good(
            (0..from).all(|r| was.0[r][v] == now.0[r][v]),
            "it reaches further back",
        )?;
        let got = hits(now, v, from..ROWS);
        good(got == want, &format!("strokes on {got:?}"))?;
        good(
            got.iter().all(|&r| now.0[r][v].instrument == sound),
            "another sound",
        )
    };
    let growing = |job: usize| -> Result<(), String> {
        let v = voice(job)?;
        let loud: Vec<u8> = hits(now, v, 56..ROWS)
            .iter()
            .map(|&r| now.0[r][v].param)
            .collect();
        good(
            loud.last() > loud.first() && loud.windows(2).filter(|w| w[1] < w[0]).count() <= 1,
            &format!("loudness {loud:?} does not grow"),
        )
    };
    let walk = |rows: &[usize], from_above: Option<bool>| -> Result<(), String> {
        let v = only(BASS)?;
        let goal = s.in_b[BASS]
            .and_then(|w| s.b.0.iter().find(|r| s.pitched(&r[w])).map(|r| r[w].note))
            .ok_or("B has no bass")?;
        let got = hits(now, v, rows[0]..ROWS);
        good(got == rows, &format!("steps on {got:?}"))?;
        let steps: Vec<i32> = got.iter().map(|&r| s.step(now.0[r][v].note)).collect();
        let way = steps[1] - steps[0];
        good(
            way.abs() == 1
                && steps.windows(2).all(|w| w[1] - w[0] == way)
                && steps[steps.len() - 1] + way == s.step(goal),
            &format!("steps {steps:?} to {}", s.step(goal)),
        )?;
        good(
            from_above.is_none_or(|above| above == (way < 0)),
            "it comes from the other side",
        )
    };
    let half_time = |from: [usize; 2]| -> Result<(), String> {
        let v = only(DRUM)?;
        for r in 0..ROWS {
            let want = if r % 2 == 1 {
                Cell::default()
            } else {
                s.bar(DRUM, from[r / 32])[r / 2 % 16]
            };
            good(now.0[r][v] == want, &format!("row {r} is not half time"))?;
        }
        Ok(())
    };
    let thin = |every: [usize; 2], bass: bool| -> Result<(), String> {
        for v in 0..4 {
            let mine = s.held >> v & 1 == 0
                && (s.voice[DRUM] == Some(v) || (bass && s.voice[BASS] == Some(v)));
            for r in 0..ROWS {
                let stays = !mine || r % every[r / 32] == 0;
                let want = if stays { was.0[r][v] } else { Cell::default() };
                good(now.0[r][v] == want, &format!("row {r} voice {v}"))?;
            }
        }
        Ok(())
    };
    // the bass line of some rows before, said by the tune
    let reply =
        |speak: &dyn Fn(usize) -> bool, back: usize, over: Option<usize>| -> Result<(), String> {
            let (v, b) = (only(TUNE)?, voice(BASS)?);
            let mut by: Vec<(usize, i32)> = Vec::new();
            let mut pivot = None;
            for r in 0..ROWS {
                let (c, o) = (&now.0[r][v], r.checked_sub(back).map(|q| now.0[q][b]));
                let o = o.filter(|o| speak(r) && s.pitched(o));
                good(
                    s.pitched(c) == o.is_some(),
                    &format!("row {r}: the tune does not say what the bass said"),
                )?;
                let Some(o) = o else { continue };
                let mut want = s.step(o.note);
                if let Some(length) = over {
                    let (at, p) = *pivot.get_or_insert((r / length, want));
                    let p = if at == r / length {
                        p
                    } else {
                        pivot = Some((r / length, want));
                        want
                    };
                    want = 2 * p - want;
                }
                by.push((r / back.max(8), s.step(c.note) - want));
            }
            good(!by.is_empty(), "the tune says nothing")?;
            good(
                by.iter().all(|b| b.1 % 7 == 0)
                    && by.windows(2).all(|w| w[0].0 != w[1].0 || w[0].1 == w[1].1),
                &format!("moved by {by:?}"),
            )
        };
    // notes of the chord, in some rhythm
    let sing = |want: &dyn Fn(usize) -> bool| -> Result<usize, String> {
        let v = only(TUNE)?;
        for r in 0..ROWS {
            let c = &now.0[r][v];
            good(
                s.pitched(c) == want(r),
                &format!("row {r}: that is not the rhythm it names"),
            )?;
            if s.pitched(c) {
                let above = (s.step(c.note) - 1 - s.root(now, r, home)).rem_euclid(7);
                good(
                    matches!(above, 0 | 2 | 4),
                    &format!("row {r}: step {above} above the root is not in the chord"),
                )?;
            }
        }
        Ok(v)
    };
    let bass_at = |r: usize| voice(BASS).is_ok_and(|b| s.pitched(&now.0[r][b]));
    let turn = |v: usize, up: bool| -> Result<(), String> {
        for n in [1, 3] {
            let got = hits(now, v, n * 16..n * 16 + 16);
            let same_chord =
                |i: usize, j: usize| s.root(now, got[i], home) == s.root(now, got[j], home);
            if got.len() > 1 && same_chord(0, 1) {
                let (x, y) = (now.0[got[0]][v].note, now.0[got[1]][v].note);
                good(
                    (y > x) == up,
                    &format!("bar {} begins the other way", n + 1),
                )?;
            }
        }
        Ok(())
    };
    let keep = |length: usize| -> Result<(), String> {
        for r in 0..ROWS {
            good(
                now.0[r] == s.a.0[r % length],
                &format!("row {r} is not what was written"),
            )?;
        }
        Ok(())
    };
    let under = |rows: [&[(usize, i32)]; 1]| -> Result<(), String> {
        let v = only(BASS)?;
        for n in 0..4 {
            let got = hits(now, v, n * 16..n * 16 + 16);
            let want: Vec<usize> = rows[0].iter().map(|w| n * 16 + w.0).collect();
            good(got == want, &format!("bass on {got:?}"))?;
            let root = s.step(now.0[got[0]][v].note);
            good(root <= 7, "the bass is not low")?;
            for (r, w) in got.iter().zip(rows[0]) {
                let c = now.0[*r][v];
                good(
                    s.step(c.note) - root == w.1 && c.instrument == synth::BASS,
                    &format!("row {r} is {} steps over the root", s.step(c.note) - root),
                )?;
            }
            if let Some(chord) = s.chord_at(now, n * 16) {
                good(
                    (s.step(chord) - root).rem_euclid(7) == 0,
                    "the bass does not stand under the chord",
                )?;
            }
        }
        Ok(())
    };
    let pulse = |want: &dyn Fn(usize) -> u8| -> Result<(), String> {
        let v = only(DRUM)?;
        for (r, cells) in now.0.iter().enumerate() {
            let c = cells[v];
            good(
                c.instrument == want(r % 16),
                &format!("row {r} plays sound {}", c.instrument),
            )?;
        }
        Ok(())
    };
    let pads = |every: usize| -> Result<(), String> {
        let v = only(CHORD)?;
        good(
            hits(now, v, 0..ROWS) == (0..ROWS).step_by(every).collect::<Vec<_>>(),
            "the chords sit elsewhere",
        )?;
        for r in (0..ROWS).step_by(every) {
            let c = now.0[r][v];
            let third = if c.instrument == synth::MAJOR {
                [4, 7, 11, 14]
            } else {
                [3, 7, 10, 14]
            };
            let inside = |n: i32| s.scale[(i32::from(c.note) - 1 + n).rem_euclid(12) as usize];
            good(
                inside(0) && third[..3].iter().all(|&n| inside(n)),
                &format!("row {r}: the chord has a note outside the key"),
            )?;
            good(c.effect == 0xc && c.param <= 32, "it is not soft")?;
        }
        Ok(())
    };
    let f = |n: usize| s.form[n];
    match line.words.as_str() {
        "KEEP THE BEAT\tA'S DRUMS CARRY ACROSS" => bars(DRUM, [0, 1, 2, 3]),
        "CHANGE THE BEAT\tA'S DRUMS, THEN B'S LAST TWO BARS" => bars(DRUM, [0, 1, 6, 7]),
        "TURN THE BEAT\tA'S DRUMS, SECOND HALF FIRST" => bars(DRUM, [2, 3, 0, 1]),
        "TRADE THE BEAT\tA AND B TAKE TURNS, BAR BY BAR" => bars(DRUM, [0, 5, 2, 7]),
        "CALL\tTHE BASS AS WRITTEN UNDER BARS 1 AND 2" => written([0, 1]),
        "ANSWER\tTHE BASS AS WRITTEN UNDER BARS 3 AND 4" => written([2, 3]),
        "CALL\tTHE RHYTHM OF A'S BASS, BARS 1 AND 2" => rhythm([0, 1]),
        "ANSWER\tTHE CHORD'S BASS NOTES IN A'S RHYTHM" => rhythm([2, 3]),
        "CALL\tBASS IN LONG HELD NOTES, BARS 1 AND 2" => long_bars([0, 1]),
        "ANSWER\tBASS IN LONG HELD NOTES, BARS 3 AND 4" => long_bars([2, 3]),
        "CALL\tTHE BASS LEAPS LATE IN BARS 1 AND 2" => leaps([0, 1]),
        "ANSWER\tTHE BASS LEAPS LATE IN BARS 3 AND 4" => leaps([2, 3]),
        "HARMONY\tA'S CHORDS, TO AGREE WITH THE VOICE THAT STAYS" => bars(CHORD, [0, 1, 2, 3]),
        "HARMONY\tA'S FIRST TWO BARS, THEN B'S" => bars(CHORD, [0, 1, 4, 5]),
        "HARMONY\tA'S LAST TWO BARS, THEN B'S FIRST" => bars(CHORD, [2, 3, 4, 5]),
        "HARMONY\tA AND B TAKE TURNS, BAR BY BAR" => bars(CHORD, [0, 4, 2, 6]),
        "HARMONY\tA'S FIRST TWO BARS, THEN B'S LAST" => bars(CHORD, [0, 1, 6, 7]),
        "TURN OVER\tA'S TUNE MIRRORED, THEN B'S AND A SOFT MIRROR" => tune(
            [
                (0, &same, &over(0, false), &loud),
                (1, &same, &over(1, false), &loud),
                (4, &same, &still, &loud),
                (4, &same, &over(4, false), &soft),
            ],
            true,
        ),
        "TURN OVER\tEVERY BAR OF THE TUNE MIRRORED" => tune(
            [0, 1, 2, 3].map(&f).each_ref().map(|n| {
                let turned: &dyn Fn(usize, i32) -> i32 = Box::leak(Box::new(over(*n, false)));
                (
                    *n,
                    &same as &dyn Fn(usize) -> usize,
                    turned,
                    &loud as &dyn Fn(usize) -> bool,
                )
            }),
            true,
        ),
        "TURN ROUND\tA'S TUNE BACKWARD, THEN B'S FORWARD" => tune(
            [
                (0, &back, &still, &loud),
                (1, &back, &still, &loud),
                (4, &same, &still, &loud),
                (5, &same, &still, &loud),
            ],
            true,
        ),
        "TURN BOTH\tA'S TUNE BACKWARD AND MIRRORED, THEN B'S" => tune(
            [
                (2, &back, &over(2, true), &loud),
                (3, &back, &over(3, true), &loud),
                (4, &same, &still, &loud),
                (5, &same, &still, &loud),
            ],
            true,
        ),
        "ECHO\tA BAR OF TUNE, THEN THE SAME SOFTLY, TWICE" => tune(
            [
                (f(0), &same, &still, &loud),
                (f(0), &same, &still, &soft),
                (f(2), &same, &still, &loud),
                (f(2), &same, &still, &soft),
            ],
            false,
        ),
        "ECHO\tTHE SECOND BARS OF THE TUNE, EACH THEN SOFTLY" => tune(
            [
                (f(1), &same, &still, &loud),
                (f(1), &same, &still, &soft),
                (f(3), &same, &still, &loud),
                (f(3), &same, &still, &soft),
            ],
            false,
        ),
        "ECHO\tA THEN B, EACH ANSWERED SOFTLY TWO STEPS UP" => tune(
            [
                (0, &same, &still, &loud),
                (0, &same, &up(2), &soft),
                (4, &same, &still, &loud),
                (4, &same, &up(2), &soft),
            ],
            false,
        ),
        "ECHO\tHALF BARS OF TUNE, EACH ANSWERED SOFTLY AT ONCE" => tune(
            [0, 1, 2, 3].map(|n| {
                (
                    f(n),
                    &half as &dyn Fn(usize) -> usize,
                    &still as &dyn Fn(usize, i32) -> i32,
                    &late as &dyn Fn(usize) -> bool,
                )
            }),
            false,
        ),
        "CLIMB\tA'S FIRST BAR, A STEP HIGHER EVERY TIME" => tune(
            [
                (0, &same, &still, &loud),
                (0, &same, &up(1), &loud),
                (0, &same, &up(2), &loud),
                (0, &same, &up(3), &loud),
            ],
            false,
        ),
        "CLIMB DOWN\tA'S FIRST BAR, A STEP LOWER EVERY TIME" => tune(
            [
                (0, &same, &still, &loud),
                (0, &same, &up(-1), &loud),
                (0, &same, &up(-2), &loud),
                (0, &same, &up(-3), &loud),
            ],
            false,
        ),
        "CLIMB\tB'S TUNE COMES CLOSER STEP BY STEP" => tune(
            [
                (4, &same, &up(-3), &loud),
                (4, &same, &up(-2), &loud),
                (4, &same, &up(-1), &loud),
                (4, &same, &still, &loud),
            ],
            false,
        ),
        "LEAP\tA'S TUNE, TWO STEPS UP, THEN B'S COMING HOME" => tune(
            [
                (0, &same, &still, &loud),
                (0, &same, &up(2), &loud),
                (4, &same, &up(-2), &loud),
                (4, &same, &still, &loud),
            ],
            false,
        ),
        "RISE\tA'S FIRST TWO BARS, THEN BOTH TWO STEPS HIGHER" => tune(
            [
                (0, &same, &still, &loud),
                (1, &same, &still, &loud),
                (0, &same, &up(2), &loud),
                (1, &same, &up(2), &loud),
            ],
            false,
        ),
        "RISE\tA'S FIRST BAR, TWO STEPS HIGHER EVERY TIME" => tune(
            [
                (0, &same, &still, &loud),
                (0, &same, &up(2), &loud),
                (0, &same, &up(4), &loud),
                (0, &same, &up(6), &loud),
            ],
            false,
        ),
        "RISE\tA'S FIRST HALF BAR, A STEP HIGHER EVERY TIME" => tune(
            [
                (0, &half, &climb(0), &loud),
                (0, &half, &climb(2), &loud),
                (0, &half, &climb(4), &loud),
                (0, &half, &climb(6), &loud),
            ],
            false,
        ),
        "RISE\tNOTES OF THE CHORD, EVERY BAR FROM HIGHER UP" => {
            let v = voice(TUNE)?;
            sing(&|r| s.pitched(&now.0[r][v]))?;
            let firsts: Vec<u8> = (0..4).map(|n| now.0[n * 16][v].note).collect();
            good(
                firsts.windows(2).all(|w| w[1] > w[0]) && hits(now, v, 0..ROWS).len() >= 16,
                &format!("the bars begin on {firsts:?}"),
            )
        }
        "REPLY\tBARS 2 AND 4 SAY THE BASS LINE BACK, HIGH UP" => reply(&|r| r & 16 != 0, 16, None),
        "REPLY\tHALF A BAR OF BASS, THEN THE TUNE SAYS IT BACK" => reply(&|r| r & 8 != 0, 8, None),
        "REPLY\tBARS 2 AND 4 SAY THE BASS LINE UPSIDE DOWN" => {
            reply(&|r| r & 16 != 0, 16, Some(16))
        }
        "FOLLOW\tTHE TUNE PLAYS THE BASS LINE ONE BEAT LATER" => reply(&|_| true, 4, None),
        "ANSWER\tBARS 2 AND 4: THE BASS RHYTHM UP THE CHORD" => {
            sing(&|r| r & 16 != 0 && bass_at(r - 16)).and_then(|v| turn(v, true))
        }
        "ANSWER\tBARS 2 AND 4: THE BASS RHYTHM DOWN THE CHORD" => {
            sing(&|r| r & 16 != 0 && bass_at(r - 16)).and_then(|v| turn(v, false))
        }
        "ANSWER\tHALF A BAR OF BASS, THEN ITS RHYTHM ON THE CHORD" => {
            sing(&|r| r & 8 != 0 && bass_at(r - 8)).map(|_| ())
        }
        "WEAVE\tNOTES OF THE CHORD WHERE THE BASS RESTS" => {
            sing(&|r| r % 2 == 0 && !bass_at(r)).map(|_| ())
        }
        "THIN\tTHE BEATS ALONE, THEN EVERY SECOND STEP" => thin([4, 2], true),
        "THIN\tDRUMS ON THE BEATS ALONE" => thin([4, 4], false),
        "THIN\tEVERY SECOND STEP, THEN THE BEATS ALONE" => thin([2, 4], true),
        "THIN\tEVERY SECOND STEP STAYS" => thin([2, 2], true),
        "FILL\tSIX GROWING SNARES INTO B" => {
            last_rows(DRUM, 56, &[56, 58, 60, 61, 62, 63], synth::SNARE)
                .and_then(|()| growing(DRUM))
        }
        "FILL\tFOUR GROWING LOW DRUMS INTO B" => {
            last_rows(DRUM, 56, &[56, 59, 62, 63], synth::KICK).and_then(|()| growing(DRUM))
        }
        "FILL\tFOUR SNARES ACROSS THE BEAT INTO B" => {
            last_rows(DRUM, 56, &[56, 59, 61, 63], synth::SNARE)
        }
        "STOP\tONE SNARE, THEN A HOLE BEFORE B" => last_rows(DRUM, 56, &[56], synth::SNARE),
        "WALK\tFOUR STEPS FROM BELOW TO B'S FIRST BASS NOTE" => {
            walk(&[56, 58, 60, 62], Some(false))
        }
        "WALK\tFOUR STEPS FROM ABOVE TO B'S FIRST BASS NOTE" => walk(&[56, 58, 60, 62], Some(true)),
        "WALK\tTWO LATE STEPS TO B'S FIRST BASS NOTE" => walk(&[60, 62], None),
        "WALK\tFOUR SLOW STEPS THROUGH THE LAST BAR" => walk(&[48, 52, 56, 60], None),
        "SWELL\tWIND RISES THROUGH THE LAST BAR" => last_rows(TUNE, 48, &[48], synth::SWELL),
        "SWELL\tWIND RISES IN THE LAST HALF BAR" => last_rows(TUNE, 56, &[56], synth::SWELL),
        "HALF TIME\tA'S FIRST TWO BARS OF DRUMS OVER FOUR" => half_time([0, 1]),
        "HALF TIME\tB'S FIRST TWO BARS OF DRUMS OVER FOUR" => half_time([4, 5]),
        "HALF TIME\tA'S LAST TWO BARS OF DRUMS OVER FOUR" => half_time([2, 3]),
        "HALF TIME\tA'S FIRST BAR OF DRUMS, TWICE" => half_time([0, 0]),
        "MEND\tSTRAY NOTES PULLED INTO THE KEY" => {
            for r in 0..ROWS {
                for v in 0..4 {
                    let (o, n) = (&was.0[r][v], &now.0[r][v]);
                    let stray = s.pitched(o) && !s.scale[usize::from(o.note - 1) % 12];
                    // down, or up where the piano has no step of the key below
                    let under = (1..o.note).any(|x| s.scale[usize::from(x - 1) % 12]);
                    let want = if under {
                        o.note.wrapping_sub(1)
                    } else {
                        o.note + 1
                    };
                    let fine = o == n || (stray && n.note == want);
                    good(fine, &format!("row {r}: {o:?} became {n:?}"))?;
                }
            }
            Ok(())
        }
        "MEND\tTUNE STEPPED OFF THE BASS WHERE THEY RUBBED" => {
            let v = only(TUNE)?;
            for r in 0..ROWS {
                let (o, n) = (&was.0[r][v], &now.0[r][v]);
                let rubbed = voice(BASS).is_ok_and(|b| {
                    was.0[..=r]
                        .iter()
                        .rev()
                        .find(|q| s.pitched(&q[b]))
                        .is_some_and(|q| {
                            matches!(
                                (i32::from(o.note) - i32::from(q[b].note)).rem_euclid(12),
                                1 | 11
                            )
                        })
                });
                let fine = o == n
                    || (rubbed && r % 4 == 0 && (s.step(o.note) - s.step(n.note)).abs() == 1);
                good(fine, &format!("row {r}: {o:?} became {n:?}"))?;
            }
            Ok(())
        }
        "STEP BACK\tTHAT DID NOT HELP, SO IT IS GONE" => Ok(()),
        "KEEP\tWHAT YOU WROTE, NOTE FOR NOTE" => keep(64),
        "KEEP\tTHE BAR YOU WROTE, FOUR TIMES" => keep(16),
        "KEEP\tTHE TWO BARS YOU WROTE, TWICE" => keep(32),
        "BASS\tA LOW NOTE AND ITS FIFTH UNDER EVERY BAR" => under([&[(0, 0), (8, 4)]]),
        "BASS\tONE LONG LOW NOTE UNDER EVERY BAR" => under([&[(0, 0)]]),
        "BASS\tONE LOW NOTE ON EVERY BEAT" => under([&[(0, 0), (4, 0), (8, 0), (12, 0)]]),
        "BASS\tLOW NOTES WITH A LEAP AND A STEP BETWEEN" => {
            under([&[(0, 0), (6, 7), (8, 0), (14, 4)]])
        }
        "PULSE\tLOW DRUM AND HAT BY TURNS, ONE A BEAT" => pulse(&|r| match r {
            0 | 8 => synth::KICK,
            4 | 12 => synth::HAT,
            _ => 0,
        }),
        "PULSE\tLOW DRUM, SNARE, AND HATS BETWEEN" => pulse(&|r| match r {
            0 | 8 => synth::KICK,
            4 | 12 => synth::SNARE,
            r if r % 2 == 0 => synth::HAT,
            _ => 0,
        }),
        "PULSE\tA LOW DRUM ON EVERY BEAT, HATS BETWEEN" => pulse(&|r| match r {
            r if r % 4 == 0 => synth::KICK,
            r if r % 2 == 0 => synth::HAT,
            _ => 0,
        }),
        "PULSE\tSOFT HATS ALONE, TWO TO A BEAT" => {
            pulse(&|r| if r % 2 == 0 { synth::HAT } else { 0 })
        }
        "CHORDS\tONE SOFT CHORD A BAR OVER THE BASS" => pads(16),
        "CHORDS\tTWO SOFT CHORDS A BAR OVER THE BASS" => pads(8),
        other => Err(format!("nobody knows the sentence {other:?}")),
    }
}

// ---- Random songs ----

pub(super) struct Dice(pub u32);
impl Dice {
    fn roll(&mut self, sides: usize) -> usize {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 17;
        self.0 ^= self.0 << 5;
        self.0 as usize % sides
    }
    fn of<T: Copy>(&mut self, from: &[T]) -> T {
        from[self.roll(from.len())]
    }
}

const KINDS: [&str; 10] = [
    "a short tune alone",
    "a sparse tune",
    "a bass alone",
    "a beat alone",
    "chords alone",
    "four voices",
    "four voices, some notes strays",
    "nothing, or silences",
    "voices in other places",
    "two voices with one job",
];

fn random_part(
    dice: &mut Dice,
    p: &mut Pattern,
    v: usize,
    job: usize,
    tonic: usize,
    stray: bool,
    bars: std::ops::Range<usize>,
) {
    const MAJOR: [usize; 7] = [0, 2, 4, 5, 7, 9, 11];
    let sound = match job {
        DRUM => 1,
        BASS => synth::BASS,
        CHORD => dice.of(&[synth::MINOR, synth::MAJOR, synth::STAB_MINOR]),
        _ => dice.of(&[
            synth::KEYS,
            synth::LEAD,
            synth::PLUCK,
            synth::STRINGS,
            synth::BELL,
        ]),
    };
    let gap = match job {
        DRUM => dice.of(&[1, 2, 2, 4]),
        CHORD => dice.of(&[4, 8, 16]),
        _ => dice.of(&[1, 2, 2, 3, 4, 8]),
    };
    let rest = dice.of(&[0, 0, 2, 5]);
    // mostly in the middle; sometimes hard against either end of the piano
    let (low, high) = match (job, dice.roll(6)) {
        (BASS, 0) => (1, 36),
        (BASS, _) => (1, 16),
        (_, 0) => (28, 36),
        (_, 1) => (1, 9),
        (_, 2) => (1, 36),
        _ => (10, 30),
    };
    let notes: Vec<usize> = (low..=high)
        .filter(|n| MAJOR.contains(&((n - 1 + 12 - tonic) % 12)))
        .collect();
    let mut at = dice.roll(notes.len());
    let rows = bars.start * 16..bars.end * 16;
    for (r, cells) in p.0.iter_mut().enumerate() {
        if !rows.contains(&r) {
            continue;
        }
        if r % gap != 0 || dice.roll(10) < rest {
            if dice.roll(30) == 0 {
                cells[v].note = OFF;
            }
            continue;
        }
        at = (at + notes.len() + dice.roll(5) - 2).min(2 * notes.len() - 1) % notes.len();
        let mut note = notes[at];
        if stray && dice.roll(6) == 0 {
            note = (note + 1).min(36);
        }
        let c = &mut cells[v];
        c.note = note as u8;
        c.instrument = if job == DRUM {
            1 + dice.roll(5) as u8
        } else {
            sound
        };
        if dice.roll(8) == 0 {
            (c.effect, c.param) = dice.of(&[(0xc, 40), (1, 4), (2, 3), (0xa, 1), (4, 0x42)]);
        }
    }
}

fn random_song(dice: &mut Dice, kind: usize) -> (Pattern, Pattern) {
    let (mut a, mut b) = (Pattern::default(), Pattern::default());
    let tonic = dice.roll(12);
    let free = dice.roll(4);
    match kind {
        0 => {
            let bars = 1 + dice.roll(2);
            random_part(dice, &mut a, free, TUNE, tonic, false, 0..bars);
            b = a.clone();
        }
        1 => {
            random_part(dice, &mut a, free, TUNE, tonic, false, 0..4);
            for cells in &mut a.0 {
                if dice.roll(3) > 0 {
                    cells[free] = Cell::default();
                }
            }
            if dice.roll(2) == 0 {
                b = a.clone();
            }
        }
        2..=4 => {
            let job = [BASS, DRUM, CHORD][kind - 2];
            random_part(dice, &mut a, free, job, tonic, false, 0..4);
            if dice.roll(2) == 0 {
                random_part(dice, &mut b, free, job, tonic, false, 0..4);
            }
        }
        7 => {
            for _ in 0..dice.roll(4) {
                a.0[dice.roll(ROWS)][dice.roll(4)].note = OFF;
            }
        }
        _ => {
            let mut seats = [DRUM, BASS, CHORD, TUNE];
            if kind >= 8 {
                for n in (1..4).rev() {
                    seats.swap(n, dice.roll(n + 1));
                }
            }
            for p in [&mut a, &mut b] {
                for (v, mut job) in seats.into_iter().enumerate() {
                    if kind == 9 && v == free {
                        job = seats[(v + 1) % 4];
                    }
                    if dice.roll(6) > 0 {
                        random_part(dice, p, v, job, tonic, kind == 6, 0..4);
                    }
                }
                if kind == 8 && dice.roll(2) == 0 {
                    seats.swap(0, 3);
                }
            }
        }
    }
    (a, b)
}

fn packed(p: &Pattern) -> Vec<u8> {
    p.0.iter()
        .flatten()
        .flat_map(|c| [c.note, c.instrument, c.effect, c.param])
        .collect()
}

impl Desk {
    /// The sentence of step `n` of the draft, from the program's own table of words.
    pub(super) fn step_words(&self, n: usize) -> Line {
        let b = self.bytes("card_steps", n * 4, 4);
        let text = |at: usize| -> String {
            self.m.ram()[at..]
                .iter()
                .take_while(|&&c| c != 0)
                .map(|&c| char::from(c))
                .collect()
        };
        let mut words = text(self.long_at("tool_words", usize::from(b[0]) * 4) as usize);
        let reason = b[1] & 15;
        if reason != 0 {
            let name = words.split('\t').next().unwrap_or_default().to_string();
            let why = text(self.long_at("step_reasons", usize::from(reason) * 4) as usize);
            words = format!("{name}\t{why}");
        }
        let count = usize::from(u16::from_be_bytes([b[2], b[3]]));
        Line {
            words,
            reason,
            cells: count & 0xfff,
            settled: count >> 12,
            octave: i32::from(b[1] & 0x80 != 0) - i32::from(b[1] & 0x40 != 0),
        }
    }
    fn scene(&self, a: &Pattern, b: &Pattern) -> Scene {
        let mut s = Scene {
            a: a.clone(),
            b: b.clone(),
            roles: roles(),
            in_a: [None; 5],
            in_b: [None; 5],
            voice: [None; 5],
            scale: scale(self.byte("key_tonic"), self.byte("key_minor") != 0),
            form: FORMS[0],
            held: self.bytes("keeper_context", 2, 1)[0],
        };
        s.in_a = s.places(a);
        s.in_b = s.places(b);
        let chosen = self.bytes("voice_for", 0, 5);
        s.voice = std::array::from_fn(|job| {
            (job > 0 && chosen[job] < 4).then(|| usize::from(chosen[job]))
        });
        s
    }
}

/// Songs by the hundred, each asked for one of the five wishes, a few takes each. `seed` decides
/// them all.
pub(super) fn sentences(name: &'static str, seed: u32, songs: usize) -> Step {
    let mut d = Desk::start(name)?;
    d.panel(3);
    d.row(8)?;
    let mut dice = Dice(seed);
    let (mut lines, mut drafts, mut refused, mut again) = (0, 0, 0, 0);
    let mut seen: std::collections::BTreeMap<String, usize> = std::collections::BTreeMap::new();
    let mut why_not: std::collections::BTreeMap<String, usize> = std::collections::BTreeMap::new();
    let show = std::env::var_os("PATTERNB_TAKES").is_some();
    // PATTERNB_FROM=N goes straight to song N, to look at a fault again
    let from = std::env::var("PATTERNB_FROM").map_or(0, |n| n.parse().unwrap_or(0));
    for n in 0..songs {
        let kind = dice.roll(KINDS.len());
        let (a, b) = random_song(&mut dice, kind);
        let alone = dice.roll(3) == 0; // one place: B is A
        let b = if alone { a.clone() } else { b };
        let own = dice.roll(3) == 0; // leave the wish to the keeper
        let wish = dice.roll(5) as u8;
        let held = if dice.roll(4) == 0 {
            dice.roll(16) as u8
        } else {
            0
        };
        let takes = 1 + dice.roll(3);
        if n < from {
            continue;
        }
        let base = d.at("patterns");
        d.m.poke(base, &packed(&a));
        d.m.poke(base + 1024, &packed(&b));
        let head = d.at("song_header");
        d.m.poke(head + 16, &[0, if alone { 1 } else { 2 }, 0, 2]);
        d.m.poke(head + 128, &[0, 1]);
        for (label, bytes) in [
            ("keeper_state", &[0u8][..]),
            ("play_pattern", &[0]),
            ("song_place", &[0, 0]),
            ("ways_at", &[0xff]),
            ("wish_chosen", &[if own { 0 } else { 0xff }]),
        ] {
            let at = d.at(label);
            d.m.poke(at, bytes);
        }
        let context = d.at("keeper_context");
        d.m.poke(context, &[wish]);
        d.m.poke(context + 2, &[held]);
        let mut last: Option<Pattern> = None;
        for take in 0..takes {
            d.m.tap(key::RETURN);
            let mut was: Option<Pattern> = None;
            let mut done = 0;
            let mut said = Vec::new();
            let mut scene = d.scene(&a, &b);
            let mut wish = d.byte("keeper_context");
            let mut tries = 0;
            let waiting = d.at("keeper_wait");
            let fail = |d: &Desk, why: String, said: &[String], now: &Pattern| -> Fault {
                let _ = d.picture("fault");
                let text = |p: &Pattern| -> String {
                    p.0.iter()
                        .enumerate()
                        .filter(|(_, r)| r.iter().any(|c| *c != Cell::default()))
                        .map(|(n, r)| {
                            let cells: Vec<String> = r
                                .iter()
                                .map(|c| {
                                    format!(
                                        "{:2}.{:x}.{:x}{:02x}",
                                        c.note, c.instrument, c.effect, c.param
                                    )
                                })
                                .collect();
                            format!("   {n:02} {}\n", cells.join("  "))
                        })
                        .collect()
                };
                Fault::Fail(format!(
                    "song {n} ({}), take {take}, {}, held {held:04b}: {why}\n  steps {said:#?}\n A\n{} B\n{} draft\n{}",
                    KINDS[kind],
                    WISHES[usize::from(d.byte("keeper_context"))],
                    text(&a),
                    text(&b),
                    text(now)
                ))
            };
            let home = |d: &Desk, s: &Scene| (s.step(d.byte("key_tonic") + 1) - 1) % 7;
            for frames in 0.. {
                if d.byte("keeper_state") == 1 {
                    wish = d.byte("keeper_context");
                    if was.is_none() {
                        scene = d.scene(&a, &b);
                        was = Some(d.pattern(DRAFT));
                    }
                }
                let mut steps = usize::from(d.word("steps_count"));
                if steps > done {
                    d.m.run(1); // the step may be half written down; the next one waits
                }
                if d.byte("tried_again") != tries {
                    // it came out like an earlier take, and the keeper has begun anew
                    tries = d.byte("tried_again");
                    d.m.run(3); // wiping takes longer than what is left of a frame
                    (steps, done, was) = (0, 0, Some(d.pattern(DRAFT)));
                    scene = d.scene(&a, &b);
                    said.clear();
                }
                if let Some(before) = was
                    .as_mut()
                    .filter(|_| d.byte("keeper_state") != 0 && steps > done)
                {
                    let now = d.pattern(DRAFT);
                    let line = d.step_words(done);
                    scene.form = FORMS[usize::from(d.byte("draft_form"))];
                    said.push(format!(
                        "{}  cells {} on chord {} octave {}",
                        line.words, line.cells, line.settled, line.octave
                    ));
                    judge_line(&scene, &line, before, &now, home(&d, &scene))
                        .map_err(|why| fail(&d, why, &said, &now))?;
                    *seen.entry(line.words.clone()).or_default() += 1;
                    *before = now;
                    lines += 1;
                    done += 1;
                }
                if d.byte("keeper_state") != 1 && frames > 2 {
                    break;
                }
                ensure(frames < 2000, "the keeper never ends")?;
                d.m.poke(waiting, &[0, 0]);
                d.m.run(1);
            }
            let now = d.pattern(DRAFT);
            let notes = |p: &Pattern, job: usize| -> usize {
                let v = scene.places(p)[job];
                v.map_or(0, |v| hits(p, v, 0..ROWS).len())
            };
            let union: Vec<usize> = (1..5)
                .filter(|&j| scene.in_a[j].is_some() || scene.in_b[j].is_some())
                .collect();
            if d.byte("keeper_state") != 2 || was.is_none() {
                // the panel and the line are painted over a few frames
                let mut words = d.message();
                for _ in 0..12 {
                    d.m.run(4);
                    let next = d.message();
                    if next == words && d.byte("panel_dirty") == 0 {
                        break;
                    }
                    words = next;
                }
                let truth = if words.starts_with("THERE ARE NO NOTES HERE YET") {
                    union.is_empty() || (wish == 4 && a.0.iter().flatten().all(|c| !struck(c)))
                } else if words.starts_with("THERE IS NO BASS TO ANSWER") {
                    wish == 0 && (!union.contains(&BASS) || scene.voice[BASS].is_none())
                } else if words.starts_with("THERE IS NO TUNE TO TURN") {
                    wish == 3 && (!union.contains(&TUNE) || scene.voice[TUNE].is_none())
                } else if words.starts_with("THERE IS ONLY A BEAT") {
                    wish == 2 && !union.iter().any(|&j| j > DRUM && scene.voice[j].is_some())
                } else if words.starts_with("THERE ARE NO NOTES HERE TO PLAY UNDER") {
                    wish == 4 && (2..5).all(|j| scene.in_a[j].is_none())
                } else if words.starts_with("ALL FOUR VOICES ARE TAKEN") {
                    (wish == 0 || wish == 2) && (0..4).all(|v| scene.job(&a, v) != 0)
                } else if words.starts_with("DRUMS, BASS AND CHORDS ARE ALL HERE") {
                    wish == 4
                        && ((1..4).all(|j| scene.in_a[j].is_some())
                            || (0..4).all(|v| scene.job(&a, v) != 0))
                } else {
                    words.starts_with("I TRIED ALL I KNOW HERE")
                        || words.starts_with("ALL I TRIED CAME OUT JUST LIKE A")
                };
                if !truth {
                    return Err(fail(
                        &d,
                        format!("it refused, and that is not so: {words:?}"),
                        &said,
                        &now,
                    ));
                }
                let short = words
                    .split(['.', ','])
                    .next()
                    .unwrap_or_default()
                    .to_string();
                if own && union.len() > 1 && show {
                    println!(
                        "  own wish {} refused: {words} {}",
                        WISHES[usize::from(wish)],
                        KINDS[kind]
                    );
                }
                *why_not.entry(short).or_default() += 1;
                refused += 1;
                break;
            }
            if last.as_ref() == Some(&now) {
                d.m.run(12);
                let words = d.message();
                if words.starts_with("ALL I TRIED CAME OUT JUST LIKE A")
                    || words.starts_with("I TRIED ALL I KNOW HERE")
                {
                    refused += 1; // and the take before is still on offer
                    break;
                }
            }
            drafts += 1;
            // what the whole draft owes you
            let whole = || -> Result<(), String> {
                let all: usize = now.0.iter().flatten().filter(|c| struck(c)).count();
                if union.is_empty() {
                    return Err("a draft made from nothing".into());
                }
                if all < 2 {
                    return Err(format!("a draft of {all} notes"));
                }
                for v in 0..4 {
                    let job = scene.job(&a, v);
                    let extra = wish != 4 && job != 0 && scene.in_a[job] != Some(v);
                    if (held & (1 << v) != 0 || extra)
                        && (0..ROWS).any(|r| now.0[r][v] != a.0[r][v])
                    {
                        return Err(format!("voice {} should be as it is in A", v + 1));
                    }
                    if wish == 4 && job != 0 && hits(&now, v, 0..ROWS).is_empty() {
                        return Err(format!("the notes of voice {} are gone", v + 1));
                    }
                }
                if let [only] = union[..]
                    && notes(&now, only) == 0
                    && !(0..4).any(|v| scene.job(&now, v) == only)
                {
                    return Err("the one part that was written is not in the draft".into());
                }
                let tune_free = scene.voice[TUNE].is_some_and(|v| held & (1 << v) == 0);
                let steps = |rows: std::ops::Range<usize>| -> Vec<i32> {
                    let v = scene.voice[TUNE].unwrap_or(0);
                    rows.filter(|&r| scene.pitched(&now.0[r][v]))
                        .map(|r| scene.step(now.0[r][v].note))
                        .collect()
                };
                if wish == 2 && tune_free {
                    let (one, two) = (steps(0..32), steps(32..64));
                    let mean = |s: &[i32]| f64::from(s.iter().sum::<i32>()) / s.len().max(1) as f64;
                    if one.is_empty() || two.is_empty() || mean(&two) < mean(&one) + 0.5 {
                        return Err(format!("it does not lift: {one:?} then {two:?}"));
                    }
                }
                if wish == 0 && tune_free {
                    let mut kinds = steps(0..64);
                    let count = kinds.len();
                    kinds.sort_unstable();
                    kinds.dedup();
                    if kinds.len() < 3 || count < 4 {
                        return Err(format!("an answer of {count} notes on steps {kinds:?}"));
                    }
                }
                Ok(())
            };
            whole().map_err(|why| fail(&d, why, &said, &now))?;
            if last.as_ref() == Some(&now) {
                let mut words = d.message();
                for _ in 0..12 {
                    d.m.run(4);
                    words = d.message();
                }
                ensure(
                    words.starts_with("NO NEW IDEA IS LEFT HERE"),
                    format!("song {n}: the same take again, and the screen says {words}"),
                )?;
                again += 1;
            }
            if last.as_ref() == Some(&now) && show {
                println!(
                    "  song {n} ({}): two takes in a row are the same, {}",
                    KINDS[kind],
                    WISHES[usize::from(wish)]
                );
            }
            last = Some(now);
        }
    }
    if show {
        for (words, count) in &seen {
            println!("  {count:5}  {}", words.replace('\t', ": "));
        }
        for (words, count) in &why_not {
            println!("  {count:5}  refused: {words}");
        }
    }
    d.say(&format!(
        "{} random songs, {drafts} drafts and {refused} refusals: {lines} sentences of {} kinds, each true of its notes; {again} takes came before, and were called so",
        songs - from.min(songs),
        seen.len()
    ));
    Ok(())
}
