#![allow(dead_code)]

use sha2::{Digest, Sha256};

pub const PHOTO: &[u8] = include_bytes!("../fixtures/media/photo_progressive_444.jpg");
pub const THUMB: &[u8] = include_bytes!("../fixtures/media/thumb_progressive_444.jpg");
pub const PHOTO_420: &[u8] = include_bytes!("../fixtures/media/photo_baseline_420.jpg");
pub const THUMB_420: &[u8] = include_bytes!("../fixtures/media/thumb_baseline_420.jpg");
pub const CLIP: &[u8] = include_bytes!("../fixtures/media/clip_h264.mp4");

pub fn sha256_hex(data: &[u8]) -> String {
    Sha256::digest(data)
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect()
}

pub fn contains(haystack: &[u8], needle: &[u8]) -> bool {
    haystack.windows(needle.len()).any(|w| w == needle)
}

pub fn segment(marker: u8, payload: &[u8]) -> Vec<u8> {
    let mut out = vec![0xFF, marker];
    out.extend_from_slice(&((payload.len() + 2) as u16).to_be_bytes());
    out.extend_from_slice(payload);
    out
}

pub fn insert_after_soi(jpeg: &[u8], seg: &[u8]) -> Vec<u8> {
    let mut out = jpeg[..2].to_vec();
    out.extend_from_slice(seg);
    out.extend_from_slice(&jpeg[2..]);
    out
}

pub fn exif(orientation: u16, marker: &[u8]) -> Vec<u8> {
    let mut p = b"Exif\0\0MM\0\x2a\0\0\0\x08".to_vec();
    p.extend_from_slice(&1u16.to_be_bytes());
    p.extend_from_slice(&0x0112u16.to_be_bytes());
    p.extend_from_slice(&3u16.to_be_bytes());
    p.extend_from_slice(&1u32.to_be_bytes());
    p.extend_from_slice(&orientation.to_be_bytes());
    p.extend_from_slice(&[0, 0]);
    p.extend_from_slice(&0u32.to_be_bytes());
    p.extend_from_slice(marker);
    segment(0xE1, &p)
}

pub fn with_orientation(jpeg: &[u8], orientation: u16) -> Vec<u8> {
    insert_after_soi(jpeg, &exif(orientation, b"SECRET-GPS"))
}

pub fn gray(width: u32, height: u32) -> Vec<u8> {
    let mut out = Vec::new();
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut out, 80)
        .encode(
            &vec![128u8; (width * height) as usize],
            width,
            height,
            image::ExtendedColorType::L8,
        )
        .expect("encode");
    out
}

pub fn patch(data: &[u8], needle: &[u8], offset: usize, value: u8) -> Vec<u8> {
    let at = data
        .windows(needle.len())
        .position(|w| w == needle)
        .expect("needle");
    let mut out = data.to_vec();
    out[at + offset] = value;
    out
}

pub fn multipart(fields: &[(&str, &str)], files: &[(&str, &[u8])]) -> (String, Vec<u8>) {
    let boundary = "----sauvbusard-test-boundary";
    let mut body = Vec::new();
    for (k, v) in fields {
        body.extend_from_slice(
            format!("--{boundary}\r\nContent-Disposition: form-data; name=\"{k}\"\r\n\r\n{v}\r\n")
                .as_bytes(),
        );
    }
    for (k, data) in files {
        body.extend_from_slice(
            format!("--{boundary}\r\nContent-Disposition: form-data; name=\"{k}\"; filename=\"f.bin\"\r\nContent-Type: application/octet-stream\r\n\r\n").as_bytes(),
        );
        body.extend_from_slice(data);
        body.extend_from_slice(b"\r\n");
    }
    body.extend_from_slice(format!("--{boundary}--\r\n").as_bytes());
    (format!("multipart/form-data; boundary={boundary}"), body)
}

pub fn bx(kind: &[u8; 4], payload: &[u8]) -> Vec<u8> {
    let mut out = ((payload.len() + 8) as u32).to_be_bytes().to_vec();
    out.extend_from_slice(kind);
    out.extend_from_slice(payload);
    out
}

