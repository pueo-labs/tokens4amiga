//! Read-only, single-load-file profile for a PAL OCS A500 with 512 KiB Chip RAM.
pub mod diorama;
pub mod harbor;
pub mod lowwater;
pub mod mixdown;
#[cfg(target_os = "linux")]
pub mod retro;
pub mod studio;
pub mod weather;

pub const CHIP: u64 = 512 * 1024;
pub const FILE_LIMIT: u64 = 1024 * 1024;

#[derive(Debug, Default, PartialEq)]
pub struct Usage {
    pub code: u64,
    pub data: u64,
    pub bss: u64,
    pub chip_only: u64,
    pub relocations: u64,
}

impl Usage {
    pub fn remaining(&self, reserve: u64) -> Result<u64, &'static str> {
        [self.code, self.data, self.bss, reserve]
            .into_iter()
            .try_fold(CHIP, |free, n| {
                free.checked_sub(n).ok_or("over 512 KiB Chip RAM budget")
            })
    }
}

struct Words<'a>(&'a [u8]);
impl Words<'_> {
    fn next(&mut self) -> Result<u32, &'static str> {
        let (word, tail) = self
            .0
            .split_first_chunk::<4>()
            .ok_or("truncated longword")?;
        self.0 = tail;
        Ok(u32::from_be_bytes(*word))
    }
    fn skip(&mut self, words: u32) -> Result<(), &'static str> {
        let bytes = (words as usize).checked_mul(4).ok_or("size overflow")?;
        self.0 = self.0.get(bytes..).ok_or("truncated segment")?;
        Ok(())
    }
}

pub fn inspect(bytes: &[u8]) -> Result<Usage, &'static str> {
    if bytes.len() as u64 > FILE_LIMIT {
        return Err("file exceeds 1 MiB inspection limit");
    }
    let mut input = Words(bytes);
    if input.next()? != 1011 || input.next()? != 0 {
        return Err("expected HUNK_HEADER with no resident libraries");
    }
    let count = input.next()?;
    if !(1..=1024).contains(&count) || input.next()? != 0 || input.next()? != count - 1 {
        return Err("expected 1 to 1024 contiguous hunks starting at zero");
    }
    let mut sizes = Vec::with_capacity(count as usize);
    let mut usage = Usage::default();
    for _ in 0..count {
        let raw = input.next()?;
        let size = u64::from(raw & 0x3fff_ffff) * 4;
        match raw >> 30 {
            0 => (),
            1 => usage.chip_only += size,
            2 => return Err("requires Fast RAM"),
            _ => return Err("extended allocation flags unsupported"),
        }
        sizes.push(size);
    }
    for (index, allocation) in sizes.into_iter().enumerate() {
        let kind = input.next()?;
        let longs = input.next()?;
        let length = u64::from(longs) * 4;
        if length > allocation {
            return Err("segment exceeds header allocation");
        }
        if index == 0 && (kind != 1001 || length == 0) {
            return Err("first hunk must contain code");
        }
        match kind {
            1001 => usage.code += allocation,
            1002 => usage.data += allocation,
            1003 => usage.bss += allocation,
            _ => return Err("unsupported segment"),
        }
        if kind != 1003 {
            input.skip(longs)?;
        }
        loop {
            match input.next()? {
                1010 => break,
                1004 if kind != 1003 => loop {
                    let entries = input.next()?;
                    if entries == 0 {
                        break;
                    }
                    if input.next()? >= count {
                        return Err("unknown relocation target");
                    }
                    for _ in 0..entries {
                        let offset = u64::from(input.next()?);
                        if offset % 2 != 0 || offset + 4 > length {
                            return Err("invalid relocation offset");
                        }
                        usage.relocations += 1;
                    }
                },
                _ => return Err("expected RELOC32 or END"),
            }
        }
    }
    if !input.0.is_empty() {
        return Err("trailing bytes");
    }
    Ok(usage)
}

/// Single position-independent 68000 code hunk with no overlay or relocations.
/// The caller must supply linked bytes with the entry point first.
pub fn pack(code: &[u8]) -> Result<Vec<u8>, &'static str> {
    if code.is_empty() || !code.len().is_multiple_of(2) || code.len() as u64 > CHIP {
        return Err("expected an even, nonzero code size up to 512 KiB");
    }
    let longs = code.len().div_ceil(4) as u32;
    let mut out = Vec::with_capacity(36 + longs as usize * 4);
    for word in [1011, 0, 1, 0, 0, longs, 1001, longs] {
        out.extend(word.to_be_bytes());
    }
    out.extend(code);
    out.resize(32 + longs as usize * 4, 0);
    out.extend(1010u32.to_be_bytes());
    Ok(out)
}

/// Minimize changed cells while keeping each locked bit at its draft value.
/// Return a one-based first impossible row. Numeric ties prefer the smaller
/// final mask, then its predecessor, continuing back to the first row.
pub fn repair<const N: usize>(
    draft: [u8; N],
    locked: [u8; N],
    disabled: [u8; N],
) -> Result<[u8; N], usize> {
    // One optimal path per ending mask. Keeping the reversed tie key in an
    // array makes the reference independent of the 68000 predecessor table.
    let mut previous = [None; 16];
    previous[0] = Some((0u32, [0u8; N]));
    for row in 0..N {
        let mut next = [None; 16];
        if (draft[row] | locked[row] | disabled[row]) > 15 {
            return Err(row + 1);
        }
        for mask in 1u8..16 {
            let difference = draft[row] ^ mask;
            if mask.count_ones() > 2 || mask & disabled[row] != 0 || difference & locked[row] != 0 {
                continue;
            }
            let best = previous
                .iter()
                .enumerate()
                .filter(|(prior, _)| (mask ^ (*prior as u8)).count_ones() <= 2)
                .filter_map(|(_, path)| *path)
                .min();
            if let Some((cost, mut path)) = best {
                path[N - 1 - row] = mask;
                next[usize::from(mask)] = Some((cost + difference.count_ones(), path));
            }
        }
        if next.iter().all(Option::is_none) {
            return Err(row + 1);
        }
        previous = next;
    }
    let (_, mut path) = previous.into_iter().flatten().min().unwrap();
    path.reverse();
    Ok(path)
}
