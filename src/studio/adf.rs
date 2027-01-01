//! A standard 880 KiB disk image: 80 cylinders, two sides, eleven 512-byte sectors.
pub const SECTOR: usize = 512;
pub const TRACK: usize = 11 * SECTOR;
pub const TRACKS: usize = 160;
pub const DISK: usize = TRACKS * TRACK;
pub const BOOT: usize = 2 * SECTOR;

/// Ones-complement sum with end-around carry, over the boot block with its checksum field zero.
pub fn boot_checksum(block: &[u8]) -> u32 {
    let mut sum = 0u32;
    for (i, word) in block[..BOOT].as_chunks::<4>().0.iter().enumerate() {
        if i == 1 {
            continue;
        }
        let (next, carry) = sum.overflowing_add(u32::from_be_bytes(*word));
        sum = next + u32::from(carry);
    }
    !sum
}

pub struct Disk {
    bytes: Vec<u8>,
}

impl Disk {
    /// Start a disk from linked boot code. The code carries its own twelve-byte header:
    /// "DOS", a checksum the ROM verifies, and the root block number.
    pub fn new(boot: &[u8]) -> Result<Self, String> {
        if boot.len() > BOOT || boot.len() < 12 || &boot[..4] != b"DOS\0" {
            return Err("boot code must start with DOS and fit in 1024 bytes".into());
        }
        let mut bytes = vec![0; DISK];
        bytes[..boot.len()].copy_from_slice(boot);
        let sum = boot_checksum(&bytes);
        bytes[4..8].copy_from_slice(&sum.to_be_bytes());
        Ok(Self { bytes })
    }
    pub fn write(&mut self, offset: usize, data: &[u8]) -> Result<(), String> {
        let end = offset + data.len();
        if offset < BOOT || end > DISK {
            return Err(format!("{} bytes at {offset} do not fit", data.len()));
        }
        if self.bytes[offset..end].iter().any(|&b| b != 0) {
            return Err(format!("disk area at {offset} is already used"));
        }
        self.bytes[offset..end].copy_from_slice(data);
        Ok(())
    }
    pub fn bytes(&self) -> &[u8] {
        &self.bytes
    }
}

/// What the ROM checks before it runs a disk.
pub fn check(image: &[u8]) -> Result<(), String> {
    if image.len() != DISK {
        return Err(format!("expected {DISK} bytes, found {}", image.len()));
    }
    if &image[..3] != b"DOS" {
        return Err("no DOS mark in the boot block".into());
    }
    let stored = u32::from_be_bytes(image[4..8].try_into().unwrap());
    if stored != boot_checksum(image) {
        return Err("boot block checksum is wrong".into());
    }
    Ok(())
}
