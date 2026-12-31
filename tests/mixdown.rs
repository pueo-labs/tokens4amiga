use a500::mixdown::{
    INTENDED_HANDOFF_BAR, MODE_AGENT, MODE_AUTH, MODE_RULE, MixdownMachine, ORIGINAL_STEMS,
    PAULA_BUFFER_LATE_LOW_WATER, PAULA_BUFFER_NORMAL_LOW_WATER, PAULA_BUFFER_SAFE_FLOOR,
    PLAN_CLEAN_DROP, PLAN_GROOVE_HOLD, PLAN_NONE_HOLD, PLAN_SIG_BRIDGE, REFERENCE_CODE_HUNK_BYTES,
    SET_BARS, STATUS_DONE, STATUS_HAND, STATUS_KEPT, STATUS_LATE, STATUS_REVT, STATUS_SKIP,
    STATUS_STAL, STATUS_STOP, STEM_A_KICK, STEM_B_LEAD, TOTAL_PRELOADED_STEM_BYTES,
    compare_mixdown_profiles, stock_mixdown_dma_report,
};
use std::process::Command;

fn run_script(script: &[u8]) -> MixdownMachine {
    let mut m = MixdownMachine::default();
    for &b in script {
        if !m.apply(b) {
            break;
        }
    }
    m
}

#[test]
fn stem_kit_chip_ram_profiles_and_dma_contention_enforce_stock_a500_limits() {
    let summed: u64 = ORIGINAL_STEMS.iter().map(|s| s.sample_bytes).sum();
    assert_eq!(summed, TOTAL_PRELOADED_STEM_BYTES);
    for stem in ORIGINAL_STEMS {
        assert!(stem.paula_channel < 4);
        assert!(stem.nominal_vol <= 64);
        assert!(stem.pal_period >= 124);
    }

    let rows = compare_mixdown_profiles(REFERENCE_CODE_HUNK_BYTES);
    assert_eq!(rows[0].profile_name, "STOCK_AUTH");
    assert_eq!(rows[1].profile_name, "STOCK_AGENT");
    assert_eq!(rows[2].profile_name, "TRAPDOOR_1M");
    assert_eq!(rows[3].profile_name, "DUAL_DECK_8CH");

    assert!(rows[0].is_stock_512k);
    assert!(rows[1].is_stock_512k);
    assert!(!rows[2].is_stock_512k);
    assert_eq!(rows[2].non_dma_expansion_bytes, 524_288);
    assert_eq!(rows[2].total_chip_bytes(), rows[0].total_chip_bytes());

    let free_auth = rows[0].headroom().expect("STOCK_AUTH fits 512 KiB");
    let free_agent = rows[1].headroom().expect("STOCK_AGENT fits 512 KiB");
    assert_eq!(free_auth - free_agent, 2_048);
    assert!(rows[2].headroom().is_ok());
    assert!(
        rows[3].headroom().is_err(),
        "DUAL_DECK_8CH must fail 512 KiB Chip RAM budget"
    );

    let dma = stock_mixdown_dma_report();
    assert_eq!(dma.bitplanes, 4);
    assert_eq!(dma.paula_channels, 4);
    assert_eq!(dma.bitplane_even_slots_per_line, 0);
    assert_eq!(dma.disk_slots_in_audio_interval, 0);
    assert!(dma.blitter_fits_vblank);
    assert!(dma.audio_deadline_met);
}

#[test]
fn three_mode_level_matched_matrix_and_same_seed_intent_divergence() {
    let mut brief_matches = [0usize; 3];
    let mut agent_seed0_plans = [0u8; 3];

    for mode in [MODE_AUTH, MODE_RULE, MODE_AGENT] {
        for intent in 0..3u8 {
            for seed in 0..4u8 {
                let mut m = MixdownMachine::default();
                for _ in 0..mode {
                    assert!(m.apply(b'M'));
                }
                for _ in 0..intent {
                    assert!(m.apply(b'I'));
                }
                for _ in 0..seed {
                    assert!(m.apply(b'D'));
                }
                assert!(m.apply(b'A'));
                for tick in 0..SET_BARS {
                    assert!(m.apply(b'T'));
                    let (voices, _) = m.active_voices_and_dmacon();
                    assert!(voices <= 4);
                    assert_eq!(m.underruns, 0);
                    assert!(m.buffer_low_water() >= PAULA_BUFFER_SAFE_FLOOR);
                    if tick == 3 {
                        // Exact atomic Bar 4 handoff frame
                        assert_eq!(m.bar, INTENDED_HANDOFF_BAR);
                        assert_eq!(m.actual_handoff_bar, INTENDED_HANDOFF_BAR);
                        assert_eq!(m.status, STATUS_HAND);
                        assert_eq!(m.buffer_low_water(), PAULA_BUFFER_NORMAL_LOW_WATER);
                        assert!((1..=3).contains(&m.active_plan));
                        if m.active_plan == PLAN_SIG_BRIDGE {
                            let ch = m.paula_channels();
                            assert_eq!(ch[0].stem_id, STEM_A_KICK);
                            assert_eq!(ch[1].stem_id, STEM_B_LEAD);
                            assert!(ch[1].volume > ch[0].volume);
                            assert_eq!(m.sig_non_masking_ok(), 1);
                        }
                        if m.active_plan == intent + 1 {
                            brief_matches[mode as usize] += 1;
                        }
                        if mode == MODE_AGENT && seed == 0 {
                            agent_seed0_plans[intent as usize] = m.active_plan;
                        }
                    }
                }
                assert_eq!(m.bar, SET_BARS);
                assert_eq!(m.playing, 0);
                assert_eq!(m.status, STATUS_DONE);
                let (voices, dmacon) = m.active_voices_and_dmacon();
                assert_eq!(voices, 0);
                assert_eq!(dmacon, 0);
            }
        }
    }

    assert_eq!(
        agent_seed0_plans,
        [PLAN_SIG_BRIDGE, PLAN_CLEAN_DROP, PLAN_GROOVE_HOLD]
    );
    assert_eq!(brief_matches, [8, 8, 11]);
}

