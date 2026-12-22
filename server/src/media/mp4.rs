use super::*;

#[derive(Debug, Clone, PartialEq)]
pub struct Info {
    pub width: u32,
    pub height: u32,
    pub rotation: u16,
    pub duration_ms: u64,
    pub frame_rate: f64,
    pub codec: String,
}

pub struct Rewritten {
    pub bytes: Vec<u8>,
    pub info: Info,
}

#[derive(Clone, Copy)]
struct Bx {
    kind: [u8; 4],
    start: usize,
    payload: usize,
    end: usize,
}

const DROPPED: [&[u8; 4]; 6] = [b"udta", b"meta", b"uuid", b"edts", b"free", b"skip"];
const CONTAINERS: [&[u8; 4]; 4] = [b"trak", b"mdia", b"minf", b"stbl"];

const MAX_SAMPLES: u64 = 2_000_000;

fn nested_in(kind: &[u8; 4]) -> Option<&'static [u8; 4]> {
    match kind {
        b"trak" => Some(b"moov"),
        b"mdia" => Some(b"trak"),
        b"minf" => Some(b"mdia"),
        b"stbl" => Some(b"minf"),
        _ => None,
    }
}

fn bad(detail: &str) -> MediaError {
    MediaError::unsupported(detail)
}

fn codec_err(detail: &str) -> MediaError {
    MediaError::unprocessable("video_codec_unsupported", detail)
}

fn be16(d: &[u8], at: usize) -> Result<u16, MediaError> {
    d.get(at..at + 2)
        .map(|b| u16::from_be_bytes([b[0], b[1]]))
        .ok_or_else(|| bad("truncated box"))
}

fn be32(d: &[u8], at: usize) -> Result<u32, MediaError> {
    d.get(at..at + 4)
        .map(|b| u32::from_be_bytes([b[0], b[1], b[2], b[3]]))
        .ok_or_else(|| bad("truncated box"))
}

fn be64(d: &[u8], at: usize) -> Result<u64, MediaError> {
    d.get(at..at + 8)
        .map(|b| u64::from_be_bytes(b.try_into().unwrap_or_default()))
        .ok_or_else(|| bad("truncated box"))
}

fn boxes(d: &[u8], from: usize, to: usize) -> Result<Vec<Bx>, MediaError> {
    let mut out = Vec::new();
    let mut at = from;
    while at < to {
        if to - at < 8 {
            return Err(bad("truncated box header"));
        }
        let size = u64::from(be32(d, at)?);
        let kind: [u8; 4] = d[at + 4..at + 8].try_into().unwrap_or_default();
        let (header, size) = match size {
            0 => (8, (to - at) as u64),
            1 => (16, be64(d, at + 8)?),
            s => (8, s),
        };
        if size < header as u64 || size > (to - at) as u64 {
            return Err(bad("box size out of range"));
        }
        let end = at + size as usize;
        out.push(Bx {
            kind,
            start: at,
            payload: at + header,
            end,
        });
        at = end;
    }
    Ok(out)
}

fn child<'a>(list: &'a [Bx], kind: &[u8; 4]) -> Option<&'a Bx> {
    list.iter().find(|b| &b.kind == kind)
}

struct Reader<'a> {
    d: &'a [u8],
    at: usize,
}

impl Reader<'_> {
    fn bit(&mut self) -> Result<u32, MediaError> {
        let byte = *self
            .d
            .get(self.at / 8)
            .ok_or_else(|| codec_err("short SPS"))?;
        let bit = (byte >> (7 - self.at % 8)) & 1;
        self.at += 1;
        Ok(u32::from(bit))
    }

    fn ue(&mut self) -> Result<u32, MediaError> {
        let mut zeros = 0;
        while self.bit()? == 0 {
            zeros += 1;
            if zeros > 31 {
                return Err(codec_err("malformed SPS"));
            }
        }
        let mut v = 0u32;
        for _ in 0..zeros {
            v = (v << 1) | self.bit()?;
        }
        Ok((1u32 << zeros) - 1 + v)
    }
}

fn unescape(sps: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(sps.len());
    let mut zeros = 0;
    for &b in sps {
        if zeros >= 2 && b == 3 {
            zeros = 0;
            continue;
        }
        zeros = if b == 0 { zeros + 1 } else { 0 };
        out.push(b);
    }
    out
}

