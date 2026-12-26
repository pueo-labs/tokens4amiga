//! Execute the packed Hunk on a 68000 core. Only six library calls are
//! simulated. The editor, display formatter and state machine are native.
use m68000::{M68000, cpu_details::Mc68000};
use std::{fs, io::Read};

const EXEC: u32 = 0x1000;
const DOS: u32 = 0x2000;
const OPEN: u32 = EXEC - 552;
const CLOSE: u32 = EXEC - 414;
const INPUT: u32 = DOS - 54;
const OUTPUT: u32 = DOS - 60;
const READ: u32 = DOS - 42;
const WRITE: u32 = DOS - 48;
const STACK: usize = 0x7f000;
const RETURN: u32 = 0xff0000;

#[derive(Clone, Copy, PartialEq)]
enum Fault {
    None,
    Open,
    Input,
    Output,
    Read,
    ShortWrite,
}

fn execute(code: &[u8], base: usize, mut keys: &[u8], fault: Fault) -> String {
    let mut ram = vec![0xa5; a500::CHIP as usize];
    ram[4..8].copy_from_slice(&EXEC.to_be_bytes());
    ram[STACK..STACK + 4].copy_from_slice(&RETURN.to_be_bytes());
    ram[base..base + code.len()].copy_from_slice(code);
    for addr in [OPEN, CLOSE, INPUT, OUTPUT, READ, WRITE] {
        ram[addr as usize..][..2].copy_from_slice(&[0x4e, 0x75]); // RTS
    }
    let mut cpu = M68000::<Mc68000>::new_no_reset();
    cpu.regs.sr.s = false;
    cpu.regs.usp.0 = STACK as u32;
    cpu.regs.pc.0 = base as u32;
    for (i, r) in cpu
        .regs
        .d
        .iter_mut()
        .chain(cpu.regs.a.iter_mut())
        .enumerate()
    {
        r.0 = 0x12340000 + i as u32;
    }
    let data = cpu.regs.d;
    let addresses = cpu.regs.a;
    let mut output = Vec::new();
    let mut opened = false;
    let mut low = STACK;
    for _ in 0..1_000_000 {
        let r = &mut cpu.regs;
        low = low.min(r.sp() as usize);
        let pc = r.pc.0;
        if pc == RETURN {
            assert!(!opened);
            assert_eq!(r.sp() as usize, STACK + 4);
            assert_eq!(r.d[0].0, if fault == Fault::None { 0 } else { 20 });
            assert_eq!(&r.d[2..], &data[2..]);
            assert_eq!(&r.a[2..], &addresses[2..]);
            assert_eq!(&ram[base..base + code.len()], code);
            assert!(ram[STACK - 512..low].iter().all(|&v| v == 0xa5));
            assert!(low >= STACK - 148);
            return String::from_utf8(output).unwrap();
        }
        let handle = r.d[1].0;
        let ptr = r.d[2].0 as usize;
        let len = r.d[3].0 as usize;
        if !(base..base + code.len()).contains(&(pc as usize)) {
            if matches!(pc, INPUT | OUTPUT | READ | WRITE) {
                assert!(opened);
                assert_eq!(r.a[6].0, DOS);
            }
            r.d[0].0 = match pc {
                OPEN => {
                    assert!(!opened);
                    assert_eq!(r.a[6].0, EXEC);
                    assert_eq!(r.d[0].0, 0);
                    assert_eq!(&ram[r.a[1].0 as usize..][..12], b"dos.library\0");
                    opened = fault != Fault::Open;
                    if opened { DOS } else { 0 }
                }
                CLOSE => {
                    assert!(opened);
                    assert_eq!(r.a[1].0, DOS);
                    assert_eq!(r.a[6].0, EXEC);
                    opened = false;
                    0
                }
                INPUT => {
                    if fault == Fault::Input {
                        0
                    } else {
                        7
                    }
                }
                OUTPUT => {
                    if fault == Fault::Output {
                        0
                    } else {
                        8
                    }
                }
                READ => {
                    assert!(opened && handle == 7 && len == 1);
                    assert!((STACK - 140..STACK - 44).contains(&ptr));
                    if fault == Fault::Read {
                        u32::MAX
                    } else if let Some((&key, rest)) = keys.split_first() {
                        ram[ptr] = key;
                        keys = rest;
                        1
                    } else {
                        0
                    }
                }
                WRITE => {
                    assert!(opened && handle == 8 && len <= 256 && output.len() < 32768);
                    assert!(
                        (base <= ptr && ptr + len <= base + code.len())
                            || (STACK - 140 <= ptr && ptr + len <= STACK - 44)
                    );
                    output.extend_from_slice(&ram[ptr..ptr + len]);
                    if fault == Fault::ShortWrite {
                        0
                    } else {
                        len as u32
                    }
                }
                _ => panic!("unexpected PC {pc:08x}"),
            };
            // Model the volatile registers, so an accidental dependency fails.
            r.a[0].0 = u32::MAX;
            r.a[1].0 = u32::MAX;
            r.d[1].0 = u32::MAX;
        }
        let (_, exception) = cpu.interpreter_exception(&mut ram[..]);
        assert!(
            exception.is_none(),
            "68000 exception {exception:?} at {pc:08x}"
        );
    }
    panic!("instruction limit reached")
}

