//! Pattern B disk tool.
use a500::studio::{adf, build, export, songs, synth};
use std::process::ExitCode;

const USAGE: &str = "usage: patternb build                 make target/patternb/PatternB.adf
       patternb inspect DISK.adf      check the boot block and list the songs on a disk
       patternb export DISK.adf       list the songs on a disk
       patternb export DISK.adf SHELF|NAME OUT.mod
                                      write a song as a module for ProTracker and other players
       patternb modules DIR           write the two songs as M.K. modules
       patternb play SCRIPT OUTDIR    boot the disk in an emulator and follow a script
       patternb verify [STAGE]        play the finished disk from cold boot to ending and check it";

fn run() -> Result<ExitCode, String> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    match args.as_slice() {
        ["build"] => {
            let report = build::build()?;
            for line in &report.lines {
                println!("{line}");
            }
            println!("wrote {}", report.image.display());
        }
        ["inspect", path] => inspect(path)?,
        ["export", path] => export(path, None)?,
        ["export", path, which, out] => export(path, Some((which, out)))?,
        ["modules", dir] => {
            let bank = synth::bank();
            for song in [songs::last_tram(), songs::salt_and_neon()] {
                let path = format!("{dir}/{}.mod", song.title.to_lowercase().replace(' ', "-"));
                std::fs::write(&path, song.module(&bank)).map_err(|e| e.to_string())?;
                println!("wrote {path}");
            }
        }
        #[cfg(target_os = "linux")]
        ["play", script, out] => play(script, out)?,
        #[cfg(target_os = "linux")]
        ["verify"] => return Ok(a500::studio::check::all()),
        #[cfg(target_os = "linux")]
        ["verify", stage] => return Ok(a500::studio::check::stage(stage)),
        _ => return Err(USAGE.into()),
    }
    Ok(ExitCode::SUCCESS)
}

fn inspect(path: &str) -> Result<(), String> {
    let image = std::fs::read(path).map_err(|e| e.to_string())?;
    adf::check(&image)?;
    println!("boot block good");
    for track in 0..=adf::TRACKS - build::SONG_TRACKS {
        let at = track * adf::TRACK;
        if image[at..].starts_with(songs::MAGIC) {
            match songs::Song::unpack(&image[at..at + songs::FILE_BYTES]) {
                Ok(s) => println!(
                    "track {track}: {} ({} places, {} patterns, {} BPM)",
                    s.title,
                    s.order.len(),
                    s.patterns.len(),
                    s.tempo
                ),
                Err(e) => println!("track {track}: damaged, {e}"),
            }
        }
    }
    Ok(())
}

/// A song leaves the disk as a module; without a wish for one, say which there are.
fn export(path: &str, wish: Option<(&str, &str)>) -> Result<(), String> {
    let image = std::fs::read(path).map_err(|e| format!("{path}: {e}"))?;
    let songs = export::songs_on(&image)?;
    let list = || {
        songs
            .iter()
            .map(|s| format!("{}: {}", s.place, s.title))
            .collect::<Vec<_>>()
            .join("\n")
    };
    let Some((which, out)) = wish else {
        println!("{}", list());
        return Ok(());
    };
    let named = |s: &&export::Found| s.place == which || s.title.eq_ignore_ascii_case(which.trim());
    let Some(song) = songs.iter().find(named) else {
        return Err(format!(
            "no song {which} on this disk. There are:\n{}",
            list()
        ));
    };
    if let Some(warning) = song.warning {
        println!("{}: {warning}", song.title);
    }
    let made = export::export(song.file, &synth::bank())?;
    std::fs::write(out, &made.module).map_err(|e| format!("{out}: {e}"))?;
    println!("wrote {} to {out}, {} bytes", song.title, made.module.len());
    for note in made.notes {
        println!("  {note}");
    }
    Ok(())
}

