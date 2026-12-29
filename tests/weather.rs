use a500::{
    CHIP, inspect, pack,
    weather::{
        BITPLANE_BYTES, ChipRamBreakdown, DEFAULT_OS_LOADER_RESERVE, DEFAULT_PAULA_SAMPLES,
        DEFAULT_VISUAL_ASSETS, DmaContention, FINE_SCROLL_EXTRA_PER_PLANE, ForecastClass,
        OcsVisualMode, WEATHER_PRESETS, WeatherFacts, WeatherMachine, advisory_mask,
        compare_all_modes, forecast_oracle, format_comparison_report,
    },
};

#[test]
fn chip_ram_breakdown_and_hunk_budget_enforced() {
    let dummy_hunk = pack(&[0x4e, 0x75].repeat(512)).unwrap(); // 1,024 B code hunk
    let usage = inspect(&dummy_hunk).unwrap();
    assert_eq!(usage.code, 1024);

    let rows = compare_all_modes(usage.code + usage.data + usage.bss);
    for row in &rows {
        assert_eq!(row.ram.os_loader_reserve, DEFAULT_OS_LOADER_RESERVE);
        assert_eq!(row.ram.paula_samples, DEFAULT_PAULA_SAMPLES);
        assert_eq!(row.ram.visual_assets, DEFAULT_VISUAL_ASSETS);
        assert_eq!(
            row.ram.headroom().unwrap(),
            row.ram.check_with_hunk(&usage).unwrap()
        );
        assert!(row.ram.headroom().unwrap() > 250_000);
    }

    // Equal asset budget, exact display Chip RAM deltas across the 3 OCS modes.
    let [stat, dirty, dual] = rows;
    assert_eq!(stat.ram.bitplanes, 4 * BITPLANE_BYTES);
    assert_eq!(dirty.ram.bitplanes, 4 * BITPLANE_BYTES);
    assert_eq!(dual.ram.bitplanes, 6 * BITPLANE_BYTES);
    assert_eq!(stat.ram.fine_scroll_extra, 0);
    assert_eq!(dirty.ram.fine_scroll_extra, 0);
    assert_eq!(dual.ram.fine_scroll_extra, 3 * FINE_SCROLL_EXTRA_PER_PLANE);
    assert_eq!(
        dual.ram.total_allocated() - dirty.ram.total_allocated(),
        2 * BITPLANE_BYTES + 3 * FINE_SCROLL_EXTRA_PER_PLANE
    );
    assert_eq!(
        dirty.ram.total_allocated() - stat.ram.total_allocated(),
        384
    );
    assert!(dirty.equal_asset_frames_or_cels > stat.equal_asset_frames_or_cels);

    // Negative control: Chip RAM over-budget configuration must be rejected.
    let mut over = ChipRamBreakdown::for_mode(OcsVisualMode::DualPlayfieldParallax, usage.code);
    over.visual_assets = CHIP;
    assert!(over.headroom().is_err());
    assert!(over.check_with_hunk(&usage).is_err());
}

#[test]
fn dma_contention_reflects_ocs_six_plane_even_cycle_stall() {
    let stat = DmaContention::for_mode(OcsVisualMode::StaticPrepacked);
    let dirty = DmaContention::for_mode(OcsVisualMode::OnePlayfieldDirtyRectCopper);
    let dual = DmaContention::for_mode(OcsVisualMode::DualPlayfieldParallax);

    // 4-plane LoRes uses odd DMA slots only: 0 CPU-blocking bitplane even slots.
    assert_eq!(stat.bitplane_even_slots_per_line, 0);
    assert_eq!(dirty.bitplane_even_slots_per_line, 0);
    assert_eq!(stat.fetch_groups_per_line, 20);
    assert_eq!(dirty.fetch_groups_per_line, 20);

    // 3+3 dual-playfield with fine scroll fetches 21 groups/line across 6 planes:
    // planes 5 and 6 steal 2 * 21 = 42 even CPU cycles per active scanline.
    assert_eq!(dual.fetch_groups_per_line, 21);
    assert_eq!(dual.bitplane_even_slots_per_line, 42);
    assert!(dual.cpu_free_even_slots_per_frame < dirty.cpu_free_even_slots_per_frame);
    assert!(dirty.cpu_free_even_slots_per_frame < stat.cpu_free_even_slots_per_frame);
    assert!(dirty.blitter_fits_vblank);
    assert!(dual.blitter_fits_vblank);
    assert!(dirty.max_forecast_steps_per_frame > dual.max_forecast_steps_per_frame);
}