fn full(kind: &[u8; 4], body: &[u8]) -> Vec<u8> {
    let mut p = vec![0, 0, 0, 0];
    p.extend_from_slice(body);
    bx(kind, &p)
}

fn u32s(values: &[u32]) -> Vec<u8> {
    values.iter().flat_map(|v| v.to_be_bytes()).collect()
}

struct Bits(Vec<u8>, usize);

impl Bits {
    fn bit(&mut self, b: u32) {
        if self.1.is_multiple_of(8) {
            self.0.push(0);
        }
        if b == 1 {
            let last = self.0.len() - 1;
            self.0[last] |= 0x80 >> (self.1 % 8);
        }
        self.1 += 1;
    }

    fn ue(&mut self, v: u32) {
        let x = v + 1;
        let n = 32 - x.leading_zeros();
        for _ in 0..n - 1 {
            self.bit(0);
        }
        for i in (0..n).rev() {
            self.bit((x >> i) & 1);
        }
    }
}

#[derive(Clone)]
pub struct Mp4 {
    pub width: u16,
    pub height: u16,
    pub matrix: [i32; 9],
    pub profile: u8,
    pub level: u8,
    pub chroma: u32,
    pub bit_depth: u32,
    pub sample_entry: [u8; 4],
    pub duration_ms: u32,
    pub fps: u32,
    pub sample_size: u32,
    pub chunks: usize,
    pub moov_last: bool,
    pub co64: bool,
    pub audio: bool,
    pub second_video: bool,
    pub edts: bool,
    pub udta: bool,
    pub uuid: bool,
    pub fragmented: bool,
    pub hdr_transfer: Option<u16>,
}

pub const IDENTITY: [i32; 9] = [0x10000, 0, 0, 0, 0x10000, 0, 0, 0, 0x4000_0000];

impl Mp4 {
    pub fn new() -> Self {
        Mp4 {
            width: 640,
            height: 360,
            matrix: IDENTITY,
            profile: 77,
            level: 31,
            chroma: 1,
            bit_depth: 8,
            sample_entry: *b"avc1",
            duration_ms: 2000,
            fps: 15,
            sample_size: 500,
            chunks: 1,
            moov_last: false,
            co64: false,
            audio: false,
            second_video: false,
            edts: false,
            udta: false,
            uuid: false,
            fragmented: false,
            hdr_transfer: None,
        }
    }

    pub fn rotated(mut self, degrees: u16) -> Self {
        self.matrix = match degrees {
            90 => [0, 0x10000, 0, -0x10000, 0, 0, 0, 0, 0x4000_0000],
            180 => [-0x10000, 0, 0, 0, -0x10000, 0, 0, 0, 0x4000_0000],
            270 => [0, -0x10000, 0, 0x10000, 0, 0, 0, 0, 0x4000_0000],
            _ => IDENTITY,
        };
        self
    }

    pub fn samples(&self) -> u32 {
        self.fps * self.duration_ms / 1000
    }

    fn sps(&self) -> Vec<u8> {
        let mut b = Bits(Vec::new(), 0);
        b.ue(0);
        if self.profile == 100 || self.profile == 110 {
            b.ue(self.chroma);
            if self.chroma == 3 {
                b.bit(0);
            }
            b.ue(self.bit_depth - 8);
            b.ue(self.bit_depth - 8);
        }
        b.ue(1);
        b.bit(1);
        let mut out = vec![0x67, self.profile, 0, self.level];
        out.extend(b.0);
        out
    }