/// Script lines: run N | tap KEY | chord KEY KEY | down KEY | up KEY | type LETTERS |
/// move DX DY | click | rclick | eject | insert DISK | shot NAME | wav NAME | freeze FILE |
/// thaw FILE | byte, word or long LABEL [OFFSET] | text LABEL SIZE | dump LABEL OFFSET SIZE FILE | poke LABEL HEX.
/// KEY is a libretro code or a single character.
#[cfg(target_os = "linux")]
fn play(script: &str, out: &str) -> Result<(), String> {
    use a500::retro::{BENCH_512K, Machine, PUAE, STOCK_A500};
    let text = std::fs::read_to_string(script).map_err(|e| e.to_string())?;
    let disk = std::path::Path::new(out).join("disk.adf");
    std::fs::copy(build::IMAGE, &disk).map_err(|e| e.to_string())?;
    let mut options = STOCK_A500.to_vec();
    // PATTERNB_OPTIONS="key=value,key=value" tries another machine profile.
    let extra = std::env::var("PATTERNB_OPTIONS").unwrap_or_default();
    options.splice(0..0, extra.split(',').filter_map(|o| o.split_once('=')));
    let rom = if extra == "bench" {
        Some(build::bench_rom()?)
    } else {
        None
    };
    if rom.is_some() {
        options.splice(0..0, BENCH_512K.iter().copied());
    }
    let mut m =
        Machine::boot(PUAE, &disk, &options, rom.as_deref()).map_err(|e| format!("{e:?}"))?;
    let key = |s: &str| {
        s.parse()
            .ok()
            .filter(|_| s.len() > 1)
            .unwrap_or(u32::from(s.as_bytes()[0]))
    };
    for line in text
        .lines()
        .map(str::trim)
        .filter(|l| !l.is_empty() && !l.starts_with('#'))
    {
        let parts: Vec<&str> = line.split_whitespace().collect();
        let number = |i: usize| parts[i].parse::<i32>().unwrap();
        match parts[0] {
            "run" => m.run(number(1) as u64),
            "tap" => m.tap(key(parts[1])),
            "chord" => m.chord(key(parts[1]), key(parts[2])),
            "type" => parts[1].bytes().for_each(|b| m.tap(u32::from(b))),
            "down" => m.key(key(parts[1]), true),
            "up" => m.key(key(parts[1]), false),
            "move" => {
                m.mouse(number(1), number(2));
                m.run(2);
            }
            "click" | "rclick" => {
                let which = usize::from(parts[0] == "rclick");
                m.button(which, true);
                m.run(4);
                m.button(which, false);
                m.run(4);
            }
            "eject" => println!("eject: {}", m.eject()),
            "insert" => println!("insert: {}", m.insert(std::path::Path::new(parts[1]))),
            "freeze" => {
                let data = m.freeze().ok_or("the core cannot save its state")?;
                std::fs::write(parts[1], data).map_err(|e| e.to_string())?;
            }
            "thaw" => {
                let data = std::fs::read(parts[1]).map_err(|e| e.to_string())?;
                m.run(1);
                if !m.thaw(&data) {
                    return Err(format!("{}: state refused", parts[1]));
                }
            }
            "poke" => {
                let at = build::symbol(parts[1])?;
                let bytes: Result<Vec<u8>, _> = (0..parts[2].len() / 2)
                    .map(|i| u8::from_str_radix(&parts[2][i * 2..i * 2 + 2], 16))
                    .collect();
                m.poke(at, &bytes.map_err(|e| e.to_string())?);
            }
            "shot" => m
                .frame()
                .save_ppm(&std::path::Path::new(out).join(format!("{}.ppm", parts[1])))
                .map_err(|e| e.to_string())?,
            "quiet" => drop(m.take_audio()),
            "wav" => {
                let sound = m.take_audio();
                let path = std::path::Path::new(out).join(format!("{}.wav", parts[1]));
                std::fs::write(path, a500::retro::wav(&sound, m.sample_rate as u32))
                    .map_err(|e| e.to_string())?;
            }
            "word" | "long" | "byte" => {
                let offset = parts.get(2).map_or(0, |o| o.parse::<isize>().unwrap());
                let at = build::symbol(parts[1])?.wrapping_add_signed(offset);
                let size = match parts[0] {
                    "byte" => 1,
                    "word" => 2,
                    _ => 4,
                };
                let v = m.ram()[at..at + size]
                    .iter()
                    .fold(0u32, |v, b| v << 8 | u32::from(*b));
                println!(
                    "{} {} = {v} ({v:#x}) at frame {}",
                    parts[0], parts[1], m.frames
                );
            }
            "dump" => {
                let at = build::symbol(parts[1])? + number(2) as usize;
                std::fs::write(parts[4], &m.ram()[at..at + number(3) as usize])
                    .map_err(|e| e.to_string())?;
            }
            "text" => {
                let at = build::symbol(parts[1])?;
                let bytes = &m.ram()[at..at + number(2) as usize];
                println!("{}: {}", parts[1], String::from_utf8_lossy(bytes));
            }
            _ => return Err(format!("unknown step: {line}")),
        }
    }
    Ok(())
}

fn main() -> ExitCode {
    match run() {
        Ok(code) => code,
        Err(e) => {
            eprintln!("{e}");
            ExitCode::FAILURE
        }
    }
}
