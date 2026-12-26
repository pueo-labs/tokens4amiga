// (draft, locked bits preserving the draft, disabled lanes), indexed by row.
// Freeze the panel independently of the solver and keep the seed stable.
pub type Case = ([u8; 8], [u8; 8], [u8; 8]);

pub fn cases() -> [Case; 100] {
    let mut seed = 0xd1a5_1e77u32;
    let mut nibble = || {
        seed ^= seed << 13;
        seed ^= seed >> 17;
        seed ^= seed << 5;
        (seed & 15) as u8
    };
    let mut cases = std::array::from_fn(|i| {
        let draft = std::array::from_fn(|_| nibble());
        let locked = std::array::from_fn(|_| {
            if i % 3 == 0 {
                nibble()
            } else {
                nibble() & nibble() & nibble()
            }
        });
        let disabled = std::array::from_fn(|_| {
            if i % 3 == 0 {
                nibble()
            } else {
                nibble() & nibble() & nibble()
            }
        });
        (draft, locked, disabled)
    });
    cases[0] = ([1; 8], [1; 8], [1; 8]); // required bit in a disabled lane
    cases[1] = ([0; 8], [0; 8], [15; 8]);
    cases[2] = ([1, 2, 3, 1, 5, 4, 8, 2], [0; 8], [0; 8]); // already legal
    cases[3] = (
        [3, 4, 4, 4, 4, 4, 4, 4],
        [0, 15, 0, 0, 0, 0, 0, 0],
        [12, 0, 0, 0, 0, 0, 0, 0],
    ); // nearest first row traps greedy
    cases[4] = ([0; 8], [0; 8], [0; 8]);
    cases[5] = ([15; 8], [0; 8], [0; 8]);
    cases[6] = ([1; 8], [0; 8], [0, 0, 0, 0, 0, 0, 0, 15]);
    cases[7] = ([3, 12, 1, 1, 1, 1, 1, 1], [15; 8], [0; 8]);
    cases
}