#[test]
fn late_deadline_holds_phrase_stale_rejected_revert_skip_pin_and_stop_silence() {
    // 1. Deliberate missed edit deadline: keeps Track A phrase, 0 underruns, safe low-water, Stop silences.
    let mut late = run_script(b"MMATTLTT");
    assert_eq!(late.bar, 4);
    assert_eq!(late.active_plan, PLAN_NONE_HOLD);
    assert_eq!(late.actual_handoff_bar, 0);
    assert_eq!(late.late_count, 1);
    assert_eq!(late.underruns, 0);
    assert_eq!(late.status, STATUS_LATE);
    assert_eq!(late.buffer_low_water(), PAULA_BUFFER_LATE_LOW_WATER);
    assert_eq!(late.paula_channels()[0].stem_id, STEM_A_KICK);

    // Stop still responds immediately with zero stuck notes; stale Z after Stop cannot mutate state.
    assert!(late.apply(b'X'));
    assert_eq!(late.playing, 0);
    assert_eq!(late.status, STATUS_STOP);
    assert_eq!(late.active_voices_and_dmacon(), (0, 0));

    let digest_before_stale = late.arrangement_digest();
    assert!(late.apply(b'Z'));
    assert_eq!(late.status, STATUS_STAL);
    assert_eq!(late.active_plan, PLAN_NONE_HOLD);
    assert_eq!(late.arrangement_digest(), digest_before_stale);

    // 2. Manual W stepping + Keep (K) holds until Bar 4 boundary, stale Z during play rejected,
    //    Revert (U) restores prior phrase, Skip (S) bumps session and clears candidate.
    let mut m = run_script(b"MMAWWWK");
    assert_eq!(m.bar, 0);
    assert_eq!(m.active_plan, PLAN_NONE_HOLD);
    assert_eq!(m.cand_valid, 1);
    assert_eq!(m.status, STATUS_KEPT);

    assert!(m.apply(b'Z'));
    assert_eq!(m.status, STATUS_STAL);
    assert_eq!(m.active_plan, PLAN_NONE_HOLD);

    // Advance to Bar 4: commits atomically
    for _ in 0..4 {
        assert!(m.apply(b'T'));
    }
    assert_eq!(m.bar, 4);
    assert_eq!(m.active_plan, PLAN_SIG_BRIDGE);
    assert_eq!(m.actual_handoff_bar, 4);

    // Revert accepted transition section cleanly
    assert!(m.apply(b'U'));
    assert_eq!(m.status, STATUS_REVT);
    assert_eq!(m.active_plan, PLAN_NONE_HOLD);
    assert_eq!(m.actual_handoff_bar, 0);

    let sess_before_skip = m.session_id;
    assert!(m.apply(b'S'));
    assert_eq!(m.status, STATUS_SKIP);
    assert_eq!(m.bar, 5);
    assert_eq!(m.session_id, sess_before_skip.wrapping_add(1));

    // 3. Hardware CH0 voice pin preserves Track A kick even across Track B bars.
    let pinned = run_script(b"IPATTTTT");
    assert_eq!(pinned.bar, 5);
    assert_eq!(pinned.pin_ch0, 1);
    assert_eq!(pinned.paula_channels()[0].stem_id, STEM_A_KICK);
}

#[test]
fn cli_mixdown_subcommand_reports_stock_expansion_and_overbudget_comparator() {
    let bin = env!("CARGO_BIN_EXE_a500");
    let out = Command::new(bin)
        .arg("mixdown")
        .output()
        .expect("run a500 mixdown");
    assert!(out.status.success(), "a500 mixdown failed");
    let stdout = String::from_utf8(out.stdout).expect("utf8 stdout");
    assert!(stdout.contains("After Hours Mixdown (#3)"));
    assert!(stdout.contains("STOCK_AUTH"));
    assert!(stdout.contains("STOCK_AGENT"));
    assert!(stdout.contains("TRAPDOOR_1M"));
    assert!(stdout.contains("DUAL_DECK_8CH"));
    assert!(stdout.contains("OVER BUDGET"));
    assert!(stdout.contains("audio_deadline_met=true"));

    let bad = Command::new(bin)
        .args(["mixdown", "a", "b"])
        .output()
        .expect("run bad a500 mixdown");
    assert!(!bad.status.success());
}
