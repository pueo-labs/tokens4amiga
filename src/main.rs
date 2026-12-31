use a500::{FILE_LIMIT, inspect};
use std::{
    env,
    fs::File,
    io::{self, Read, Write},
    process::ExitCode,
};

fn run() -> Result<(), String> {
    let args: Vec<_> = env::args_os().skip(1).collect();
    if let [cmd, path] = args.as_slice()
        && cmd == "pack"
    {
        let mut code = Vec::new();
        File::open(path)
            .and_then(|f| f.take(a500::CHIP + 1).read_to_end(&mut code))
            .map_err(|e| e.to_string())?;
        let bytes = a500::pack(&code)?;
        return io::stdout()
            .lock()
            .write_all(&bytes)
            .map_err(|e| e.to_string());
    }
    if let Some(cmd) = args.first()
        && cmd == "weather"
    {
        let code_bytes = match args.as_slice() {
            [_] => a500::weather::REFERENCE_CODE_HUNK_BYTES,
            [_, path] => {
                let mut bytes = Vec::new();
                File::open(path)
                    .and_then(|f| f.take(FILE_LIMIT + 1).read_to_end(&mut bytes))
                    .map_err(|e| e.to_string())?;
                let usage = inspect(&bytes)?;
                let rows = a500::weather::compare_all_modes(usage.code + usage.data + usage.bss);
                for row in &rows {
                    row.ram.check_with_hunk(&usage)?;
                }
                print!("{}", a500::weather::format_comparison_report(&rows));
                return Ok(());
            }
            _ => return Err("usage: a500 weather [HUNK_PATH]".into()),
        };
        let rows = a500::weather::compare_all_modes(code_bytes);
        for row in &rows {
            row.ram.headroom()?;
        }
        print!("{}", a500::weather::format_comparison_report(&rows));
        return Ok(());
    }
    if let Some(cmd) = args.first()
        && cmd == "harbor"
    {
        let code_bytes = match args.as_slice() {
            [_] => a500::harbor::REFERENCE_CODE_HUNK_BYTES,
            [_, path] => {
                let mut bytes = Vec::new();
                File::open(path)
                    .and_then(|f| f.take(FILE_LIMIT + 1).read_to_end(&mut bytes))
                    .map_err(|e| e.to_string())?;
                let usage = inspect(&bytes)?;
                let rows = a500::harbor::compare_survey_modes(usage.code + usage.data + usage.bss);
                for row in &rows[..3] {
                    row.check_with_hunk(&usage)?;
                }
                print!("{}", a500::harbor::format_survey_report(&rows));
                return Ok(());
            }
            _ => return Err("usage: a500 harbor [HUNK_PATH]".into()),
        };
        let rows = a500::harbor::compare_survey_modes(code_bytes);
        for row in &rows[..3] {
            row.headroom()?;
        }
        print!("{}", a500::harbor::format_survey_report(&rows));
        return Ok(());
    }
    if let Some(cmd) = args.first()
        && cmd == "lowwater"
    {
        let code_bytes = match args.as_slice() {
            [_] => a500::lowwater::REFERENCE_CODE_HUNK_BYTES,
            [_, path] => {
                let mut bytes = Vec::new();
                File::open(path)
                    .and_then(|f| f.take(FILE_LIMIT + 1).read_to_end(&mut bytes))
                    .map_err(|e| e.to_string())?;
                let usage = inspect(&bytes)?;
                let rows =
                    a500::lowwater::compare_lowwater_profiles(usage.code + usage.data + usage.bss);
                for row in &rows[..3] {
                    row.check_with_hunk(&usage)?;
                }
                print!("{}", a500::lowwater::format_lowwater_report(&rows));
                return Ok(());
            }
            _ => return Err("usage: a500 lowwater [HUNK_PATH]".into()),
        };
        let rows = a500::lowwater::compare_lowwater_profiles(code_bytes);
        for row in &rows[..3] {
            row.headroom()?;
        }
        print!("{}", a500::lowwater::format_lowwater_report(&rows));
        return Ok(());
    }
    if let Some(cmd) = args.first()
        && cmd == "mixdown"
    {
        let code_bytes = match args.as_slice() {
            [_] => a500::mixdown::REFERENCE_CODE_HUNK_BYTES,
            [_, path] => {
                let mut bytes = Vec::new();
                File::open(path)
                    .and_then(|f| f.take(FILE_LIMIT + 1).read_to_end(&mut bytes))
                    .map_err(|e| e.to_string())?;
                let usage = inspect(&bytes)?;
                let rows =
                    a500::mixdown::compare_mixdown_profiles(usage.code + usage.data + usage.bss);
                for row in &rows[..3] {
                    row.check_with_hunk(&usage)?;
                }
                print!("{}", a500::mixdown::format_mixdown_report(&rows));
                return Ok(());
            }
            _ => return Err("usage: a500 mixdown [HUNK_PATH]".into()),
        };
        let rows = a500::mixdown::compare_mixdown_profiles(code_bytes);
        for row in &rows[..3] {
            row.headroom()?;
        }
        print!("{}", a500::mixdown::format_mixdown_report(&rows));
        return Ok(());
    }
    let [cmd, path, reserve] = args.as_slice() else {
        return Err(
            "usage: a500 inspect PATH RESERVE_BYTES | a500 pack CODE > PROGRAM | a500 weather [HUNK_PATH] | a500 harbor [HUNK_PATH] | a500 lowwater [HUNK_PATH] | a500 mixdown [HUNK_PATH]"
                .into(),
        );
    };
    if cmd != "inspect" {
        return Err("expected inspect".into());
    }
    let reserve = reserve
        .to_str()
        .and_then(|s| s.parse::<u64>().ok())
        .ok_or("expected decimal reserve in bytes")?;
    let mut bytes = Vec::new();
    File::open(path)
        .and_then(|f| f.take(FILE_LIMIT + 1).read_to_end(&mut bytes))
        .map_err(|e| e.to_string())?;
    let usage = inspect(&bytes)?;
    println!(
        "PAL A500 OCS | 524288 bytes Chip RAM | disk bytes {}",
        bytes.len()
    );
    println!(
        "allocated bytes: code {}  data {}  BSS {}  external reserve {}",
        usage.code, usage.data, usage.bss, reserve
    );
    println!(
        "Chip-only subset {} bytes | RELOC32 entries {}",
        usage.chip_only, usage.relocations
    );
    println!(
        "unassigned bytes {} (static estimate)",
        usage.remaining(reserve)?
    );
    Ok(())
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("{e}");
            ExitCode::FAILURE
        }
    }
}
