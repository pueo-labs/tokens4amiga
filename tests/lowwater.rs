use a500::lowwater::{
    CHOICE1_FERRY, CHOICE1_SEEDS, CHOICE2_CONVOY, CHOICE2_RESERVE, EVENT1_ANCHOR, EVENT1_BRACE,
    EVENT1_RELAY, HISTORY_COUNT, HISTORY_PALETTES, HISTORY_PAULA, JOURNAL_AID_BIT,
    JOURNAL_ENDING_BIT, JOURNAL_GATE_BIT, LB_STATUS_ABST, LB_STATUS_AUTH, LB_STATUS_LATE,
    LB_STATUS_MLOK, LB_STATUS_STEP, LowWaterMachine, REFERENCE_CODE_HUNK_BYTES, STAGE_ENDING,
    STAGE_RETURN, authored_recollection, compare_lowwater_profiles, history_summary,
    ml_recollection_line,
};
use std::collections::BTreeSet;
use std::process::Command;

fn run_script(script: &[u8]) -> LowWaterMachine {
    let mut m = LowWaterMachine::default();
    for &b in script {
        if !m.apply(b) {
            break;
        }
    }
    m
}

#[test]
fn all_four_histories_reach_ending_with_identical_canonical_state_model_off_and_on() {
    let routes: [(u8, u8, u8, u8, u8, u8, u8); HISTORY_COUNT] = [
        // (verb, c1, c2, expected_h, expected_supply, expected_delay, expected_ev1)
        (b'B', b'1', b'1', 0, 1, 0, EVENT1_BRACE),
        (b'R', b'1', b'2', 1, 3, 2, EVENT1_RELAY),
        (b'A', b'2', b'1', 2, 1, 0, EVENT1_ANCHOR),
        (b'R', b'2', b'2', 3, 3, 2, EVENT1_RELAY),
    ];

    let mut digests = BTreeSet::new();
    let mut palettes = BTreeSet::new();
    let mut paula_phrases = BTreeSet::new();

    for (verb, c1, c2, want_h, want_sup, want_dly, want_ev1) in routes {
        // Model OFF run: hazard retry, verb recovery, choices, journal inspect, ending, save/reopen
        let off_script = [b'H', verb, c1, c2, b'J', b'E', b'S'];
        let off = run_script(&off_script);

        // Model ON run: same canonical actions plus bounded 3-step ML look-back before ending
        let on_script = [b'M', b'H', verb, c1, c2, b'L', b'L', b'L', b'J', b'E', b'S'];
        let on = run_script(&on_script);

        assert_eq!(off.stage, STAGE_ENDING);
        assert!(off.ending_reached);
        assert_eq!(off.history_id, want_h);
        assert_eq!(off.supply, want_sup);
        assert_eq!(off.delay_cycles, want_dly);
        assert_eq!(off.event1_id, want_ev1);
        assert_eq!(
            off.journal_mask,
            JOURNAL_GATE_BIT | JOURNAL_AID_BIT | JOURNAL_ENDING_BIT
        );
        assert_eq!(off.visits, 2);
        assert_eq!(off.retries, 1);

        // Canonical state and canonical digest MUST be bit-for-bit identical model-off vs model-on!
        assert_eq!(off.canonical_bytes(), on.canonical_bytes());
        assert_eq!(off.canonical_digest(), on.canonical_digest());

        // Ephemeral ML look-back must NEVER survive save/reopen (`S`).
        assert_eq!(on.lookback_step, 0);
        assert_eq!(on.lookback_status, LB_STATUS_AUTH);
        assert_eq!(on.lookback_line, 0);

        let shadow = off.ocs_shadow();
        assert_eq!(&shadow[0..12], &on.ocs_shadow()[0..12]);
        assert_eq!(&shadow[16..18], &on.ocs_shadow()[16..18]);
        // Copper palette and Paula motif bytes must also be identical model-off vs model-on
        assert_eq!(&shadow[18..38], &on.ocs_shadow()[18..38]);

        digests.insert(off.canonical_digest());
        palettes.insert(HISTORY_PALETTES[usize::from(want_h)]);
        paula_phrases.insert(HISTORY_PAULA[usize::from(want_h)][0].phrase_id);

        // Verify distinct authored summary and villager disagreement lines exist
        let (title, v1, v2) = history_summary(want_h);
        assert!(!title.is_empty() && !v1.is_empty() && !v2.is_empty());
        assert_ne!(v1, v2);
    }

    assert_eq!(digests.len(), HISTORY_COUNT);
    assert_eq!(palettes.len(), HISTORY_COUNT);
    assert_eq!(paula_phrases.len(), HISTORY_COUNT);
}

