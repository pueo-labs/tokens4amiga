use a500::{CHIP, FILE_LIMIT, inspect};

const SAMPLE: [u32; 24] = [
    1011, 0, 3, 0, 2, 2, 0x40000004, 2048, 1001, 1, 0, 1004, 1, 1, 0, 0, 1010, 1002, 1, 0, 1010,
    1003, 2048, 1010,
];

fn bytes(words: &[u32]) -> Vec<u8> {
    words.iter().flat_map(|v| v.to_be_bytes()).collect()
}

#[test]
fn allocation_includes_padding_and_zero_fill() {
    let usage = inspect(&bytes(&SAMPLE)).unwrap();
    assert_eq!(
        (
            usage.code,
            usage.data,
            usage.bss,
            usage.chip_only,
            usage.relocations
        ),
        (8, 16, 8192, 16, 1)
    );
    assert_eq!(usage.remaining(CHIP - 8216), Ok(0));
    assert!(usage.remaining(CHIP - 8215).is_err());
    assert!(usage.remaining(u64::MAX).is_err());
}

#[test]
fn malformed_files_are_rejected() {
    let mut image = bytes(&SAMPLE);
    for n in 0..image.len() {
        assert!(inspect(&image[..n]).is_err());
    }
    image.push(0);
    assert!(inspect(&image).is_err());
    assert!(inspect(&vec![0; FILE_LIMIT as usize + 1]).is_err());
    for (i, value) in [
        (0, 0),
        (1, 1),
        (2, 0),
        (2, u32::MAX),
        (3, 1),
        (4, 1),
        (5, 0x80000002),
        (5, 0xc0000002),
        (8, 1002),
        (9, 0),
        (9, u32::MAX),
        (11, 999),
        (13, 3),
        (14, 1),
        (14, 2),
        (14, u32::MAX),
        (17, 1111),
        (22, 2049),
    ] {
        let mut bad = SAMPLE;
        bad[i] = value;
        assert!(inspect(&bytes(&bad)).is_err(), "word {i} value {value}");
    }
}

#[test]
fn cli_enforces_budget() {
    use std::{fs, process::Command};
    let tmp = std::env::temp_dir().join(format!("a500-budget-{}", std::process::id()));
    fs::create_dir(&tmp).unwrap();
    let path = tmp.join("sample");
    fs::write(&path, bytes(&SAMPLE)).unwrap();
    let run = |reserve: &str| {
        Command::new(env!("CARGO_BIN_EXE_a500"))
            .arg("inspect")
            .arg(&path)
            .arg(reserve)
            .output()
            .unwrap()
    };
    let output = run("131072");
    assert!(output.status.success());
    assert!(
        String::from_utf8(output.stdout)
            .unwrap()
            .contains("unassigned bytes 385000")
    );
    assert!(!run("524288").status.success());
    assert!(!run("-1").status.success());
    let pack = || {
        Command::new(env!("CARGO_BIN_EXE_a500"))
            .arg("pack")
            .arg(&path)
            .output()
            .unwrap()
    };
    fs::write(&path, [0x4e, 0x75]).unwrap();
    let packed = pack();
    assert!(packed.status.success());
    assert_eq!(packed.stdout, a500::pack(&[0x4e, 0x75]).unwrap());
    fs::write(&path, [0xff]).unwrap();
    let invalid = pack();
    assert!(!invalid.status.success() && invalid.stdout.is_empty());
    fs::remove_file(path).unwrap();
    fs::remove_dir(tmp).unwrap();
}

#[test]
fn pack_round_trips_a_word_aligned_entry() {
    for size in [0, 1, 3, CHIP as usize + 2] {
        assert!(a500::pack(&vec![0; size]).is_err());
    }
    let bytes = a500::pack(&[0x4e, 0x75]).unwrap();
    assert_eq!(&bytes[32..], &[0x4e, 0x75, 0, 0, 0, 0, 3, 0xf2]);
    assert_eq!(inspect(&bytes).unwrap().code, 4);
    assert_eq!(
        inspect(&a500::pack(&vec![0; CHIP as usize]).unwrap())
            .unwrap()
            .remaining(0),
        Ok(0)
    );
}