fn check_sps(sps: &[u8]) -> Result<(), MediaError> {
    if sps.len() < 5 || sps[0] & 0x1F != 7 {
        return Err(codec_err("malformed SPS"));
    }
    let rbsp = unescape(&sps[1..]);
    let profile = rbsp[0];
    if matches!(
        profile,
        100 | 110 | 122 | 244 | 44 | 83 | 86 | 118 | 128 | 138 | 139 | 134 | 135
    ) {
        let mut r = Reader { d: &rbsp, at: 24 };
        r.ue()?;
        let chroma = r.ue()?;
        if chroma == 3 {
            r.bit()?;
        }
        let luma = r.ue()?;
        let chroma_depth = r.ue()?;
        if chroma != 1 || luma != 0 || chroma_depth != 0 {
            return Err(codec_err("only 8-bit 4:2:0 H.264 is accepted"));
        }
    }
    Ok(())
}

struct Track {
    coded_w: u32,
    coded_h: u32,
    rotation: u16,
    timescale: u32,
    duration: u64,
    samples: u64,
    sample_bytes: u64,
    codec: String,
}

fn rotation_of(d: &[u8], tkhd: &Bx) -> Result<u16, MediaError> {
    let version = *d.get(tkhd.payload).ok_or_else(|| bad("truncated tkhd"))?;
    let at = tkhd.payload
        + if version == 1 {
            4 + 8 + 8 + 4 + 4 + 8
        } else {
            4 + 4 + 4 + 4 + 4 + 4
        };
    let at = at + 8 + 2 + 2 + 2 + 2;
    let mut m = [0i32; 9];
    for (i, v) in m.iter_mut().enumerate() {
        *v = be32(d, at + 4 * i)? as i32;
    }
    const ONE: i32 = 0x10000;
    let linear = [m[0], m[1], m[3], m[4]];
    let rotation = match linear {
        [ONE, 0, 0, ONE] => 0,
        [0, ONE, x, 0] if x == -ONE => 90,
        [x, 0, 0, y] if x == -ONE && y == -ONE => 180,
        [0, x, ONE, 0] if x == -ONE => 270,
        _ => return Err(bad("unsupported track transformation")),
    };
    if m[2] != 0 || m[5] != 0 || m[8] != 0x4000_0000 {
        return Err(bad("unsupported track transformation"));
    }
    Ok(rotation)
}

fn sample_table(d: &[u8], stbl: &Bx, mdats: &[Bx]) -> Result<(u64, u64, Bx), MediaError> {
    let kids = boxes(d, stbl.payload, stbl.end)?;
    let stsz = child(&kids, b"stsz").ok_or_else(|| bad("no sample sizes"))?;
    let stsc = child(&kids, b"stsc").ok_or_else(|| bad("no sample-to-chunk table"))?;
    let stsd = child(&kids, b"stsd").ok_or_else(|| bad("no sample description"))?;
    let fixed = be32(d, stsz.payload + 4)?;
    let count = u64::from(be32(d, stsz.payload + 8)?);
    if count > MAX_SAMPLES {
        return Err(bad("sample count out of range"));
    }
    let sizes: Vec<u64> = if fixed == 0 {
        if (stsz.end - stsz.payload) as u64 != 12 + 4 * count {
            return Err(bad("sample size table length"));
        }
        (0..count as usize)
            .map(|i| be32(d, stsz.payload + 12 + 4 * i).map(u64::from))
            .collect::<Result<_, _>>()?
    } else if count <= d.len() as u64 / u64::from(fixed) {
        vec![u64::from(fixed); count as usize]
    } else {
        return Err(bad("sample count out of range"));
    };
    let total: u64 = sizes.iter().sum();

    let n = be32(d, stsc.payload + 4)? as usize;
    if (stsc.end - stsc.payload) as u64 != 8 + 12 * n as u64 || n == 0 {
        return Err(bad("sample-to-chunk table length"));
    }
    let runs: Vec<(u32, u32)> = (0..n)
        .map(|i| {
            let at = stsc.payload + 8 + 12 * i;
            Ok((be32(d, at)?, be32(d, at + 4)?))
        })
        .collect::<Result<_, MediaError>>()?;
    let offsets: Vec<u64> = if let Some(b) = child(&kids, b"stco") {
        let c = be32(d, b.payload + 4)? as usize;
        if (b.end - b.payload) as u64 != 8 + 4 * c as u64 {
            return Err(bad("chunk offset table length"));
        }
        (0..c)
            .map(|i| be32(d, b.payload + 8 + 4 * i).map(u64::from))
            .collect::<Result<_, _>>()?
    } else if let Some(b) = child(&kids, b"co64") {
        let c = be32(d, b.payload + 4)? as usize;
        if (b.end - b.payload) as u64 != 8 + 8 * c as u64 {
            return Err(bad("chunk offset table length"));
        }
        (0..c)
            .map(|i| be64(d, b.payload + 8 + 8 * i))
            .collect::<Result<_, _>>()?
    } else {
        return Err(bad("no chunk offsets"));
    };
    if runs[0].0 != 1 || runs.windows(2).any(|w| w[0].0 >= w[1].0) {
        return Err(bad("sample-to-chunk table order"));
    }
    let mut next_sample = 0usize;
    let mut run = 0usize;
    for (k, off) in offsets.iter().enumerate() {
        let chunk = (k + 1) as u32;
        while run + 1 < runs.len() && runs[run + 1].0 <= chunk {
            run += 1;
        }
        let per = runs[run].1 as usize;
        let upto = next_sample
            .checked_add(per)
            .filter(|u| *u <= sizes.len())
            .ok_or_else(|| bad("sample table overruns"))?;
        let len: u64 = sizes[next_sample..upto].iter().sum();
        next_sample = upto;
        let inside = mdats
            .iter()
            .any(|m| *off >= m.payload as u64 && off.saturating_add(len) <= m.end as u64);
        if !inside {
            return Err(bad("sample data outside of mdat"));
        }
    }
    if next_sample != sizes.len() {
        return Err(bad("samples not covered by chunks"));
    }
    Ok((count, total, *stsd))
}

