//! Makes the disk: writes the data, runs the 68000 assembler, and lays everything out in tracks.
use super::{adf, art, font, songs, synth};
use std::f64::consts::TAU;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

pub const DIR: &str = "target/patternb";
pub const IMAGE: &str = "target/patternb/PatternB.adf";
pub const KERNEL_BASE: usize = 0x1000;
pub const CHIP: usize = 512 * 1024;
/// Track numbers. Saves are whole tracks, so a save never shares a track with anything else.
pub const SCENE_TRACK: usize = 12;
pub const SONG_TRACKS: usize = 5;
pub const SAVE_SLOTS: usize = 4;
pub const SAVE_TRACK: usize = 116;
/// What stands in both lists of shelves on a new disk.
const NEVER_WRITTEN: &[u8] = b"PBN0";
pub const MEMORY_TRACK: usize = SAVE_TRACK + SAVE_SLOTS * 2 * SONG_TRACKS;

pub struct Report {
    pub image: PathBuf,
    pub lines: Vec<String>,
}

fn words(values: &[u16]) -> Vec<u8> {
    values.iter().flat_map(|v| v.to_be_bytes()).collect()
}

fn tracks(bytes: usize) -> usize {
    bytes.div_ceil(adf::TRACK)
}

/// How many art rows each water line climbs, so the whole bank fits in the reflection.
fn climb(lines: usize, rows: usize) -> Vec<u8> {
    let at = |line: usize| -> usize {
        let t = line as f64 / lines as f64;
        // Waves near the horizon are closer together.
        (rows as f64 * (0.82 * t + 0.18 * t * t)) as usize
    };
    (0..lines).map(|l| (at(l + 1) - at(l)) as u8).collect()
}

/// Run one line of the 68000 toolchain, from the path or from the container image.
pub fn toolchain() -> Result<Vec<String>, String> {
    if Command::new("m68k-linux-gnu-as")
        .arg("--version")
        .output()
        .is_ok()
    {
        return Ok(Vec::new());
    }
    let image = std::env::var("PATTERNB_TOOLS").unwrap_or_else(|_| "tokens4-m68k".into());
    let here = std::env::current_dir().map_err(|e| e.to_string())?;
    let found = Command::new("podman")
        .args(["image", "exists", &image])
        .status();
    if !found.is_ok_and(|s| s.success()) {
        return Err("needs m68k-linux-gnu binutils, or a podman image named tokens4-m68k".into());
    }
    let mount = format!("{}:/work:Z", here.display());
    Ok([
        "podman",
        "run",
        "--rm",
        "--network",
        "none",
        "-v",
        &mount,
        "-w",
        "/work",
        &image,
    ]
    .map(String::from)
    .to_vec())
}

fn assemble(prefix: &[String], name: &str, base: usize) -> Result<(Vec<u8>, String), String> {
    let run = |tool: &str, args: &[&str]| -> Result<String, String> {
        let mut all = prefix.to_vec();
        all.push(format!("m68k-linux-gnu-{tool}"));
        all.extend(args.iter().map(|a| (*a).to_owned()));
        let out = Command::new(&all[0])
            .args(&all[1..])
            .output()
            .map_err(|e| e.to_string())?;
        if !out.status.success() {
            return Err(format!(
                "{tool} {name}: {}",
                String::from_utf8_lossy(&out.stderr)
            ));
        }
        Ok(String::from_utf8_lossy(&out.stdout).into())
    };
    let (source, object) = (format!("asm/studio/{name}.s"), format!("{DIR}/{name}.o"));
    let (elf, bin) = (format!("{DIR}/{name}.elf"), format!("{DIR}/{name}.bin"));
    run(
        "as",
        &[
            "-m68000",
            "--register-prefix-optional",
            "--fatal-warnings",
            "-o",
            &object,
            &source,
        ],
    )?;
    let text = format!("-Ttext={base:#x}");
    let mut link = vec!["-N", "--no-warn-rwx-segments", &text, "-o", &elf, &object];
    if name == "benchrom" {
        link.insert(1, "-Tbss=0x60000");
    }
    run("ld", &link)?;
    run(
        "objcopy",
        &["-O", "binary", "-j", ".text", "-j", ".data", &elf, &bin],
    )?;
    let symbols = run("nm", &["-n", &elf])?;
    Ok((fs::read(&bin).map_err(|e| e.to_string())?, symbols))
}

