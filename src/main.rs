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
    let [cmd, path, reserve] = args.as_slice() else {
        return Err("usage: a500 inspect PATH RESERVE_BYTES | a500 pack CODE > PROGRAM".into());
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