    fn video_trak(&self, offsets: &[u64]) -> Vec<u8> {
        let tkhd = {
            let mut p = u32s(&[1_234_567, 1_234_567, 1, 0, self.duration_ms]);
            p.extend_from_slice(&[0; 8]);
            p.extend_from_slice(&[0; 8]);
            p.extend(self.matrix.iter().flat_map(|v| v.to_be_bytes()));
            p.extend(u32s(&[
                u32::from(self.width) << 16,
                u32::from(self.height) << 16,
            ]));
            full(b"tkhd", &p)
        };
        let mdhd = {
            let mut p = u32s(&[1_234_567, 1_234_567, 1000, self.duration_ms]);
            p.extend_from_slice(&[0x55, 0xC4, 0, 0]);
            full(b"mdhd", &p)
        };
        let hdlr = {
            let mut p = u32s(&[0]);
            p.extend_from_slice(b"vide");
            p.extend_from_slice(&[0; 12]);
            p.extend_from_slice(b"video\0");
            full(b"hdlr", &p)
        };
        let sps = self.sps();
        let avcc = {
            let mut p = vec![1, self.profile, 0, self.level, 0xFF, 0xE1];
            p.extend_from_slice(&(sps.len() as u16).to_be_bytes());
            p.extend(&sps);
            p.extend_from_slice(&[1, 0, 4, 0x68, 0xCE, 0x38, 0x80]);
            bx(b"avcC", &p)
        };
        let mut entry = vec![0u8; 6];
        entry.extend_from_slice(&1u16.to_be_bytes());
        entry.extend_from_slice(&[0; 16]);
        entry.extend_from_slice(&self.width.to_be_bytes());
        entry.extend_from_slice(&self.height.to_be_bytes());
        entry.extend(u32s(&[0x0048_0000, 0x0048_0000, 0]));
        entry.extend_from_slice(&1u16.to_be_bytes());
        entry.extend_from_slice(&[0; 32]);
        entry.extend_from_slice(&0x18u16.to_be_bytes());
        entry.extend_from_slice(&0xFFFFu16.to_be_bytes());
        entry.extend(avcc);
        if let Some(t) = self.hdr_transfer {
            let mut c = b"nclx".to_vec();
            c.extend_from_slice(&9u16.to_be_bytes());
            c.extend_from_slice(&t.to_be_bytes());
            c.extend_from_slice(&9u16.to_be_bytes());
            c.push(0);
            entry.extend(bx(b"colr", &c));
        }
        let stsd = {
            let mut p = u32s(&[1]);
            p.extend(bx(&self.sample_entry, &entry));
            full(b"stsd", &p)
        };
        let n = self.samples();
        let stts = full(b"stts", &u32s(&[1, n, self.duration_ms / n.max(1)]));
        let per_chunk = n / self.chunks as u32;
        let stsc = full(b"stsc", &u32s(&[1, 1, per_chunk, 1]));
        let mut stsz_body = u32s(&[0, n]);
        stsz_body.extend(u32s(&vec![self.sample_size; n as usize]));
        let stsz = full(b"stsz", &stsz_body);
        let stco = if self.co64 {
            let mut p = u32s(&[offsets.len() as u32]);
            p.extend(offsets.iter().flat_map(|o| o.to_be_bytes()));
            full(b"co64", &p)
        } else {
            let mut p = u32s(&[offsets.len() as u32]);
            p.extend(offsets.iter().flat_map(|o| (*o as u32).to_be_bytes()));
            full(b"stco", &p)
        };
        let stbl = bx(b"stbl", &[stsd, stts, stsc, stsz, stco].concat());
        let dref = {
            let mut p = u32s(&[0, 1]);
            p.extend(bx(b"url ", &[0, 0, 0, 1]));
            bx(b"dref", &p)
        };
        let dinf = bx(b"dinf", &dref);
        let minf = bx(
            b"minf",
            &[full(b"vmhd", &[0, 1, 0, 0, 0, 0, 0, 0, 0, 0]), dinf, stbl].concat(),
        );
        let mdia = bx(b"mdia", &[mdhd, hdlr, minf].concat());
        let mut parts = vec![tkhd];
        if self.edts {
            let mut elst = u32s(&[1, self.duration_ms, 2]);
            elst.extend_from_slice(&[0, 1, 0, 0]);
            parts.push(bx(b"edts", &full(b"elst", &elst)));
        }
        parts.push(mdia);
        bx(b"trak", &parts.concat())
    }

