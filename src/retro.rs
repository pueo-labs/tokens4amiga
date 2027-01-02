//! Std-only libretro host for running the finished disk in a full Amiga emulator.
//! One core per process: libretro keeps its state in globals, and so does this.
use std::ffi::{CStr, CString, c_char, c_void};
use std::path::{Path, PathBuf};

unsafe extern "C" {
    fn dlopen(file: *const c_char, flags: i32) -> *mut c_void;
    fn dlsym(handle: *mut c_void, name: *const c_char) -> *mut c_void;
    fn dlerror() -> *const c_char;
}

#[repr(C)]
struct Game {
    path: *const c_char,
    data: *const c_void,
    size: usize,
    meta: *const c_char,
}
#[repr(C)]
struct Variable {
    key: *const c_char,
    value: *const c_char,
}
type KeyEvent = extern "C" fn(bool, u32, u32, u16);

/// The core's own drive door, in the order libretro lists it.
#[repr(C)]
#[derive(Clone, Copy)]
struct Door {
    set_ejected: extern "C" fn(bool) -> bool,
    ejected: extern "C" fn() -> bool,
    index: extern "C" fn() -> u32,
    set_index: extern "C" fn(u32) -> bool,
    count: extern "C" fn() -> u32,
    replace: extern "C" fn(u32, *const Game) -> bool,
    add: extern "C" fn() -> bool,
}

/// Packed RGB picture as the core produced it.
#[derive(Clone, Default)]
pub struct Frame {
    pub width: usize,
    pub height: usize,
    pub rgb: Vec<u8>,
}

impl Frame {
    pub fn save_ppm(&self, path: &Path) -> std::io::Result<()> {
        let mut out = format!("P6\n{} {}\n255\n", self.width, self.height).into_bytes();
        out.extend(&self.rgb);
        std::fs::write(path, out)
    }
    pub fn pixel(&self, x: usize, y: usize) -> [u8; 3] {
        let at = (y * self.width + x) * 3;
        [self.rgb[at], self.rgb[at + 1], self.rgb[at + 2]]
    }
}

#[derive(Default)]
struct State {
    format: u32,
    raw: Vec<u8>,
    width: usize,
    height: usize,
    pitch: usize,
    audio: Vec<i16>,
    options: Vec<(CString, CString)>,
    offered: Vec<(String, String)>,
    wanted: Vec<(String, String)>,
    directory: CString,
    key_event: Option<KeyEvent>,
    door: Option<Door>,
    keys: Vec<u32>,
    mouse: (i32, i32),
    buttons: [bool; 2],
}

static mut STATE: Option<State> = None;
fn state() -> &'static mut State {
    let whole = &raw mut STATE;
    unsafe { (*whole).get_or_insert_with(State::default) }
}

extern "C" fn log(level: u32, text: *const c_char) {
    if level >= 3 && !text.is_null() && std::env::var_os("RETRO_LOG").is_some() {
        unsafe { eprint!("core: {}", CStr::from_ptr(text).to_string_lossy()) }
    }
}

extern "C" fn environment(command: u32, data: *mut c_void) -> bool {
    let s = state();
    unsafe {
        match command & 0xffff {
            10 => s.format = *(data as *const u32),
            9 | 30 | 31 => *(data as *mut *const c_char) = s.directory.as_ptr(),
            3 => *(data as *mut bool) = true,
            13 => s.door = Some(*(data as *const Door)),
            12 => s.key_event = Some(*(data as *const KeyEvent)),
            27 => *(data as *mut extern "C" fn(u32, *const c_char)) = log,
            16 => {
                let mut entry = data as *const Variable;
                while !(*entry).key.is_null() {
                    let key = CStr::from_ptr((*entry).key).to_string_lossy().into_owned();
                    let text = CStr::from_ptr((*entry).value)
                        .to_string_lossy()
                        .into_owned();
                    let choices = text.split_once("; ").map_or("", |x| x.1).to_owned();
                    let wanted = s.wanted.iter().find(|w| w.0 == key).map(|w| w.1.clone());
                    let value = wanted
                        .unwrap_or_else(|| choices.split('|').next().unwrap_or("").to_owned());
                    s.options.push((
                        CString::new(key.clone()).unwrap(),
                        CString::new(value).unwrap(),
                    ));
                    s.offered.push((key, choices));
                    entry = entry.add(1);
                }
            }
            15 => {
                let v = &mut *(data as *mut Variable);
                v.value = std::ptr::null();
                if v.key.is_null() {
                    return false;
                }
                let key = CStr::from_ptr(v.key);
                match s.options.iter().rev().find(|o| o.0.as_c_str() == key) {
                    Some(o) => v.value = o.1.as_ptr(),
                    None => return false,
                }
            }
            17 => *(data as *mut bool) = false,
            _ => return false,
        }
    }
    true
}

