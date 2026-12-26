#[path = "fixtures/cases.rs"]
mod fixtures;
use a500::repair;

fn brute(draft: [u8; 4], locked: [u8; 4], off: [u8; 4]) -> Result<[u8; 4], usize> {
    let mut best = None;
    let mut prefix = 0;
    // Low nibble first. Enumerating integers in order also independently
    // resolves ties by the final row, then the preceding rows.
    'paths: for n in 0..=u16::MAX {
        let mut path = [0; 4];
        let mut cost = 0;
        for i in 0..4 {
            let m = ((n >> (4 * i)) & 15) as u8;
            if !(1..=2).contains(&m.count_ones())
                || m & locked[i] != draft[i] & locked[i]
                || m & off[i] != 0
                || (i != 0 && (m ^ path[i - 1]).count_ones() > 2)
            {
                continue 'paths;
            }
            prefix = prefix.max(i + 1);
            path[i] = m;
            cost += (draft[i] ^ m).count_ones();
        }
        if best.is_none_or(|(old, _)| cost < old) {
            best = Some((cost, path))
        }
    }
    best.map(|(_, path)| path).ok_or(prefix + 1)
}

#[test]
fn exhaustive_four_row_optima_and_first_dead_ends() {
    for (draft, lock, off) in fixtures::cases() {
        let short = |rows: [u8; 8]| <[u8; 4]>::try_from(&rows[..4]).unwrap();
        let (a, b, c) = (short(draft), short(lock), short(off));
        assert_eq!(repair(a, b, c), brute(a, b, c));
    }
    assert_eq!(repair([0, 16], [0; 2], [0; 2]), Err(2));
}

fn greedy((draft, lock, off): fixtures::Case) -> Option<u32> {
    let mut prior = 0;
    let mut cost = 0;
    for i in 0..8 {
        prior = (1u8..16)
            .filter(|&m| {
                m.count_ones() <= 2
                    && m & off[i] == 0
                    && (m ^ draft[i]) & lock[i] == 0
                    && (m ^ prior).count_ones() <= 2
            })
            .min_by_key(|&m| (m ^ draft[i]).count_ones())?;
        cost += (prior ^ draft[i]).count_ones();
    }
    Some(cost)
}

#[test]
fn eight_row_controls() {
    let mut costs = Vec::new();
    let (mut trapped, mut worse) = (0, 0);
    for case @ (draft, lock, off) in fixtures::cases() {
        let Ok(path) = repair(draft, lock, off) else {
            assert_eq!(greedy(case), None);
            continue;
        };
        let mut cost = 0;
        for i in 0..8 {
            let diff = path[i] ^ draft[i];
            assert_eq!(diff & lock[i], 0);
            assert_eq!(path[i] & off[i], 0);
            assert!((1..=2).contains(&path[i].count_ones()));
            if i > 0 {
                assert!((path[i] ^ path[i - 1]).count_ones() <= 2)
            }
            cost += diff.count_ones();
        }
        match greedy(case) {
            None => trapped += 1,
            Some(n) => {
                assert!(n >= cost);
                worse += usize::from(n > cost)
            }
        }
        costs.push(cost);
    }
    costs.sort();
    println!(
        "feasible {} greedy dead ends {trapped}, suboptimal {worse}, costs {costs:?}",
        costs.len()
    );
    assert_eq!((costs.len(), trapped, worse), (52, 5, 16));
    assert_eq!(&costs[25..27], &[6, 6]);
}
