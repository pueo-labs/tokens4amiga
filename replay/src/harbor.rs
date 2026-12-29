//! Execute the packed HarborSurvey Hunk on a 68000 core, verify bit-for-bit
//! parity against `a500::harbor::HarborSurveyMachine` (including the 32-byte
//! Chip-RAM OCS/Blitter/Paula shadow block), and run planted-fault controls.

use a500::harbor::{HARBOR_OCS_SHADOW_LEN, HarborSurveyMachine, compare_survey_modes};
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

const LOCALS: usize = 100;
const SAVED: usize = 44;
const FRAME: usize = STACK - SAVED - LOCALS;
const STACK: usize = 0x7f000;
const RETURN: u32 = 0xff0000;
const OCS_SHADOW_OFFSET: usize = 8;
const INPUT_BYTE_OFFSET: usize = 40;
const DISPLAY_OFFSET: usize = 42;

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
    final_ocs_shadow: [u8; HARBOR_OCS_SHADOW_LEN],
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
    let mut last_shadow = [0u8; HARBOR_OCS_SHADOW_LEN];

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
                    assert!(opened && handle == 8);
                    let ok_range =
                        (base..base + code.len()).contains(&ptr) || ptr == FRAME + DISPLAY_OFFSET;
                    assert!(ok_range, "unexpected write ptr {ptr:#x}");
                    if ptr == FRAME + DISPLAY_OFFSET {
                        last_shadow.copy_from_slice(
                            &ram[FRAME + OCS_SHADOW_OFFSET
                                ..FRAME + OCS_SHADOW_OFFSET + HARBOR_OCS_SHADOW_LEN],
                        );
                    }
                    if fault == Fault::ShortWrite {
                        len.saturating_sub(1) as u32
                    } else {
                        output.extend_from_slice(&ram[ptr..ptr + len]);
                        len as u32
                    }
                }
                other => panic!("unexpected jump to {other:#x}"),
            };
            r.a[0].0 = u32::MAX;
            r.a[1].0 = u32::MAX;
            r.d[1].0 = u32::MAX;
        }
        let (_, exception) = cpu.interpreter_exception(&mut ram[..]);
        assert!(
            exception.is_none(),
            "68000 exception {exception:?} at {pc:#x}"
        );
    }
    panic!("HarborSurvey 68000 execution timeout");
}

fn load_hunk_code(path: &str) -> Vec<u8> {
    let mut bytes = Vec::new();
    fs::File::open(path)
        .and_then(|f| f.take(a500::FILE_LIMIT + 1).read_to_end(&mut bytes))
        .expect("run assemble.sh and verify.sh first");
    let usage = a500::inspect(&bytes).expect("HarborSurvey Hunk must pass inspect");
    assert_eq!(usage.relocations, 0);
    let rows = compare_survey_modes(usage.code + usage.data + usage.bss);
    for row in &rows[..3] {
        row.check_with_hunk(&usage)
            .expect("HarborSurvey must fit 512 KiB PAL OCS Chip RAM");
    }
    assert!(rows[3].check_with_hunk(&usage).is_err());
    let longs = u32::from_be_bytes(bytes[28..32].try_into().unwrap()) as usize;
    bytes[32..32 + longs * 4].to_vec()
}

fn expected_transcript(keys: &[u8]) -> (String, [u8; HARBOR_OCS_SHADOW_LEN]) {
    let mut m = HarborSurveyMachine::default();
    let mut out = String::from("HarborSurvey: A/D turn I clue G file E reopen V mode Q quit\n");
    out.push_str(&m.format_panel());
    for &b in keys {
        if b == b'\n' || b == b'\r' {
            continue;
        }
        if !m.apply(b) {
            break;
        }
        out.push_str(&m.format_panel());
    }
    (out, m.ocs_shadow())
}

pub fn verify() {
    let code = load_hunk_code("target/HarborSurvey");
    // Ordinary full controller replay:
    // 1. Premature G refused (LOCK), I at N finds fog only (NONE)
    // 2. Turn D, D, D -> SE slip (angle 3) -> I adds slip clue (ADD) -> duplicate I stays 1 (DUP)
    // 3. E leave/reopen -> angle 0 with slip clue intact (OPEN)
    // 4. Turn A, A -> W breakwater (angle 6) -> I adds chain clue (ADD) -> G files report (FILE)
    // 5. E leave/reopen -> both clues & filed status intact (OPEN)
    // 6. V -> WIRE -> D -> V -> FIXED (locks angle 0, D & I cannot reach slip) -> V -> BAKED -> Q
    let script = b"G\nI\nD\nD\nD\nI\nI\nE\nA\nA\nI\nG\nE\nV\nD\nV\nD\nI\nV\nQ\n";
    let (want_out, want_shadow) = expected_transcript(script);

    for base in [0x4000usize, 0x34000usize] {
        let res = execute(&code, base, script, Fault::None);
        assert_eq!(
            res.output, want_out,
            "HarborSurvey panel diverged at {base:#x}"
        );
        assert_eq!(
            res.final_ocs_shadow, want_shadow,
            "HarborSurvey OCS shadow diverged at {base:#x}"
        );
    }

    // I/O fault injection checks (all must close dos.library cleanly and return 20)
    for fault in [
        Fault::Open,
        Fault::Input,
        Fault::Output,
        Fault::Read,
        Fault::ShortWrite,
    ] {
        let _ = execute(&code, 0x4000, b"Q\n", fault);
    }

    // Planted negative control 1: patch `cmp.b #3,%d0` (0x0c00 0x0003) -> `cmp.b #0,%d0`
    // so angle 0 leaks the occluded slip clue -> replay MUST detect divergence!
    let mut bad_leak = code.clone();
    let needle_slip = [0x0cu8, 0x00, 0x00, 0x03];
    let pos_slip = bad_leak
        .windows(4)
        .rposition(|w| w == needle_slip)
        .expect("locate angle-3 slip check in HarborSurvey");
    bad_leak[pos_slip + 3] = 0x00;
    let res_leak = execute(&bad_leak, 0x4000, b"I\nQ\n", Fault::None);
    let (want_clean, _) = expected_transcript(b"I\nQ\n");
    assert_ne!(
        res_leak.output, want_clean,
        "planted angle-0 slip-clue leak must be caught"
    );

    // Planted negative control 2: patch `addq.b #1,JOURNAL_CNT(%a4)` (0x522c 0x0003)
    // to `addq.b #2,JOURNAL_CNT(%a4)` (0x542c 0x0003) -> duplicate/inflated journal count caught!
    let mut bad_dup = code.clone();
    let needle_cnt = [0x52u8, 0x2c, 0x00, 0x03];
    let pos_cnt = bad_dup
        .windows(4)
        .position(|w| w == needle_cnt)
        .expect("locate journal increment in HarborSurvey");
    bad_dup[pos_cnt] = 0x54;
    let res_dup = execute(&bad_dup, 0x4000, b"D\nD\nD\nI\nQ\n", Fault::None);
    let (want_slip, _) = expected_transcript(b"D\nD\nD\nI\nQ\n");
    assert_ne!(
        res_dup.output, want_slip,
        "planted journal count inflation must be caught"
    );

    println!(
        "HarborSurvey 68000 replay OK ({} bytes code, bases $4000/$34000, 32 B OCS shadow exact, 5 I/O faults + 2 bytecode negative controls + RAW8 over-budget caught)",
        code.len()
    );
}