fn codec_of(d: &[u8], stsd: &Bx) -> Result<(u32, u32, String), MediaError> {
    let entries = be32(d, stsd.payload + 4)?;
    let first = boxes(d, stsd.payload + 8, stsd.end)?;
    if entries != 1 || first.len() != 1 {
        return Err(codec_err("a single sample description is expected"));
    }
    let e = first[0];
    if &e.kind != b"avc1" {
        return Err(codec_err("only H.264 (avc1) is accepted"));
    }
    let w = u32::from(be16(d, e.payload + 24)?);
    let h = u32::from(be16(d, e.payload + 26)?);
    let kids = boxes(d, e.payload + 78, e.end)?;
    let avcc = child(&kids, b"avcC").ok_or_else(|| codec_err("no avcC box"))?;
    let c = &d[avcc.payload..avcc.end];
    if c.len() < 8 || c[0] != 1 {
        return Err(codec_err("malformed avcC"));
    }
    let (profile, compat, level) = (c[1], c[2], c[3]);
    if !matches!(profile, 66 | 77 | 100) || level > 42 {
        return Err(codec_err("H.264 profile or level not accepted"));
    }
    if c[5] & 0x1F == 0 {
        return Err(codec_err("avcC without SPS"));
    }
    let len = usize::from(be16(c, 6)?);
    check_sps(
        c.get(8..8 + len)
            .ok_or_else(|| codec_err("truncated avcC"))?,
    )?;
    if let Some(colr) = child(&kids, b"colr") {
        let p = &d[colr.payload..colr.end];
        if p.starts_with(b"nclx") && matches!(be16(p, 6)?, 16 | 18) {
            return Err(codec_err("HDR video is not accepted"));
        }
    }
    Ok((w, h, format!("avc1.{profile:02x}{compat:02x}{level:02x}")))
}

fn read_track(d: &[u8], trak: &Bx, mdats: &[Bx]) -> Result<Track, MediaError> {
    let kids = boxes(d, trak.payload, trak.end)?;
    let tkhd = child(&kids, b"tkhd").ok_or_else(|| bad("no tkhd"))?;
    let mdia = child(&kids, b"mdia").ok_or_else(|| bad("no mdia"))?;
    let mk = boxes(d, mdia.payload, mdia.end)?;
    let mdhd = child(&mk, b"mdhd").ok_or_else(|| bad("no mdhd"))?;
    let minf = child(&mk, b"minf").ok_or_else(|| bad("no minf"))?;
    let stbl = child(&boxes(d, minf.payload, minf.end)?, b"stbl")
        .copied()
        .ok_or_else(|| bad("no stbl"))?;
    let rotation = rotation_of(d, tkhd)?;
    let (timescale, duration) = if d.get(mdhd.payload) == Some(&1) {
        (be32(d, mdhd.payload + 20)?, be64(d, mdhd.payload + 24)?)
    } else {
        (
            be32(d, mdhd.payload + 12)?,
            u64::from(be32(d, mdhd.payload + 16)?),
        )
    };
    if timescale == 0 {
        return Err(bad("zero timescale"));
    }
    let (samples, sample_bytes, stsd) = sample_table(d, &stbl, mdats)?;
    let (coded_w, coded_h, codec) = codec_of(d, &stsd)?;
    Ok(Track {
        coded_w,
        coded_h,
        rotation,
        timescale,
        duration,
        samples,
        sample_bytes,
        codec,
    })
}

