//! Execute the packed WeatherBand Hunk on a 68000 core, verify bit-for-bit
//! parity against `a500::weather::WeatherMachine` (including the 40-byte
//! Chip-RAM OCS hardware shadow block), and run planted-fault negative controls.

use a500::weather::{
    ChipRamBreakdown, OcsVisualMode, WEATHER_PRESETS, WeatherMachine, compare_all_modes,
    forecast_oracle,
};
use m68000::{M68000, cpu_details::Mc68000};
use std::{fs, io::Read};

const EXEC: u32 = 0x1000;
const DOS: u32 = 0x2000;
const OPEN: u32 = EXEC - 552;
const CLOSE: u32 = EXEC - 414;
const INPUT: u32 = DOS - 54;
const OUTPUT: u32 = DOS - 60;
const READ: u32 = DOS - 42;
const WRITE: u32 = DOS - 48;

const LOCALS: usize = 216;
const SAVED: usize = 44;
const FRAME: usize = STACK - SAVED - LOCALS;
const STACK: usize = 0x7f000;
const RETURN: u32 = 0xff0000;
const OCS_SHADOW_OFFSET: usize = 40;
const OCS_SHADOW_LEN: usize = 40;
const INPUT_BYTE_OFFSET: usize = 80;
const DISPLAY_OFFSET: usize = 82;

#[derive(Clone, Copy, PartialEq)]
enum Fault {
    None,
    Open,
    Input,
    Output,
    Read,
    ShortWrite,
}

struct ExecResult {
    output: String,
    final_ocs_shadow: [u8; OCS_SHADOW_LEN],
}

fn execute(code: &[u8], base: usize, mut keys: &[u8], fault: Fault) -> ExecResult {
    let mut ram = vec![0xa5; a500::CHIP as usize];
    ram[4..8].copy_from_slice(&EXEC.to_be_bytes());
    ram[STACK..STACK + 4].copy_from_slice(&RETURN.to_be_bytes());
    ram[base..base + code.len()].copy_from_slice(code);
    for addr in [OPEN, CLOSE, INPUT, OUTPUT, READ, WRITE] {
        ram[addr as usize..][..2].copy_from_slice(&[0x4e, 0x75]); // RTS
    }
    let mut cpu = M68000::<Mc68000>::new_no_reset();
    cpu.regs.sr.s = false;
    cpu.regs.usp.0 = STACK as u32;
    cpu.regs.pc.0 = base as u32;
    for (i, r) in cpu
        .regs
        .d
        .iter_mut()
        .chain(cpu.regs.a.iter_mut())
        .enumerate()
    {
        r.0 = 0x12340000 + i as u32;
    }
    let data = cpu.regs.d;
    let addresses = cpu.regs.a;
    let mut output = Vec::new();
    let mut opened = false;
    let mut low = STACK;
    let mut last_shadow = [0u8; OCS_SHADOW_LEN];

    for _ in 0..1_000_000 {
        let r = &mut cpu.regs;
        low = low.min(r.sp() as usize);
        let pc = r.pc.0;
        if pc == RETURN {
            assert!(!opened);
            assert_eq!(r.sp() as usize, STACK + 4);
            assert_eq!(r.d[0].0, if fault == Fault::None { 0 } else { 20 });
            assert_eq!(&r.d[2..], &data[2..]);
            assert_eq!(&r.a[2..], &addresses[2..]);
            assert_eq!(&ram[base..base + code.len()], code);
            assert!(ram[STACK - 512..low].iter().all(|&v| v == 0xa5));
            assert!(low >= FRAME - 12);
            return ExecResult {
                output: String::from_utf8(output).unwrap(),
                final_ocs_shadow: last_shadow,
            };
        }
        let handle = r.d[1].0;
        let ptr = r.d[2].0 as usize;
        let len = r.d[3].0 as usize;
        if !(base..base + code.len()).contains(&(pc as usize)) {
            if matches!(pc, INPUT | OUTPUT | READ | WRITE) {
                assert!(opened);
                assert_eq!(r.a[6].0, DOS);
            }
            r.d[0].0 = match pc {
                OPEN => {
                    assert!(!opened);
                    assert_eq!(r.a[6].0, EXEC);
                    assert_eq!(r.d[0].0, 0);
                    assert_eq!(&ram[r.a[1].0 as usize..][..12], b"dos.library\0");
                    opened = fault != Fault::Open;
                    if opened { DOS } else { 0 }
                }
                CLOSE => {
                    assert!(opened);
                    assert_eq!(r.a[1].0, DOS);
                    assert_eq!(r.a[6].0, EXEC);
                    opened = false;
                    0
                }
                INPUT => {
                    if fault == Fault::Input {
                        0
                    } else {
                        7
                    }
                }
                OUTPUT => {
                    if fault == Fault::Output {
                        0
                    } else {
                        8
                    }
                }
                READ => {
                    assert!(opened && handle == 7 && len == 1);
                    assert_eq!(ptr, FRAME + INPUT_BYTE_OFFSET);
                    if fault == Fault::Read {
                        u32::MAX
                    } else if let Some((&key, rest)) = keys.split_first() {
                        ram[ptr] = key;
                        keys = rest;
                        1
                    } else {
                        0
                    }
                }
                WRITE => {
                    assert!(opened && handle == 8 && len <= 256 && output.len() < 65536);
                    assert!(
                        (base <= ptr && ptr + len <= base + code.len())
                            || (ptr == FRAME + DISPLAY_OFFSET && ptr + len <= FRAME + LOCALS)
                    );
                    if ptr == FRAME + DISPLAY_OFFSET {
                        last_shadow.copy_from_slice(
                            &ram[FRAME + OCS_SHADOW_OFFSET
                                ..FRAME + OCS_SHADOW_OFFSET + OCS_SHADOW_LEN],
                        );
                    }
                    output.extend_from_slice(&ram[ptr..ptr + len]);
                    if fault == Fault::ShortWrite {
                        0
                    } else {
                        len as u32
                    }
                }
                _ => panic!("unexpected PC {pc:08x}"),
            };
            r.a[0].0 = u32::MAX;
            r.a[1].0 = u32::MAX;
            r.d[1].0 = u32::MAX;
        }
        let (_, exception) = cpu.interpreter_exception(&mut ram[..]);
        assert!(
            exception.is_none(),
            "68000 exception {exception:?} at {pc:08x}"
        );
    }
    panic!("instruction limit reached")
}

