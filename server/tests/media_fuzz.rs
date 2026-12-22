use sauvbusard_server::media::jpeg::{Role, sanitize};
use sauvbusard_server::media::mp4::process;
use std::alloc::{GlobalAlloc, Layout, System};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::{Duration, Instant};

struct Counting;

static LIVE: AtomicUsize = AtomicUsize::new(0);
static PEAK: AtomicUsize = AtomicUsize::new(0);

unsafe impl GlobalAlloc for Counting {
    unsafe fn alloc(&self, layout: Layout) -> *mut u8 {
        let p = unsafe { System.alloc(layout) };
        if !p.is_null() {
            let now = LIVE.fetch_add(layout.size(), Ordering::Relaxed) + layout.size();
            PEAK.fetch_max(now, Ordering::Relaxed);
        }
        p
    }

    unsafe fn dealloc(&self, ptr: *mut u8, layout: Layout) {
        unsafe { System.dealloc(ptr, layout) };
        LIVE.fetch_sub(layout.size(), Ordering::Relaxed);
    }
}

#[global_allocator]
static ALLOC: Counting = Counting;

const MEMORY_BOUND: usize = 64 * 1024 * 1024;
const TIME_BOUND: Duration = Duration::from_secs(2);

struct Rng(u64);

impl Rng {
    fn next(&mut self) -> u64 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        self.0
    }

    fn below(&mut self, n: usize) -> usize {
        (self.next() % n.max(1) as u64) as usize
    }
}

const INTERESTING: [u32; 10] = [
    0,
    1,
    7,
    8,
    9,
    0x7FFF_FFFF,
    0x8000_0000,
    0xFFFF_FFF8,
    0xFFFF_FFFF,
    0x0010_0000,
];

fn mutate(rng: &mut Rng, seed: &[u8]) -> Vec<u8> {
    let mut d = seed.to_vec();
    for _ in 0..1 + rng.below(4) {
        if d.is_empty() {
            break;
        }
        let at = rng.below(d.len());
        match rng.below(7) {
            0 => d[at] ^= 1 << rng.below(8),
            1 => d[at] = [0x00, 0xFF, 0x7F, 0x80, 0xD8, 0xD9, 0xE1][rng.below(7)],
            2 => d.truncate(at),
            3 => {
                let v = INTERESTING[rng.below(INTERESTING.len())].to_be_bytes();
                let end = (at + 4).min(d.len());
                d[at..end].copy_from_slice(&v[..end - at]);
            }
            4 => {
                let len = rng.below(64).min(d.len() - at);
                let chunk = d[at..at + len].to_vec();
                let to = rng.below(d.len());
                d.splice(to..to, chunk);
            }
            5 => {
                let len = rng.below(64).min(d.len() - at);
                d.drain(at..at + len);
            }
            _ => {
                let bytes: Vec<u8> = (0..rng.below(16)).map(|_| rng.next() as u8).collect();
                d.splice(at..at, bytes);
            }
        }
    }
    d
}

fn measured<T>(f: impl FnOnce() -> T) -> (T, usize, Duration) {
    let base = LIVE.load(Ordering::Relaxed);
    PEAK.store(base, Ordering::Relaxed);
    let t = Instant::now();
    let out = f();
    let took = t.elapsed();
    (out, PEAK.load(Ordering::Relaxed).saturating_sub(base), took)
}

fn jpeg_segments(d: &[u8]) -> Vec<u8> {
    let mut out = Vec::new();
    let mut i = 2;
    while i + 4 <= d.len() && d[i] == 0xFF {
        let marker = d[i + 1];
        if marker == 0xD9 {
            break;
        }
        out.push(marker);
        if marker == 0xDA {
            break;
        }
        let len = u16::from_be_bytes([d[i + 2], d[i + 3]]) as usize;
        i += 2 + len;
    }
    out
}

fn mp4_kinds(d: &[u8], from: usize, to: usize, out: &mut Vec<[u8; 4]>) {
    let mut at = from;
    while at + 8 <= to {
        let size = u32::from_be_bytes(d[at..at + 4].try_into().unwrap()) as usize;
        let kind: [u8; 4] = d[at + 4..at + 8].try_into().unwrap();
        out.push(kind);
        if size < 8 || at + size > to {
            return;
        }
        if [b"moov", b"trak", b"mdia", b"minf", b"stbl"].contains(&&kind) {
            mp4_kinds(d, at + 8, at + size, out);
        }
        at += size;
    }
}

fn check_jpeg_output(out: &[u8]) {
    let segs = jpeg_segments(out);
    assert_eq!(segs.first(), Some(&0xE0), "JFIF first");
    for m in &segs[1..] {
        assert!(
            !(0xE0..=0xEF).contains(m) && *m != 0xFE,
            "metadata segment {m:#x} kept"
        );
    }
}

