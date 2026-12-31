//! Execute the packed AfterHours Hunk on a 68000 core, verify bit-for-bit
//! parity against `a500::mixdown::MixdownMachine` across all 3 producer modes
//! (AUTH, RULE, AGENT), all 3 musical intents, all 4 seeds, hands-off finite
//! set completion, Bar 4 Paula handoff / non-masking proof, late-deadline
//! hold, stale rejection, revert, skip, CH0 voice pin, zero stuck notes on
//! Stop/Done, 5 Exec/DOS I/O faults, and 4 planted bytecode negative controls.

use a500::mixdown::{
    INTENDED_HANDOFF_BAR, MIXDOWN_OCS_SHADOW_LEN, MODE_AGENT, MODE_AUTH, MODE_RULE, MixdownMachine,
    PAULA_BUFFER_LATE_LOW_WATER, PAULA_BUFFER_NORMAL_LOW_WATER, PAULA_BUFFER_SAFE_FLOOR,
    PLAN_CLEAN_DROP, PLAN_GROOVE_HOLD, PLAN_NONE_HOLD, PLAN_SIG_BRIDGE, STEM_A_KICK, STEM_B_KICK,
    STEM_B_LEAD, compare_mixdown_profiles,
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

const LOCALS: usize = 160;
const SAVED: usize = 44;
const FRAME: usize = STACK - SAVED - LOCALS;
const STACK: usize = 0x7f000;
const RETURN: u32 = 0xff0000;
const INPUT_BYTE_OFFSET: usize = 30;
const OCS_SHADOW_OFFSET: usize = 32;
const DISPLAY_OFFSET: usize = 80;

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
    final_ocs_shadow: [u8; MIXDOWN_OCS_SHADOW_LEN],
    all_shadows: Vec<[u8; MIXDOWN_OCS_SHADOW_LEN]>,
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
    let mut last_shadow = [0u8; MIXDOWN_OCS_SHADOW_LEN];
    let mut all_shadows = Vec::new();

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
                all_shadows,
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
                                ..FRAME + OCS_SHADOW_OFFSET + MIXDOWN_OCS_SHADOW_LEN],
                        );
                        all_shadows.push(last_shadow);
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
    panic!("AfterHours 68000 execution timeout");
}

fn load_hunk_code(path: &str) -> Vec<u8> {
    let mut bytes = Vec::new();
    fs::File::open(path)
        .and_then(|f| f.take(a500::FILE_LIMIT + 1).read_to_end(&mut bytes))
        .expect("run assemble.sh and verify.sh first");
    let usage = a500::inspect(&bytes).expect("AfterHours Hunk must pass inspect");
    assert_eq!(usage.relocations, 0);
    let rows = compare_mixdown_profiles(usage.code + usage.data + usage.bss);
    for row in &rows[..3] {
        row.check_with_hunk(&usage)
            .expect("AfterHours stock and separate expansion profiles must fit 512 KiB Chip RAM");
    }
    assert!(
        rows[3].check_with_hunk(&usage).is_err(),
        "DUAL_DECK_8CH negative comparator must fail 512 KiB Chip RAM budget"
    );
    let longs = u32::from_be_bytes(bytes[28..32].try_into().unwrap()) as usize;
    bytes[32..32 + longs * 4].to_vec()
}

fn expected_transcript(keys: &[u8]) -> (String, Vec<[u8; MIXDOWN_OCS_SHADOW_LEN]>) {
    let mut m = MixdownMachine::default();
    let mut out = String::from(
        "AfterHours: A auto T tick M mode I intent D seed P pin W step K keep U rev S skip L late Z stale X stop Q quit\n",
    );
    let mut shadows = Vec::new();
    out.push_str(&m.format_panel());
    shadows.push(m.ocs_shadow());
    for &b in keys {
        if b == b'\n' || b == b'\r' {
            continue;
        }
        if !m.apply(b) {
            break;
        }
        out.push_str(&m.format_panel());
        shadows.push(m.ocs_shadow());
    }
    (out, shadows)
}