    fn audio_trak() -> Vec<u8> {
        let tkhd = full(b"tkhd", &[0; 80]);
        let mdhd = full(b"mdhd", &u32s(&[0, 0, 44100, 44100, 0]));
        let mut h = u32s(&[0]);
        h.extend_from_slice(b"soun");
        h.extend_from_slice(&[0; 13]);
        let hdlr = full(b"hdlr", &h);
        bx(
            b"trak",
            &[tkhd, bx(b"mdia", &[mdhd, hdlr].concat())].concat(),
        )
    }

    fn moov(&self, offsets: &[u64]) -> Vec<u8> {
        let mvhd = {
            let mut p = u32s(&[1_234_567, 1_234_567, 1000, self.duration_ms, 0x10000]);
            p.extend_from_slice(&[1, 0]);
            p.extend_from_slice(&[0; 10]);
            p.extend(IDENTITY.iter().flat_map(|v| v.to_be_bytes()));
            p.extend_from_slice(&[0; 24]);
            p.extend(u32s(&[3]));
            full(b"mvhd", &p)
        };
        let mut parts = vec![mvhd, self.video_trak(offsets)];
        if self.second_video {
            parts.push(self.video_trak(offsets));
        }
        if self.audio {
            parts.push(Self::audio_trak());
        }
        if self.udta {
            parts.push(bx(
                b"udta",
                &bx(
                    b"meta",
                    &[
                        0, 0, 0, 0, b'S', b'E', b'C', b'R', b'E', b'T', b'-', b'U', b'D', b'T',
                        b'A',
                    ],
                ),
            ));
        }
        if self.fragmented {
            parts.push(bx(b"mvex", &[]));
        }
        bx(b"moov", &parts.concat())
    }

    pub fn build(&self) -> Vec<u8> {
        let mut ftyp = b"mp42".to_vec();
        ftyp.extend(u32s(&[0]));
        ftyp.extend_from_slice(b"mp42isom");
        let ftyp = bx(b"ftyp", &ftyp);
        let mut head = ftyp.clone();
        if self.uuid {
            head.extend(bx(b"uuid", b"0123456789abcdefSECRET-UUID"));
        }
        head.extend(bx(b"free", &[0; 24]));
        let n = self.samples() as usize;
        let per = n / self.chunks;
        let payloads: Vec<Vec<u8>> = (0..self.chunks)
            .map(|c| {
                (0..per * self.sample_size as usize)
                    .map(|i| ((c * 7 + i) % 251) as u8)
                    .collect()
            })
            .collect();
        let moov_len = self.moov(&vec![0; self.chunks]).len();
        let mdat_start = if self.moov_last {
            head.len()
        } else {
            head.len() + moov_len
        };
        let mut at = mdat_start + 8;
        let mut offsets = Vec::new();
        for p in &payloads {
            offsets.push(at as u64);
            at += p.len() + 8;
        }
        let mut out = head;
        let moov = self.moov(&offsets);
        if !self.moov_last {
            out.extend(&moov);
        }
        for p in &payloads {
            out.extend(bx(b"mdat", p));
        }
        if self.moov_last {
            out.extend(&moov);
        }
        out
    }
}

impl Default for Mp4 {
    fn default() -> Self {
        Self::new()
    }
}

use super::{NEST, OBS_PLAIN, TestApp, uid};
use axum::body::Body;
use axum::http::{HeaderMap, Method, Request, StatusCode, header};
use http_body_util::BodyExt;
use serde_json::Value;
use tower::ServiceExt;

pub struct Reply {
    pub status: StatusCode,
    pub headers: HeaderMap,
    pub body: Vec<u8>,
}

impl Reply {
    pub fn json(&self) -> Value {
        serde_json::from_slice(&self.body).unwrap_or(Value::Null)
    }

    pub fn code(&self) -> String {
        self.json()["code"].as_str().unwrap_or_default().to_string()
    }
}