fn check_replay(code: &[u8], inputs: &[&[u8]]) -> Result<(String, WeatherMachine), String> {
    let mut reference = WeatherMachine::default();
    let mut stream = Vec::new();
    let mut expected = vec![reference.panel()];
    for line in inputs {
        stream.extend_from_slice(line);
        stream.extend_from_slice(b"\r\n");
        reference.command(line);
        expected.push(reference.panel());
    }
    stream.extend_from_slice(b"q\n");

    let run_lo = execute(code, 0x4000, &stream, Fault::None);
    let run_hi = execute(code, 0x34000, &stream, Fault::None);
    if run_lo.output != run_hi.output || run_lo.final_ocs_shadow != run_hi.final_ocs_shadow {
        return Err("position-independence mismatch between $4000 and $34000".into());
    }

    let mut rendered = run_lo
        .output
        .lines()
        .map(|s| s.trim_start_matches("> "))
        .filter(|s| s.starts_with("MD ") || s.starts_with("WX "));
    for (i, want) in expected.iter().enumerate() {
        let Some(l1) = rendered.next() else {
            return Err(format!("missing panel {i} line 1"));
        };
        let Some(l2) = rendered.next() else {
            return Err(format!("missing panel {i} line 2"));
        };
        let actual = format!("{l1}\n{l2}");
        if &actual != want {
            return Err(format!(
                "panel {i} mismatch:\n  actual: {actual}\n  want:   {want}"
            ));
        }
    }
    if rendered.next().is_some() {
        return Err("unexpected trailing panel lines".into());
    }
    let want_shadow = reference.ocs_shadow().to_be_bytes();
    if run_lo.final_ocs_shadow != want_shadow {
        return Err(format!(
            "Chip-RAM OCS shadow mismatch:\n  actual: {:02X?}\n  want:   {:02X?}",
            run_lo.final_ocs_shadow, want_shadow
        ));
    }
    Ok((run_lo.output, reference))
}