/// The bench ROM: original code standing in for a Kickstart, for tests only.
pub fn bench_rom() -> Result<PathBuf, String> {
    const SIZE: usize = 256 * 1024;
    let (mut rom, _) = assemble(&toolchain()?, "benchrom", 0xfc_0000)?;
    rom.resize(SIZE, 0);
    // An A500 answers interrupt acknowledge cycles from the last sixteen bytes of its ROM.
    for (n, vector) in rom[SIZE - 16..]
        .as_chunks_mut::<2>()
        .0
        .iter_mut()
        .zip(24u8..)
    {
        n[1] = vector;
    }
    let path = Path::new(DIR).join("bench.rom");
    fs::write(&path, rom).map_err(|e| e.to_string())?;
    Ok(path)
}

/// Address of a label in the running program, for tests that watch the machine.
pub fn symbol(name: &str) -> Result<usize, String> {
    if let Some(hex) = name.strip_prefix('$') {
        return usize::from_str_radix(hex, 16).map_err(|e| e.to_string());
    }
    let text = fs::read_to_string(format!("{DIR}/kernel.sym")).map_err(|e| e.to_string())?;
    lookup(&text, name).ok_or_else(|| format!("no symbol {name}"))
}

fn lookup(symbols: &str, name: &str) -> Option<usize> {
    symbols.lines().find_map(|l| {
        let mut parts = l.split_whitespace();
        let (at, _, label) = (parts.next()?, parts.next()?, parts.next()?);
        (label == name).then(|| usize::from_str_radix(at, 16).ok())?
    })
}