fn handler(d: &[u8], trak: &Bx) -> Result<[u8; 4], MediaError> {
    let kids = boxes(d, trak.payload, trak.end)?;
    let mdia = child(&kids, b"mdia").ok_or_else(|| bad("no mdia"))?;
    let mk = boxes(d, mdia.payload, mdia.end)?;
    let hdlr = child(&mk, b"hdlr").ok_or_else(|| bad("no hdlr"))?;
    d.get(hdlr.payload + 8..hdlr.payload + 12)
        .map(|b| [b[0], b[1], b[2], b[3]])
        .ok_or_else(|| bad("truncated hdlr"))
}

struct Layout {
    info: Info,
    moov: Bx,
    mdats: Vec<Bx>,
}

fn analyze(d: &[u8]) -> Result<Layout, MediaError> {
    if d.len() as u64 > VIDEO_MAX_BYTES {
        return Err(MediaError::too_large("video file too large"));
    }
    let top = boxes(d, 0, d.len())?;
    let mut has_ftyp = false;
    let mut moovs = Vec::new();
    let mut mdats = Vec::new();
    for b in &top {
        match &b.kind {
            b"ftyp" => has_ftyp = true,
            b"moov" => moovs.push(*b),
            b"mdat" => mdats.push(*b),
            b"free" | b"skip" | b"uuid" | b"meta" | b"udta" => {}
            _ => return Err(bad("unsupported top-level box (fragmented MP4?)")),
        }
    }
    if !has_ftyp {
        return Err(bad("no ftyp box"));
    }
    if moovs.len() != 1 || mdats.is_empty() || mdats.len() > 16 {
        return Err(bad("one moov and at least one mdat are required"));
    }
    let moov = moovs[0];
    let kids = boxes(d, moov.payload, moov.end)?;
    if child(&kids, b"mvex").is_some() {
        return Err(bad("fragmented MP4 is not accepted"));
    }
    let traks: Vec<&Bx> = kids.iter().filter(|b| &b.kind == b"trak").collect();
    if traks.is_empty() {
        return Err(bad("no track"));
    }
    for t in &traks {
        if &handler(d, t)? != b"vide" {
            return Err(MediaError::unprocessable(
                "video_extra_tracks",
                "only a single video track is accepted",
            ));
        }
    }
    if traks.len() > 1 {
        return Err(MediaError::unprocessable(
            "video_extra_tracks",
            "only a single video track is accepted",
        ));
    }
    let t = read_track(d, traks[0], &mdats)?;
    let (long, short) = (t.coded_w.max(t.coded_h), t.coded_w.min(t.coded_h));
    if short == 0 || long > VIDEO_MAX_LONG_SIDE || short > VIDEO_MAX_SHORT_SIDE {
        return Err(MediaError::unprocessable(
            "media_dimensions_exceeded",
            format!("{}x{} is outside 1920x1080", t.coded_w, t.coded_h),
        ));
    }
    let duration_ms = t.duration.saturating_mul(1000) / u64::from(t.timescale);
    if duration_ms < VIDEO_MIN_DURATION_MS {
        return Err(MediaError::unprocessable(
            "video_too_short",
            "at least 1 s is required",
        ));
    }
    if duration_ms > VIDEO_MAX_DURATION_MS {
        return Err(MediaError::unprocessable(
            "video_too_long",
            "at most 30 s is accepted",
        ));
    }
    let seconds = t.duration as f64 / f64::from(t.timescale);
    let frame_rate = t.samples as f64 / seconds;
    if frame_rate > VIDEO_MAX_FPS {
        return Err(MediaError::unprocessable(
            "video_frame_rate_exceeded",
            "at most 30 frames per second are accepted",
        ));
    }
    if t.sample_bytes as f64 * 8.0 / seconds > VIDEO_MAX_BITRATE_BPS {
        return Err(MediaError::unprocessable(
            "video_bitrate_exceeded",
            "the average bitrate must not exceed 4 Mbit/s",
        ));
    }
    let swap = t.rotation == 90 || t.rotation == 270;
    Ok(Layout {
        info: Info {
            width: if swap { t.coded_h } else { t.coded_w },
            height: if swap { t.coded_w } else { t.coded_h },
            rotation: t.rotation,
            duration_ms,
            frame_rate,
            codec: t.codec,
        },
        moov,
        mdats,
    })
}