fn patch_marked_bsr_with_nops(code: &[u8], marker: [u8; 4]) -> Vec<u8> {
    let positions: Vec<usize> = code
        .windows(4)
        .enumerate()
        .filter_map(|(i, w)| (w == marker).then_some(i))
        .collect();
    assert_eq!(
        positions.len(),
        1,
        "expected unique 4-byte marker {marker:02X?}, found {}",
        positions.len()
    );
    let pos = positions[0];
    let mut patched = code.to_vec();
    // Marker is [0x72, imm, 0x61, 0x00]; bsr.w clear_draft occupies pos+2..pos+6.
    patched[pos + 2..pos + 6].copy_from_slice(&[0x4e, 0x71, 0x4e, 0x71]); // nop; nop
    patched
}

pub fn verify() {
    let mut hunk = Vec::new();
    fs::File::open("target/WeatherBand")
        .unwrap()
        .take(a500::FILE_LIMIT + 1)
        .read_to_end(&mut hunk)
        .unwrap();
    let usage = a500::inspect(&hunk).unwrap();
    let code = &hunk[32..hunk.len() - 4];
    assert_eq!(hunk, a500::pack(code).unwrap());
    assert_eq!(usage.code as usize, code.len());

    // Verify all 3 OCS visual mode Chip RAM budgets against the real assembled Hunk.
    let comparisons = compare_all_modes(usage.code + usage.data + usage.bss);
    for row in &comparisons {
        row.ram.check_with_hunk(&usage).unwrap();
    }

    // 1. Visual modes, animation cels, Copper lamp cycle, Paula mute/unmute, and stepped forecast.
    let (_, m1) = check_replay(
        code,
        &[
            b"a", b"a", b"a", b"a", b"m", b"a", b"m", b"a", b"m", b"p", b"p", b"f", b"a", b"s",
            b"s", b"s", b"c",
        ],
    )
    .unwrap();
    let c1 = m1.committed.unwrap();
    assert_eq!(c1.class, forecast_oracle(WEATHER_PRESETS[0], 0).0);

    // 2. Cadence invariance: identical (facts, seed) under fast run vs animated stepped run.
    let (_, fast) = check_replay(code, &[b"t", b"t", b"t", b"t", b"e", b"r", b"c"]).unwrap();
    let (_, slow) = check_replay(
        code,
        &[
            b"t", b"a", b"m", b"t", b"p", b"t", b"a", b"t", b"e", b"f", b"a", b"s", b"m", b"a",
            b"s", b"p", b"s", b"a", b"c",
        ],
    )
    .unwrap();
    assert_eq!(fast.committed, slow.committed);
    let want_oracle = forecast_oracle(WEATHER_PRESETS[4], 1);
    assert_eq!(fast.committed.unwrap().class, want_oracle.0);
    assert_eq!(fast.committed.unwrap().score, want_oracle.1);

    // 3. One-key cancel (X and B) mid-step and when ready + weather-fact invalidation (T, 1-4, E).
    let (_, cancelled) = check_replay(
        code,
        &[
            b"r", b"x", b"c", // cancel ready draft with X, verify C commits nothing
            b"f", b"s", b"b", b"c", // cancel mid-step draft with B, verify C commits nothing
            b"r", b"t", b"c", // weather preset change invalidates ready draft
            b"r", b"1", b"c", // pressure edit invalidates ready draft
            b"r", b"2", b"c", // wind edit invalidates ready draft
            b"r", b"3", b"c", // visibility edit invalidates ready draft
            b"r", b"4", b"c", // tide edit invalidates ready draft
            b"r", b"e", b"c", // seed edit invalidates ready draft
        ],
    )
    .unwrap();
    assert_eq!(cancelled.committed, None);

    // 4. Sweep all 8 weather presets across both $4000 and $34000 bases + malformed input rejection.
    let mut sweep: Vec<&[u8]> = vec![b"cc", b"#C", b"c ", b"", b"\0C", b"\xff"];
    for _ in 0..8 {
        sweep.extend([b"r".as_slice(), b"c", b"a", b"t"]);
    }
    check_replay(code, &sweep).unwrap();

    // 5. Exec/DOS I/O fault handling and EOF clean exit.
    for fault in [
        Fault::Open,
        Fault::Input,
        Fault::Output,
        Fault::Read,
        Fault::ShortWrite,
    ] {
        execute(code, 0x4000, b"a\n", fault);
    }
    let eof = execute(code, 0x4000, b"r\nc", Fault::None);
    assert!(eof.output.contains("DFT FOG  STEP 4/4 OUT ----"));

    // 6. Planted-fault negative controls:
    // (a) Stale draft leak on cancel: NOP out bsr.w clear_draft in cmd_cancel.
    let fault_cancel = patch_marked_bsr_with_nops(code, [0x72, 0x58, 0x61, 0x00]);
    let cancel_err = check_replay(&fault_cancel, &[b"r", b"x", b"c"])
        .expect_err("planted cancel fault must be caught");
    assert!(
        cancel_err.contains("OUT FOG ") || cancel_err.contains("panel 2 mismatch"),
        "unexpected cancel fault error: {cancel_err}"
    );

    // (b) Stale forecast on weather change: NOP out bsr.w clear_draft in cmd_preset.
    let fault_weather = patch_marked_bsr_with_nops(code, [0x72, 0x54, 0x61, 0x00]);
    let weather_err = check_replay(&fault_weather, &[b"r", b"t", b"c"])
        .expect_err("planted weather-change invalidation fault must be caught");
    assert!(
        weather_err.contains("panel 2 mismatch"),
        "unexpected weather-change fault error: {weather_err}"
    );

    // (c) Chip RAM over-budget rejection against the packed WeatherBand Hunk.
    let mut over_budget =
        ChipRamBreakdown::for_mode(OcsVisualMode::DualPlayfieldParallax, usage.code);
    over_budget.visual_assets = a500::CHIP;
    assert_eq!(
        over_budget.check_with_hunk(&usage),
        Err("over 512 KiB Chip RAM budget")
    );

    // 7. Live m68000-replayed WeatherBand Hunk + OCS shadow cross-check against
    //    committed host-only CRT monitor diorama SVGs (#5).
    let live_hunk_sha = a500::diorama::sha256_hex(&hunk);
    assert_eq!(
        live_hunk_sha,
        a500::diorama::WEATHER_BAND_HUNK_SHA256,
        "WeatherBand Hunk SHA-256 drifted from showcase binding"
    );
    let live_showcase = execute(code, 0x4000, b"r\nc\na\na\na\nq\n", Fault::None);
    let ref_shadow = a500::diorama::canonical_showcase_machine().ocs_shadow();
    assert_eq!(
        live_showcase.final_ocs_shadow,
        ref_shadow.to_be_bytes(),
        "live m68000 OCS shadow diverged from host diorama reference"
    );
    let live_pixels = a500::diorama::render_radio_dial_frame(&ref_shadow);
    for view in [
        a500::diorama::DioramaView::Native,
        a500::diorama::DioramaView::Left,
        a500::diorama::DioramaView::Fixed,
        a500::diorama::DioramaView::Right,
    ] {
        let svg_path = format!("docs/showcase/{}", view.file_name());
        let svg =
            fs::read_to_string(&svg_path).unwrap_or_else(|e| panic!("missing {svg_path}: {e}"));
        a500::diorama::verify_svg_readback(&svg, &live_pixels, view, &live_hunk_sha)
            .unwrap_or_else(|e| panic!("{svg_path} failed live m68000 readback: {e}"));
    }

    println!(
        "PASS: WeatherBand ({} B code, {} B Hunk) at $4000/$34000, OCS shadow table, cadence invariance, cancel/weather invalidation, I/O faults, 3 planted-fault negative controls, and 4 host monitor diorama SVGs",
        usage.code,
        hunk.len()
    );
}