pub fn build() -> Result<Report, String> {
    let fail = |e: std::io::Error| e.to_string();
    fs::create_dir_all(DIR).map_err(fail)?;
    let put = |name: &str, data: &[u8]| fs::write(format!("{DIR}/{name}"), data).map_err(fail);

    let scene = art::scene();
    let whole = art::Region {
        x: 0,
        y: 0,
        width: art::WIDTH,
        height: art::HEIGHT,
    };
    let mut picture = scene.plain.planes(&whole);
    let mut at = Vec::new();
    for (canvas, region) in [
        (&scene.bridged, &art::SPAN),
        (&scene.plain, &art::SPAN),
        (&scene.titled, &art::LOGO),
        (&scene.plain, &art::LOGO),
    ] {
        at.push(picture.len());
        picture.extend(canvas.planes(region));
    }
    picture.resize(tracks(picture.len()) * adf::TRACK, 0);

    let instruments = synth::bank();
    let mut bank = synth::pack_bank(&instruments);
    let sound_bytes = bank.len();
    bank.resize(tracks(bank.len()) * adf::TRACK, 0);
    let bank_track = SCENE_TRACK + tracks(picture.len());
    let factory_track = bank_track + tracks(bank.len());
    if factory_track + 2 * SONG_TRACKS > SAVE_TRACK {
        return Err("samples run into the save area".into());
    }

    put("palette.bin", &words(&art::PALETTE))?;
    put("deep.bin", &words(&art::PALETTE.map(art::under_water)))?;
    put("sky.bin", &words(&art::sky_gradient()))?;
    put("water.bin", &words(&art::water_gradient()))?;
    put("logo.bin", &words(&art::logo_gradient()))?;
    put("font.bin", &font::hires())?;
    let sine: Vec<u8> = (0..256)
        .map(|i| ((f64::from(i) * TAU / 256.0).sin() * 127.0).round() as i8 as u8)
        .collect();
    put("sine.bin", &sine)?;
    put("steps.bin", &climb(art::WATER_LINES, 148))?;
    put("steps_strip.bin", &climb(16, 36))?;

    let layout = |kernel: usize| {
        let offset = |r: &art::Region| r.y * art::ROW_BYTES * art::PLANES + r.x / 8;
        let mut text = String::from("| Written by the disk tool. Do not edit.\n");
        for (name, value) in [
            ("KERNEL_BASE", KERNEL_BASE),
            ("KERNEL_BYTES", kernel),
            ("SCENE_TRACK", SCENE_TRACK),
            ("SCENE_TRACKS", tracks(picture.len())),
            ("SCENE_BYTES", picture.len()),
            ("SPAN_BRIDGED", at[0]),
            ("SPAN_PLAIN", at[1]),
            ("LOGO_IMAGE", at[2]),
            ("LOGO_PLAIN", at[3]),
            ("SPAN_OFFSET", offset(&art::SPAN)),
            ("SPAN_BYTES", art::SPAN.width / 8),
            ("SPAN_H", art::SPAN.height),
            ("LOGO_OFFSET", offset(&art::LOGO)),
            ("LOGO_BYTES", art::LOGO.width / 8),
            ("LOGO_Y", art::LOGO.y),
            ("LOGO_H", art::LOGO.height),
            ("BANK_TRACK", bank_track),
            ("BANK_TRACKS", tracks(bank.len())),
            ("BANK_BYTES", bank.len()),
            ("INSTRUMENTS", instruments.len()),
            ("FACTORY_TRACK", factory_track),
            ("SONG_TRACKS", SONG_TRACKS),
            ("SAVE_TRACK", SAVE_TRACK),
            ("MEMORY_TRACK", MEMORY_TRACK),
        ] {
            text += &format!(".equ {name}, {value}\n");
        }
        text
    };
    let prefix = toolchain()?;
    put("layout.inc", layout(0).as_bytes())?;
    let (mut kernel, symbols) = assemble(&prefix, "kernel", KERNEL_BASE)?;
    put("kernel.sym", symbols.as_bytes())?;
    let end = lookup(&symbols, "bss_end").ok_or("no bss_end")?;
    if end > CHIP {
        return Err(format!(
            "program ends at {end:#x}, past 512 KiB of Chip RAM"
        ));
    }
    // Whole sectors, with the last longword making the sum zero for the boot block.
    let code_bytes = kernel.len();
    let size = (kernel.len() + 4).next_multiple_of(adf::SECTOR);
    kernel.resize(size, 0);
    let sum = 0u32.wrapping_sub(songs::long_sum(&kernel));
    kernel[size - 4..].copy_from_slice(&sum.to_be_bytes());
    if adf::BOOT + size > SCENE_TRACK * adf::TRACK {
        return Err("kernel runs into the picture tracks".into());
    }
    put("layout.inc", layout(size).as_bytes())?;
    let (boot, _) = assemble(&prefix, "boot", 0)?;

    let mut disk = adf::Disk::new(&boot)?;
    disk.write(adf::BOOT, &kernel)?;
    disk.write(SCENE_TRACK * adf::TRACK, &picture)?;
    disk.write(bank_track * adf::TRACK, &bank)?;
    for (i, song) in [songs::last_tram(), songs::salt_and_neon()]
        .iter()
        .enumerate()
    {
        disk.write((factory_track + i * SONG_TRACKS) * adf::TRACK, &song.pack())?;
    }
    // so that a list that was never written is not taken for one that was wiped
    for side in 0..2 {
        disk.write((MEMORY_TRACK + side) * adf::TRACK, NEVER_WRITTEN)?;
    }
    adf::check(disk.bytes())?;
    fs::write(IMAGE, disk.bytes()).map_err(fail)?;
    let free = CHIP - end;
    Ok(Report {
        image: IMAGE.into(),
        lines: vec![
            format!("boot block {} of 1024 bytes", boot.len()),
            format!(
                "kernel {code_bytes} bytes, memory used to {end:#x}, {free} bytes of Chip RAM free"
            ),
            format!(
                "sound {sound_bytes} bytes in {} instruments",
                instruments.len()
            ),
            format!(
                "disk tracks used {} of 160, saves from track {SAVE_TRACK}",
                factory_track + 2 * SONG_TRACKS
            ),
        ],
    })
}

/// True when the image is older than any file it is made from.
pub fn stale() -> bool {
    let time = |p: &Path| fs::metadata(p).and_then(|m| m.modified()).ok();
    let Some(made) = time(Path::new(IMAGE)) else {
        return true;
    };
    ["asm/studio", "src/studio"].iter().any(|dir| {
        fs::read_dir(dir).is_ok_and(|d| {
            d.flatten()
                .any(|f| time(&f.path()).is_none_or(|t| t > made))
        })
    })
}
