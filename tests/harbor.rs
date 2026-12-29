use a500::harbor::{
    CLUE_BREAKWATER_CHAIN, CLUE_SLIP_MOORING, HarborSurveyMachine, REFERENCE_CODE_HUNK_BYTES,
    SurveyRenderMode, VIEW_MAP_SIGNATURES, compare_survey_modes, format_survey_report,
};
use std::collections::BTreeSet;

#[test]
fn stock_a500_chip_ram_comparison_and_raw8_overflow() {
    let rows = compare_survey_modes(REFERENCE_CODE_HUNK_BYTES);
    assert_eq!(rows.len(), 4);
    assert_eq!(rows[0].mode_name, "BAKED");
    assert_eq!(rows[1].mode_name, "WIRE");
    assert_eq!(rows[2].mode_name, "FIXED");
    assert_eq!(rows[3].mode_name, "RAW8");

    // BAKED, WIRE, and FIXED all fit stock 512 KiB PAL OCS Chip RAM with >300 KiB free.
    for row in &rows[..3] {
        let free = row.headroom().expect("must fit stock 512 KiB Chip RAM");
        assert!(
            free > 300_000,
            "{} headroom too tight: {free}",
            row.mode_name
        );
    }
    // 8 raw full-screen 4bpl bitmaps exceed 512 KiB Chip RAM once OS + buffers are charged.
    assert!(rows[3].headroom().is_err());
    assert!(rows[3].scene_assets / rows[0].scene_assets >= 134);

    // Decision-gate contrast: BAKED & WIRE expose the occluded slip clue; FIXED control does not.
    assert!(rows[0].slip_clue_reachable);
    assert!(rows[1].slip_clue_reachable);
    assert!(!rows[2].slip_clue_reachable);

    let report = format_survey_report(&rows);
    assert!(report.contains("BAKED"));
    assert!(report.contains("OVER BUDGET"));
}

#[test]
fn eight_baked_views_are_distinct_and_occluded_slip_clue_is_angle_gated() {
    let uniq: BTreeSet<u8> = VIEW_MAP_SIGNATURES.into_iter().collect();
    assert_eq!(uniq.len(), 8);

    let mut m = HarborSurveyMachine::default();
    // Premature report before discovering slip clue is refused.
    assert!(m.apply(b'G'));
    assert!(!m.report_filed);
    assert_eq!(m.status, 5);

    // Inspecting angle 0 (N) finds fog only, never fabricates a clue.
    assert!(m.apply(b'I'));
    assert_eq!(m.journal_count, 0);
    assert_eq!(m.journal_mask, 0);
    assert_eq!(m.status, 3);

    // Turn 3 clicks clockwise to SE slip (angle 3) -> missing mooring visible!
    for _ in 0..3 {
        assert!(m.apply(b'D'));
    }
    assert_eq!(m.angle, 3);
    assert!(m.apply(b'I'));
    assert_eq!(m.journal_mask, CLUE_SLIP_MOORING);
    assert_eq!(m.journal_count, 1);
    assert_eq!(m.status, 1);

    // Duplicate inspection does NOT duplicate the journal entry.
    assert!(m.apply(b'I'));
    assert_eq!(m.journal_count, 1);
    assert_eq!(m.status, 2);

    // Leave and reopen preserves the slip clue with zero loss or duplication.
    assert!(m.apply(b'E'));
    assert_eq!(m.angle, 0);
    assert_eq!(m.visits, 2);
    assert_eq!(m.journal_mask, CLUE_SLIP_MOORING);
    assert_eq!(m.journal_count, 1);

    // Turn 2 clicks counter-clockwise to W breakwater (angle 6) -> chain clue visible!
    assert!(m.apply(b'A'));
    assert!(m.apply(b'A'));
    assert_eq!(m.angle, 6);
    assert!(m.apply(b'I'));
    assert_eq!(m.journal_mask, CLUE_SLIP_MOORING | CLUE_BREAKWATER_CHAIN);
    assert_eq!(m.journal_count, 2);

    // Filing report now succeeds and survives another leave/reopen.
    assert!(m.apply(b'G'));
    assert!(m.report_filed);
    assert!(m.apply(b'E'));
    assert!(m.report_filed);
    assert_eq!(m.journal_count, 2);
    assert_eq!(m.visits, 3);
}

#[test]
fn fixed_view_control_hides_occluded_slip_clue_and_quits_cleanly() {
    let mut m = HarborSurveyMachine::default();
    assert!(m.apply(b'V')); // WIRE
    assert_eq!(m.mode, SurveyRenderMode::Wire);
    assert!(m.apply(b'V')); // FIXED
    assert_eq!(m.mode, SurveyRenderMode::Fixed);
    for _ in 0..5 {
        assert!(m.apply(b'D'));
        assert_eq!(m.angle, 0);
        assert!(m.apply(b'I'));
        assert_eq!(m.journal_count, 0);
    }
    assert!(!m.apply(b'Q'));
}