#[derive(Default)]
struct Reference {
    active: [u8; 8],
    draft: Option<[u8; 8]>,
    undo: Option<[u8; 8]>,
    row: usize,
    preview: bool,
}

impl Reference {
    fn command(&mut self, line: &[u8]) {
        let [key] = line else { return };
        match key.to_ascii_lowercase() {
            b'n' if self.draft.is_none() => {
                self.draft = Some(self.active);
                self.preview = true;
            }
            b'v' if self.draft.is_some() => self.preview = !self.preview,
            b'x' => {
                self.draft = None;
                self.preview = false;
                self.undo = None;
            }
            b'c' if self.preview => {
                self.active = self.draft.take().unwrap();
                self.preview = false;
                self.undo = None;
            }
            b'u' if self.preview => {
                if let Some(old) = self.undo.take() {
                    self.draft = Some(old);
                }
            }
            b'+' => self.row = (self.row + 1) % 8,
            b'-' => self.row = (self.row + 7) % 8,
            k @ b'1'..=b'4' if self.preview => {
                self.undo = self.draft;
                self.draft.as_mut().unwrap()[self.row] ^= 1 << (k - b'1');
            }
            _ => (),
        }
    }
    fn panel(&self) -> String {
        let masks = |items: [u8; 8]| {
            items
                .map(|v| b"0123456789ABCDEF"[v as usize] as char)
                .into_iter()
                .collect::<String>()
        };
        let slot = self.draft.map(masks).unwrap_or("--------".into());
        let view = if self.preview { 'B' } else { 'A' };
        format!(
            "A {}  B {slot}  VIEW {view}  ROW {}",
            masks(self.active),
            self.row + 1
        )
    }
}

fn replay(code: &[u8], inputs: &[&[u8]]) -> String {
    let mut reference = Reference::default();
    let mut stream = Vec::new();
    let mut expected = vec![reference.panel()];
    for line in inputs {
        stream.extend_from_slice(line);
        stream.extend_from_slice(b"\r\n");
        reference.command(line);
        expected.push(reference.panel());
    }
    stream.extend_from_slice(b"q\n");
    let output = execute(code, 0x4000, &stream, Fault::None);
    assert_eq!(execute(code, 0x34000, &stream, Fault::None), output);
    let rendered = output
        .lines()
        .map(|s| s.trim_start_matches("> "))
        .filter(|s| s.starts_with("A "))
        .collect::<Vec<_>>();
    assert_eq!(rendered, expected);
    output
}

fn main() {
    let mut hunk = Vec::new();
    fs::File::open("target/PatternB")
        .unwrap()
        .take(a500::FILE_LIMIT + 1)
        .read_to_end(&mut hunk)
        .unwrap();
    let usage = a500::inspect(&hunk).unwrap();
    usage.remaining(131072).unwrap();
    let code = &hunk[32..hunk.len() - 4];
    assert_eq!(hunk, a500::pack(code).unwrap());
    assert_eq!(usage.code as usize, code.len());
    let output = replay(
        code,
        &[
            b"n", b"1", b"+", b"4", b"v", b"c", b"v", b"u", b"x", b"c", b"n", b"2", b"c",
        ],
    );
    print!("{output}");
    replay(
        code,
        &[
            b"U", b"1", b"-", b"N", b"4", b"3", b"2", b"1", b"N", b"V", b"X", b"U", b"C", b"+",
            b"n", b"u", b"c",
        ],
    );
    replay(
        code,
        &[
            b"n", b"3", b"cc", b"#C", b"c ", b"", b"\0C", b"\xff", b"v", b"1", b"c", b"v", b"c",
            b"n", b"u",
        ],
    );
    let mut sweep: Vec<&[u8]> = vec![b"n"];
    for _ in 0..8 {
        sweep.extend([b"1".as_slice(), b"2", b"3", b"4", b"+"]);
    }
    sweep.extend([b"C".as_slice(), b"N", b"4", b"U", b"U", b"X"]);
    replay(code, &sweep);
    for fault in [
        Fault::Open,
        Fault::Input,
        Fault::Output,
        Fault::Read,
        Fault::ShortWrite,
    ] {
        execute(code, 0x4000, b"n\n", fault);
    }
    let eof = execute(code, 0x4000, b"n\n3\nc", Fault::None);
    assert!(eof.ends_with("A 00000000  B 40000000  VIEW B  ROW 1\n> "));
    println!("PASS: two load addresses, all cells, A/B, undo, cancel, commit and I/O errors");
}
