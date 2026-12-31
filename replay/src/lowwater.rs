//! Execute the packed LowWater Hunk on a 68000 core, verify bit-for-bit
//! parity against `a500::lowwater::LowWaterMachine` across all four canonical
//! histories (both model-off and model-on, including the 40-byte Chip-RAM
//! OCS/Paula/Journal shadow block), and run planted-fault negative controls.

use a500::lowwater::{
    LB_STATUS_MLOK, LOWWATER_OCS_SHADOW_LEN, LowWaterMachine, compare_lowwater_profiles,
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

const LOCALS: usize = 148;
const SAVED: usize = 44;
const FRAME: usize = STACK - SAVED - LOCALS;
const STACK: usize = 0x7f000;
const RETURN: u32 = 0xff0000;
const INPUT_BYTE_OFFSET: usize = 26;
const OCS_SHADOW_OFFSET: usize = 28;
const DISPLAY_OFFSET: usize = 68;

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
    final_ocs_shadow: [u8; LOWWATER_OCS_SHADOW_LEN],
    instructions: u64,
    stack_used: usize,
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
    let mut last_shadow = [0u8; LOWWATER_OCS_SHADOW_LEN];

    for step in 0..1_000_000u64 {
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
                instructions: step,
                stack_used: STACK - low,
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
                                ..FRAME + OCS_SHADOW_OFFSET + LOWWATER_OCS_SHADOW_LEN],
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
    panic!("LowWater 68000 execution timeout");
}

fn load_hunk_code(path: &str) -> Vec<u8> {
    let mut bytes = Vec::new();
    fs::File::open(path)
        .and_then(|f| f.take(a500::FILE_LIMIT + 1).read_to_end(&mut bytes))
        .expect("run assemble.sh and verify.sh first");
    let usage = a500::inspect(&bytes).expect("LowWater Hunk must pass inspect");
    assert_eq!(usage.relocations, 0);
    let rows = compare_lowwater_profiles(usage.code + usage.data + usage.bss);
    for row in &rows[..3] {
        row.check_with_hunk(&usage)
            .expect("LowWater stock and separate expansion profiles must fit 512 KiB Chip RAM");
    }
    assert!(
        rows[3].check_with_hunk(&usage).is_err(),
        "OVERSIZED_CARDS negative comparator must fail 512 KiB Chip RAM budget"
    );
    let longs = u32::from_be_bytes(bytes[28..32].try_into().unwrap()) as usize;
    bytes[32..32 + longs * 4].to_vec()
}