#[test]
fn bounded_lookback_covers_all_classes_abstain_late_cancel_and_stale_invalidation() {
    let mut seen_lines = BTreeSet::new();

    // Class 1 (index 0): H0 (Ferry + Reserve) with Brace
    let m0 = run_script(b"MB11K");
    assert_eq!(m0.stage, STAGE_RETURN);
    assert_eq!(m0.lookback_step, 3);
    assert_eq!(m0.lookback_status, LB_STATUS_MLOK);
    assert_eq!(m0.lookback_line, 1);
    seen_lines.insert(m0.lookback_line);
    assert!(
        ml_recollection_line(m0.lookback_line, m0.event1_id, m0.event2_id, m0.promise_id).is_some()
    );

    // Class 2 (index 1): H2 (Seeds + Reserve) with Anchor
    let m1 = run_script(b"MA21K");
    assert_eq!(m1.lookback_status, LB_STATUS_MLOK);
    assert_eq!(m1.lookback_line, 2);
    seen_lines.insert(m1.lookback_line);

    // Class 3 (index 2): H1 (Ferry + Convoy) with Relay
    let m2 = run_script(b"MR12K");
    assert_eq!(m2.lookback_status, LB_STATUS_MLOK);
    assert_eq!(m2.lookback_line, 3);
    seen_lines.insert(m2.lookback_line);

    assert_eq!(seen_lines, BTreeSet::from([1, 2, 3]));

    // Honest abstention when look-back runs before choices / witnessed events are present
    let abst = run_script(b"MK");
    assert_eq!(abst.lookback_step, 3);
    assert_eq!(abst.lookback_status, LB_STATUS_ABST);
    assert_eq!(abst.lookback_line, 0);
    assert_eq!(
        ml_recollection_line(
            abst.lookback_line,
            abst.event1_id,
            abst.event2_id,
            abst.promise_id
        ),
        None
    );

    // Bounded step yield -> mid-flight cancel (`X`) clears cleanly
    let mut m = run_script(b"MB11L");
    assert_eq!(m.lookback_step, 1);
    assert_eq!(m.lookback_status, LB_STATUS_STEP);
    assert_eq!(m.lookback_line, 0);
    m.apply(b'X');
    assert_eq!(m.lookback_step, 0);
    assert_eq!(m.lookback_status, LB_STATUS_AUTH);
    assert_eq!(m.lookback_line, 0);

    // Late / deadline-exceeded fallback (`U`) switches immediately to authored control
    let mut late = run_script(b"MB11LL");
    assert_eq!(late.lookback_step, 2);
    assert_eq!(late.lookback_status, LB_STATUS_STEP);
    late.apply(b'U');
    assert_eq!(late.lookback_step, 0);
    assert_eq!(late.lookback_status, LB_STATUS_LATE);
    assert_eq!(late.lookback_line, 0);
    let auth = authored_recollection(late.event1_id, late.event2_id, late.promise_id);
    assert!(auth.contains("braced the sluice"));
    assert!(auth.contains("keep the ferry crossing open"));
    assert!(auth.contains("opened the reserve store"));

    // Stale-history invalidation: completing ML on H0 then starting new run (`N`) wipes look-back
    let mut stale = run_script(b"MB11K");
    assert_eq!(stale.lookback_status, LB_STATUS_MLOK);
    assert_eq!(stale.lookback_line, 1);
    stale.apply(b'N');
    assert_eq!(stale.stage, 0);
    assert_eq!(stale.lookback_step, 0);
    assert_eq!(stale.lookback_status, LB_STATUS_AUTH);
    assert_eq!(stale.lookback_line, 0);
    assert!(stale.model_enabled);

    // Verify Choice 1 and Choice 2 constants match expected story encoding
    let h2 = run_script(b"A21");
    assert_eq!(h2.choice1, CHOICE1_SEEDS);
    assert_eq!(h2.choice2, CHOICE2_RESERVE);
    let h1 = run_script(b"R12");
    assert_eq!(h1.choice1, CHOICE1_FERRY);
    assert_eq!(h1.choice2, CHOICE2_CONVOY);
}

#[test]
fn stock_a500_chip_ram_profiles_separate_expansions_and_reject_oversized_cards() {
    let rows = compare_lowwater_profiles(REFERENCE_CODE_HUNK_BYTES);
    assert_eq!(rows[0].profile_name, "STOCK_OFF");
    assert_eq!(rows[1].profile_name, "STOCK_ML");
    assert_eq!(rows[2].profile_name, "TRAPDOOR_1M");
    assert_eq!(rows[3].profile_name, "OVERSIZED_CARDS");

    // Stock model-off and model-on both fit inside 512 KiB Chip RAM with 0 Fast RAM
    assert!(rows[0].is_stock_512k);
    assert_eq!(rows[0].non_dma_expansion_bytes, 0);
    assert!(rows[0].headroom().unwrap() > 280_000);

    assert!(rows[1].is_stock_512k);
    assert_eq!(rows[1].non_dma_expansion_bytes, 0);
    assert_eq!(
        rows[1].total_chip_bytes() - rows[0].total_chip_bytes(),
        2_048
    );
    assert!(rows[1].headroom().unwrap() > 280_000);

    // Trapdoor 1 MiB expansion is explicitly separated and never counted as DMA Chip RAM
    assert!(!rows[2].is_stock_512k);
    assert_eq!(rows[2].non_dma_expansion_bytes, 524_288);
    assert_eq!(rows[2].total_chip_bytes(), rows[0].total_chip_bytes());

    // Negative comparator: 8 uncompressed full-screen scene cards exceed 512 KiB Chip RAM
    assert!(rows[3].headroom().is_err());

    // All OCS palette entries across arrival and all 4 histories must be valid 12-bit $0RGB
    for pal in HISTORY_PALETTES {
        for color in pal {
            assert_eq!(color & 0xf000, 0, "non-12-bit OCS color {color:#06x}");
        }
    }
}

#[test]
fn cli_lowwater_subcommand_reports_all_four_profiles() {
    let output = Command::new(env!("CARGO_BIN_EXE_a500"))
        .arg("lowwater")
        .output()
        .expect("run a500 lowwater");
    assert!(output.status.success());
    let stdout = String::from_utf8(output.stdout).unwrap();
    assert!(stdout.contains("STOCK_OFF"));
    assert!(stdout.contains("STOCK_ML"));
    assert!(stdout.contains("TRAPDOOR_1M"));
    assert!(stdout.contains("OVERSIZED_CARDS"));
    assert!(stdout.contains("OVER BUDGET"));
}