fn build_auto_set_script(mode: u8, intent: u8, seed: u8) -> Vec<u8> {
    let mut keys = Vec::new();
    for _ in 0..mode {
        keys.extend_from_slice(b"M\n");
    }
    for _ in 0..intent {
        keys.extend_from_slice(b"I\n");
    }
    for _ in 0..seed {
        keys.extend_from_slice(b"D\n");
    }
    // Start Auto once and finish the entire 8-bar finite set hands-off (zero approval prompts!)
    keys.extend_from_slice(b"A\nT\nT\nT\nT\nT\nT\nT\nT\nQ\n");
    keys
}

pub fn verify() {
    let code = load_hunk_code("target/AfterHours");

    // 1. Level-matched 3-mode matrix: replay all 3 modes (AUTH, RULE, AGENT) x
    //    3 intents (RHYTHM, DROP, HOLD) x 4 seeds (0..3) = 36 complete hands-off
    //    8-bar club sets on m68000 0.2.3 (checking both $4000 and $34000 on seed 0
    //    and $4000 across all 36 runs).
    let mut mode_brief_matches = [0usize; 3];
    let mut agent_seed0_plans = [0u8; 3];
    let mut receipt_lines = Vec::new();

    for mode in [MODE_AUTH, MODE_RULE, MODE_AGENT] {
        let mut mode_instrs = 0u64;
        let mut mode_max_stack = 0usize;
        let mut seed0_sig_digest = 0u16;
        let mut seed0_handoff_bar = 0u8;
        let mut seed0_low_water = 0u16;
        let mut seed0_nm = 0u8;

        for intent in 0..3u8 {
            for seed in 0..4u8 {
                let script = build_auto_set_script(mode, intent, seed);
                let (want_out, want_shadows) = expected_transcript(&script);
                let bases: &[usize] = if seed == 0 {
                    &[0x4000, 0x34000]
                } else {
                    &[0x4000]
                };

                for &base in bases {
                    let res = execute(&code, base, &script, Fault::None);
                    assert_eq!(
                        res.output, want_out,
                        "mode={mode} intent={intent} seed={seed} base={base:#x} output diverged"
                    );
                    assert_eq!(
                        res.all_shadows, want_shadows,
                        "mode={mode} intent={intent} seed={seed} base={base:#x} 48B OCS/Paula shadow diverged"
                    );

                    // Verify every frame stays <= 4 Paula voices and 0 underruns
                    for sh in &res.all_shadows {
                        assert!(sh[44] <= 4, "Paula voice count exceeded 4");
                        assert_eq!(sh[11], 0, "unexpected Paula underrun");
                        let lw = u16::from_be_bytes([sh[14], sh[15]]);
                        assert!(lw >= PAULA_BUFFER_SAFE_FLOOR);
                    }

                    // Inspect Bar 4 atomic handoff frame (4 ticks after A)
                    let handoff_sh = res
                        .all_shadows
                        .iter()
                        .find(|s| s[0] == INTENDED_HANDOFF_BAR && s[1] == 1)
                        .expect("Bar 4 active handoff frame must exist");
                    assert_eq!(handoff_sh[8], INTENDED_HANDOFF_BAR);
                    assert_eq!(handoff_sh[9], INTENDED_HANDOFF_BAR);
                    assert_eq!(
                        u16::from_be_bytes([handoff_sh[14], handoff_sh[15]]),
                        PAULA_BUFFER_NORMAL_LOW_WATER
                    );
                    let committed_plan = handoff_sh[7];
                    assert!((1..=3).contains(&committed_plan));

                    // Signature transition non-masking hardware proof on Plan 1 (SIG)
                    if committed_plan == PLAN_SIG_BRIDGE {
                        assert_eq!(handoff_sh[31], STEM_A_KICK);
                        assert_eq!(handoff_sh[35], STEM_B_LEAD);
                        assert!(
                            handoff_sh[34] > handoff_sh[30],
                            "Track B lead must not be masked"
                        );
                        assert_eq!(handoff_sh[45], 1, "SIG_NON_MASKING_OK must be 1");
                    }

                    // Final frame (Bar 8 DONE): zero stuck notes!
                    let final_sh = res.final_ocs_shadow;
                    assert_eq!(final_sh[0], 8);
                    assert_eq!(final_sh[1], 0);
                    assert_eq!(u16::from_be_bytes([final_sh[18], final_sh[19]]), 0x0000);
                    assert_eq!(final_sh[44], 0);
                    for c in 0..4 {
                        assert_eq!(final_sh[28 + c * 4 + 2], 0, "stuck volume on DONE");
                    }

                    if seed == 0 && base == 0x4000 {
                        if intent == 0 {
                            mode_instrs = res.instructions;
                            seed0_sig_digest = u16::from_be_bytes([handoff_sh[16], handoff_sh[17]]);
                            seed0_handoff_bar = handoff_sh[9];
                            seed0_low_water = u16::from_be_bytes([handoff_sh[14], handoff_sh[15]]);
                            seed0_nm = handoff_sh[45];
                        }
                        if mode == MODE_AGENT {
                            agent_seed0_plans[intent as usize] = committed_plan;
                        }
                    }
                    mode_max_stack = mode_max_stack.max(res.stack_used);
                }

                // Count brief-aligned transitions (intent 0->SIG, 1->DROP, 2->HOLD)
                let handoff_sh = want_shadows
                    .iter()
                    .find(|s| s[0] == INTENDED_HANDOFF_BAR && s[1] == 1)
                    .unwrap();
                if handoff_sh[7] == intent + 1 {
                    mode_brief_matches[mode as usize] += 1;
                }
            }
        }

        let name = match mode {
            MODE_AUTH => "AUTH ",
            MODE_RULE => "RULE ",
            _ => "AGENT",
        };
        receipt_lines.push(format!(
            "  {name}: brief_match={}/12 bar4_handoff={seed0_handoff_bar} sig_nm={seed0_nm} low_water={seed0_low_water}B bar4_digest=0x{seed0_sig_digest:04x} m68k_instrs={mode_instrs} stack={mode_max_stack}B",
            mode_brief_matches[mode as usize]
        ));
    }

    // Same-seed changed-intent proof: native 68000 AGENT responds to all 3 briefs at seed=0
    assert_eq!(
        agent_seed0_plans,
        [PLAN_SIG_BRIDGE, PLAN_CLEAN_DROP, PLAN_GROOVE_HOLD],
        "AGENT must produce 3 distinct plans across 3 intents at identical seed=0"
    );
    assert_eq!(mode_brief_matches, [8, 8, 11]);

    // 2. Deliberate missed edit deadline (L): sequencer keeps previous valid Track A phrase
    //    at Bar 4 with zero underruns, safe buffer low-water (1536 B >= 1024 B), and
    //    immediate Stop (X) with zero stuck notes.
    let late_script = b"M\nM\nA\nT\nT\nL\nT\nT\nX\nZ\nQ\n";
    let (want_late, want_late_shadows) = expected_transcript(late_script);
    for base in [0x4000usize, 0x34000usize] {
        let res = execute(&code, base, late_script, Fault::None);
        assert_eq!(res.output, want_late, "late script diverged at {base:#x}");
        assert_eq!(
            res.all_shadows, want_late_shadows,
            "late shadows diverged at {base:#x}"
        );
        let bar4 = res
            .all_shadows
            .iter()
            .find(|s| s[0] == 4 && s[1] == 1)
            .expect("late Bar 4 frame");
        assert_eq!(bar4[7], PLAN_NONE_HOLD);
        assert_eq!(bar4[9], 0, "actual_handoff_bar must stay 0 on late hold");
        assert_eq!(bar4[10], 1, "late_count must be 1");
        assert_eq!(bar4[11], 0, "underruns must stay 0");
        assert_eq!(
            u16::from_be_bytes([bar4[14], bar4[15]]),
            PAULA_BUFFER_LATE_LOW_WATER
        );
        assert_eq!(bar4[31], STEM_A_KICK, "Track A groove must stay intact");

        // After Stop (X) and stale injection (Z): still stopped, 0 stuck notes, plan untouched
        let fin = res.final_ocs_shadow;
        assert_eq!(fin[1], 0);
        assert_eq!(fin[7], PLAN_NONE_HOLD);
        assert_eq!(u16::from_be_bytes([fin[18], fin[19]]), 0x0000);
        assert_eq!(fin[44], 0);
    }

    // 3. Full interactive edge-case lifecycle: manual W stepping, K keep (holds until Bar 4),
    //    Z stale rejection during play, U revert of accepted transition, S skip invalidation,
    //    P hardware CH0 voice pin across DROP + Track B, and X stop.
    let lifecycle = b"M\nM\nA\nW\nW\nW\nK\nZ\nT\nT\nT\nT\nU\nS\nX\nI\nP\nA\nT\nT\nT\nT\nT\nX\nQ\n";
    let (want_life, want_life_shadows) = expected_transcript(lifecycle);
    for base in [0x4000usize, 0x34000usize] {
        let res = execute(&code, base, lifecycle, Fault::None);
        assert_eq!(res.output, want_life, "lifecycle diverged at {base:#x}");
        assert_eq!(
            res.all_shadows, want_life_shadows,
            "lifecycle shadows diverged at {base:#x}"
        );
    }

    // 4. All 5 Exec/DOS I/O fault injections
    for fault in [
        Fault::Open,
        Fault::Input,
        Fault::Output,
        Fault::Read,
        Fault::ShortWrite,
    ] {
        let _ = execute(&code, 0x4000, b"Q\n", fault);
    }

    // 5. Planted negative control 1: bypass session-freshness check in cmd_stale (Z)
    //    Patch `bne.s stale_reject` (66 06) right before `move.b #2,ACTIVE_PLAN(%a4)` (197C 0002 0007).
    let mut bad_stale = code.clone();
    let needle_stale = [
        0x66u8, 0x06, 0x19, 0x7c, 0x00, 0x02, 0x00, 0x07, 0x19, 0x7c, 0x00, 0x06, 0x00, 0x17,
    ];
    let pos_stale = bad_stale
        .windows(needle_stale.len())
        .position(|w| w == needle_stale)
        .expect("locate cmd_stale freshness branch in AfterHours");
    assert_eq!(
        Some(pos_stale),
        bad_stale
            .windows(needle_stale.len())
            .rposition(|w| w == needle_stale),
        "cmd_stale freshness sequence must be unique"
    );
    bad_stale[pos_stale..pos_stale + 2].copy_from_slice(&[0x4e, 0x71]); // nop
    let stale_probe = b"A\nT\nZ\nQ\n";
    let (want_stale_clean, want_stale_shadows) = expected_transcript(stale_probe);
    let res_bad_stale = execute(&bad_stale, 0x4000, stale_probe, Fault::None);
    assert_ne!(
        res_bad_stale.output, want_stale_clean,
        "planted stale-edit acceptance must diverge panel"
    );
    assert_ne!(
        &res_bad_stale.final_ocs_shadow[16..18],
        &want_stale_shadows.last().unwrap()[16..18],
        "planted stale-edit acceptance must change arrangement digest"
    );

    // 6. Planted negative control 2: stuck note on Stop (X)
    //    Patch `clr.b PLAYING(%a4)` (422C 0001) at start of cmd_stop to `nop; nop`.
    let mut bad_stop = code.clone();
    let needle_stop = [
        0x42u8, 0x2c, 0x00, 0x01, 0x42, 0x2c, 0x00, 0x02, 0x42, 0x2c, 0x00, 0x09, 0x52, 0x2c, 0x00,
        0x0c,
    ];
    let pos_stop = bad_stop
        .windows(needle_stop.len())
        .position(|w| w == needle_stop)
        .expect("locate cmd_stop sequence in AfterHours");
    assert_eq!(
        Some(pos_stop),
        bad_stop
            .windows(needle_stop.len())
            .rposition(|w| w == needle_stop),
        "cmd_stop sequence must be unique"
    );
    bad_stop[pos_stop..pos_stop + 4].copy_from_slice(&[0x4e, 0x71, 0x4e, 0x71]);
    let stop_probe = b"A\nT\nX\nQ\n";
    let (want_stop_clean, _) = expected_transcript(stop_probe);
    let res_bad_stop = execute(&bad_stop, 0x4000, stop_probe, Fault::None);
    assert_ne!(
        res_bad_stop.output, want_stop_clean,
        "planted stuck note on Stop must diverge panel"
    );
    assert_ne!(
        u16::from_be_bytes([
            res_bad_stop.final_ocs_shadow[18],
            res_bad_stop.final_ocs_shadow[19]
        ]),
        0x0000,
        "planted stuck note must leave DMACON_AUDIO nonzero"
    );

    // 7. Planted negative control 3: bypass late-deadline guard in tick_bar3
    //    Patch `tst.b LATE_INJECT(%a4); beq.s ...` (4A2C 0009 67) -> `bra.s` (60).
    let mut bad_late = code.clone();
    let needle_late = [0x4au8, 0x2c, 0x00, 0x09, 0x67];
    let pos_late = bad_late
        .windows(needle_late.len())
        .position(|w| w == needle_late)
        .expect("locate tick_bar3 LATE_INJECT branch in AfterHours");
    assert_eq!(
        Some(pos_late),
        bad_late
            .windows(needle_late.len())
            .rposition(|w| w == needle_late),
        "tick_bar3 LATE_INJECT guard must be unique"
    );
    bad_late[pos_late + 4] = 0x60; // bra.s
    let late_probe = b"A\nT\nT\nL\nT\nT\nQ\n";
    let (want_late_probe, want_late_probe_sh) = expected_transcript(late_probe);
    let res_bad_late = execute(&bad_late, 0x4000, late_probe, Fault::None);
    assert_ne!(
        res_bad_late.output, want_late_probe,
        "planted late-deadline bypass must diverge panel"
    );
    assert_ne!(
        res_bad_late.final_ocs_shadow[10],
        want_late_probe_sh.last().unwrap()[10],
        "planted late-deadline bypass must alter late_count"
    );

    // 8. Planted negative control 4: bypass hardware PIN_CH0 voice lock in update_ocs
    //    Patch `tst.b PIN_CH0(%a4); beq.s pin_done` right before `cmp.b #5,OCS_SHADOW+31(%a4)` (0C2C 0005 003F).
    let mut bad_pin = code.clone();
    let needle_pin = [0x0cu8, 0x2c, 0x00, 0x05, 0x00, 0x3f];
    let pos_pin = bad_pin
        .windows(needle_pin.len())
        .position(|w| w == needle_pin)
        .expect("locate PIN_CH0 cmp.b #5,OCS_SHADOW+31 in AfterHours");
    assert_eq!(
        Some(pos_pin),
        bad_pin
            .windows(needle_pin.len())
            .rposition(|w| w == needle_pin),
        "PIN_CH0 guard must be unique"
    );
    assert_eq!(
        bad_pin[pos_pin - 2],
        0x67,
        "expected beq.s immediately before PIN_CH0 cmp"
    );
    bad_pin[pos_pin - 2] = 0x60; // bra.s pin_done
    let pin_probe = b"I\nP\nA\nT\nT\nT\nT\nT\nQ\n";
    let (_, want_pin_sh) = expected_transcript(pin_probe);
    let res_bad_pin = execute(&bad_pin, 0x4000, pin_probe, Fault::None);
    assert_eq!(
        want_pin_sh.last().unwrap()[31],
        STEM_A_KICK,
        "clean pinned Bar 5 must preserve STEM_A_KICK on CH0"
    );
    assert_eq!(
        res_bad_pin.final_ocs_shadow[31], STEM_B_KICK,
        "planted PIN_CH0 bypass must leak STEM_B_KICK onto CH0"
    );
    assert_ne!(
        &res_bad_pin.final_ocs_shadow[16..18],
        &want_pin_sh.last().unwrap()[16..18],
        "planted PIN_CH0 bypass must change arrangement digest"
    );

    println!(
        "PASS: AfterHours ({} B code, bases $4000/$34000, 36 hands-off sets across AUTH/RULE/AGENT, 48 B OCS/Paula shadow exact, late hold + stale reject + revert + pin + 0 stuck notes, 5 I/O faults + 4 bytecode negative controls + DUAL_DECK_8CH caught)",
        code.len()
    );
    for line in receipt_lines {
        println!("{line}");
    }
}