fn expected_transcript(keys: &[u8]) -> (String, [u8; LOWWATER_OCS_SHADOW_LEN]) {
    let mut m = LowWaterMachine::default();
    let mut out = String::from(
        "LowWater: B/R/A verbs H retry 1/2 choice E end S save N new M ml L/K/U/X lb J cur Q quit\n",
    );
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
    let code = load_hunk_code("target/LowWater");

    // 1. Replay all four canonical histories start-to-ending BOTH model-off and model-on
    //    at both $4000 and $34000, checking bit-for-bit panel + 40-byte OCS/Paula shadow parity
    //    and canonical state invariance between model-off and model-on.
    struct HistoryRoute {
        label: &'static str,
        off_script: &'static [u8],
        ml_mid_script: &'static [u8],
        on_script: &'static [u8],
    }

    let history_routes = [
        HistoryRoute {
            label: "H0(FERRY+RES)",
            off_script: b"H\nB\n1\n1\nJ\nE\nS\nQ\n",
            ml_mid_script: b"M\nH\nB\n1\n1\nL\nL\nL\nQ\n",
            on_script: b"M\nH\nB\n1\n1\nL\nL\nL\nJ\nE\nS\nQ\n",
        },
        HistoryRoute {
            label: "H1(FERRY+CNV)",
            off_script: b"H\nR\n1\n2\nJ\nE\nS\nQ\n",
            ml_mid_script: b"M\nH\nR\n1\n2\nL\nL\nL\nQ\n",
            on_script: b"M\nH\nR\n1\n2\nL\nL\nL\nJ\nE\nS\nQ\n",
        },
        HistoryRoute {
            label: "H2(SEEDS+RES)",
            off_script: b"H\nA\n2\n1\nJ\nE\nS\nQ\n",
            ml_mid_script: b"M\nH\nA\n2\n1\nL\nL\nL\nQ\n",
            on_script: b"M\nH\nA\n2\n1\nL\nL\nL\nJ\nE\nS\nQ\n",
        },
        HistoryRoute {
            label: "H3(SEEDS+CNV)",
            off_script: b"H\nR\n2\n2\nJ\nE\nS\nQ\n",
            ml_mid_script: b"M\nH\nR\n2\n2\nL\nL\nL\nQ\n",
            on_script: b"M\nH\nR\n2\n2\nL\nL\nL\nJ\nE\nS\nQ\n",
        },
    ];

    let mut receipt_lines = Vec::new();
    for route in history_routes {
        let HistoryRoute {
            label,
            off_script,
            ml_mid_script,
            on_script,
        } = route;
        let (want_off, want_off_shadow) = expected_transcript(off_script);
        let (want_mid, want_mid_shadow) = expected_transcript(ml_mid_script);
        let (want_on, want_on_shadow) = expected_transcript(on_script);

        // Verify ML look-back actually completed with MLOK before ending/save
        assert_eq!(want_mid_shadow[14], LB_STATUS_MLOK);
        assert!((1..=3).contains(&want_mid_shadow[15]));

        let mut off_instrs = 0u64;
        let mut on_instrs = 0u64;
        let mut max_stack = 0usize;

        for base in [0x4000usize, 0x34000usize] {
            let res_off = execute(&code, base, off_script, Fault::None);
            assert_eq!(res_off.output, want_off, "{label} off output at {base:#x}");
            assert_eq!(
                res_off.final_ocs_shadow, want_off_shadow,
                "{label} off shadow at {base:#x}"
            );

            let res_mid = execute(&code, base, ml_mid_script, Fault::None);
            assert_eq!(res_mid.output, want_mid, "{label} mid output at {base:#x}");
            assert_eq!(
                res_mid.final_ocs_shadow, want_mid_shadow,
                "{label} mid shadow at {base:#x}"
            );

            let res_on = execute(&code, base, on_script, Fault::None);
            assert_eq!(res_on.output, want_on, "{label} on output at {base:#x}");
            assert_eq!(
                res_on.final_ocs_shadow, want_on_shadow,
                "{label} on shadow at {base:#x}"
            );

            // Canonical state, canonical digest, Copper palette, and Paula motif MUST match
            // bit-for-bit between model-off and model-on runs!
            assert_eq!(
                &res_off.final_ocs_shadow[0..12],
                &res_on.final_ocs_shadow[0..12]
            );
            assert_eq!(
                &res_off.final_ocs_shadow[16..38],
                &res_on.final_ocs_shadow[16..38]
            );
            // Ephemeral ML look-back must be wiped by save/reopen (`S`)
            assert_eq!(&res_on.final_ocs_shadow[13..16], &[0, 0, 0]);

            off_instrs = res_off.instructions;
            on_instrs = res_on.instructions;
            max_stack = max_stack.max(res_off.stack_used).max(res_on.stack_used);
        }

        let digest = u16::from_be_bytes([want_off_shadow[16], want_off_shadow[17]]);
        let paula_phrase = want_off_shadow[29];
        let ml_line = want_mid_shadow[15];
        receipt_lines.push(format!(
            "  {label}: digest=0x{digest:04x} paula_phrase={paula_phrase} ml_line={ml_line} off==on=true m68k_instrs(off/on)={off_instrs}/{on_instrs} stack={max_stack}B"
        ));
    }

    // 2. Full lifecycle edge-case script: premature locks, model-off AUTH, honest ABST,
    //    bounded yield + cancel (`X`), late fallback (`U`), seed invalidation (`T`),
    //    branch-switch stale-history invalidation (`N`), all 3 ML classes, and save (`S`).
    let lifecycle = b"E\n1\n2\nL\nK\nM\nK\nH\nB\n1\n1\nL\nX\nL\nL\nU\nK\nT\nK\nN\nA\n2\n1\nK\nN\nR\n1\n2\nK\nS\nE\nQ\n";
    let (want_life, want_life_shadow) = expected_transcript(lifecycle);
    for base in [0x4000usize, 0x34000usize] {
        let res = execute(&code, base, lifecycle, Fault::None);
        assert_eq!(res.output, want_life, "lifecycle diverged at {base:#x}");
        assert_eq!(
            res.final_ocs_shadow, want_life_shadow,
            "lifecycle shadow diverged at {base:#x}"
        );
    }

    // 3. All 5 Exec/DOS I/O fault injections
    for fault in [
        Fault::Open,
        Fault::Input,
        Fault::Output,
        Fault::Read,
        Fault::ShortWrite,
    ] {
        let _ = execute(&code, 0x4000, b"Q\n", fault);
    }

    // 4. Planted negative control 1: corrupt canonical SUPPLY(%a4) inside run_one_lb_step
    //    by patching unique `move.b #9,STATUS(%a4)` (197C 0009 0013) -> offset 0x0004 (SUPPLY).
    let mut bad_canon = code.clone();
    let needle_lb_done = [0x19u8, 0x7c, 0x00, 0x09, 0x00, 0x13];
    let pos_lb = bad_canon
        .windows(6)
        .position(|w| w == needle_lb_done)
        .expect("locate unique lb_done STATUS write in LowWater");
    assert_eq!(
        Some(pos_lb),
        bad_canon.windows(6).rposition(|w| w == needle_lb_done),
        "lb_done STATUS write must be unique"
    );
    bad_canon[pos_lb + 5] = 0x04; // SUPPLY offset
    let res_bad_canon = execute(&bad_canon, 0x4000, b"M\nB\n1\n1\nK\nQ\n", Fault::None);
    let (want_clean_ml, want_clean_shadow) = expected_transcript(b"M\nB\n1\n1\nK\nQ\n");
    assert_ne!(
        res_bad_canon.output, want_clean_ml,
        "planted canonical supply mutation during look-back must diverge"
    );
    assert_ne!(
        &res_bad_canon.final_ocs_shadow[16..18],
        &want_clean_shadow[16..18],
        "planted canonical supply mutation must change canonical digest"
    );

    // 5. Planted negative control 2: skip `bsr.w clear_lookback` in cmd_cancel (X)
    //    by patching the 4 bytes immediately preceding `move.b #10,STATUS(%a4)` to nop; nop.
    let mut bad_cancel = code.clone();
    let needle_cancel = [0x19u8, 0x7c, 0x00, 0x0a, 0x00, 0x13];
    let pos_cancel = bad_cancel
        .windows(6)
        .position(|w| w == needle_cancel)
        .expect("locate cmd_cancel STATUS write in LowWater");
    assert_eq!(
        &bad_cancel[pos_cancel - 4..pos_cancel - 2],
        &[0x61, 0x00],
        "expected bsr.w clear_lookback before cmd_cancel STATUS write"
    );
    bad_cancel[pos_cancel - 4..pos_cancel].copy_from_slice(&[0x4e, 0x71, 0x4e, 0x71]);
    let res_bad_cancel = execute(&bad_cancel, 0x4000, b"M\nB\n1\n1\nK\nX\nQ\n", Fault::None);
    let (want_cancel, _) = expected_transcript(b"M\nB\n1\n1\nK\nX\nQ\n");
    assert_ne!(
        res_bad_cancel.output, want_cancel,
        "planted stale look-back leak after cancel must be caught"
    );

    // 6. Planted negative control 3: skip `bsr.w clear_lookback` in cmd_save_reopen (S)
    //    so ephemeral ML prose leaks across save/reopen.
    let mut bad_save = code.clone();
    let needle_save = [0x19u8, 0x7c, 0x00, 0x06, 0x00, 0x13];
    let pos_save = bad_save
        .windows(6)
        .position(|w| w == needle_save)
        .expect("locate cmd_save_reopen STATUS write in LowWater");
    assert_eq!(
        &bad_save[pos_save - 4..pos_save - 2],
        &[0x61, 0x00],
        "expected bsr.w clear_lookback before cmd_save_reopen STATUS write"
    );
    bad_save[pos_save - 4..pos_save].copy_from_slice(&[0x4e, 0x71, 0x4e, 0x71]);
    let res_bad_save = execute(&bad_save, 0x4000, b"M\nB\n1\n1\nK\nS\nQ\n", Fault::None);
    let (want_save, _) = expected_transcript(b"M\nB\n1\n1\nK\nS\nQ\n");
    assert_ne!(
        res_bad_save.output, want_save,
        "planted ephemeral prose leak across save/reopen must be caught"
    );

    println!(
        "PASS: LowWater ({} B code, bases $4000/$34000, 4 histories off==on, 40 B OCS/Paula shadow exact, 5 I/O faults + 3 bytecode negative controls + OVERSIZED_CARDS caught)",
        code.len()
    );
    for line in receipt_lines {
        println!("{line}");
    }
}
