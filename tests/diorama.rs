//! Host-only PAL OCS Amiga monitor diorama verification and negative controls (#5).
use a500::diorama::{
    DIORAMA_HEIGHT, DIORAMA_WIDTH, DioramaCamera, DioramaView, OCS_HEIGHT, OCS_WIDTH,
    SCREEN_ORIGIN_X, SCREEN_ORIGIN_Y, WEATHER_BAND_HUNK_SHA256, canonical_showcase_machine,
    is_ocs12_rgb, ocs12_to_rgb, render_radio_dial_frame, render_svg, sha256_hex,
    verify_svg_readback,
};
use std::{fs, path::Path};

#[test]
fn host_monitor_diorama_matches_ocs_radio_dial_and_keeps_labels_clear() {
    let machine = canonical_showcase_machine();
    let shadow = machine.ocs_shadow();
    let pixels = render_radio_dial_frame(&shadow);
    assert_eq!(pixels.len(), OCS_WIDTH * OCS_HEIGHT);

    // Every pixel must stay strictly within stock 12-bit PAL OCS ($0RGB) colors.
    assert!(
        pixels.iter().all(|&rgb| is_ocs12_rgb(rgb)),
        "frame contains non-OCS 24-bit color"
    );

    // Dial label contrast check: reserved high-contrast ink (#eeffdd) vs dark background (#001111).
    let ink = ocs12_to_rgb(shadow.copper_colors[6]);
    let bg = ocs12_to_rgb(shadow.copper_colors[7]);
    let luma = |c: [u8; 3]| -> u32 {
        299 * u32::from(c[0]) + 587 * u32::from(c[1]) + 114 * u32::from(c[2])
    };
    assert!(
        luma(ink) > luma(bg) + 200_000,
        "dial label luminance contrast too low"
    );
    // Verify dial frequency label row (y=186..193) actually contains ink pixels.
    let px = pixels.as_slice();
    let dial_ink_count = (186..194)
        .flat_map(|y| (22..240).map(move |x| px[y * OCS_WIDTH + x]))
        .filter(|&c| c == ink)
        .count();
    assert!(
        dial_ink_count > 100,
        "dial labels missing or faint: {dial_ink_count}"
    );

    let out_dir = Path::new("docs/showcase");
    let refresh = std::env::var_os("AMIGA_SHOWCASE_REFRESH").is_some();
    if refresh {
        fs::create_dir_all(out_dir).unwrap();
    }

    let views = [
        DioramaView::Native,
        DioramaView::Left,
        DioramaView::Fixed,
        DioramaView::Right,
    ];
    let mut rendered = Vec::with_capacity(4);
    for view in views {
        let svg = render_svg(&pixels, view, WEATHER_BAND_HUNK_SHA256);
        verify_svg_readback(&svg, &pixels, view, WEATHER_BAND_HUNK_SHA256).unwrap();
        let path = out_dir.join(view.file_name());
        if refresh {
            fs::write(&path, &svg).unwrap();
        } else {
            let disk = fs::read_to_string(&path).unwrap_or_else(|_| {
                panic!(
                    "missing {}; run with AMIGA_SHOWCASE_REFRESH=1",
                    path.display()
                )
            });
            assert_eq!(
                disk.replace("\r\n", "\n"),
                svg,
                "{} drifted from canonical WeatherBand OCS frame",
                path.display()
            );
        }
        rendered.push(svg);
    }

    // Shallow monitor surround shifts cleanly across Left / Fixed / Right while
    // the 320x256 PAL OCS screen aperture stays pinned at (64, 40).
    assert_ne!(rendered[1], rendered[2]);
    assert_ne!(rendered[2], rendered[3]);
    assert_ne!(rendered[1], rendered[3]);
    assert!(rendered[1].contains("translate(-5 0)"));
    assert!(rendered[1].contains("translate(2 0)"));
    assert!(rendered[1].contains("translate(-8 0)"));
    assert!(rendered[3].contains("translate(5 0)"));
    assert!(rendered[3].contains("translate(-2 0)"));
    assert!(rendered[3].contains("translate(8 0)"));
    for framed in &rendered[1..] {
        assert!(framed.contains(&format!("viewBox=\"0 0 {DIORAMA_WIDTH} {DIORAMA_HEIGHT}\"")));
        assert!(framed.contains(&format!(
            "<g transform=\"translate({SCREEN_ORIGIN_X} {SCREEN_ORIGIN_Y})\">"
        )));
    }
}

#[test]
fn bounded_keyboard_camera_and_planted_negative_controls() {
    let mut cam = DioramaCamera::default();
    assert_eq!(cam.view(), DioramaView::Fixed);
    cam.step_left();
    assert_eq!(cam.view(), DioramaView::Left);
    cam.step_left();
    assert_eq!(cam.view(), DioramaView::Left);
    cam.step_right();
    assert_eq!(cam.view(), DioramaView::Fixed);
    cam.step_right();
    assert_eq!(cam.view(), DioramaView::Right);
    cam.step_right();
    assert_eq!(cam.view(), DioramaView::Right);
    cam.center();
    assert_eq!(cam.view(), DioramaView::Fixed);

    let shadow = canonical_showcase_machine().ocs_shadow();
    let pixels = render_radio_dial_frame(&shadow);
    let fixed_svg = render_svg(&pixels, DioramaView::Fixed, WEATHER_BAND_HUNK_SHA256);
    verify_svg_readback(
        &fixed_svg,
        &pixels,
        DioramaView::Fixed,
        WEATHER_BAND_HUNK_SHA256,
    )
    .unwrap();

    // Control 1: 1-pixel mutation inside the radio-dial label row MUST fail.
    let mut bad_dial = pixels.clone();
    bad_dial[188 * OCS_WIDTH + 30][0] ^= 0x11;
    assert!(
        verify_svg_readback(
            &fixed_svg,
            &bad_dial,
            DioramaView::Fixed,
            WEATHER_BAND_HUNK_SHA256
        )
        .is_err()
    );

    // Control 2: 1-pixel mutation inside the Copper sky band MUST fail.
    let mut bad_sky = pixels.clone();
    bad_sky[20 * OCS_WIDTH + 20][2] ^= 0x11;
    assert!(
        verify_svg_readback(
            &fixed_svg,
            &bad_sky,
            DioramaView::Fixed,
            WEATHER_BAND_HUNK_SHA256
        )
        .is_err()
    );

    // Control 3: tampered WeatherBand Hunk digest MUST fail closed.
    let wrong_sha = sha256_hex(b"tampered-weather-band-hunk");
    assert_ne!(wrong_sha, WEATHER_BAND_HUNK_SHA256);
    assert!(verify_svg_readback(&fixed_svg, &pixels, DioramaView::Fixed, &wrong_sha).is_err());

    // Control 4: trailing glass overlay painted AFTER screen block MUST fail.
    let occluded = fixed_svg.replace(
        "</svg>\n",
        "<rect x=\"64\" y=\"40\" width=\"320\" height=\"256\" opacity=\".15\"/>\n</svg>\n",
    );
    assert!(
        verify_svg_readback(
            &occluded,
            &pixels,
            DioramaView::Fixed,
            WEATHER_BAND_HUNK_SHA256
        )
        .is_err()
    );

    // Control 5: 1-pixel aperture shift away from (64, 40) MUST fail.
    let shifted = fixed_svg.replace("translate(64 40)", "translate(65 40)");
    assert!(
        verify_svg_readback(
            &shifted,
            &pixels,
            DioramaView::Fixed,
            WEATHER_BAND_HUNK_SHA256
        )
        .is_err()
    );
}