struct Shift<'a> {
    mdats: &'a [Bx],
    new_payload: &'a [u64],
}

impl Shift<'_> {
    fn apply(&self, off: u64) -> u64 {
        self.mdats
            .iter()
            .zip(self.new_payload)
            .find(|(m, _)| off >= m.payload as u64 && off < m.end as u64)
            .map_or(off, |(m, new)| off - m.payload as u64 + new)
    }
}

fn wrap(kind: &[u8; 4], body: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(body.len() + 8);
    out.extend_from_slice(&((body.len() + 8) as u32).to_be_bytes());
    out.extend_from_slice(kind);
    out.extend_from_slice(body);
    out
}

fn clean(d: &[u8], parent: &Bx, shift: &Shift) -> Result<Vec<u8>, MediaError> {
    let mut body = Vec::new();
    for b in boxes(d, parent.payload, parent.end)? {
        if DROPPED.iter().any(|k| **k == b.kind) {
            continue;
        }
        if CONTAINERS.iter().any(|k| **k == b.kind) {
            if nested_in(&b.kind) != Some(&parent.kind) {
                return Err(bad("unexpected box nesting"));
            }
            body.extend(clean(d, &b, shift)?);
            continue;
        }
        let mut raw = d[b.start..b.end].to_vec();
        let p = b.payload - b.start;
        match &b.kind {
            b"mvhd" | b"tkhd" | b"mdhd" => {
                let span = if raw.get(p) == Some(&1) { 16 } else { 8 };
                raw.get_mut(p + 4..p + 4 + span)
                    .ok_or_else(|| bad("truncated header box"))?
                    .fill(0);
            }
            b"stco" => {
                let n = be32(&raw, p + 4)? as usize;
                for i in 0..n {
                    let at = p + 8 + 4 * i;
                    let v = shift.apply(u64::from(be32(&raw, at)?));
                    let v = u32::try_from(v).map_err(|_| bad("offset overflow"))?;
                    raw[at..at + 4].copy_from_slice(&v.to_be_bytes());
                }
            }
            b"co64" => {
                let n = be32(&raw, p + 4)? as usize;
                for i in 0..n {
                    let at = p + 8 + 8 * i;
                    let v = shift.apply(be64(&raw, at)?);
                    raw[at..at + 8].copy_from_slice(&v.to_be_bytes());
                }
            }
            _ => {}
        }
        body.extend(raw);
    }
    Ok(wrap(&parent.kind, &body))
}

fn ftyp() -> Vec<u8> {
    let mut body = b"isom".to_vec();
    body.extend_from_slice(&512u32.to_be_bytes());
    for brand in [b"isom", b"iso2", b"avc1", b"mp41"] {
        body.extend_from_slice(brand);
    }
    wrap(b"ftyp", &body)
}

pub fn process(data: &[u8]) -> Result<Rewritten, MediaError> {
    let layout = analyze(data)?;
    let head = ftyp();
    let probe = Shift {
        mdats: &layout.mdats,
        new_payload: &vec![0; layout.mdats.len()],
    };
    let moov_len = clean(data, &layout.moov, &probe)?.len() as u64;
    let mut at = head.len() as u64 + moov_len;
    let mut new_payload = Vec::new();
    for m in &layout.mdats {
        new_payload.push(at + 8);
        at += 8 + (m.end - m.payload) as u64;
    }
    let shift = Shift {
        mdats: &layout.mdats,
        new_payload: &new_payload,
    };
    let moov = clean(data, &layout.moov, &shift)?;
    let mut out = head;
    out.extend(moov);
    for m in &layout.mdats {
        out.extend_from_slice(&((8 + m.end - m.payload) as u32).to_be_bytes());
        out.extend_from_slice(b"mdat");
        out.extend_from_slice(&data[m.payload..m.end]);
    }
    let check = analyze(&out)?;
    Ok(Rewritten {
        bytes: out,
        info: check.info,
    })
}