fn check_mp4_output(out: &[u8]) {
    let mut kinds = Vec::new();
    mp4_kinds(out, 0, out.len(), &mut kinds);
    for k in &kinds {
        assert!(
            ![b"udta", b"meta", b"uuid", b"free", b"skip", b"edts"].contains(&k),
            "metadata box {} kept",
            String::from_utf8_lossy(k)
        );
    }
}

fn fixture(name: &str) -> Vec<u8> {
    std::fs::read(format!(
        "{}/tests/fixtures/media/{name}",
        env!("CARGO_MANIFEST_DIR")
    ))
    .expect("fixture")
}

fn iterations() -> usize {
    std::env::var("MEDIA_FUZZ_ITERATIONS")
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(2000)
}

fn nested_stbl_bomb(clip: &[u8], depth: usize) -> Vec<u8> {
    let be = |d: &[u8], at: usize| u32::from_be_bytes(d[at..at + 4].try_into().unwrap());
    let mut path = Vec::new();
    let mut at = 0;
    let mut end = clip.len();
    for want in [b"moov", b"trak", b"mdia", b"minf", b"stbl"] {
        loop {
            let size = be(clip, at) as usize;
            if &clip[at + 4..at + 8] == want {
                path.push(at);
                end = at + size;
                at += 8;
                break;
            }
            at += size;
            assert!(at < end, "box path");
        }
    }
    let delta = 8 * depth;
    let mut chain = Vec::with_capacity(delta);
    for k in 0..depth {
        chain.extend_from_slice(&((delta - 8 * k) as u32).to_be_bytes());
        chain.extend_from_slice(b"stbl");
    }
    let mut out = clip[..end].to_vec();
    out.extend_from_slice(&chain);
    out.extend_from_slice(&clip[end..]);
    for p in path {
        let size = be(&out, p) + delta as u32;
        out[p..p + 4].copy_from_slice(&size.to_be_bytes());
    }
    let mut i = 0;
    while i + 8 < out.len() {
        if &out[i + 4..i + 8] == b"stco" {
            let n = be(&out, i + 12) as usize;
            for e in 0..n {
                let at = i + 16 + 4 * e;
                let v = be(&out, at) + delta as u32;
                out[at..at + 4].copy_from_slice(&v.to_be_bytes());
            }
            break;
        }
        i += 1;
    }
    out
}

#[test]
fn media_parsers_survive_mutations_with_bounded_time_and_memory() {
    let mut rng = Rng(0x5EED_B05A_4D00_0001);
    let n = iterations();
    for (name, role) in [
        ("photo_baseline_420.jpg", Role::Image),
        ("photo_progressive_444.jpg", Role::Image),
        ("thumb_baseline_420.jpg", Role::Thumb),
        ("thumb_progressive_444.jpg", Role::Thumb),
    ] {
        let seed = fixture(name);
        let clean = sanitize(&seed, role).expect("fixture is valid");
        check_jpeg_output(&clean.bytes);
        let mut accepted = 0;
        for _ in 0..n / 4 {
            let input = mutate(&mut rng, &seed);
            let (res, peak, took) = measured(|| sanitize(&input, role));
            assert!(peak < MEMORY_BOUND, "{name}: {peak} bytes");
            assert!(took < TIME_BOUND, "{name}: {took:?}");
            if let Ok(out) = res {
                accepted += 1;
                assert!(out.bytes.len() <= input.len() + 32);
                check_jpeg_output(&out.bytes);
            }
        }
        assert!(
            accepted > 0,
            "{name}: no mutant accepted, the loop tests nothing"
        );
    }
    let seed = fixture("clip_h264.mp4");
    let clean = process(&seed).expect("fixture is valid");
    check_mp4_output(&clean.bytes);
    let mut accepted = 0;
    for _ in 0..n {
        let input = mutate(&mut rng, &seed);
        let (res, peak, took) = measured(|| process(&input));
        assert!(peak < MEMORY_BOUND, "mp4: {peak} bytes");
        assert!(took < TIME_BOUND, "mp4: {took:?}");
        if let Ok(out) = res {
            accepted += 1;
            assert!(out.bytes.len() <= input.len() + 64);
            check_mp4_output(&out.bytes);
        }
    }
    assert!(
        accepted > 0,
        "mp4: no mutant accepted, the loop tests nothing"
    );
}

#[test]
fn deeply_nested_mp4_boxes_are_rejected_without_recursing() {
    let clip = fixture("clip_h264.mp4");
    let bomb = nested_stbl_bomb(&clip, 200_000);
    let handle = std::thread::Builder::new()
        .stack_size(256 * 1024)
        .spawn(move || process(&bomb).map(|_| ()).map_err(|e| e.code))
        .expect("thread");
    assert_eq!(
        handle.join().expect("no stack overflow"),
        Err("media_unsupported_format")
    );
}