extern "C" fn video(data: *const c_void, width: u32, height: u32, pitch: usize) {
    if data.is_null() || data as usize == usize::MAX {
        return;
    }
    let s = state();
    (s.width, s.height, s.pitch) = (width as usize, height as usize, pitch);
    s.raw.clear();
    let bytes = unsafe { std::slice::from_raw_parts(data as *const u8, pitch * s.height) };
    s.raw.extend_from_slice(bytes);
}

/// The last picture as packed RGB, worked out only when somebody looks.
fn decode(s: &State) -> Frame {
    let mut rgb = Vec::with_capacity(s.width * s.height * 3);
    for row in s.raw.chunks_exact(s.pitch.max(1)) {
        if s.format == 1 {
            for p in row.as_chunks::<4>().0.iter().take(s.width) {
                rgb.extend([p[2], p[1], p[0]]);
            }
        } else {
            for p in row.as_chunks::<2>().0.iter().take(s.width) {
                let v = u16::from_le_bytes(*p);
                let (r, g, b) = if s.format == 2 {
                    (v >> 11, (v >> 6) & 31, v & 31)
                } else {
                    ((v >> 10) & 31, (v >> 5) & 31, v & 31)
                };
                rgb.extend([(r << 3) as u8, (g << 3) as u8, (b << 3) as u8]);
            }
        }
    }
    Frame {
        width: s.width,
        height: s.height,
        rgb,
    }
}
extern "C" fn sample(left: i16, right: i16) {
    state().audio.extend([left, right]);
}
extern "C" fn batch(data: *const i16, frames: usize) -> usize {
    state()
        .audio
        .extend(unsafe { std::slice::from_raw_parts(data, frames * 2) });
    frames
}
extern "C" fn poll() {}
extern "C" fn input(port: u32, device: u32, _index: u32, id: u32) -> i16 {
    let s = state();
    match (port, device & 0xff) {
        (0, 2) => match id {
            0 => std::mem::take(&mut s.mouse.0) as i16,
            1 => std::mem::take(&mut s.mouse.1) as i16,
            2 => s.buttons[0] as i16,
            3 => s.buttons[1] as i16,
            _ => 0,
        },
        (0, 3) => s.keys.contains(&id) as i16,
        _ => 0,
    }
}

/// Keyboard codes libretro defines for keys that are not plain ASCII.
pub mod key {
    pub const BACKSPACE: u32 = 8;
    pub const TAB: u32 = 9;
    pub const RETURN: u32 = 13;
    pub const ESCAPE: u32 = 27;
    pub const SPACE: u32 = 32;
    pub const DELETE: u32 = 127;
    pub const UP: u32 = 273;
    pub const DOWN: u32 = 274;
    pub const RIGHT: u32 = 275;
    pub const LEFT: u32 = 276;
    pub const F1: u32 = 282;
    pub const HELP: u32 = 315;
    pub const LSHIFT: u32 = 304;
    pub const LCTRL: u32 = 306;
}

#[derive(Debug)]
pub enum LoadError {
    /// The emulator is not installed. Checks must say "skipped".
    Missing(String),
    Failed(String),
}

pub struct Machine {
    run: extern "C" fn(),
    memory: extern "C" fn(u32) -> *mut u8,
    memory_size: extern "C" fn(u32) -> usize,
    state_size: extern "C" fn() -> usize,
    store: extern "C" fn(*mut c_void, usize) -> bool,
    recall: extern "C" fn(*const c_void, usize) -> bool,
    pub sample_rate: f64,
    pub frames: u64,
    pub directory: PathBuf,
}

pub const PUAE: &str = "/usr/lib/libretro/puae_libretro.so";

/// Options for an unexpanded PAL A500: OCS, 68000, 512 KiB Chip RAM, no Kickstart supplied.
pub const STOCK_A500: &[(&str, &str)] = &[
    ("puae_model", "A500OG"),
    ("puae_model_fd", "A500OG"),
    ("puae_kickstart", "aros"),
    ("puae_chipmem_size", "1"),
    ("puae_bogomem_size", "2"),
    ("puae_video_standard", "PAL"),
    ("puae_video_allow_hz_change", "disabled"),
    ("puae_video_resolution", "hires"),
    ("puae_video_vresolution", "single"),
    ("puae_crop", "disabled"),
    ("puae_cpu_compatibility", "exact"),
    ("puae_cpu_throttle", "0.0"),
    ("puae_immediate_blits", "disabled"),
    ("puae_floppy_speed", "100"),
    ("puae_floppy_sound", "100"),
    ("puae_floppy_write_protection", "disabled"),
    ("puae_floppy_write_redirect", "disabled"),
    ("puae_gfx_colors", "24bit"),
    ("puae_sound_stereo_separation", "100%"),
    ("puae_statusbar", "bottom"),
    ("puae_physicalmouse", "enabled"),
    ("puae_physical_keyboard_pass_through", "enabled"),
];

