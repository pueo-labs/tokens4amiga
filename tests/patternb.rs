//! Host checks for the Pattern B disk: data that must be right before a machine sees it,
//! each with a damaged twin that must be refused.
use a500::studio::{adf, songs, synth};

fn both() -> [songs::Song; 2] {
    [songs::last_tram(), songs::salt_and_neon()]
}

#[test]
fn boot_block_checksum_accepts_ours_and_refuses_a_flipped_bit() {
    let disk = adf::Disk::new(b"DOS\0\0\0\0\0\0\0\x03\x70\x4e\x71").unwrap();
    adf::check(disk.bytes()).unwrap();
    let mut bad = disk.bytes().to_vec();
    bad[600] ^= 1;
    assert!(adf::check(&bad).unwrap_err().contains("checksum"));
    assert!(adf::check(&bad[1..]).is_err());
}

#[test]
fn disk_areas_cannot_overlap_or_reach_the_boot_block() {
    let mut disk = adf::Disk::new(b"DOS\0\0\0\0\0\0\0\x03\x70").unwrap();
    disk.write(5632, &[1; 100]).unwrap();
    assert!(disk.write(5700, &[2; 10]).is_err());
    assert!(disk.write(0, &[2; 10]).is_err());
    assert!(disk.write(adf::DISK - 4, &[2; 10]).is_err());
}

#[test]
fn songs_survive_the_trip_to_disk() {
    for song in both() {
        let file = song.pack();
        assert_eq!(songs::long_sum(&file), 0);
        let back = songs::Song::unpack(&file).unwrap();
        assert_eq!(
            (back.title, back.tempo, back.order),
            (song.title, song.tempo, song.order)
        );
        assert_eq!(back.patterns, song.patterns);
    }
}

#[test]
fn damaged_and_senseless_song_files_are_refused() {
    let good = both()[0].pack();
    let mut flipped = good.clone();
    flipped[5000] ^= 4;
    assert!(songs::Song::unpack(&flipped).is_err());
    // a valid sum over nonsense is still nonsense
    let mut nonsense = good;
    nonsense[128] = 25;
    nonsense[4..8].fill(0);
    let sum = 0u32.wrapping_sub(songs::long_sum(&nonsense));
    nonsense[4..8].copy_from_slice(&sum.to_be_bytes());
    assert!(
        songs::Song::unpack(&nonsense)
            .unwrap_err()
            .contains("order")
    );
}

#[test]
fn every_sound_fits_what_paula_can_play() {
    let bank = synth::bank();
    assert_eq!(bank.len(), 15);
    for i in &bank {
        assert!(
            i.data.len() % 2 == 0 && (4..=131_070).contains(&i.data.len()),
            "{}",
            i.name
        );
        assert!(i.volume <= 64, "{}", i.name);
        if let Some((at, length)) = i.looped {
            assert!(
                at % 2 == 0 && length % 2 == 0 && at + length <= i.data.len(),
                "{}",
                i.name
            );
        }
    }
}

#[test]
fn exported_modules_have_the_size_their_header_promises() {
    let bank = synth::bank();
    for song in both() {
        let file = song.module(&bank);
        assert_eq!(&file[1080..1084], b"M.K.");
        let patterns = usize::from(*file[952..1080].iter().max().unwrap()) + 1;
        let samples: usize = (0..31)
            .map(|n| {
                let at = 20 + n * 30 + 22;
                2 * usize::from(u16::from_be_bytes([file[at], file[at + 1]]))
            })
            .sum();
        assert_eq!(file.len(), 1084 + patterns * 1024 + samples);
    }
}