impl TestApp {
    pub async fn call(
        &self,
        method: Method,
        path: &str,
        user: Option<&str>,
        headers: &[(&str, String)],
        body: Vec<u8>,
    ) -> Reply {
        let mut req = Request::builder().method(method).uri(path);
        if let Some(u) = user {
            req = req.header(header::AUTHORIZATION, format!("Bearer {}", self.token(u)));
        }
        for (k, v) in headers {
            req = req.header(*k, v);
        }
        let res = self
            .router
            .clone()
            .oneshot(req.body(Body::from(body)).expect("request"))
            .await
            .expect("response");
        let status = res.status();
        let headers = res.headers().clone();
        let body = res
            .into_body()
            .collect()
            .await
            .expect("body")
            .to_bytes()
            .to_vec();
        Reply {
            status,
            headers,
            body,
        }
    }

    pub async fn plain(&self, method: Method, path: &str, user: &str) -> Reply {
        self.call(method, path, Some(user), &[], Vec::new()).await
    }

    pub async fn form(
        &self,
        path: &str,
        user: &str,
        fields: &[(&str, &str)],
        files: &[(&str, &[u8])],
    ) -> Reply {
        let (ct, body) = multipart(fields, files);
        self.call(
            Method::POST,
            path,
            Some(user),
            &[("content-type", ct)],
            body,
        )
        .await
    }

    pub async fn upload_photo(&self, user: &str, id: &str, parent: (&str, &str)) -> Reply {
        self.form(
            "/api/v1/photos",
            user,
            &[("id", id), parent],
            &[("file", PHOTO), ("thumb", THUMB)],
        )
        .await
    }

    pub async fn create_video(
        &self,
        user: &str,
        id: &str,
        parent: (&str, &str),
        video: &[u8],
    ) -> Reply {
        self.create_video_declared(user, id, parent, video.len() as u64, &sha256_hex(video))
            .await
    }

    pub async fn create_video_declared(
        &self,
        user: &str,
        id: &str,
        parent: (&str, &str),
        bytes: u64,
        sha: &str,
    ) -> Reply {
        let bytes = bytes.to_string();
        self.form(
            "/api/v1/videos",
            user,
            &[("id", id), parent, ("bytes", &bytes), ("sha256", sha)],
            &[("poster", PHOTO), ("poster_thumb", THUMB)],
        )
        .await
    }

    pub async fn put_chunk(
        &self,
        user: &str,
        id: &str,
        video: &[u8],
        start: usize,
        end: usize,
    ) -> Reply {
        let range = format!("bytes {}-{}/{}", start, end - 1, video.len());
        self.call(
            Method::PUT,
            &format!("/api/v1/videos/{id}/content"),
            Some(user),
            &[("content-range", range)],
            video[start..end].to_vec(),
        )
        .await
    }

    pub async fn upload_all(&self, user: &str, id: &str, video: &[u8], chunk: usize) -> Reply {
        self.upload_from(user, id, video, 0, chunk).await
    }

    pub async fn upload_from(
        &self,
        user: &str,
        id: &str,
        video: &[u8],
        from: usize,
        chunk: usize,
    ) -> Reply {
        let mut last = None;
        let mut at = from;
        while at < video.len() {
            let end = (at + chunk).min(video.len());
            let r = self.put_chunk(user, id, video, at, end).await;
            if r.status != StatusCode::OK {
                return r;
            }
            at = end;
            last = Some(r);
        }
        last.expect("chunks")
    }

    pub fn part_file(&self, id: &str) -> std::path::PathBuf {
        self.dir.path().join("uploads").join(format!("{id}.part"))
    }

    pub fn store_file(&self, key: &str) -> std::path::PathBuf {
        self.dir.path().join("photos").join(key)
    }
}

pub fn obs_parent() -> (&'static str, &'static str) {
    ("observation_id", OBS_PLAIN)
}

pub fn nest_parent() -> (&'static str, &'static str) {
    ("nest_id", NEST)
}

pub fn vid(n: u32) -> String {
    uid(9000 + n)
}