/// Changes that turn the profile above into the strict one: 512 KiB in all, no trapdoor memory,
/// started by the bench ROM because this core's AROS ROM does not finish starting in that space.
pub const BENCH_512K: &[(&str, &str)] = &[("puae_kickstart", "auto"), ("puae_bogomem_size", "0")];

impl Machine {
    /// `rom` is copied into a private system folder under the name this core looks for.
    pub fn boot(
        core: &str,
        disk: &Path,
        options: &[(&str, &str)],
        rom: Option<&Path>,
    ) -> Result<Self, LoadError> {
        if !Path::new(core).exists() {
            return Err(LoadError::Missing(format!("no emulator core at {core}")));
        }
        let directory = disk.with_extension("system");
        std::fs::create_dir_all(&directory).map_err(|e| LoadError::Failed(e.to_string()))?;
        if let Some(rom) = rom {
            for name in ["kick33180.A500", "kick34005.A500"] {
                std::fs::copy(rom, directory.join(name))
                    .map_err(|e| LoadError::Failed(e.to_string()))?;
            }
        }
        let s = state();
        *s = State {
            wanted: options
                .iter()
                .map(|(k, v)| ((*k).into(), (*v).into()))
                .collect(),
            directory: CString::new(directory.to_str().unwrap()).unwrap(),
            format: s.format, // a second boot in one process does not tell it again
            ..State::default()
        };
        unsafe {
            // This core uses libm without naming it, so make those symbols global first.
            const NOW_GLOBAL: i32 = 0x102;
            dlopen(c"libm.so.6".as_ptr(), NOW_GLOBAL);
            let path = CString::new(core).unwrap();
            let handle = dlopen(path.as_ptr(), 2);
            if handle.is_null() {
                let why = CStr::from_ptr(dlerror()).to_string_lossy().into_owned();
                return Err(LoadError::Failed(why));
            }
            macro_rules! symbol {
                ($name:literal, $kind:ty) => {{
                    let p = dlsym(handle, $name.as_ptr());
                    if p.is_null() {
                        return Err(LoadError::Failed(format!("missing {:?}", $name)));
                    }
                    std::mem::transmute::<*mut c_void, $kind>(p)
                }};
            }
            symbol!(
                c"retro_set_environment",
                extern "C" fn(extern "C" fn(u32, *mut c_void) -> bool)
            )(environment);
            symbol!(c"retro_init", extern "C" fn())();
            symbol!(
                c"retro_set_video_refresh",
                extern "C" fn(extern "C" fn(*const c_void, u32, u32, usize))
            )(video);
            symbol!(
                c"retro_set_audio_sample",
                extern "C" fn(extern "C" fn(i16, i16))
            )(sample);
            symbol!(
                c"retro_set_audio_sample_batch",
                extern "C" fn(extern "C" fn(*const i16, usize) -> usize)
            )(batch);
            symbol!(c"retro_set_input_poll", extern "C" fn(extern "C" fn()))(poll);
            symbol!(
                c"retro_set_input_state",
                extern "C" fn(extern "C" fn(u32, u32, u32, u32) -> i16)
            )(input);
            let file = CString::new(disk.to_str().unwrap()).unwrap();
            let data = std::fs::read(disk).map_err(|e| LoadError::Failed(e.to_string()))?;
            let game = Game {
                path: file.as_ptr(),
                data: data.as_ptr() as _,
                size: data.len(),
                meta: std::ptr::null(),
            };
            if !symbol!(c"retro_load_game", extern "C" fn(*const Game) -> bool)(&game) {
                return Err(LoadError::Failed("core refused the disk".into()));
            }
            let mut av = [0u64; 16];
            symbol!(c"retro_get_system_av_info", extern "C" fn(*mut c_void))(av.as_mut_ptr() as _);
            symbol!(c"retro_set_controller_port_device", extern "C" fn(u32, u32))(0, 1);
            Ok(Self {
                run: symbol!(c"retro_run", extern "C" fn()),
                memory: symbol!(c"retro_get_memory_data", extern "C" fn(u32) -> *mut u8),
                memory_size: symbol!(c"retro_get_memory_size", extern "C" fn(u32) -> usize),
                state_size: symbol!(c"retro_serialize_size", extern "C" fn() -> usize),
                store: symbol!(
                    c"retro_serialize",
                    extern "C" fn(*mut c_void, usize) -> bool
                ),
                recall: symbol!(
                    c"retro_unserialize",
                    extern "C" fn(*const c_void, usize) -> bool
                ),
                sample_rate: f64::from_bits(av[4]),
                frames: 0,
                directory,
            })
        }
    }
    pub fn offered_options(&self) -> &[(String, String)] {
        &state().offered
    }
    pub fn run(&mut self, frames: u64) {
        for _ in 0..frames {
            (self.run)();
            self.frames += 1;
        }
    }
    pub fn key(&mut self, code: u32, down: bool) {
        let s = state();
        s.keys.retain(|&k| k != code);
        if down {
            s.keys.push(code);
        }
        if let Some(event) = s.key_event {
            event(down, code, 0, 0);
        }
    }
    /// Press and release like a person: a few frames down, a few frames up.
    pub fn tap(&mut self, code: u32) {
        self.key(code, true);
        self.run(4);
        self.key(code, false);
        self.run(4);
    }
    pub fn chord(&mut self, modifier: u32, code: u32) {
        self.key(modifier, true);
        self.run(3);
        self.tap(code);
        self.key(modifier, false);
        self.run(3);
    }
    pub fn mouse(&mut self, dx: i32, dy: i32) {
        let s = state();
        s.mouse.0 += dx;
        s.mouse.1 += dy;
    }
    pub fn button(&mut self, which: usize, down: bool) {
        state().buttons[which] = down;
    }
    /// Take the floppy out of DF0. False when the core has no door to open.
    pub fn eject(&mut self) -> bool {
        state().door.is_some_and(|d| (d.set_ejected)(true))
    }
    /// Put another disk image into an open DF0.
    pub fn insert(&mut self, disk: &Path) -> bool {
        let Some(door) = state().door else {
            return false;
        };
        let file = CString::new(disk.to_str().unwrap()).unwrap();
        let game = Game {
            path: file.as_ptr(),
            data: std::ptr::null(),
            size: 0,
            meta: std::ptr::null(),
        };
        (door.replace)(0, &game) && (door.set_index)(0) && (door.set_ejected)(false)
    }
    pub fn frame(&self) -> Frame {
        decode(state())
    }
    /// The whole machine as bytes, to skip a boot while working. None if the core cannot.
    pub fn freeze(&self) -> Option<Vec<u8>> {
        let mut data = vec![0u8; (self.state_size)()];
        (self.store)(data.as_mut_ptr() as _, data.len()).then_some(data)
    }
    /// Go on from bytes that `freeze` gave. The machine must have run at least one frame.
    pub fn thaw(&mut self, data: &[u8]) -> bool {
        (self.recall)(data.as_ptr() as _, data.len())
    }
    pub fn take_audio(&mut self) -> Vec<i16> {
        std::mem::take(&mut state().audio)
    }
    /// The machine's Chip RAM, big-endian as the 68000 sees it. Empty if the core hides it.
    pub fn ram(&self) -> &[u8] {
        let (data, size) = ((self.memory)(2), (self.memory_size)(2));
        if data.is_null() {
            return &[];
        }
        unsafe { std::slice::from_raw_parts(data, size) }
    }
    /// Change memory behind the program's back. For fault injection only.
    pub fn poke(&mut self, at: usize, bytes: &[u8]) {
        let (data, size) = ((self.memory)(2), (self.memory_size)(2));
        assert!(!data.is_null() && at + bytes.len() <= size);
        unsafe {
            std::slice::from_raw_parts_mut(data, size)[at..at + bytes.len()].copy_from_slice(bytes)
        }
    }
}

/// Sixteen-bit stereo WAV file.
pub fn wav(samples: &[i16], rate: u32) -> Vec<u8> {
    let bytes = (samples.len() * 2) as u32;
    let mut out = b"RIFF".to_vec();
    out.extend((36 + bytes).to_le_bytes());
    out.extend(b"WAVEfmt ");
    out.extend(16u32.to_le_bytes());
    out.extend([1, 0, 2, 0]);
    out.extend(rate.to_le_bytes());
    out.extend((rate * 4).to_le_bytes());
    out.extend([4, 0, 16, 0]);
    out.extend(b"data");
    out.extend(bytes.to_le_bytes());
    out.extend(samples.iter().flat_map(|s| s.to_le_bytes()));
    out
}