#[test]
fn forecast_oracle_covers_all_presets_and_authorized_advisories() {
    let expected_classes = [
        ForecastClass::Fog,
        ForecastClass::Calm,
        ForecastClass::Fog,
        ForecastClass::Rain,
        ForecastClass::Gale,
        ForecastClass::Fog,
        ForecastClass::Rain,
        ForecastClass::Calm,
    ];
    for (preset, want) in WEATHER_PRESETS.iter().zip(expected_classes) {
        let (cls, score, scores) = forecast_oracle(*preset, 0);
        assert_eq!(cls, want);
        assert_eq!(score, scores[cls as usize]);
        assert!(scores.iter().all(|&s| s <= score));
    }

    // Advisory flags are derived strictly from authorized weather facts.
    assert_eq!(advisory_mask(WeatherFacts::new(14, 1, 15, 2)), 0);
    assert_eq!(advisory_mask(WeatherFacts::new(8, 4, 6, 5)), 1); // LAMP ON
    assert_eq!(advisory_mask(WeatherFacts::new(10, 2, 2, 6)), 3); // LAMP + HORN
    assert_eq!(advisory_mask(WeatherFacts::new(1, 14, 3, 13)), 7); // LAMP + HORN + PORT SHUT
}

#[test]
fn forecast_commit_is_invariant_to_animation_cadence_and_blocks_stale_leaks() {
    // Run the exact same (facts, seed) under two completely different animation/mode/audio cadences.
    let mut fast = WeatherMachine::default();
    for cmd in [b"T".as_slice(), b"T", b"T", b"T", b"R", b"C"] {
        fast.command(cmd);
    }
    let mut animated = WeatherMachine::default();
    for cmd in [
        b"T".as_slice(),
        b"A",
        b"M",
        b"T",
        b"A",
        b"P",
        b"T",
        b"A",
        b"T",
        b"F",
        b"A",
        b"A",
        b"S",
        b"M",
        b"S",
        b"A",
        b"P",
        b"S",
        b"A",
        b"C",
    ] {
        animated.command(cmd);
    }
    assert_eq!(fast.committed, animated.committed);
    let committed = fast.committed.unwrap();
    let (oracle_cls, oracle_scr, _) = forecast_oracle(WEATHER_PRESETS[4], 0);
    assert_eq!(committed.class, oracle_cls);
    assert_eq!(committed.score, oracle_scr);

    // One-key cancel (X and B) discards pending/ready drafts with zero stale leak on C.
    let mut m = WeatherMachine::default();
    for cmd in [b"R".as_slice(), b"X", b"C"] {
        m.command(cmd);
    }
    assert_eq!(m.committed, None);
    for cmd in [b"F".as_slice(), b"S", b"B", b"C"] {
        m.command(cmd);
    }
    assert_eq!(m.committed, None);

    // Weather-fact change (T, 1-4, E) invalidates a ready draft so C cannot commit stale facts.
    for invalidator in [b"T".as_slice(), b"1", b"2", b"3", b"4", b"E"] {
        let mut m = WeatherMachine::default();
        m.command(b"R");
        assert!(m.draft_active && m.draft_step == 4);
        m.command(invalidator);
        assert!(!m.draft_active && m.draft_step == 0);
        m.command(b"C");
        assert_eq!(m.committed, None);
    }
}

#[test]
fn cli_weather_subcommand_reports_all_three_modes() {
    use std::process::Command;

    let report = format_comparison_report(&compare_all_modes(2048));
    assert!(report.contains("[STAT]"));
    assert!(report.contains("[DIRT]"));
    assert!(report.contains("[DUAL]"));
    assert!(report.contains("no WinUAE or physical A500 capture"));

    let out = Command::new(env!("CARGO_BIN_EXE_a500"))
        .arg("weather")
        .output()
        .unwrap();
    assert!(out.status.success());
    let text = String::from_utf8(out.stdout).unwrap();
    assert!(text.contains("Tradeoff summary:"));
    assert!(text.contains("68000 free slots"));
}
